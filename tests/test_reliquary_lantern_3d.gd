extends SceneTree

## =============================================================================
## LIVE INTEGRATION TEST: 3D RELIQUARY LANTERN & F->SSS+ COSMETICS
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

const LanternSkinDataClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")
const Lantern3DClass := preload("res://scripts/entities/reliquary_lantern_3d.gd")
const Protagonist25DClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")


func _init() -> void:
	run_all_tests()
	quit(0 if _failed == 0 else 1)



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
	print("=== LIVE INTEGRATION TEST: 3D RELIQUARY LANTERN & COSMETIC SYSTEM ===")
	test_rarity_tier_ladder()
	test_zero_stat_guarantee()
	test_skin_resources_exist()
	test_3d_lantern_instantiation()
	test_stained_glass_element_colors()
	test_wardrobe_skin_swapping()
	test_delve_stance_adaptation()
	test_summon_bloom_animation()
	test_protagonist_attachment()
	test_all_70_lantern_skins()

	print("\nTEST RESULTS: %d Passed, %d Failed" % [_passed, _failed])
	if _failed > 0:
		push_error("Reliquary Lantern tests failed!")


static func test_all_70_lantern_skins() -> void:
	print("\n--- Test 10: 70 Reliquary Lantern Skins Catalog & Verification ---")
	var wardrobe = load("res://scripts/systems/wardrobe_manager.gd").new()
	var catalog: Array = wardrobe.get_all_lantern_skins()
	assert_true(catalog.size() == 70, "Catalog contains exactly 70 Reliquary Lantern skins (found %d)" % catalog.size())

	var tier_counts: Dictionary = {}
	var stat_violations: int = 0
	for skin in catalog:
		var res := skin as ReliquaryLanternSkinData
		if res == null:
			continue
		var t_idx: int = int(res.tier)
		tier_counts[t_idx] = tier_counts.get(t_idx, 0) + 1
		if not res.get_combat_stats().is_empty():
			stat_violations += 1

	assert_true(stat_violations == 0, "Zero-Stat Guarantee holds across all 70 skins (0 stat violations)")
	assert_true(tier_counts.size() == 10, "All 10 rarity tiers (F through SSS+) are represented in skin catalog")

	# Test applying all 70 skins to 3D lantern
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.add_child(lantern)
		var apply_count: int = 0
		for skin in catalog:
			lantern.apply_skin(skin as ReliquaryLanternSkinData)
			if lantern.current_skin_id == (skin as ReliquaryLanternSkinData).skin_id:
				apply_count += 1
		assert_true(apply_count == 70, "Successfully applied all 70 skins to 3D Reliquary Lantern in real-time")
		lantern.queue_free()
	wardrobe.queue_free()



static func test_rarity_tier_ladder() -> void:
	print("\n--- Test 1: F -> SSS+ Item Rarity Tier Ladder ---")
	assert_true(LanternSkinDataClass.Tier.F == 0, "F tier index is 0")
	assert_true(LanternSkinDataClass.Tier.D == 2, "D tier (Sturdy) index is 2")
	assert_true(LanternSkinDataClass.Tier.SSS_PLUS == 9, "SSS+ tier (Aetherial) index is 9")

	var dummy := LanternSkinDataClass.new()
	dummy.tier = LanternSkinDataClass.Tier.SSS_PLUS
	assert_true(dummy.get_tier_label() == "Aetherial (SSS+)", "SSS+ label correctly formatted")
	assert_true(dummy.get_tier_color() == "#FF6EFF", "SSS+ prismatic tier color is #FF6EFF")


static func test_zero_stat_guarantee() -> void:
	print("\n--- Test 2: Zero-Stat Guarantee Verification ---")
	var base_skin := load("res://data/lantern_skins/reliquary_lantern_base.tres") as ReliquaryLanternSkinData
	assert_true(base_skin != null, "Base lantern skin resource loaded")
	if base_skin:
		var stats := base_skin.get_combat_stats()
		assert_true(stats.is_empty(), "Base lantern skin grants ZERO combat stats")

	var sss_skin := load("res://data/lantern_skins/reliquary_lantern_prismatic_voidbloom.tres") as ReliquaryLanternSkinData
	assert_true(sss_skin != null, "SSS+ lantern skin resource loaded")
	if sss_skin:
		var stats := sss_skin.get_combat_stats()
		assert_true(stats.is_empty(), "SSS+ lantern skin grants ZERO combat stats")


