extends RefCounted
class_name LeaderboardBoard

# =============================================================================
# VOLTSPIRE LEADERBOARD — ranking logic + snapshot cache (logic-only layer)
#
# Lore hook (§13.5): Voltspire is "obsessed with records to three decimal
# places" with "visible timers everywhere". This module is the data behind the
# physical board: five ranked categories, each snapshotted rather than queried
# live, with the next-refresh countdown exposed so the world object can render
# a Voltspire-appropriate visible timer.
#
# INFRASTRUCTURE NOTE — the §27.10 dependency is already satisfied:
# §27.8 Arena and §27.9 Guild Battle both carry a hard "needs the account
# backend from §27.10 first" warning. That backend EXISTS
# (scripts/systems/account_manager.gd, with MockAccountBackend), so this module
# is unblocked on the same terms Arena/Guild Battle were.
#
# This module follows the exact discipline of pvp_arena.gd / guild_battle.gd:
# it is pure logic and NEVER reaches across the network itself. The host pulls
# rows from the §27.10 backend and hands them in as plain Dictionaries, so the
# whole thing is testable with mock data.
#
# WHY SNAPSHOTS, NOT LIVE QUERIES (same reasoning as the Arena/Guild Battle
# async model and the Aetherwalker presence pool): every player standing at the
# board would otherwise issue a full sort against every other player's row on
# every tab switch. Instead each category holds a cached snapshot refreshed on
# a fixed interval (REFRESH_INTERVAL_SEC, placeholder 15 min). Between refreshes
# every view is served from memory for zero backend load.
#
# WEEKLY CATEGORIES: Arena Rank and Guild Battle Standings reset weekly, which
# matches the Rival bond's existing "weekly leaderboard/duel comparison" cadence
# (§ bond table) and the §27.9 weekly Guild Battle event. The week index reuses
# the SAME UTC-week arithmetic already used by cosmetic_shop_manager.gd
# (unix / 604800) rather than inventing a second calendar.
# =============================================================================

# --- Categories -------------------------------------------------------------
enum Category {
	ARENA_RANK = 0,          # weekly reset
	GUILD_BATTLE = 1,        # weekly reset, per-guild
	FASTEST_DUNGEON = 2,     # all-time, per-dungeon
	AETHERLING_LEVEL = 3,    # all-time
	FIVE_STAR_HEROES = 4,    # all-time
}

const CATEGORY_IDS: Array = [
	"arena_rank",
	"guild_battle",
	"fastest_dungeon",
	"aetherling_level",
	"five_star_heroes",
]

const CATEGORY_NAMES: Array = [
	"Arena Rank",
	"Guild Battle Standings",
	"Fastest Dungeon Clears",
	"Aetherling Level",
	"Most 5-Star Heroes",
]

## Categories that wipe on the weekly boundary. Arena mirrors the Rival bond's
## weekly duel-comparison cadence; Guild Battle is a weekly event by spec.
const WEEKLY_CATEGORIES: Array = [Category.ARENA_RANK, Category.GUILD_BATTLE]

## Lower-is-better categories (a dungeon clear TIME ranks ascending).
const ASCENDING_CATEGORIES: Array = [Category.FASTEST_DUNGEON]

# --- Tuning -----------------------------------------------------------------
const TOP_N := 10
## Placeholder cadence — snapshot rather than live-query. 15 minutes.
const REFRESH_INTERVAL_SEC := 900
const SECONDS_PER_WEEK := 604800

# --- Determinism hook -------------------------------------------------------
# Mirrors cadence_timing.gd's injectable clock so tests never read the wall
# clock. Returns unix seconds.
var _now_provider: Callable = func() -> int: return int(Time.get_unix_time_from_system())

func set_now_provider(p: Callable) -> void:
	_now_provider = p

func now_unix() -> int:
	return int(_now_provider.call())


# --- State ------------------------------------------------------------------
## category(int) -> {rows: Array, taken_at: int, week: int, scope: String}
var _snapshots: Dictionary = {}
## Set by the host; a duck-typed object exposing pull_leaderboard(category_id,
## scope) -> Array of row dicts. Normally AccountManager.
var source: RefCounted = null
## The local player's account/profile id, used to pin their own rank.
var self_id: String = ""
## Counts how many times we actually hit the source (tests assert cache works).
var fetch_count: int = 0


