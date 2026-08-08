extends SceneTree

# ENEMY LEVEL SCALING (design discussion 2026-08-07) + DIFFICULTY TIERS (Item 2).
# Asserts the average-active-hero-level -> enemy-level banding, and that the
# expanded tiers (Easy/Normal/Hard/Nightmare/Philippines) apply correct
# multipliers and unlock gates.

const EnemyLevelScalerClass = preload("res://scripts/systems/enemy_level_scaler.gd")
const RegionDataClass = preload("res://scripts/systems/region_data.gd")
const DifficultyManagerClass = preload("res://scripts/systems/difficulty_manager.gd")

static var _passed: int = 0
static var _failed: int = 0

class ScriptedFlags:
	extends RefCounted
	var _flags: Dictionary = {}
	func get_flag(name: String, default: bool = false) -> bool:
		return _flags.get(name, default)
	func set_flag(name: String, value: bool) -> void:
		_flags[name] = value

func _init():
	run_all_tests()
	print()
	print("=== ENEMY SCALING & DIFFICULTY SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE ENEMY SCALING + DIFFICULTY TIERS ===")
	test_average_level()
	test_band_clamping_per_tier()
	test_tier_multipliers()
	test_tier_unlock_gates()

static func test_average_level() -> void:
	print("\n--- Average active-hero level ---")
	_assert(EnemyLevelScalerClass.average_active_level([1000, 1000, 1000]) == 1000, "all Lv1000 -> 1000")
	_assert(EnemyLevelScalerClass.average_active_level([1000, 1, 1]) == 334, "1000/1/1 -> 334 (replacing a card lowers avg)")
	_assert(EnemyLevelScalerClass.average_active_level([]) == 1, "empty squad -> Lv1")

static func test_band_clamping_per_tier() -> void:
	print("\n--- Enemy level clamped to region danger_tier band ---")
	# Tier 1 zone (emberhold): band [1,100]; even a Lv1000 squad fights Lv100.
	_assert(EnemyLevelScalerClass.compute_enemy_level([1000, 1000, 1000], "emberhold") == 100,
		"tier1 (emberhold) caps enemy at 100")
	# Tier 5 zone (aether_gateway): band [1,1000]; full squad -> Lv1000.
	_assert(EnemyLevelScalerClass.compute_enemy_level([1000, 1000, 1000], "aether_gateway") == 1000,
		"tier5 (aether_gateway) tracks to 1000")
	# Tier 5 but a weak squad -> easier enemies.
	_assert(EnemyLevelScalerClass.compute_enemy_level([1, 1, 1], "aether_gateway") == 1,
		"tier5 with Lv1 squad -> enemy Lv1")
	# Mid squad in tier 3 (whispering_catacombs, band [1,500]).
	_assert(EnemyLevelScalerClass.compute_enemy_level([300, 300, 300], "whispering_catacombs") == 300,
		"tier3 tracks a 300 avg")

static func test_tier_multipliers() -> void:
	print("\n--- Difficulty tier multipliers (Easy/Normal/Hard/Nightmare/Philippines) ---")
	_assert(EnemyLevelScalerClass != null, "scaler loaded")
	_assert(abs(DifficultyManagerClass.get_enemy_stat_multiplier("Easy") - 0.8) < 0.001, "Easy enemy x0.8")
	_assert(abs(DifficultyManagerClass.get_enemy_stat_multiplier("Normal") - 1.0) < 0.001, "Normal enemy x1.0")
	_assert(abs(DifficultyManagerClass.get_enemy_stat_multiplier("Hard") - 1.25) < 0.001, "Hard enemy x1.25")
	_assert(abs(DifficultyManagerClass.get_enemy_stat_multiplier("Nightmare") - 1.5) < 0.001, "Nightmare enemy x1.5")
	_assert(abs(DifficultyManagerClass.get_enemy_stat_multiplier("Philippines") - 1.5) < 0.001, "Philippines enemy x1.5")
	# Case-insensitive
	_assert(abs(DifficultyManagerClass.get_reward_multiplier("NIGHTMARE") - 2.0) < 0.001, "Nightmare reward x2.0 (case-insensitive)")
	# Reward multipliers
	_assert(abs(DifficultyManagerClass.get_reward_multiplier("Easy") - 0.8) < 0.001, "Easy reward x0.8")
	_assert(abs(DifficultyManagerClass.get_reward_multiplier("Hard") - 1.5) < 0.001, "Hard reward x1.5")
	# Philippines is a flavour alias of Nightmare
	_assert(DifficultyManagerClass.get_enemy_stat_multiplier("Philippines") == DifficultyManagerClass.get_enemy_stat_multiplier("Nightmare"),
		"Philippines mirrors Nightmare enemy mult")

static func test_tier_unlock_gates() -> void:
	print("\n--- Tier unlock gates (Easy/Normal always; Hard after Normal clear; Nightmare after Hard clear) ---")
	var flags := ScriptedFlags.new()
	var dungeon := "gate_verge_warrens"
	var tiers0 := DifficultyManagerClass.selectable_tiers(dungeon, flags)
	_assert(tiers0.has("Easy") and tiers0.has("Normal"), "fresh save: Easy+Normal available")
	_assert(not tiers0.has("Hard"), "fresh save: Hard locked")
	DifficultyManagerClass.unlock_hard(dungeon, flags)
	var tiers1 := DifficultyManagerClass.selectable_tiers(dungeon, flags)
	_assert(tiers1.has("Hard"), "after Normal clear: Hard available")
	_assert(not tiers1.has("Nightmare"), "Hard unlocked but Nightmare still locked")
	DifficultyManagerClass.unlock_nightmare(dungeon, flags)
	var tiers2 := DifficultyManagerClass.selectable_tiers(dungeon, flags)
	_assert(tiers2.has("Nightmare"), "after Hard clear: Nightmare available")
	_assert(tiers2.has("Philippines"), "after Hard clear: Philippines (flavour) available")
