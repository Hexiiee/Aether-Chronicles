extends Node

## Style-A test (static funcs + static counters) — runs via _live_count_runner.tscn
## Verifies Level 500 progression scaling, damage stability, and open-world region data.

static var _passed: int = 0
static var _failed: int = 0

const HeroDataClass := preload("res://scripts/systems/hero_data.gd")

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE LEVEL 500 & OPEN-WORLD SCALING TEST ===")
	test_level_500_stat_growth()
	test_level_500_combat_damage_stability()
	test_open_world_10_element_zones()

static func test_level_500_stat_growth() -> void:
	print("\n--- Test 1: Level 500 Stat Growth Curve ---")
	var hero_res: HeroData = load("res://data/heroes/hero_ember.tres") as HeroData
	assert_true(hero_res != null, "hero_ember.tres loads successfully as HeroData")
	if hero_res:
		var stats_1 = hero_res.get_total_stats(1)
		var stats_100 = hero_res.get_total_stats(100)
		var stats_250 = hero_res.get_total_stats(250)
		var stats_500 = hero_res.get_total_stats(500)

		print("  Lv 1 Stats: ", stats_1)
		print("  Lv 100 Stats: ", stats_100)
		print("  Lv 250 Stats: ", stats_250)
		print("  Lv 500 Stats: ", stats_500)

		assert_true(stats_1.get("ATK", 0) > 0, "Lv 1 ATK is positive")
		assert_true(stats_100.get("ATK", 0) > stats_1.get("ATK", 0), "Lv 100 ATK > Lv 1 ATK")
		assert_true(stats_250.get("ATK", 0) > stats_100.get("ATK", 0), "Lv 250 ATK > Lv 100 ATK")
		assert_true(stats_500.get("ATK", 0) > stats_250.get("ATK", 0), "Lv 500 ATK > Lv 250 ATK")

		# Check cap ratio: Lv 500 growth factor should be < 5.0 (design cap)
		var ratio: float = float(stats_500.get("ATK", 1)) / float(stats_1.get("ATK", 1))
		print("  Lv 500 / Lv 1 Growth Ratio: %.3fx" % ratio)
		assert_true(ratio < 5.0, "Lv 500 growth is soft-capped under 5.0x (found %.3fx)" % ratio)

static func test_level_500_combat_damage_stability() -> void:
	print("\n--- Test 2: Level 500 Combat Damage Stability ---")
	var hero_atk: HeroData = load("res://data/heroes/hero_ember.tres") as HeroData
	var hero_def: HeroData = load("res://data/heroes/hero_boulderheart.tres") as HeroData
	if hero_atk and hero_def:
		var atk_stats = hero_atk.get_total_stats(500)
		var def_stats = hero_def.get_total_stats(500)

		var dmg = BattleCalculator.calculate_damage(
			atk_stats, def_stats, 1.5,
			ElementData.Element.PYRE, ElementData.Element.TERRA,
			0.15, 1.5, 0.15
		)
		print("  Lv 500 Combat Damage Calculated: %.2f" % dmg)
		assert_true(dmg > 0.0, "Lv 500 combat damage is strictly positive")
		assert_true(dmg < 100000.0, "Lv 500 combat damage does not overflow into absurdity (found %.2f)" % dmg)

static func test_open_world_10_element_zones() -> void:
	print("\n--- Test 3: Open-World 10-Element Region Data ---")
	var nation_ids = RegionData.get_nation_ids()
	assert_true(nation_ids.size() == 6, "6 Core Nations registered in RegionData")

	var all_regions = RegionData.REGIONS
	assert_true(all_regions.has("shadow_abyss"), "Umbra open-world zone (shadow_abyss) registered")
	assert_true(all_regions.has("frozen_peaks"), "Glacies open-world zone (frozen_peaks) registered")
	assert_true(all_regions.has("sona_valley"), "Sona open-world zone (sona_valley) registered")
	assert_true(all_regions.has("aether_gateway"), "Aether open-world zone (aether_gateway) registered")

	var valid = RegionData.validate_regions()
	assert_true(valid, "All open-world regions pass RegionData validation")
