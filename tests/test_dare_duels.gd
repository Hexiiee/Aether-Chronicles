extends SceneTree

# SECTION 27.14 — EMBERHOLD DARE DUELS.
# Verifies the duel system REUSES the §27.8 Arena battle engine rather than
# reimplementing combat, that the wager escalates per CONSECUTIVE win against
# the same rival and resets on a loss, that rewards are cosmetic-only, and that
# a callout produces a loud PUBLIC announcement (Emberhold burrow-quirk) rather
# than a quiet private notification.

const DareDuelManager = preload("res://scripts/systems/dare_duel_manager.gd")
const PvpArena = preload("res://scripts/systems/pvp_arena.gd")
const ElementData = preload("res://scripts/systems/element_data.gd")

static var _passed: int = 0
static var _failed: int = 0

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

static func run_all_tests() -> void:
	print("=== CHECKPOINT 27.14: EMBERHOLD DARE DUELS ===")
	print()
	_test_callout_is_loud_and_public()
	_test_callout_requires_earshot()
	_test_reuses_arena_engine()
	_test_wager_escalates_per_consecutive_win()
	_test_streak_resets_on_loss()
	_test_streak_is_per_rival()
	_test_cosmetic_only_no_power_creep()

# A team that reliably beats the other under the shared simulator, and its
# inverse, so we can drive deterministic wins/losses without hardcoding a winner.
static func _teams() -> Array:
	return [
		[ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.TERRA],
		[ElementData.Element.UMBRA, ElementData.Element.VENTUS, ElementData.Element.LUX],
	]

# Find an EVENT seed that makes the challenger win (or lose) a duel between this
# specific pair. Note the duel re-derives its battle seed from the event seed and
# BOTH participant ids (the guild_battle idiom), so we must probe through the
# real resolve path rather than calling PvpArena directly — the raw seed we pass
# in is not the seed the simulator ultimately sees.
static func _find_event_seed(challenger: String, rival: String, atk: Array, def: Array, want_win: bool, level: int) -> int:
	for s in range(1, 600):
		var probe := DareDuelManager.new()
		var ch = probe.call_out(challenger, rival, Vector3.ZERO, Vector3(2, 0, 0))
		var r := probe.resolve_dare(ch, atk, {"level": level, "elements": def}, s, level)
		if bool(r["won"]) == want_win:
			return s
	return -1

# --- 1. The dare is a PERFORMANCE: loud, public, world-visible ---------------
static func _test_callout_is_loud_and_public() -> void:
	print("T1 callout emits a loud PUBLIC announcement, not a quiet notification")
	var m := DareDuelManager.new()
	var ch = m.call_out("ember_a", "ember_b", Vector3.ZERO, Vector3(5, 0, 0))
	_assert(ch != null, "callout within earshot succeeds")
	_assert(ch.has("announcement"), "callout carries an announcement payload")
	var ann: Dictionary = ch["announcement"]
	_assert(bool(ann.get("public", false)) == true, "announcement is flagged PUBLIC")
	_assert(float(ann.get("radius", 0.0)) > 0.0, "announcement has a broadcast radius (nearby players see it)")
	_assert(float(ann.get("duration_sec", 0.0)) > 0.0, "announcement is a timed visible effect")
	_assert(str(ann.get("text", "")).find("ember_a") >= 0, "shout names the challenger")
	_assert(str(ann.get("text", "")).find("ember_b") >= 0, "shout names the rival")
	# It is queued for the world layer to render, i.e. broadcast not point-to-point.
	var drained := m.take_announcements()
	_assert(drained.size() == 1, "announcement queued for world broadcast")
	_assert(m.take_announcements().size() == 0, "queue drains once taken")
	# Bystanders in range are part of the audience, not just the two duellists.
	var nearby := {"watcher_1": Vector3(3, 0, 0), "watcher_2": Vector3(9, 0, 0), "far_off": Vector3(500, 0, 0)}
	var audience := DareDuelManager.announcement_audience(ann, nearby)
	_assert("watcher_1" in audience, "nearby bystander sees the dare")
	_assert("watcher_2" in audience, "second nearby bystander sees the dare")
	_assert(not ("far_off" in audience), "distant player does not see the dare")
	_assert("ember_a" in audience and "ember_b" in audience, "both duellists always in audience")

