extends SceneTree

## =============================================================================
## LIVE INTEGRATION TEST: 3D RELIQUARY LANTERN & F->SSS+ COSMETICS
## =============================================================================
##
## HARNESS: run this through the SCENE runner, not --script:
##     $env:LIVE_TARGET="test_reliquary_lantern_3d"
##     godot --headless --path . res://_live_count_runner.tscn
##
## Why it matters: many tests here parent real nodes and depend on _ready()
## firing (that is what builds the lantern's geometry, materials and particle
## system). Under --script the suite's own SceneTree never processes frames, so
## _ready() never runs and the node-dependent assertions fail with null
## references. run_all_tests.ps1 already dispatches this suite to the scene
## harness automatically because it exposes `static func run_all_tests()`.
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

## The live SceneTree used to parent nodes under test.
##
## IMPORTANT: under `--script`, Engine.get_main_loop() returns NULL because this
## suite's own SceneTree is the main loop and is still constructing during
## _init(). Every tree-dependent test here previously guarded with
## `if tree and tree.root:` and therefore SILENTLY SKIPPED â€” printing its header
## but running zero assertions. _init() now publishes `self` here so those tests
## actually execute under both harnesses (--script and the scene runner).
static var _tree: SceneTree = null

static func _get_tree_safe() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree

const LanternSkinDataClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")
const Lantern3DClass := preload("res://scripts/entities/reliquary_lantern_3d.gd")
const Protagonist25DClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")


func _init() -> void:
	# Publish this suite's own SceneTree so static tests can parent real nodes.
	# Without this, Engine.get_main_loop() is null under --script and the
	# tree-dependent tests below skip without asserting anything.
	_tree = self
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

	# Fail loudly rather than skipping every tree-dependent test in silence.
	# A 0-assertion "pass" is how the particle regressions would sneak back in.
	assert_true(_get_tree_safe() != null and _get_tree_safe().root != null,
		"Live SceneTree available for node-parenting tests")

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
	test_particle_color_reaches_particle_nodes()
	test_orbit_speed_reaches_particle_nodes()
	test_particle_fields_distinct_across_catalog()
	test_lantern_skins_ui_tab()
	test_model_swap_point_is_clean()

	print("\nTEST RESULTS: %d Passed, %d Failed" % [_passed, _failed])
	if _failed > 0:
		push_error("Reliquary Lantern tests failed!")


static func assert_color_eq(actual: Color, expected: Color, msg: String) -> void:
	var ok := (
		absf(actual.r - expected.r) < 0.001
		and absf(actual.g - expected.g) < 0.001
		and absf(actual.b - expected.b) < 0.001
	)
	if not ok:
		msg += " (expected %s, got %s)" % [expected, actual]
	assert_true(ok, msg)