static func test_skin_resources_exist() -> void:
	print("\n--- Test 3: Base Item & SSS+ Skin Resources ---")
	assert_true(ResourceLoader.exists("res://data/lantern_skins/reliquary_lantern_base.tres"), "reliquary_lantern_base.tres exists")
	assert_true(ResourceLoader.exists("res://data/lantern_skins/reliquary_lantern_prismatic_voidbloom.tres"), "reliquary_lantern_prismatic_voidbloom.tres exists")


static func test_3d_lantern_instantiation() -> void:
	print("\n--- Test 4: 3D Reliquary Lantern Scene Instantiation ---")
	var scene := load("res://scenes/entities/reliquary_lantern_3d.tscn") as PackedScene
	assert_true(scene != null, "reliquary_lantern_3d.tscn scene exists and loads")
	if scene:
		var lantern = scene.instantiate() as ReliquaryLantern3D
		assert_true(lantern != null, "3D Reliquary Lantern instantiates cleanly")
		if lantern:
			var tree := Engine.get_main_loop() as SceneTree
			if tree and tree.root:
				tree.root.add_child(lantern)
				assert_true(lantern.is_inside_tree(), "Lantern added to scene tree")
				assert_true(lantern.frame_root != null, "Lantern frame 3D geometry root exists")
				assert_true(lantern.light_node != null, "Lantern core OmniLight3D exists")
				assert_true(lantern.particles_node != null, "Lantern light mote particles exist")
				lantern.queue_free()


static func test_stained_glass_element_colors() -> void:
	print("\n--- Test 5: Stained Glass Card Panes Element Colors ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.add_child(lantern)
		lantern.update_active_team_elements([0, 1, 2, 4])
		assert_true(lantern._pane_meshes.size() == 4, "Created 4 stained glass card panes for active squad")
		lantern.queue_free()


static func test_wardrobe_skin_swapping() -> void:
	print("\n--- Test 6: Wardrobe Equip & Skin Swapping ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.add_child(lantern)
		lantern.apply_skin_by_id("reliquary_lantern_base")
		assert_true(lantern.current_skin_id == "reliquary_lantern_base", "Applied base skin ID")

		lantern.apply_skin_by_id("reliquary_lantern_prismatic_voidbloom")
		assert_true(lantern.current_skin_id == "reliquary_lantern_prismatic_voidbloom", "Applied SSS+ Prismatic Voidbloom skin ID")
		assert_true(lantern.current_skin_data.tier == LanternSkinDataClass.Tier.SSS_PLUS, "Equipped skin is Tier SSS+")
		lantern.queue_free()


static func test_delve_stance_adaptation() -> void:
	print("\n--- Test 7: Delve Stance Altitude Adaptation ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	assert_true(not lantern.is_delving, "Lantern starts in surface stance")
	lantern.set_delve_stance(true)
	assert_true(lantern.is_delving, "Lantern switched to subterranean Delve stance")
	lantern.set_delve_stance(false)
	assert_true(not lantern.is_delving, "Lantern returned to surface stance")


static func test_summon_bloom_animation() -> void:
	print("\n--- Test 8: Summon Bloom Animation Trigger ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.add_child(lantern)
		lantern.summon_bloom()
		assert_true(lantern.is_blooming, "Lantern bloom animation triggered")
		lantern.queue_free()


static func test_protagonist_attachment() -> void:
	print("\n--- Test 9: Protagonist Attachment & Binding ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	assert_true(p_scene != null, "Aetherling protagonist scene loads")
	if p_scene:
		var hero = p_scene.instantiate() as AetherlingProtagonist25D
		var tree := Engine.get_main_loop() as SceneTree
		if tree and tree.root:
			tree.root.add_child(hero)
			assert_true(hero.reliquary_lantern != null, "Reliquary Lantern is attached to Aetherling protagonist")
			hero.toggle_delve()
			assert_true(hero.reliquary_lantern.is_delving, "Toggling protagonist delve updates lantern stance")
			hero.queue_free()