# --- 2. You must be near enough to shout at them ----------------------------
static func _test_callout_requires_earshot() -> void:
	print("T2 callout requires proximity and rejects self-dares")
	var m := DareDuelManager.new()
	_assert(m.call_out("a", "b", Vector3.ZERO, Vector3(1000, 0, 0)) == null, "out-of-earshot dare rejected")
	_assert(m.call_out("a", "a", Vector3.ZERO, Vector3.ZERO) == null, "self-dare rejected")
	_assert(m.call_out("", "b", Vector3.ZERO, Vector3.ZERO) == null, "empty challenger rejected")
	_assert(DareDuelManager.in_earshot(Vector3.ZERO, Vector3(10, 0, 0), 30.0), "10m is within a 30m shout")
	_assert(not DareDuelManager.in_earshot(Vector3.ZERO, Vector3(31, 0, 0), 30.0), "31m is outside a 30m shout")

# --- 3. REUSE: resolution goes through the Arena engine, not new combat math --
static func _test_reuses_arena_engine() -> void:
	print("T3 duel resolution REUSES the §27.8 Arena engine (no new combat math)")
	var t := _teams()
	var m := DareDuelManager.new()
	var ch = m.call_out("duelist", "rival", Vector3.ZERO, Vector3(2, 0, 0))
	var snap := {"level": 40, "elements": t[1]}
	var res := m.resolve_dare(ch, t[0], snap, 777, 40)
	# The Arena's result contract is passed through intact — that is the proof
	# the fight was delegated rather than recomputed locally.
	_assert(res.has("battle"), "duel carries the Arena battle result")
	var battle: Dictionary = res["battle"]
	for k in ["attacker_won", "draw", "winner", "combat_log"]:
		_assert(battle.has(k), "battle result carries Arena key '%s'" % k)
	# combat_log is BattleSimulator's aggregate — the shared, validated engine.
	var log: Dictionary = battle["combat_log"]
	_assert(log.has("a_wins") and log.has("b_wins"), "combat_log is the BattleSimulator aggregate")
	_assert(log.has("total_damage"), "combat_log carries simulator damage totals")
	# Determinism inherited from the Arena: same inputs -> same outcome.
	var m2 := DareDuelManager.new()
	var ch2 = m2.call_out("duelist", "rival", Vector3.ZERO, Vector3(2, 0, 0))
	var res2 := m2.resolve_dare(ch2, t[0], snap, 777, 40)
	_assert(res["won"] == res2["won"], "same event seed reproduces the same duel outcome")
	_assert(res["battle"]["winner"] == res2["battle"]["winner"], "winner reproducible")
	# A resolved dare is not re-resolvable.
	var again := m.resolve_dare(res, t[0], snap, 777, 40)
	_assert(again["resolved"] == true, "already-resolved dare is not re-run")

# --- 4. THE ESCALATION RULE ---------------------------------------------------
static func _test_wager_escalates_per_consecutive_win() -> void:
	print("T4 wager escalates one rung per CONSECUTIVE win vs the same rival")
	var t := _teams()
	var win_seed := _find_event_seed("cinder", "ash", t[0], t[1], true, 40)
	_assert(win_seed > 0, "found a deterministic winning event seed for the challenger")
	var m := DareDuelManager.new()
	var snap := {"level": 40, "elements": t[1]}
	# Rung 0 before any history.
	_assert(m.streak_against("cinder", "ash") == 0, "streak starts at 0")
	_assert(m.pending_wager("cinder", "ash") == DareDuelManager.WAGER_TIERS[0], "first dare wagers tier 0")
	# Four consecutive wins should walk the ladder 0 -> 1 -> 2 -> 3 -> 4.
	var expected_tiers := DareDuelManager.WAGER_TIERS
	for i in range(5):
		var ch = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
		_assert(int(ch["wager_rung"]) == mini(i, DareDuelManager.MAX_WAGER_RUNG),
			"dare %d is staked at rung %d" % [i, mini(i, DareDuelManager.MAX_WAGER_RUNG)])
		_assert(str(ch["wager_tier"]) == expected_tiers[mini(i, DareDuelManager.MAX_WAGER_RUNG)],
			"dare %d tier name matches ladder" % i)
		var r := m.resolve_dare(ch, t[0], snap, win_seed, 40)
		_assert(bool(r["won"]) == true, "duel %d is a win (seeded)" % i)
		_assert(m.streak_against("cinder", "ash") == i + 1, "streak is %d after %d wins" % [i + 1, i + 1])
	# Ladder caps rather than running off the end of the array.
	_assert(m.streak_against("cinder", "ash") == 5, "streak keeps counting past the cap")
	_assert(m.pending_wager("cinder", "ash") == expected_tiers[DareDuelManager.MAX_WAGER_RUNG],
		"wager tier caps at the top rung")
	var capped = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
	_assert(int(capped["wager_rung"]) == DareDuelManager.MAX_WAGER_RUNG, "rung clamps to MAX_WAGER_RUNG")

