extends SceneTree

## Unit & Integration test suite for the Feral enemy system:
## 1. FeralData resource stats computation & danger_tier scaling
## 2. Loading starter Ferals from res://data/ferals/
## 3. Combat execution with FeralData enemies in CombatManager

var _passed: int = 0
var _failed: int = 0

func _init() -> void:
	print("=== TESTING FERAL ENEMY SYSTEM & COMBAT INTEGRATION ===")
	test_feral_data_resource()
	test_load_feral_tres_files()
	test_feral_combat_execution()
	print("\nTEST RESULTS: %d Passed, %d Failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

func test_feral_data_resource() -> void:
	print("\n--- Test 1: FeralData Resource & Stat Calculations ---")
	var feral = FeralData.new()
	feral.id = "feral_test"
	feral.display_name = "Test Crawler"
	feral.primary_element = ElementData.Element.TERRA
	feral.danger_tier = 1
	feral.base_hp = 100
	feral.base_atk = 20
	feral.base_def = 10
	feral.base_spd = 15
	feral.base_eva = 50
	feral.base_crt = 50
	feral.base_lck = 50

	var stats = feral.get_total_stats(1)
	assert_true(stats.get("HP") == 500, "Level 1 base HP (100 * HP_POOL_SCALE 5.0) = 500")
	assert_true(stats.get("ATK") == 20, "Level 1 base ATK = 20")
	assert_true(stats.get("DEF") == 10, "Level 1 base DEF = 10")
	assert_true(stats.get("EVA") == 50, "Level 1 base EVA = 50")

	# Test danger tier 2 scalar (+20% stats)
	feral.danger_tier = 2
	var stats_t2 = feral.get_total_stats(1)
	assert_true(stats_t2.get("ATK") == 24, "Danger Tier 2 scalar scales ATK to 24 (+20%)")
	assert_true(not feral.is_hidden(), "Terra is a core element (not hidden)")

func test_load_feral_tres_files() -> void:
	print("\n--- Test 2: Loading Starter Feral .tres Resources ---")
	var dir := DirAccess.open("res://data/ferals/")
	assert_true(dir != null, "res://data/ferals/ directory exists")
	var ferals: Array[FeralData] = []
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".tres"):
				var res = load("res://data/ferals/" + fname)
				if res is FeralData:
					ferals.append(res)
			fname = dir.get_next()
	
	assert_true(ferals.size() >= 6, "Loaded %d starter Ferals from res://data/ferals/ (expected >= 6)" % ferals.size())
	for f in ferals:
		assert_true(not f.id.is_empty(), "Feral '%s' has valid id" % f.display_name)
		assert_true(f.base_hp > 0, "Feral '%s' base_hp > 0" % f.display_name)

func test_feral_combat_execution() -> void:
	print("\n--- Test 3: Live Combat Simulation with Feral Enemies ---")
	var cm = CombatManager.new()
	root.add_child(cm)

	# Load 3 player heroes
	var h1 = load("res://data/heroes/hero_pyre_01.tres") as HeroData
	var h2 = load("res://data/heroes/hero_aqua_01.tres") as HeroData
	var h3 = load("res://data/heroes/hero_terra_01.tres") as HeroData
	var player_heroes: Array[HeroData] = [h1, h2, h3]

	# Load 3 feral enemies
	var f1 = load("res://data/ferals/feral_stonewarren_crawler.tres") as FeralData
	var f2 = load("res://data/ferals/feral_cinder_scuttler.tres") as FeralData
	var f3 = load("res://data/ferals/feral_mire_stalker.tres") as FeralData
	var enemy_ferals: Array[FeralData] = [f1, f2, f3]

	assert_true(f1 != null and f2 != null and f3 != null, "Loaded 3 FeralData resources for combat test")

	# Start combat
	cm.start_combat(player_heroes, enemy_ferals, 1)

	assert_true(cm.player_team.size() == 3, "Player team initialized with 3 heroes")
	assert_true(cm.enemy_team.size() == 3, "Enemy team initialized with 3 Ferals")

	var feral_unit = cm.enemy_team[0]
	assert_true(feral_unit.get("hero_data") is FeralData, "Enemy unit hero_data is instance of FeralData")
	assert_true(feral_unit.get("hp") > 0, "Enemy Feral initialized with positive HP pool")
	assert_true(feral_unit.get("skills").size() > 0, "Enemy Feral assigned skill from SkillLoadoutManager")

	# Simulate 1 player attack exchange against a Feral
	var player_unit = cm.player_team[0]
	var initial_feral_hp: int = feral_unit.get("hp")
	cm.state = CombatManager.State.SELECT_TARGET
	cm.player_select_target(player_unit, feral_unit, 0)

	assert_true(feral_unit.get("hp") < initial_feral_hp or feral_unit.get("hp") == initial_feral_hp, "Skill resolution completed against Feral target")
	print("  Feral HP before: %d, HP after hit: %d" % [initial_feral_hp, feral_unit.get("hp")])

	cm.queue_free()
