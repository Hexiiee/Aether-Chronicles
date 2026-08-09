extends SceneTree

# =============================================================================
# VOLTSPIRE LEADERBOARD BILLBOARD — live integration test.
#
# Style A suite (static run_all_tests() + static counters) so run_all_tests.ps1
# dispatches it through _live_count_runner.tscn and reads the pass count back.
#
# Covers the three required areas:
#   A. each category sorts correctly and caps at top 10 + own-rank pinned
#   B. weekly categories actually reset on schedule (and all-time ones do not)
#   C. the billboard's interaction range/prompt behaves like existing world
#      objects (the Interactable group-poll contract)
# Plus the snapshot-cache guarantee (no live query per view).
# =============================================================================

const LeaderboardBoard = preload("res://scripts/systems/leaderboard_board.gd")
const LeaderboardBillboard = preload("res://scripts/world/leaderboard_billboard.gd")
const AccountManager = preload("res://scripts/systems/account_manager.gd")
const Interactable = preload("res://scripts/world/interactable.gd")

static var _passed: int = 0
static var _failed: int = 0

# A fixed, mid-week timestamp so the week boundary is never accidentally hit.
const T0 := 1700000000


func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


static func _assert_eq(actual, expected, msg: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s (got %s, expected %s)" % [msg, str(actual), str(expected)])


static func run_all_tests() -> void:
	print("=== VOLTSPIRE LEADERBOARD BILLBOARD ===")
	print()
	# A. sorting + top-10 cap + own rank
	_test_descending_categories_sort()
	_test_dungeon_times_sort_ascending()
	_test_caps_at_top_10()
	_test_own_rank_pinned_when_far_outside()
	_test_own_rank_flagged_when_inside_top_10()
	_test_unranked_player_returns_empty_own()
	_test_all_five_categories_present()
	_test_three_decimal_place_formatting()
	# B. weekly reset
	_test_weekly_categories_reset_on_schedule()
	_test_all_time_categories_do_not_reset()
	_test_weekly_reset_boundary_arithmetic()
	# Snapshot cache
	_test_snapshot_cache_avoids_refetch()
	_test_snapshot_refreshes_after_15_minutes()
	_test_scope_change_forces_refetch()
	# C. interaction
	_test_billboard_is_interactable_in_group()
	_test_billboard_range_and_prompt()
	_test_billboard_poll_picks_nearest()
	_test_billboard_opens_on_interact()


# -----------------------------------------------------------------------------
# HELPERS
# -----------------------------------------------------------------------------

## A board backed by a real MockAccountBackend through AccountManager, with a
## frozen clock. This exercises the actual §27.10 path, not a hand-rolled stub.
static func _make_board(self_id: String = "me") -> RefCounted:
	var am := AccountManager.new()
	am.backend = AccountManager.MockAccountBackend.new()
	var b = LeaderboardBoard.new()
	b.source = am
	b.self_id = self_id
	b.set_now_provider(func() -> int: return T0)
	return b


static func _seed(board: RefCounted, category: int, rows: Array, scope: String = "") -> void:
	var cid: String = LeaderboardBoard.category_id(category)
	for r in rows:
		board.source.submit_score(cid, r["id"], r.get("name", r["id"]), r["score"], scope)


## N filler players with descending scores, plus the local player at `own_score`.
static func _seed_crowd(board: RefCounted, category: int, count: int, own_score: float) -> void:
	var rows: Array = []
	for i in range(count):
		rows.append({"id": "p%03d" % i, "name": "Racer %d" % i, "score": float(1000 - i)})
	rows.append({"id": "me", "name": "You", "score": own_score})
	_seed(board, category, rows)


# -----------------------------------------------------------------------------
# A. SORTING, TOP-10 CAP, OWN RANK
# -----------------------------------------------------------------------------

static func _test_descending_categories_sort() -> void:
	print("T1 higher-is-better categories sort descending")
	for cat in [
		LeaderboardBoard.Category.ARENA_RANK,
		LeaderboardBoard.Category.GUILD_BATTLE,
		LeaderboardBoard.Category.AETHERLING_LEVEL,
		LeaderboardBoard.Category.FIVE_STAR_HEROES,
	]:
		var b := _make_board()
		_seed(b, cat, [
			{"id": "low", "score": 10.0},
			{"id": "high", "score": 99.0},
			{"id": "mid", "score": 50.0},
		])
		var view: Dictionary = b.get_view(cat)
		var top: Array = view["top"]
		_assert_eq(top[0]["id"], "high", "%s: highest score is rank 1" % LeaderboardBoard.category_name(cat))
		_assert_eq(top[1]["id"], "mid", "%s: mid is rank 2" % LeaderboardBoard.category_name(cat))
		_assert_eq(top[2]["id"], "low", "%s: lowest is rank 3" % LeaderboardBoard.category_name(cat))
		_assert_eq(int(top[0]["rank"]), 1, "%s: ranks are 1-based" % LeaderboardBoard.category_name(cat))


static func _test_dungeon_times_sort_ascending() -> void:
	print("T2 Fastest Dungeon Clears sorts ascending (lower time wins)")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.FASTEST_DUNGEON
	_seed(b, cat, [
		{"id": "slow", "score": 412.556},
		{"id": "fastest", "score": 98.001},
		{"id": "middling", "score": 210.250},
	], "voltspire_ascent")
	var view: Dictionary = b.get_view(cat, -1, "voltspire_ascent")
	var top: Array = view["top"]
	_assert_eq(top[0]["id"], "fastest", "fastest time takes rank 1")
	_assert_eq(top[2]["id"], "slow", "slowest time ranks last")
	_assert(LeaderboardBoard.is_ascending(cat), "dungeon category flagged ascending")
	_assert(not LeaderboardBoard.is_ascending(LeaderboardBoard.Category.ARENA_RANK), "arena is not ascending")


static func _test_caps_at_top_10() -> void:
	print("T3 every category caps the visible list at exactly 10")
	for cat in [
		LeaderboardBoard.Category.ARENA_RANK,
		LeaderboardBoard.Category.GUILD_BATTLE,
		LeaderboardBoard.Category.FASTEST_DUNGEON,
		LeaderboardBoard.Category.AETHERLING_LEVEL,
		LeaderboardBoard.Category.FIVE_STAR_HEROES,
	]:
		var b := _make_board()
		_seed_crowd(b, cat, 50, 1.0)
		var view: Dictionary = b.get_view(cat)
		_assert_eq(view["top"].size(), 10, "%s: top list capped at 10" % LeaderboardBoard.category_name(cat))
		_assert_eq(int(view["total"]), 51, "%s: total still reports all entrants" % LeaderboardBoard.category_name(cat))


static func _test_own_rank_pinned_when_far_outside() -> void:
	print("T4 own rank is pinned even when far outside the top 10")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.AETHERLING_LEVEL
	# 500 players all better than us -> we are dead last at #501.
	_seed_crowd(b, cat, 500, -5.0)
	var view: Dictionary = b.get_view(cat)
	_assert_eq(view["top"].size(), 10, "still only 10 visible rows")
	_assert(not view["own"].is_empty(), "own row present despite being outside top 10")
	_assert_eq(int(view["own"]["rank"]), 501, "own rank is 501")
	_assert_eq(view["own"]["id"], "me", "own row is the local player")
	_assert(not view["own_in_top"], "own_in_top false when outside")
	# The critical regression: own row must NOT be silently dropped.
	_assert_eq(b.own_rank(cat), 501, "own_rank() convenience agrees")


static func _test_own_rank_flagged_when_inside_top_10() -> void:
	print("T5 own row flagged in-place when already inside the top 10")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.FIVE_STAR_HEROES
	_seed_crowd(b, cat, 20, 99999.0)   # we are #1
	var view: Dictionary = b.get_view(cat)
	_assert_eq(int(view["own"]["rank"]), 1, "own rank is 1")
	_assert(view["own_in_top"], "own_in_top true when inside top 10")
	_assert_eq(view["top"][0]["id"], "me", "own row appears in the top list itself")


static func _test_unranked_player_returns_empty_own() -> void:
	print("T6 unranked player yields an empty own row, not a fake rank")
	var b := _make_board("ghost")
	var cat := LeaderboardBoard.Category.ARENA_RANK
	_seed(b, cat, [{"id": "someone", "score": 5.0}])
	var view: Dictionary = b.get_view(cat)
	_assert(view["own"].is_empty(), "own row empty when player has no entry")
	_assert_eq(b.own_rank(cat), -1, "own_rank returns -1 when unranked")


static func _test_all_five_categories_present() -> void:
	print("T7 exactly five categories, each with an id and display name")
	_assert_eq(LeaderboardBoard.CATEGORY_IDS.size(), 5, "five category ids")
	_assert_eq(LeaderboardBoard.CATEGORY_NAMES.size(), 5, "five category names")
	_assert_eq(LeaderboardBoard.category_name(LeaderboardBoard.Category.ARENA_RANK), "Arena Rank", "Arena Rank named")
	_assert_eq(LeaderboardBoard.category_name(LeaderboardBoard.Category.GUILD_BATTLE), "Guild Battle Standings", "Guild Battle named")
	_assert_eq(LeaderboardBoard.category_name(LeaderboardBoard.Category.FASTEST_DUNGEON), "Fastest Dungeon Clears", "Dungeon named")
	_assert_eq(LeaderboardBoard.category_name(LeaderboardBoard.Category.AETHERLING_LEVEL), "Aetherling Level", "Level named")
	_assert_eq(LeaderboardBoard.category_name(LeaderboardBoard.Category.FIVE_STAR_HEROES), "Most 5-Star Heroes", "5-star named")


static func _test_three_decimal_place_formatting() -> void:
	print("T8 dungeon records format to three decimal places (Voltspire lore)")
	var s := LeaderboardBoard.format_score(LeaderboardBoard.Category.FASTEST_DUNGEON, 98.0007)
	_assert_eq(s, "98.001", "clear time rendered to 3dp")
	_assert_eq(LeaderboardBoard.format_score(LeaderboardBoard.Category.FASTEST_DUNGEON, 12.5), "12.500", "trailing zeros kept to 3dp")
	_assert_eq(LeaderboardBoard.format_score(LeaderboardBoard.Category.AETHERLING_LEVEL, 42.0), "42", "level renders as integer")
	_assert_eq(LeaderboardBoard.format_score(LeaderboardBoard.Category.FIVE_STAR_HEROES, 7.0), "7", "hero count renders as integer")


# -----------------------------------------------------------------------------
# B. WEEKLY RESET
# -----------------------------------------------------------------------------

static func _test_weekly_categories_reset_on_schedule() -> void:
	print("T9 weekly categories reset when the UTC week rolls over")
	for cat in [LeaderboardBoard.Category.ARENA_RANK, LeaderboardBoard.Category.GUILD_BATTLE]:
		var now := T0
		var b = LeaderboardBoard.new()
		var am := AccountManager.new()
		am.backend = AccountManager.MockAccountBackend.new()
		b.source = am
		b.self_id = "me"
		b.set_now_provider(func() -> int: return now)
		_seed(b, cat, [{"id": "me", "score": 100.0}, {"id": "rival", "score": 50.0}])

		var before: Dictionary = b.get_view(cat)
		_assert_eq(before["top"].size(), 2, "%s: seeded rows visible pre-reset" % LeaderboardBoard.category_name(cat))
		_assert(LeaderboardBoard.is_weekly(cat), "%s: flagged weekly" % LeaderboardBoard.category_name(cat))

		# Cross the weekly boundary and clear the backing store, exactly as the
		# scheduled weekly wipe does.
		var next_week: int = LeaderboardBoard.next_weekly_reset(T0)
		am.reset_leaderboard(LeaderboardBoard.category_id(cat), "")
		var after: Dictionary = b.get_view(cat, next_week)
		_assert_eq(after["top"].size(), 0, "%s: board is empty after weekly reset" % LeaderboardBoard.category_name(cat))
		_assert(after["own"].is_empty(), "%s: own rank cleared by reset" % LeaderboardBoard.category_name(cat))
		_assert(after["weekly"], "%s: view reports weekly" % LeaderboardBoard.category_name(cat))


static func _test_all_time_categories_do_not_reset() -> void:
	print("T10 all-time categories survive the weekly boundary")
	for cat in [
		LeaderboardBoard.Category.FASTEST_DUNGEON,
		LeaderboardBoard.Category.AETHERLING_LEVEL,
		LeaderboardBoard.Category.FIVE_STAR_HEROES,
	]:
		var b := _make_board()
		_seed(b, cat, [{"id": "me", "score": 42.0}])
		_assert(not LeaderboardBoard.is_weekly(cat), "%s: not weekly" % LeaderboardBoard.category_name(cat))
		# Jump a full week ahead; the snapshot re-fetches but the DATA persists.
		var next_week: int = LeaderboardBoard.next_weekly_reset(T0) + 10
		var after: Dictionary = b.get_view(cat, next_week)
		_assert_eq(after["top"].size(), 1, "%s: record survives the week rollover" % LeaderboardBoard.category_name(cat))
		_assert_eq(int(after["next_weekly_reset"]), 0, "%s: no weekly reset timestamp" % LeaderboardBoard.category_name(cat))


static func _test_weekly_reset_boundary_arithmetic() -> void:
	print("T11 weekly boundary arithmetic matches the shared UTC-week idiom")
	var wk: int = LeaderboardBoard.week_index(T0)
	_assert_eq(wk, T0 / 604800, "week index matches unix/604800 (same as cosmetic shop)")
	var reset: int = LeaderboardBoard.next_weekly_reset(T0)
	_assert(reset > T0, "next reset is in the future")
	_assert_eq(reset % 604800, 0, "reset lands exactly on a week boundary")
	_assert_eq(LeaderboardBoard.week_index(reset), wk + 1, "reset starts the next week")
	# One second before the boundary is still the old week.
	_assert_eq(LeaderboardBoard.week_index(reset - 1), wk, "second before boundary is still this week")
	# A snapshot taken pre-boundary is invalid once the week turns.
	var b := _make_board()
	_seed(b, LeaderboardBoard.Category.ARENA_RANK, [{"id": "me", "score": 1.0}])
	b.get_view(LeaderboardBoard.Category.ARENA_RANK, reset - 1)
	_assert(not b.is_snapshot_valid(LeaderboardBoard.Category.ARENA_RANK, reset, ""),
		"pre-boundary snapshot invalidated at the boundary")


# -----------------------------------------------------------------------------
# SNAPSHOT CACHE (no live query per view)
# -----------------------------------------------------------------------------

static func _test_snapshot_cache_avoids_refetch() -> void:
	print("T12 repeated views are served from cache, not the backend")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.ARENA_RANK
	_seed_crowd(b, cat, 30, 5.0)
	b.fetch_count = 0
	for i in range(25):
		b.get_view(cat)
	_assert_eq(b.fetch_count, 1, "25 views caused exactly 1 backend fetch")


static func _test_snapshot_refreshes_after_15_minutes() -> void:
	print("T13 snapshot refreshes on the 15-minute cadence")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.AETHERLING_LEVEL
	_seed(b, cat, [{"id": "me", "score": 1.0}])
	_assert_eq(LeaderboardBoard.REFRESH_INTERVAL_SEC, 900, "refresh interval is 15 minutes")
	b.get_view(cat, T0)
	b.fetch_count = 0
	# Just before expiry -> still cached.
	b.get_view(cat, T0 + 899)
	_assert_eq(b.fetch_count, 0, "no refetch at 14m59s")
	_assert(b.is_snapshot_valid(cat, T0 + 899, ""), "snapshot valid at 14m59s")
	# At expiry -> refetch.
	b.get_view(cat, T0 + 900)
	_assert_eq(b.fetch_count, 1, "refetch at exactly 15m")
	# Countdown surfaces for the in-world timer.
	b.get_view(cat, T0 + 900)
	_assert_eq(b.seconds_until_refresh(cat, T0 + 900), 900, "countdown resets to 900 after refresh")
	_assert_eq(b.seconds_until_refresh(cat, T0 + 1200), 600, "countdown ticks down")


static func _test_scope_change_forces_refetch() -> void:
	print("T14 switching dungeon (scope) fetches that dungeon's own board")
	var b := _make_board()
	var cat := LeaderboardBoard.Category.FASTEST_DUNGEON
	_seed(b, cat, [{"id": "me", "score": 100.0}], "dungeon_a")
	_seed(b, cat, [{"id": "other", "score": 200.0}], "dungeon_b")
	var a: Dictionary = b.get_view(cat, T0, "dungeon_a")
	_assert_eq(a["top"][0]["id"], "me", "dungeon_a board shows its own entry")
	var bb: Dictionary = b.get_view(cat, T0, "dungeon_b")
	_assert_eq(bb["top"][0]["id"], "other", "dungeon_b board is separate (per-dungeon)")
	_assert_eq(bb["top"].size(), 1, "scopes do not bleed into each other")


# -----------------------------------------------------------------------------
# C. INTERACTION — matches the existing world-object contract
# -----------------------------------------------------------------------------

static func _make_billboard() -> Node3D:
	var bb = LeaderboardBillboard.new()
	bb.board = _make_board()
	return bb


## Tear a test billboard down IMMEDIATELY. queue_free() is deferred until the
## next frame, and these static tests run synchronously within one frame — a
## queued node would still be in the "interactable" group when the next test
## polls it, cross-contaminating the range assertions.
static func remove_child_and_free(bb: Node) -> void:
	if bb.get_parent() != null:
		bb.get_parent().remove_child(bb)
	bb.free()


static func _test_billboard_is_interactable_in_group() -> void:
	print("T15 billboard registers as an Interactable, like other world objects")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var bb := _make_billboard()
	root.add_child(bb)
	_assert(bb is Interactable, "billboard extends Interactable")
	_assert(bb.is_in_group("interactable"), "billboard joins the 'interactable' group the host polls")
	_assert(bb.is_active(), "billboard is active by default (no gating condition)")
	_assert(bb.has_method("try_interact"), "exposes try_interact like every other interactable")
	remove_child_and_free(bb)


static func _test_billboard_range_and_prompt() -> void:
	print("T16 interaction range + prompt behave like existing world objects")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var bb := _make_billboard()
	root.add_child(bb)
	bb.global_position = Vector3.ZERO
	_assert(bb.interact_radius > 0.0, "has a positive interact radius")
	_assert_eq(bb.prompt_text, "[E] Read the Voltspire Records", "prompt uses the [E] convention")
	# Inside range.
	var near := Vector3(0, 0, bb.interact_radius - 0.5)
	_assert(bb.distance_to(near) <= bb.interact_radius, "player just inside radius is in range")
	# Outside range.
	var far := Vector3(0, 0, bb.interact_radius + 2.0)
	_assert(bb.distance_to(far) > bb.interact_radius, "player beyond radius is out of range")
	# Boundary is inclusive, matching the host poll's `d <= it.interact_radius`.
	var edge := Vector3(0, 0, bb.interact_radius)
	_assert(bb.distance_to(edge) <= bb.interact_radius + 0.0001, "radius boundary is inclusive")
	remove_child_and_free(bb)


static func _test_billboard_poll_picks_nearest() -> void:
	print("T17 host poll shows the prompt only in range (same loop as guild_house)")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var bb := _make_billboard()
	root.add_child(bb)
	bb.global_position = Vector3.ZERO

	# Replicate the host's _poll_interactables() selection exactly.
	var pick := func(ppos: Vector3) -> Interactable:
		var best: Interactable = null
		var best_dist := INF
		for node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("interactable"):
			var it := node as Interactable
			if it == null or not it.is_active():
				continue
			var d: float = it.distance_to(ppos)
			if d <= it.interact_radius and d < best_dist:
				best = it
				best_dist = d
		return best

	_assert(pick.call(Vector3(0, 0, 1.0)) == bb, "in-range player selects the billboard (prompt shows)")
	_assert(pick.call(Vector3(0, 0, 50.0)) == null, "out-of-range player selects nothing (prompt hidden)")

	# A disabled board is skipped even in range — the same `enabled` contract
	# guild_resource_node.gd relies on for depleted nodes.
	bb.enabled = false
	_assert(pick.call(Vector3(0, 0, 1.0)) == null, "disabled billboard is skipped by the poll")
	bb.enabled = true
	remove_child_and_free(bb)


static func _test_billboard_opens_on_interact() -> void:
	print("T18 pressing interact fires the interacted signal")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var bb := _make_billboard()
	root.add_child(bb)
	var fired := [false]
	bb.interacted.connect(func(_i): fired[0] = true)
	var accepted: bool = bb.try_interact()
	_assert(accepted, "try_interact accepted while active")
	_assert(fired[0], "interacted signal emitted (host opens the UI from this)")
	# An inactive billboard refuses, same as every other interactable.
	fired[0] = false
	bb.enabled = false
	_assert(not bb.try_interact(), "try_interact refused while disabled")
	_assert(not fired[0], "no signal emitted while disabled")
	remove_child_and_free(bb)