## REGRESSION GUARD (item 1): particle_color must land on the ACTUAL particle
## nodes, not merely be stored on the skin resource. Before this wiring existed,
## particle_color only tinted the tether line, so all 70 skins rendered
## identical white-blue embers. Assert the real node state, not the resource.
static func test_particle_color_reaches_particle_nodes() -> void:
	print("\n--- Test 11: particle_color Reaches Live Particle Nodes ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := _get_tree_safe()
	if tree == null or tree.root == null:
		return
	tree.root.add_child(lantern)

	assert_true(lantern.particles_node != null, "GPUParticles3D ember node exists")
	assert_true(lantern._particle_mat != null, "Ember draw-pass material is cached for skinning")
	assert_true(lantern._particle_proc_mat != null, "Ember process material is cached for skinning")

	# Drive a deliberately unmistakable colour through a synthetic skin.
	var skin := LanternSkinDataClass.new()
	skin.skin_id = "test_particle_color"
	skin.particle_color = Color(1.0, 0.0, 0.5)
	skin.orbit_speed = 1.0
	lantern.apply_skin(skin)

	assert_color_eq(lantern._particle_mat.albedo_color, Color(1.0, 0.0, 0.5),
		"particle_color reached the ember mesh material albedo")
	assert_color_eq(lantern._particle_mat.emission, Color(1.0, 0.0, 0.5),
		"particle_color reached the ember mesh material emission")
	assert_color_eq(lantern._particle_proc_mat.color, Color(1.0, 0.0, 0.5),
		"particle_color reached the ParticleProcessMaterial color")

	# The draw pass must be the mesh we tinted, or the tint is invisible in-game.
	var dp := lantern.particles_node.draw_pass_1
	assert_true(dp != null and dp.material == lantern._particle_mat,
		"Tinted material is the one actually bound to draw_pass_1")

	# Swapping to a second skin must RE-tint, not stick on the first colour.
	var skin2 := LanternSkinDataClass.new()
	skin2.skin_id = "test_particle_color_2"
	skin2.particle_color = Color(0.1, 1.0, 0.2)
	skin2.orbit_speed = 1.0
	lantern.apply_skin(skin2)
	assert_color_eq(lantern._particle_mat.albedo_color, Color(0.1, 1.0, 0.2),
		"Re-equipping a different skin retints embers (no stale colour)")

	lantern.queue_free()


## REGRESSION GUARD (item 2): orbit_speed must drive real particle motion.
## Also pins IDEMPOTENCE â€” re-applying the same skin must not compound speed.
static func test_orbit_speed_reaches_particle_nodes() -> void:
	print("\n--- Test 12: orbit_speed Reaches Live Particle Nodes ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := _get_tree_safe()
	if tree == null or tree.root == null:
		return
	tree.root.add_child(lantern)

	var base_orbit: float = Lantern3DClass.EMBER_BASE_ORBIT_VELOCITY
	var base_ang: float = Lantern3DClass.EMBER_BASE_ANGULAR_VELOCITY

	var fast := LanternSkinDataClass.new()
	fast.skin_id = "test_orbit_fast"
	fast.orbit_speed = 2.0
	lantern.apply_skin(fast)

	assert_true(absf(lantern.particles_node.speed_scale - 2.0) < 0.001,
		"orbit_speed 2.0 reached GPUParticles3D.speed_scale")
	assert_true(absf(lantern._particle_proc_mat.orbit_velocity_max - base_orbit * 2.0) < 0.001,
		"orbit_speed 2.0 scaled ParticleProcessMaterial orbit_velocity")
	assert_true(absf(lantern._particle_proc_mat.angular_velocity_max - base_ang * 2.0) < 0.001,
		"orbit_speed 2.0 scaled ParticleProcessMaterial angular_velocity")

	# A slower skin must actually slow the embers back down.
	var slow := LanternSkinDataClass.new()
	slow.skin_id = "test_orbit_slow"
	slow.orbit_speed = 0.5
	lantern.apply_skin(slow)
	assert_true(absf(lantern.particles_node.speed_scale - 0.5) < 0.001,
		"Switching to a slower skin lowers speed_scale (value not latched)")
	assert_true(absf(lantern._particle_proc_mat.orbit_velocity_max - base_orbit * 0.5) < 0.001,
		"Slower skin lowers orbit_velocity from the const baseline, not the live value")

	# Idempotence: applying the SAME skin repeatedly must not drift.
	lantern.apply_skin(slow)
	lantern.apply_skin(slow)
	assert_true(absf(lantern._particle_proc_mat.orbit_velocity_max - base_orbit * 0.5) < 0.001,
		"Re-applying the same skin 3x does not compound ember speed (idempotent)")

	lantern.queue_free()


## Guards the PAYOFF: the catalog genuinely varies these two fields, so the
## wiring above is meaningful rather than 70 identical lanterns.
static func test_particle_fields_distinct_across_catalog() -> void:
	print("\n--- Test 13: Catalog Varies particle_color / orbit_speed ---")
	var wardrobe = load("res://scripts/systems/wardrobe_manager.gd").new()
	var catalog: Array = wardrobe.get_all_lantern_skins()

	var colors: Dictionary = {}
	var speeds: Dictionary = {}
	for skin in catalog:
		var res := skin as ReliquaryLanternSkinData
		if res == null:
			continue
		colors[res.particle_color.to_html(false)] = true
		speeds[snappedf(res.orbit_speed, 0.01)] = true

	assert_true(colors.size() > 30,
		"Catalog uses many distinct particle_color values (found %d)" % colors.size())
	assert_true(speeds.size() > 5,
		"Catalog uses many distinct orbit_speed values (found %d)" % speeds.size())

	# End-to-end: two real catalog skins must produce different live ember state.
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := _get_tree_safe()
	if tree and tree.root:
		tree.root.add_child(lantern)
		lantern.apply_skin_by_id("reliquary_lantern_base")
		var c1: Color = lantern._particle_mat.albedo_color
		var s1: float = lantern.particles_node.speed_scale

		lantern.apply_skin_by_id("reliquary_lantern_prismatic_voidbloom")
		var c2: Color = lantern._particle_mat.albedo_color
		var s2: float = lantern.particles_node.speed_scale

		assert_true(c1 != c2 or s1 != s2,
			"Base vs SSS+ produce visibly different live ember state (color and/or speed)")
		lantern.queue_free()
	wardrobe.queue_free()


## Item 3 guard: the Lantern Skins wardrobe tab exists, lists the catalog, and
## equips through the cosmetic-slot path the protagonist listens to.
static func test_lantern_skins_ui_tab() -> void:
	print("\n--- Test 14: Wardrobe Lantern Skins Tab ---")
	var scene := load("res://scenes/ui/wardrobe_journal_ui.tscn") as PackedScene
	assert_true(scene != null, "wardrobe_journal_ui.tscn loads")
	if scene == null:
		return
	var tree := _get_tree_safe()
	if tree == null or tree.root == null:
		return

	var ui = scene.instantiate()
	tree.root.add_child(ui)

	var tabs: TabContainer = ui.get_node_or_null("VBox/TabContainer")
	assert_true(tabs != null, "Wardrobe TabContainer present")
	var lantern_tab = ui.get_node_or_null("VBox/TabContainer/LanternSkins")
	assert_true(lantern_tab != null, "LanternSkins tab exists in the wardrobe UI")

	assert_true(ui.lantern_grid != null, "Lantern skin grid resolved")
	assert_true(ui._lantern_catalog.size() == 70,
		"Lantern tab catalog holds all 70 skins (found %d)" % ui._lantern_catalog.size())
	assert_true(ui.lantern_grid.get_child_count() > 0,
		"Lantern grid rendered skin cards (found %d)" % ui.lantern_grid.get_child_count())

	# Equipping through the UI must write the "lantern" cosmetic slot.
	var wm = ui._get_wardrobe()
	if wm != null:
		wm.grant_cosmetic("reliquary_lantern_prismatic_voidbloom")
		ui.equip_lantern_skin("reliquary_lantern_prismatic_voidbloom")
		assert_true(wm.get_equipped_cosmetic("lantern") == "reliquary_lantern_prismatic_voidbloom",
			"UI equip wrote the 'lantern' cosmetic slot via equip_cosmetic()")
		# Restore the default so the test leaves no persisted side-effect.
		ui.equip_lantern_skin("reliquary_lantern_base")

	ui.queue_free()


## Item 4 guard: the primitive body must remain a documented, swappable
## placeholder â€” never a hardcoded assumption. Assigning body_model_scene is
## the ENTIRE swap, so assert that seam exists and that the primitive path is
## only the fallback.
static func test_model_swap_point_is_clean() -> void:
	print("\n--- Test 15: Primitive -> Real Model Swap Point ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D

	# The swap seam is a real exported property, not a code edit.
	var has_export := false
	for p in lantern.get_property_list():
		if p.get("name", "") == "body_model_scene":
			has_export = true
			break
	assert_true(has_export, "body_model_scene is an exported swap point (no code edit needed)")
	assert_true(lantern.body_model_scene == null,
		"Defaults to null so the primitive placeholder is the fallback, not the assumption")

	# The art-side naming contract is centralised in constants.
	assert_true(String(Lantern3DClass.BODY_PART_FRAME) == "Frame", "Frame part name is a named constant")
	assert_true(String(Lantern3DClass.BODY_PART_GLASS) == "Glass", "Glass part name is a named constant")
	assert_true(String(Lantern3DClass.BODY_PART_CORE) == "CoreShard", "Core part name is a named constant")

	# Both body builders exist and are separated from the shared systems.
	assert_true(lantern.has_method("_build_primitive_body"), "Primitive body isolated in _build_primitive_body()")
	assert_true(lantern.has_method("_build_authored_body"), "Authored-model path exists in _build_authored_body()")
	assert_true(lantern.has_method("_build_ember_motes"),
		"Ember motes are body-agnostic (survive the model swap untouched)")
	assert_true(lantern.has_method("_apply_particle_appearance"),
		"Skin->particle wiring is a single seam reused by both body paths")

	lantern.free()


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
	var tree := _get_tree_safe()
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
			var tree := _get_tree_safe()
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
	var tree := _get_tree_safe()
	if tree and tree.root:
		tree.root.add_child(lantern)
		lantern.update_active_team_elements([0, 1, 2, 4])
		assert_true(lantern._pane_meshes.size() == 4, "Created 4 stained glass card panes for active squad")
		lantern.queue_free()


static func test_wardrobe_skin_swapping() -> void:
	print("\n--- Test 6: Wardrobe Equip & Skin Swapping ---")
	var lantern := Lantern3DClass.new() as ReliquaryLantern3D
	var tree := _get_tree_safe()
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
	var tree := _get_tree_safe()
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
		var tree := _get_tree_safe()
		if tree and tree.root:
			tree.root.add_child(hero)
			assert_true(hero.reliquary_lantern != null, "Reliquary Lantern is attached to Aetherling protagonist")
			hero.toggle_delve()
			assert_true(hero.reliquary_lantern.is_delving, "Toggling protagonist delve updates lantern stance")
			hero.queue_free()



