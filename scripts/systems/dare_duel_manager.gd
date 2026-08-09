extends RefCounted
class_name DareDuelManager

# =============================================================================
# SECTION 27.14 — EMBERHOLD DARE DUELS (casual callout duels)
#
# Emberhold lore: "Brash, loud, warm-hearted... Courage is performance. Dares,
# duels, escalating challenge chains... Burrows loudly and on purpose —
# surfacing with a shout is a *greeting*." So a callout here is a PERFORMANCE:
# it is announced out loud to everyone nearby, never a quiet DM.
#
# DISTINCT FROM THE RANKED ARENA (§27.8):
#   Arena              -> ranked, same-level-only matchmaking, coins + dust.
#   Dare Duel          -> casual, no matchmaking (you pick a specific rival you
#                         can see), no level gate, COSMETIC-ONLY wagers.
#
# WHAT IS REUSED, NOT REBUILT:
#   - Battle resolution is delegated wholesale to PvpArena.resolve_battle(),
#     which itself wraps the validated headless BattleSimulator. This module
#     contains ZERO combat math. It only decides who may duel whom, how the
#     wager escalates, and what cosmetic tier is handed out.
#   - The seed-derivation idiom (Knuth multiplicative hash of a base seed mixed
#     with both participant ids) is copied from guild_battle.gd so every duel is
#     independently varied yet fully reproducible from one event seed.
#   - The §27.10 account backend supplies the rival's saved team snapshot, in
#     exactly the same shape the Arena already consumes:
#     {"account_id", "level", "elements":[int,...]}. The HOST resolves the
#     backend and injects a plain Dictionary; this module never reaches across
#     the network itself (same law as PvpArena / GuildBattle).
#
# NO POWER CREEP: a duel NEVER awards coins, dust, shards, materials, stats or
# any progression currency. The wager escalates in COSMETIC PRESTIGE ONLY. This
# is asserted by the test suite, not just documented here.
# =============================================================================

const PvpArena := preload("res://scripts/systems/pvp_arena.gd")

# --- Wager escalation ladder --------------------------------------------------
# Each CONSECUTIVE win against the SAME rival raises the stakes one rung. A loss
# (or a draw) against that rival resets the chain to rung 0 — the streak is what
# is being wagered, so it has to be losable. Rungs are cosmetic tiers only.
const WAGER_TIERS: Array[String] = [
	"ember_spark",      # rung 0 — first callout
	"ember_flare",      # rung 1
	"ember_blaze",      # rung 2
	"ember_inferno",    # rung 3
	"ember_sunbrand",   # rung 4+ (ladder caps here)
]
const MAX_WAGER_RUNG := 4

# Cosmetic-only reward per rung. These are wardrobe/lantern flair ids, never
# stat-bearing items. Higher rungs are RARER, not STRONGER.
const WAGER_COSMETICS: Dictionary = {
	"ember_spark": "emberhold_scorch_decal",
	"ember_flare": "emberhold_flame_torch",
	"ember_blaze": "emberhold_brass_cage",
	"ember_inferno": "emberhold_heat_shimmer",
	"ember_sunbrand": "emberhold_sunbrand_mantle",
}

# Proximity: a dare is shouted, so the rival must actually be within earshot.
const DEFAULT_CALLOUT_RADIUS := 30.0

# The shout itself. Emberhold speech: short exclamations, all volume.
const ANNOUNCE_LINES: Array[String] = [
	"%s bellows a dare at %s!",
	"%s slams the dirt and calls %s out!",
	"%s erupts from the burrow howling for %s!",
]
const ANNOUNCE_DURATION_SEC := 4.0
const ANNOUNCE_RADIUS := 40.0   # who SEES the shout (wider than callout range)

# streak key "challenger|rival" -> consecutive wins by challenger over rival
var _streaks: Dictionary = {}
# Broadcast announcements pending pickup by the world layer.
var _announcements: Array[Dictionary] = []
var _seq: int = 0


# -----------------------------------------------------------------------------
# CALLOUT
# -----------------------------------------------------------------------------

## Distance check for a shouted dare. Pure so it is testable without a 3D tree.
static func in_earshot(a_pos: Vector3, b_pos: Vector3, radius: float = DEFAULT_CALLOUT_RADIUS) -> bool:
	return a_pos.distance_to(b_pos) <= radius


## Current consecutive-win rung the challenger holds over this rival.
func streak_against(challenger_id: String, rival_id: String) -> int:
	return int(_streaks.get(_streak_key(challenger_id, rival_id), 0))


## The wager tier that WOULD be at stake for the next duel between these two.
func pending_wager(challenger_id: String, rival_id: String) -> String:
	return WAGER_TIERS[_rung(streak_against(challenger_id, rival_id))]


static func _streak_key(challenger_id: String, rival_id: String) -> String:
	return "%s|%s" % [challenger_id, rival_id]


static func _rung(streak: int) -> int:
	return clampi(streak, 0, MAX_WAGER_RUNG)


## Issue a public dare. Returns a challenge dict, or null when the dare is not
## legal (self-callout, or the rival is out of earshot — you cannot shout at
## someone who is not there).
##
## Issuing a dare ALWAYS produces a loud, world-visible announcement (see
## `_announce`), per the Emberhold burrow-quirk. There is deliberately no quiet
## variant of this call.
func call_out(
	challenger_id: String,
	rival_id: String,
	challenger_pos: Vector3 = Vector3.ZERO,
	rival_pos: Vector3 = Vector3.ZERO,
	radius: float = DEFAULT_CALLOUT_RADIUS
) -> Variant:
	if challenger_id == "" or rival_id == "":
		return null
	if challenger_id == rival_id:
		return null   # you cannot dare yourself, however Emberhold that feels
	if not in_earshot(challenger_pos, rival_pos, radius):
		return null
	_seq += 1
	var rung := _rung(streak_against(challenger_id, rival_id))
	var challenge := {
		"id": "dare_%d" % _seq,
		"challenger_id": challenger_id,
		"rival_id": rival_id,
		"streak": streak_against(challenger_id, rival_id),
		"wager_rung": rung,
		"wager_tier": WAGER_TIERS[rung],
		"resolved": false,
	}
	challenge["announcement"] = _announce(challenger_id, rival_id, challenger_pos, rung)
	return challenge