# --- 5. A loss resets the chain ----------------------------------------------
static func _test_streak_resets_on_loss() -> void:
	print("T5 a loss resets the escalation chain to rung 0")
	var t := _teams()
	var win_seed := _find_event_seed("cinder", "ash", t[0], t[1], true, 40)
	var loss_seed := _find_event_seed("cinder", "ash", t[0], t[1], false, 40)
	_assert(loss_seed > 0, "found a deterministic losing event seed for the challenger")
	var m := DareDuelManager.new()
	var snap := {"level": 40, "elements": t[1]}
	# Build a streak of 2.
	for i in range(2):
		var ch = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
		m.resolve_dare(ch, t[0], snap, win_seed, 40)
	_assert(m.streak_against("cinder", "ash") == 2, "streak of 2 established")
	_assert(m.pending_wager("cinder", "ash") == DareDuelManager.WAGER_TIERS[2], "wager escalated to rung 2")
	# Now lose.
	var lose_ch = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
	var lost := m.resolve_dare(lose_ch, t[0], snap, loss_seed, 40)
	_assert(bool(lost["won"]) == false, "duel is a loss (seeded)")
	_assert(m.streak_against("cinder", "ash") == 0, "streak RESET to 0 after a loss")
	_assert(m.pending_wager("cinder", "ash") == DareDuelManager.WAGER_TIERS[0], "wager falls back to rung 0")
	_assert(str(lost["cosmetic_reward"]) == "", "a loss awards no cosmetic")

# --- 6. Streaks are per-rival, not global ------------------------------------
static func _test_streak_is_per_rival() -> void:
	print("T6 escalation is tracked per rival, not globally")
	var t := _teams()
	var win_seed := _find_event_seed("cinder", "ash", t[0], t[1], true, 40)
	var m := DareDuelManager.new()
	var snap := {"level": 40, "elements": t[1]}
	for i in range(3):
		var ch = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
		m.resolve_dare(ch, t[0], snap, win_seed, 40)
	_assert(m.streak_against("cinder", "ash") == 3, "3 wins vs ash")
	_assert(m.streak_against("cinder", "sparkle") == 0, "streak vs a DIFFERENT rival is still 0")
	_assert(m.pending_wager("cinder", "sparkle") == DareDuelManager.WAGER_TIERS[0],
		"a fresh rival starts at the bottom rung")
	_assert(m.streak_against("ash", "cinder") == 0, "the reverse pairing is tracked separately")

# --- 7. Cosmetic-only rewards -------------------------------------------------
static func _test_cosmetic_only_no_power_creep() -> void:
	print("T7 duel rewards are COSMETIC ONLY (no currency, no stats, no power creep)")
	var t := _teams()
	var win_seed := _find_event_seed("cinder", "ash", t[0], t[1], true, 40)
	var m := DareDuelManager.new()
	var snap := {"level": 40, "elements": t[1]}
	var ch = m.call_out("cinder", "ash", Vector3.ZERO, Vector3(2, 0, 0))
	var r := m.resolve_dare(ch, t[0], snap, win_seed, 40)
	_assert(int(r["coins"]) == 0, "duel awards ZERO coins")
	_assert(int(r["forge_dust"]) == 0, "duel awards ZERO forge dust")
	_assert(not r.has("materials"), "no material rewards")
	_assert(not r.has("shards"), "no shard rewards")
	_assert(not r.has("stats"), "no stat rewards")
	_assert(not r.has("exp"), "no experience rewards")
	_assert(str(r["cosmetic_reward"]) != "", "a win DOES award a cosmetic")
	# Every ladder rung maps to a cosmetic, and they are all distinct flair ids.
	var seen: Dictionary = {}
	for tier in DareDuelManager.WAGER_TIERS:
		var cid: String = str(DareDuelManager.WAGER_COSMETICS.get(tier, ""))
		_assert(cid != "", "tier '%s' has a cosmetic reward" % tier)
		_assert(not seen.has(cid), "cosmetic '%s' is unique to its rung" % cid)
		seen[cid] = true
	# Award routes through a wardrobe, never a wallet.
	var wardrobe := _WardrobeSpy.new()
	var granted := m.award_cosmetic(wardrobe, r)
	_assert(granted == str(r["cosmetic_reward"]), "cosmetic handed to the wardrobe")
	_assert(wardrobe.unlocked.size() == 1, "exactly one cosmetic unlocked")
	_assert(wardrobe.unlocked[0] == granted, "wardrobe received the right flair id")

class _WardrobeSpy extends RefCounted:
	var unlocked: Array = []
	func unlock_cosmetic(cid: String) -> void:
		unlocked.append(cid)
