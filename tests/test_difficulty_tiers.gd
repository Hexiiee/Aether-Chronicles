extends SceneTree

# ITEM 2 (design doc Section 24) — DIFFICULTY TIERS: live integration test.
# Mirrors test_kill_drop_rewards.gd / test_movement_abilities.gd: static
# run_all_tests() + assert helpers, driven by the _live_count_runner scene.
# DifficultyManager / RewardManager / DungeonManager / RegionData are global
# class_names (registered in the script-class cache).

# Deterministic RNG for exact drop assertions in the reward-flow test.
class ScriptedRNG:
	extends RefCounted
	var _queue: Array = []
	func push(values: Array) -> void:
		_queue.append_array(values)
	func randf() -> float:
		if _queue.is_empty():
			return 0.0
		return _queue.pop_front()


# Lightweight stand-in for the player_flags store (ElementDiscoveryManager),
# so Hard-unlock persistence can be tested without touching the save file.
class ScriptedFlags:
	extends RefCounted
	var _flags: Dictionary = {}
	func get_flag(name: String, default: bool = false) -> bool:
		return _flags.get(name, default)
	func set_flag(name: String, value: bool) -> void:
		_flags[name] = value


static var _passed: int = 0
static var _failed: int = 0

# DifficultyManager is preloaded (not referenced by global class_name) so the
# suite runs under headless without requiring a fresh editor script-class
# cache scan. RewardManager/RegionData/DungeonManager are already cached.
const DifficultyManager = preload("res://scripts/systems/difficulty_manager.gd")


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


static func _miss_rng() -> ScriptedRNG:
	var r := ScriptedRNG.new()
	r.push([0.99, 0.99])
	return r


static func run_all_tests() -> void:
	print("=== CHECKPOINT 24: DIFFICULTY TIERS ===")
	print()
	_test_default_normal()
	_test_hard_locked()
	_test_unlock()
	_test_multipliers_normal()
	_test_multipliers_hard()
	_test_effective_hazard()
	_test_enemy_stat_scaling()
	_test_reward_flows_to_rewards()
	_test_nightmare_deferred()


static func _test_default_normal() -> void:
	print("T1 default Normal always available")
	var flags := ScriptedFlags.new()
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(tiers.size() == 1, "only one tier by default")
	_assert(tiers[0] == "Normal", "default tier is Normal")


static func _test_hard_locked() -> void:
	print("T2 Hard locked initially")
	var flags := ScriptedFlags.new()
	_assert(not DifficultyManager.is_hard_unlocked("emberhold", flags), "Hard not unlocked initially")
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(not tiers.has("Hard"), "Hard not in selectable tiers")


static func _test_unlock() -> void:
	print("T3 Hard unlocks after first Normal clear")
	var flags := ScriptedFlags.new()
	DifficultyManager.unlock_hard("emberhold", flags)
	_assert(DifficultyManager.is_hard_unlocked("emberhold", flags), "Hard unlocked after unlock call")
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(tiers.has("Hard"), "Hard now selectable")
	_assert(tiers.size() == 2, "two tiers selectable")
	_assert(not DifficultyManager.is_hard_unlocked("mirrorfen", flags), "other dungeon still locked")


static func _test_multipliers_normal() -> void:
	print("T4 Normal multipliers = 1.0")
	_assert(DifficultyManager.get_enemy_stat_multiplier("Normal") == 1.0, "Normal enemy 1.0")
	_assert(DifficultyManager.get_hazard_multiplier("Normal") == 1.0, "Normal hazard 1.0")
	_assert(DifficultyManager.get_reward_multiplier("Normal") == 1.0, "Normal reward 1.0")


static func _test_multipliers_hard() -> void:
	print("T5 Hard multipliers")
	_assert(abs(DifficultyManager.get_enemy_stat_multiplier("Hard") - 1.25) < 0.0001, "Hard enemy 1.25")
	_assert(abs(DifficultyManager.get_hazard_multiplier("Hard") - 1.25) < 0.0001, "Hard hazard 1.25")
	_assert(abs(DifficultyManager.get_reward_multiplier("Hard") - 1.5) < 0.0001, "Hard reward 1.5")


static func _test_effective_hazard() -> void:
	print("T6 effective hazard intensity = base * haz mult")
	# emberhold is non-hidden -> Phase 4 hazard tier 0 -> base intensity 1.0.
	var base: float = 1.0
	_assert(abs(DifficultyManager.get_effective_hazard_intensity(base, "Normal") - base) < 0.0001, "Normal keeps base intensity")
	_assert(abs(DifficultyManager.get_effective_hazard_intensity(base, "Hard") - base * 1.25) < 0.0001, "Hard = base * 1.25")


static func _test_enemy_stat_scaling() -> void:
	print("T7 Hard scales enemy stats by 1.25 (player untouched)")
	var stats: Dictionary = {"HP": 100, "ATK": 40, "DEF": 80}
	var normal_stats: Dictionary = DifficultyManager.apply_enemy_stat_multiplier(stats, "Normal")
	_assert(normal_stats["HP"] == 100 and normal_stats["ATK"] == 40, "Normal leaves stats unchanged")
	var hard_stats: Dictionary = DifficultyManager.apply_enemy_stat_multiplier(stats, "Hard")
	_assert(hard_stats["HP"] == 125, "Hard HP 100*1.25=125, got %d" % hard_stats["HP"])
	_assert(hard_stats["ATK"] == 50, "Hard ATK 40*1.25=50, got %d" % hard_stats["ATK"])
	_assert(hard_stats["DEF"] == 100, "Hard DEF 80*1.25=100, got %d" % hard_stats["DEF"])


static func _test_reward_flows_to_rewards() -> void:
	print("T8 Hard reward mult flows into RewardManager")
	var normal_drop: Dictionary = RewardManager.roll_kill_drop("emberhold", false, DifficultyManager.get_reward_multiplier("Normal"), [], _miss_rng(), {})
	var hard_drop: Dictionary = RewardManager.roll_kill_drop("emberhold", false, DifficultyManager.get_reward_multiplier("Hard"), [], _miss_rng(), {})
	_assert(normal_drop.currency == 8, "Normal tier1 currency 8, got %d" % normal_drop.currency)
	_assert(hard_drop.currency == 12, "Hard tier1 currency 12 (8*1.5), got %d" % hard_drop.currency)


static func _test_nightmare_deferred() -> void:
	print("T9 Nightmare deferred (not in TIERS)")
	_assert(not DifficultyManager.TIERS.has("Nightmare"), "Nightmare not present in TIERS")
	_assert(DifficultyManager.TIERS.size() == 2, "exactly Normal + Hard tiers")