# -----------------------------------------------------------------------------
# WEEK ARITHMETIC (shared idiom with cosmetic_shop_manager.gd)
# -----------------------------------------------------------------------------

## UTC week index. Same formula the weekly cosmetic rotation already uses, so
## every weekly system in the project rolls over on the same boundary.
static func week_index(unix_time: int) -> int:
	return int(unix_time) / SECONDS_PER_WEEK


## Unix timestamp of the next weekly rollover after `unix_time`.
static func next_weekly_reset(unix_time: int) -> int:
	return (week_index(unix_time) + 1) * SECONDS_PER_WEEK


static func is_weekly(category: int) -> bool:
	return WEEKLY_CATEGORIES.has(category)


static func is_ascending(category: int) -> bool:
	return ASCENDING_CATEGORIES.has(category)


static func category_id(category: int) -> String:
	if category < 0 or category >= CATEGORY_IDS.size():
		return ""
	return CATEGORY_IDS[category]


static func category_name(category: int) -> String:
	if category < 0 or category >= CATEGORY_NAMES.size():
		return ""
	return CATEGORY_NAMES[category]


# -----------------------------------------------------------------------------
# SORTING
# -----------------------------------------------------------------------------

## Sort rows for a category and assign 1-based ranks.
##
## A row is {id, name, score, ...}. Ties are broken by id so the ordering is
## STABLE and identical for every client viewing the same snapshot (the same
## determinism rule guild_battle.gd's _sort_by_level follows). Voltspire ranks
## times to three decimal places, so scores stay floats and are never rounded
## to int here.
static func sort_rows(rows: Array, category: int) -> Array:
	var out: Array = []
	for r in rows:
		if r is Dictionary:
			out.append((r as Dictionary).duplicate(true))
	var ascending := is_ascending(category)
	out.sort_custom(func(a, b):
		var sa := float(a.get("score", 0.0))
		var sb := float(b.get("score", 0.0))
		if is_equal_approx(sa, sb):
			# Stable, client-independent tiebreak.
			return str(a.get("id", "")) < str(b.get("id", ""))
		return sa < sb if ascending else sa > sb
	)
	for i in range(out.size()):
		out[i]["rank"] = i + 1
	return out


# -----------------------------------------------------------------------------
# SNAPSHOT / CACHE
# -----------------------------------------------------------------------------

## Is the cached snapshot for `category` still valid at `now`?
## Invalid when: never taken, older than REFRESH_INTERVAL_SEC, the requested
## scope differs (a different dungeon tab), or — for weekly categories — the
## UTC week rolled over since it was taken.
func is_snapshot_valid(category: int, now: int, scope: String = "") -> bool:
	if not _snapshots.has(category):
		return false
	var snap: Dictionary = _snapshots[category]
	if str(snap.get("scope", "")) != scope:
		return false
	if now - int(snap.get("taken_at", 0)) >= REFRESH_INTERVAL_SEC:
		return false
	if is_weekly(category) and week_index(now) != int(snap.get("week", -1)):
		return false
	return true


## Seconds until this category's snapshot next refreshes (Voltspire's "visible
## timer"). Returns 0 when a refresh is already due.
func seconds_until_refresh(category: int, now: int) -> int:
	if not _snapshots.has(category):
		return 0
	var snap: Dictionary = _snapshots[category]
	var due: int = int(snap.get("taken_at", 0)) + REFRESH_INTERVAL_SEC
	return max(0, due - now)


## Pull fresh rows from the source and cache them. Called only by refresh().
func _fetch(category: int, scope: String) -> Array:
	fetch_count += 1
	if source == null or not source.has_method("pull_leaderboard"):
		return []
	var raw = source.call("pull_leaderboard", category_id(category), scope)
	return raw if raw is Array else []


## Force a snapshot refresh for one category, ignoring cache validity.
func refresh(category: int, now: int = -1, scope: String = "") -> Array:
	var t: int = now if now >= 0 else now_unix()
	var rows := sort_rows(_fetch(category, scope), category)
	_snapshots[category] = {
		"rows": rows,
		"taken_at": t,
		"week": week_index(t),
		"scope": scope,
	}
	return rows


