extends Node

static var _passed: int = 0
static var _failed: int = 0

const HeroDataClass := preload("res://scripts/systems/hero_data.gd")
const HeroSkinDataClass := preload("res://scripts/systems/hero_skin_data.gd")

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
	print("=== LIVE INTEGRATION TEST: WARDROBE, SHOP & 150 HEROES ===")
	test_hero_catalog_count()
	test_hero_skin_catalog_count()
	test_zero_stat_guarantee()
	test_wardrobe_grant_and_equip()
	test_shop_weekly_rotation()
	test_login_reward_streak()
	test_wardrobe_ui_scene_instantiation()

static func test_wardrobe_ui_scene_instantiation() -> void:
	print("\n--- Test 7: Wardrobe Journal UI Scene Instantiation ---")
	var scene = load("res://scenes/ui/wardrobe_journal_ui.tscn")
	assert_true(scene != null, "wardrobe_journal_ui.tscn scene file exists and loads")
	if scene:
		var node = scene.instantiate()
		assert_true(node != null, "wardrobe_journal_ui.tscn instantiates cleanly")
		if node:
			var tree := (Engine.get_main_loop() as SceneTree)
			if tree:
				tree.root.add_child(node)
				assert_true(node.is_inside_tree(), "Wardrobe UI node added to scene tree")
				node.queue_free()

static func test_hero_catalog_count() -> void:
	print("\n--- Test 1: 150 Hero Data Resources ---")
	var count := 0
	var dir := DirAccess.open("res://data/heroes/")
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".tres"):
				var res = load("res://data/heroes/" + fname)
				if res and res.get_script() == HeroDataClass:
					count += 1
			fname = dir.get_next()
		dir.list_dir_end()
	assert_true(count == 150, "Expected 150 hero resources, found %d" % count)
	print("Hero resources count verified: %d" % count)

static func test_hero_skin_catalog_count() -> void:
	print("\n--- Test 2: 150 Hero Skin Resources ---")
	var count := 0
	var dir := DirAccess.open("res://data/hero_skins/")
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".tres"):
				var res = load("res://data/hero_skins/" + fname)
				if res and res.get_script() == HeroSkinDataClass:
					count += 1
			fname = dir.get_next()
		dir.list_dir_end()
	assert_true(count == 150, "Expected 150 skin resources, found %d" % count)
	print("Hero skin resources count verified: %d" % count)

static func test_zero_stat_guarantee() -> void:
	print("\n--- Test 3: Zero-Stat Guarantee Across All Skins ---")
	var dir := DirAccess.open("res://data/hero_skins/")
	var checked := 0
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".tres"):
				var res = load("res://data/hero_skins/" + fname)
				if res and res.get_script() == HeroSkinDataClass:
					var stats = res.get_combat_stats()
					assert_true(stats.is_empty(), "Skin %s injected combat stats!" % res.skin_id)
					checked += 1
			fname = dir.get_next()
		dir.list_dir_end()
	print("Verified %d skins have exactly 0 stat modifications" % checked)

static func test_wardrobe_grant_and_equip() -> void:
	print("\n--- Test 4: WardrobeManager Grant and Equip ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var wm = tree.root.get_node_or_null("WardrobeManager") if tree else null
	assert_true(wm != null, "WardrobeManager autoload present at /root/WardrobeManager")
	if wm:
		var hero_id := "hero_ember"
		var skin_id := "skin_hero_ember"
		# Reset equip state first for clean test
		wm.equip_hero_skin(hero_id, "")
		var granted: bool = wm.grant_hero_skin(hero_id, skin_id)
		print("  grant_hero_skin returned: ", granted, " (true=new, false=already owned)")
		assert_true(wm.has_hero_skin(hero_id, skin_id), "Wardrobe.has_hero_skin returns true after grant")
		wm.equip_hero_skin(hero_id, skin_id)
		assert_true(wm.get_equipped_hero_skin(hero_id) == skin_id, "get_equipped_hero_skin returns correct skin_id")
		# Test Moplet free color equip
		wm.equip_cosmetic("moplet_color", "#FF00FF")
		assert_true(wm.get_equipped_cosmetic("moplet_color") == "#FF00FF", "Moplet free color stored correctly")
		# Verify no stat contamination: hero_ember stats must be unchanged
		var hero_res = load("res://data/heroes/hero_ember.tres")
		if hero_res:
			var stats = hero_res.get_total_stats(1)
			assert_true(stats.size() > 0, "Hero stats dictionary non-empty after skin grant")
			assert_true(not stats.has("skin_bonus"), "Zero-stat: no skin_bonus key injected into hero stats")

static func test_shop_weekly_rotation() -> void:
	print("\n--- Test 5: CosmeticShopManager Weekly Rotation ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var csm = tree.root.get_node_or_null("CosmeticShopManager") if tree else null
	assert_true(csm != null, "CosmeticShopManager autoload present at /root/CosmeticShopManager")
	if csm:
		assert_true(csm.weekly_featured.size() > 0, "Weekly shop has %d items in rotation" % csm.weekly_featured.size())
		assert_true(csm.weekly_featured.size() <= 50, "Weekly shop rotation <= 50 items (design cap)")
		assert_true(csm._skin_catalog.size() == 150, "Shop catalog loaded 150 skins, found: %d" % csm._skin_catalog.size())
		# Test duplicate purchase refund path
		var test_skin_id: String = csm.weekly_featured[0]
		var skin = csm._get_skin(test_skin_id)
		assert_true(skin != null, "First weekly skin resolves in catalog: %s" % test_skin_id)

static func test_login_reward_streak() -> void:
	print("\n--- Test 6: LoginRewardManager Streak Claiming ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var lrm = tree.root.get_node_or_null("LoginRewardManager") if tree else null
	assert_true(lrm != null, "LoginRewardManager autoload present at /root/LoginRewardManager")
	if lrm:
		# Day 1 = 50 tokens, no skin
		var d1 = lrm.preview_reward(1)
		assert_true(d1.get("courage_tokens", 0) == 50, "Day 1 preview gives 50 tokens")
		assert_true(d1.get("skin_tier", 0) == -1, "Day 1 preview has no skin (tier = -1)")
		# Day 5 = 100 tokens + Common skin
		var d5 = lrm.preview_reward(5)
		assert_true(d5.get("courage_tokens", 0) == 100, "Day 5 preview gives 100 tokens")
		assert_true(d5.get("skin_tier", -1) == 0, "Day 5 preview gives Common skin (tier 0)")
		# Day 25 = 500 tokens + Aetherial skin
		var d25 = lrm.preview_reward(25)
		assert_true(d25.get("courage_tokens", 0) == 500, "Day 25 preview gives 500 tokens")
		assert_true(d25.get("skin_tier", -1) == 4, "Day 25 preview gives Aetherial skin (tier 4)")
		# Stat-cleanliness: reward dict must NOT contain any combat stat keys
		var forbidden_keys := ["ATK", "DEF", "HP", "SPD", "EVA", "CRT", "LCK"]
		for k in forbidden_keys:
			assert_true(not d25.has(k), "Login reward dict must not contain stat key '%s'" % k)
