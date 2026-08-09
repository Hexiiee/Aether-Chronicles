extends SceneTree

# =============================================================================
# SECTION 15 — WEEKEND FERAL SIEGE (Part 1) — logic verification
#
# The siege manager is a pure RefCounted (no SceneTree), so this suite drives it
# directly with mock data. It is a `--script` Style-B suite: self-runs from
# _init() and prints `Passed: N | Failed: N`. Run via run_all_tests.ps1, NOT
# through the _live_count_runner scene runner (which expects run_all_tests()).
# =============================================================================

var _passed := 0
var _failed := 0

func _init() -> void:
	_test_calendar_gate()
	_test_start_scaling()
	_test_tower_slot_cap()
	_test_wave_determinism()
	_test_full_siege_victory()
	_test_full_siege_defeat()
	_test_reward_application()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

func _new_siege(force: bool = true) -> WeekendFeralSiegeLogic:
	var s: WeekendFeralSiegeLogic = load("res://scripts/systems/weekend_siege_manager.gd").new()
	s.force_active = force
	return s

func _test_calendar_gate() -> void:
	var s := _new_siege(false)
	# Monday (1) must be blocked; forcing must bypass.
	_assert(s.is_siege_active({"weekday": 1}) == false, "Monday should be inactive")
	_assert(s.is_siege_active({"weekday": 6}) == true, "Saturday should be active")
	_assert(s.is_siege_active({"weekday": 7}) == true, "Sunday should be active")
	# start_siege respects the gate when force_active is false.
	_assert(s.start_siege(0, 1) == false, "start_siege blocked on Monday")
	s.force_active = true
	_assert(s.start_siege(0, 1) == true, "start_siege allowed when force_active")

func _test_start_scaling() -> void:
	var s := _new_siege()
	# No hidden unlocks: baseline slots + waves.
	_assert(s.start_siege(0, 1), "siege starts with 0 hidden")
	_assert(s.get_tower_slots() == 3, "baseline tower slots == 3")
	_assert(s.get_waves_total() == 5, "baseline waves == 5")
	# 4 hidden unlocks (max) raises both via DungeonManager intensity (0.15/step).
	var s2 := _new_siege()
	_assert(s2.start_siege(4, 1), "siege starts with 4 hidden")
	_assert(s2.get_tower_slots() == 7, "maxed tower slots == 7")
	_assert(s2.get_waves_total() == 13, "maxed waves == 13")

func _test_tower_slot_cap() -> void:
	var s := _new_siege()
	s.start_siege(0, 1)
	# Deploy up to the 3-slot cap, then one overflow.
	_assert(s.deploy_tower(0, 20) == 0, "deploy slot 0")
	_assert(s.deploy_tower(1, 20) == 1, "deploy slot 1")
	_assert(s.deploy_tower(2, 20) == 2, "deploy slot 2")
	_assert(s.deploy_tower(3, 20) == -1, "overflow deploy rejected")
	_assert(s.towers_deployed_count() == 3, "exactly 3 towers deployed")
	# Removal frees a slot.
	_assert(s.remove_tower(1) == true, "remove tower 1")
	_assert(s.deploy_tower(4, 20) == 2, "redeploy appends into next slot (2)")
	# Removing out of range is rejected.
	_assert(s.remove_tower(99) == false, "remove out-of-range rejected")

func _test_wave_determinism() -> void:
	var s := _new_siege()
	s.start_siege(0, 42)
	var a := s.generate_feral_wave(3, 42)
	var b := s.generate_feral_wave(3, 42)
	_assert(a["count"] == b["count"], "wave count deterministic")
	_assert(a["level"] == b["level"], "wave level deterministic")
	_assert(a["elements"].hash() == b["elements"].hash(), "wave elements deterministic")
	# Wave size grows with index.
	var w1 := s.generate_feral_wave(1, 42)
	var w5 := s.generate_feral_wave(5, 42)
	_assert(w5["count"] > w1["count"], "later waves have more ferals")
	_assert(w5["level"] > w1["level"], "later waves have higher level")

func _test_full_siege_victory() -> void:
	# Heavy over-level towers should steamroll the waves -> victory.
	var s := _new_siege()
	s.start_siege(4, 7)
	for i in 7:
		s.deploy_tower(i % 10, 500)
	var res := s.run_full_siege(7)
	_assert(s.get_state() == WeekendFeralSiegeLogic.State.VICTORY, "over-leveled siege wins")
	_assert(res.get("player_won", false), "final wave won")
	_assert(res.has("rewards"), "victory carries rewards")
	var rw: Dictionary = res["rewards"]
	_assert(int(rw["waves_cleared"]) == s.get_waves_total(), "all waves cleared")
	_assert(int(rw["coins"]) > 0 and int(rw["forge_dust"]) > 0, "rewards non-zero")

func _test_full_siege_defeat() -> void:
	# Under-level single tower vs scaling waves -> defeat.
	var s := _new_siege()
	s.start_siege(0, 99)
	s.deploy_tower(0, 1)
	var res := s.run_full_siege(99)
	_assert(s.get_state() == WeekendFeralSiegeLogic.State.DEFEAT, "under-leveled siege loses")
	_assert(res.get("player_won", true) == false, "final wave lost")
	_assert(not res.has("rewards"), "defeat carries no rewards")
	# Cannot resolve past the end of a finished siege.
	var after := s.resolve_next_wave(99)
	_assert(after.is_empty(), "no wave resolves after siege over")

func _test_reward_application() -> void:
	var s := _new_siege()
	s.start_siege(0, 3)
	for i in 3:
		s.deploy_tower(i, 500)
	var res := s.run_full_siege(3)
	# Build a minimal wallet double that mimics the PlayerWallet API surface.
	var wallet := _FakeWallet.new()
	var before_c := wallet.coins
	var before_d := wallet.forge_dust
	var applied := s.apply_rewards(wallet, res["rewards"])
	_assert(applied["coins"] > 0 and applied["forge_dust"] > 0, "applied rewards non-zero")
	_assert(wallet.coins == before_c + applied["coins"], "coins added to wallet")
	_assert(wallet.forge_dust == before_d + applied["forge_dust"], "dust added to wallet")

class _FakeWallet:
	var coins := 0
	var forge_dust := 0
	func add_coins(c: int) -> void: coins += c
	func add_forge_dust(d: int) -> void: forge_dust += d