## Build + queue the loud public shout. Emberhold dares are a PERFORMANCE: this
## is a broadcast effect at a world position with a radius, not a notification
## delivered privately to the rival. The world layer drains these each frame and
## spawns the actual VFX/shout banner.
func _announce(challenger_id: String, rival_id: String, at: Vector3, rung: int) -> Dictionary:
	var line: String = ANNOUNCE_LINES[rung % ANNOUNCE_LINES.size()]
	var ann := {
		"kind": "dare_callout",
		"text": line % [challenger_id, rival_id],
		"challenger_id": challenger_id,
		"rival_id": rival_id,
		"position": at,
		"radius": ANNOUNCE_RADIUS,
		"duration_sec": ANNOUNCE_DURATION_SEC,
		"public": true,     # hard flag: never downgrade this to a quiet ping
		"wager_rung": rung,
	}
	_announcements.append(ann)
	return ann


## Drain queued announcements (world layer calls this; returns and clears).
func take_announcements() -> Array:
	var out := _announcements.duplicate()
	_announcements.clear()
	return out


## Everyone who should SEE a given announcement — nearby players only, and the
## two duellists are always included even if the crowd list is stale.
static func announcement_audience(ann: Dictionary, nearby: Dictionary) -> Array:
	var out: Array = []
	var origin: Vector3 = ann.get("position", Vector3.ZERO)
	var radius: float = float(ann.get("radius", ANNOUNCE_RADIUS))
	for pid in nearby.keys():
		var p: Vector3 = nearby[pid]
		if origin.distance_to(p) <= radius:
			out.append(pid)
	for required in [ann.get("challenger_id", ""), ann.get("rival_id", "")]:
		if required != "" and not (required in out):
			out.append(required)
	return out


# -----------------------------------------------------------------------------
# RESOLUTION — delegated to the Arena engine
# -----------------------------------------------------------------------------

## Resolve a dare by handing the fight to the SAME async engine the ranked Arena
## uses. `challenger_elements` is the live team; `rival_snapshot` is the rival's
## saved defense-team snapshot pulled from the §27.10 backend by the host, in the
## Arena's existing shape {"level": int, "elements": [int,...]}.
##
## Returns the challenge dict, mutated with the outcome + cosmetic payout.
func resolve_dare(challenge: Dictionary, challenger_elements: Array, rival_snapshot: Dictionary, event_seed: int, challenger_level: int = 1) -> Dictionary:
	if challenge == null or challenge.get("resolved", false):
		return challenge
	var challenger_id: String = str(challenge.get("challenger_id", ""))
	var rival_id: String = str(challenge.get("rival_id", ""))
	var rival_elements: Array = rival_snapshot.get("elements", [])
	var rival_level: int = int(rival_snapshot.get("level", 1))

	# Same seed-derivation idiom as guild_battle.gd so each duel in an event is
	# distinct but the whole event replays identically from one seed.
	var duel_seed: int = (int(event_seed) * 2654435761 + challenger_id.hash() + rival_id.hash()) & 0x7FFFFFFF

	# >>> THE REUSE POINT: no combat math lives in this file. <<<
	var battle: Dictionary = PvpArena.new().resolve_battle(
		challenger_elements, rival_elements, duel_seed, challenger_level, rival_level
	)

	var won: bool = bool(battle.get("attacker_won", false))
	var draw: bool = bool(battle.get("draw", false))

	# The rung that was WAGERED on this duel (locked in at callout time).
	var staked_rung: int = int(challenge.get("wager_rung", 0))

	# Escalate on a win; reset on a loss OR a draw (a draw does not defend the
	# streak — Emberhold does not award courage for a tie).
	var key := _streak_key(challenger_id, rival_id)
	if won:
		_streaks[key] = int(_streaks.get(key, 0)) + 1
	else:
		_streaks[key] = 0

	challenge["resolved"] = true
	challenge["won"] = won
	challenge["draw"] = draw
	challenge["battle"] = battle
	challenge["new_streak"] = int(_streaks.get(key, 0))
	challenge["next_wager_tier"] = WAGER_TIERS[_rung(int(_streaks.get(key, 0)))]
	# Cosmetic-only payout, and ONLY on a win.
	challenge["cosmetic_reward"] = WAGER_COSMETICS.get(WAGER_TIERS[staked_rung], "") if won else ""
	# Explicitly zeroed so no caller can mistake a duel for a currency source.
	challenge["coins"] = 0
	challenge["forge_dust"] = 0
	return challenge


## Grant the cosmetic prize. Routed through the wardrobe so a duel can only ever
## unlock flair — there is no code path here that touches a wallet or stats.
func award_cosmetic(wardrobe: Object, challenge: Dictionary) -> String:
	var cid: String = str(challenge.get("cosmetic_reward", ""))
	if cid == "" or wardrobe == null:
		return ""
	if wardrobe.has_method("unlock_cosmetic"):
		wardrobe.unlock_cosmetic(cid)
	return cid


func clear_all() -> void:
	_streaks.clear()
	_announcements.clear()
	_seq = 0