## Refresh every category whose snapshot has expired. Returns the categories
## that were actually refreshed. The host calls this on a timer; it is safe to
## call every frame because it no-ops while snapshots are valid.
func refresh_due(now: int = -1, scope: String = "") -> Array:
	var t: int = now if now >= 0 else now_unix()
	var refreshed: Array = []
	for c in [
		Category.ARENA_RANK,
		Category.GUILD_BATTLE,
		Category.FASTEST_DUNGEON,
		Category.AETHERLING_LEVEL,
		Category.FIVE_STAR_HEROES,
	]:
		var s: String = scope if c == Category.FASTEST_DUNGEON else ""
		if not is_snapshot_valid(c, t, s):
			refresh(c, t, s)
			refreshed.append(c)
	return refreshed


## Get the cached rows for a category, refreshing ONLY if the snapshot is stale.
## This is the read path every UI view uses — it must not hit the backend while
## a snapshot is valid.
func get_rows(category: int, now: int = -1, scope: String = "") -> Array:
	var t: int = now if now >= 0 else now_unix()
	if not is_snapshot_valid(category, t, scope):
		refresh(category, t, scope)
	return _snapshots[category]["rows"]


# -----------------------------------------------------------------------------
# VIEW: TOP 10 + OWN RANK PINNED
# -----------------------------------------------------------------------------

## Build the display payload for one category tab.
##
## Returns:
##   {
##     category, category_id, category_name, scope, weekly,
##     top:          Array (<= TOP_N rows, rank-assigned),
##     own:          Dictionary (the player's own row, or {} if unranked),
##     own_in_top:   bool  (true when the player is already inside `top`)
##     total:        int   (full participant count)
##     taken_at:     int   (snapshot time — the board shows its own staleness)
##     next_refresh_sec: int
##     next_weekly_reset: int (0 for all-time categories)
##   }
##
## `own` is ALWAYS populated when the player has a row, even at rank 4,812 —
## the board never shows a bare top-10 with nothing for the viewer. When the
## player is already in the top 10 the same row is returned AND `own_in_top` is
## true, so the UI can highlight in place instead of duplicating the line.
func get_view(category: int, now: int = -1, scope: String = "") -> Dictionary:
	var t: int = now if now >= 0 else now_unix()
	var rows := get_rows(category, t, scope)
	var top: Array = rows.slice(0, min(TOP_N, rows.size()))

	var own: Dictionary = {}
	var own_in_top := false
	if self_id != "":
		for r in rows:
			if str(r.get("id", "")) == self_id:
				own = (r as Dictionary).duplicate(true)
				own_in_top = int(r.get("rank", 0)) <= TOP_N
				break

	var snap: Dictionary = _snapshots.get(category, {})
	return {
		"category": category,
		"category_id": category_id(category),
		"category_name": category_name(category),
		"scope": scope,
		"weekly": is_weekly(category),
		"top": top,
		"own": own,
		"own_in_top": own_in_top,
		"total": rows.size(),
		"taken_at": int(snap.get("taken_at", t)),
		"next_refresh_sec": seconds_until_refresh(category, t),
		"next_weekly_reset": next_weekly_reset(t) if is_weekly(category) else 0,
	}


## Convenience: the player's rank in a category, or -1 when unranked.
func own_rank(category: int, now: int = -1, scope: String = "") -> int:
	var v := get_view(category, now, scope)
	if v["own"].is_empty():
		return -1
	return int(v["own"].get("rank", -1))


# -----------------------------------------------------------------------------
# FORMATTING (Voltspire: records to three decimal places)
# -----------------------------------------------------------------------------

## Format a score for display. Dungeon clear times render to THREE DECIMAL
## PLACES per Voltspire's stated obsession; count/level categories render as
## plain integers.
static func format_score(category: int, score: float) -> String:
	match category:
		Category.FASTEST_DUNGEON:
			return "%.3f" % score
		Category.GUILD_BATTLE:
			# Guild Battle score is a participation-adjusted win RATE (0..1),
			# matching guild_battle.gd's guild_a_score/guild_b_score floats.
			return "%.1f%%" % (score * 100.0)
		_:
			return str(int(round(score)))


## Format a countdown as Voltspire's clipped, numbers-forward wrist display.
static func format_countdown(seconds: int) -> String:
	var s: int = max(0, seconds)
	var d: int = s / 86400
	var h: int = (s % 86400) / 3600
	var m: int = (s % 3600) / 60
	var sec: int = s % 60
	if d > 0:
		return "%dd %02dh %02dm %02ds" % [d, h, m, sec]
	return "%02dh %02dm %02ds" % [h, m, sec]
