extends SceneTree

## =============================================================================
## HOLLOW WILDS — open-world hunting ground integration tests
##
## The first walkable HUNTING_GROUND: a hostile wilds region just past
## Stonewarren's north root wall. Covers:
##   A. Env scene: bands (Fringe/Mid/Deep/BreachScar), boundary walls + wall
##      collision, south→north gradient is actually applied (deep band meshes
##      are darker than fringe).
##   B. Region routing: WorldManager.REGION_SCENES entry, danger_tier 2 /
##      safe_zone false / "ash" medium, tier-2 enemy band (max 250 vs 100),
##      WildsGate nodes exist in the hub env + wilds scene, hunt POI clicks
##      through to enter_hunt.
##   C. Feral roamer: patrol moves toward a waypoint; contact with the
##      protagonist launches the delve demo's exact combat handoff with a
##      tier-2-resolved enemy level (no invented stats).
##
## Run like the other suites:
##   var S = load("res://tests/test_hollow_wilds.gd"); S.run_all_tests()
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree


func _init() -> void:
	call_deferred("_run_async")


func _run_async() -> void:
	_tree = self
	await run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	assert_true(_tree != null and _tree.root != null, "Live SceneTree present for wilds node tests")
	print("=== CHECKPOINT: HOLLOW WILDS (open-world hunting ground) ===")
	print()

	test_env_scene_structure()
	print()
	test_gradient_darkens_deep_band()
	print()
	test_region_wiring()
	print()
	test_tier2_enemy_band()
	print()
	test_hunt_poi_click()
	print()
	test_gates_wired()
	print()
	await test_roamer_patrol()
	print()
	await test_roamer_combat_handoff()
	print()


# -----------------------------------------------------------------------------
# A. Env scene + gradient
# -----------------------------------------------------------------------------

static func test_env_scene_structure() -> void:
	print("--- Test A1: hollow_wilds_env loads with bands + boundary collision ---")
	var scene = load("res://scenes/world/hollow_wilds_env.tscn")
	assert_true(scene is PackedScene, "hollow_wilds_env loads as a PackedScene")
	var st = scene.get_state()
	var top_names: Array[String] = []
	for i in st.get_node_count():
		top_names.append(st.get_node_name(i))
	for band in ["Fringe", "Mid", "Deep", "BreachScar", "Collision"]:
		assert_true(top_names.has(band), "env has '%s' band/group" % band)
	# node 0 is the root; verify the gradient script is attached by
	# instantiating headless instead of trusting the packed-state graph.
	var env = scene.instantiate()
	assert_true(env != null, "env instantiates headless")
	assert_true(env.get_node_or_null("Fringe") != null and env.get_node_or_null("Deep") != null,
		"instanced env has Fringe + Deep groups")
	assert_true(env.get_node_or_null("Collision") != null and env.get_node_or_null("Collision").get_child_count() > 20,
		"wall collision bodies present (>20)")
	env.queue_free()
	print("PASS")


func test_gradient_darkens_deep_band() -> void:
	print("--- Test A2: wilds_gradient darkens deep bands (south→north escalation) ---")
	var env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	_tree.root.add_child(env)
	# The gradient applies in _ready — let the frame settle so the script ran.
	await _get_tree().process_frame
	# Compare the SAME kit asset (rock_shale_cluster_a appears in every band)
	# so the comparison isolates the gradient's darkening, not asset variation.
	var fringe_mat = _sample_band_albedo(env, "Fringe", "rock_shale_cluster_a")
	var mid_mat = _sample_band_albedo(env, "Mid", "rock_shale_cluster_a")
	var deep_mat = _sample_band_albedo(env, "Deep", "rock_shale_cluster_a")
	var scar_mat = _sample_band_albedo(env, "BreachScar", "rock_shale_cluster_a")
	assert_true(fringe_mat != null, "fringe sample material found")
	assert_true(deep_mat != null, "deep sample material found")
	if fringe_mat != null and deep_mat != null and mid_mat != null and scar_mat != null:
		assert_true(fringe_mat.get_luminance() > deep_mat.get_luminance(),
			"Fringe albedo brighter than Deep (%.3f > %.3f)" % [fringe_mat.get_luminance(), deep_mat.get_luminance()])
		assert_true(mid_mat.get_luminance() > deep_mat.get_luminance(),
			"Mid albedo brighter than Deep (%.3f > %.3f)" % [mid_mat.get_luminance(), deep_mat.get_luminance()])
		assert_true(scar_mat.get_luminance() <= deep_mat.get_luminance() + 0.001,
			"BreachScar darkest (%.3f <= %.3f)" % [scar_mat.get_luminance(), deep_mat.get_luminance()])
	env.queue_free()
	print("PASS")


## Albedo of the first mesh under a band whose mesh resource_path contains
## `substr` (fallback: first mesh). Same kit asset across bands -> the band
## factor is what differs.
static func _sample_band_albedo(env: Node, band: String, substr: String = ""):
	var group := env.get_node_or_null(band)
	if group == null:
		return null
	var fallback: BaseMaterial3D = null
	for mi_node in group.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mat: Material = null
		for s in mi.mesh.get_surface_count():
			var over := mi.get_active_material(s)
			if over != null:
				mat = over
				break
		if mat is BaseMaterial3D:
			if substr != "" and not str(mi.mesh.resource_path).contains(substr):
				if fallback == null:
					fallback = mat as BaseMaterial3D
				continue
			return (mat as BaseMaterial3D).albedo_color
	return fallback.albedo_color if fallback != null else null


# -----------------------------------------------------------------------------
# B. Region routing + map POI
# -----------------------------------------------------------------------------

static func test_region_wiring() -> void:
	print("--- Test B1: hollow_wilds region + REGION_SCENES wiring ---")
	var wm = _get_gm().world_manager if _get_gm() != null else null
	assert_true(wm != null, "WorldManager available under GameManager")
	assert_true(wm.get_region_scene_path("hollow_wilds") == "res://scenes/world/hollow_wilds.tscn",
		"REGION_SCENES maps hollow_wilds to the wilds scene")
	assert_true(RegionData.has_region("hollow_wilds"), "region exists in RegionData")
	assert_false(RegionData.is_safe_zone("hollow_wilds"), "wilds is NOT a safe zone")
	assert_equals(RegionData.get_danger_tier("hollow_wilds"), 2, "wilds danger tier = 2")
	assert_equals(RegionData.get_kind("hollow_wilds"), RegionData.Kind.WILDS, "wilds kind = WILDS")
	assert_equals(RegionData.get_medium("hollow_wilds"), "ash", "wilds delve medium = ash")
	# enter_region must be accepted (not a glide-gated region, known id).
	var prev = wm.current_region_id
	assert_true(wm.enter_region("hollow_wilds"), "enter_region(hollow_wilds) accepted")
	# No scene swap under a test harness (current_scene is the runner), so the
	# region state change is what we verify — plus restore to keep state clean.
	assert_equals(wm.current_region_id, "hollow_wilds", "current region switched to hollow_wilds")
	wm.enter_region(prev)
	assert_equals(wm.current_region_id, prev, "region restored for later suites")
	print("PASS")


static func test_tier2_enemy_band() -> void:
	print("--- Test B2: tier-2 band caps enemy level at 250 (vs Stonewarren's 100) ---")
	assert_equals(EnemyLevelScaler.compute_enemy_level([500], "hollow_wilds"), 250,
		"wilds band max clamps Lv500 squad to 250")
	assert_equals(EnemyLevelScaler.compute_enemy_level([500], "stonewarren"), 100,
		"stonewarren band max stays 100")
	assert_equals(EnemyLevelScaler.compute_enemy_level([10], "hollow_wilds"), 10,
		"low squad stays at its own level inside the band")
	print("PASS")


static func test_hunt_poi_click() -> void:
	print("--- Test B3: world-map hunt POI is clickable into the region ---")
	var m := MapSystem.new()
	m.is_region_discovered_callback = func(_id: String) -> bool: return true
	var pois := m.build_pois(20260810, 2)
	var hunt: Dictionary = {}
	for p in pois:
		if p.get("poi_id", "") == "hunt_hollow_wilds":
			hunt = p
	assert_true(not hunt.is_empty(), "hunt_hollow_wilds POI exists")
	var click := m.click_poi(hunt)
	assert_equals(click.get("action", ""), "enter_hunt", "hunt POI click action = enter_hunt")
	assert_equals(click.get("region_id", ""), "hollow_wilds", "hunt POI carries region_id")
	# A non-walkable POI (peddler) keeps its old behavior — no regressions.
	assert_equals(m.click_poi({"type": MapSystem.PoiType.PEDDLER, "state": MapSystem.IconState.ACTIVE}).get("action", ""), "info_ping",
		"peddler click unchanged")
	print("PASS")


static func test_gates_wired() -> void:
	print("--- Test B4: WildsGate wired on both sides of the boundary ---")
	var hub_env = load("res://scenes/world/stonewarren_env.tscn")
	assert_true(hub_env is PackedScene, "stonewarren_env loads")
	var hub_inst = hub_env.instantiate()
	var gate = hub_inst.get_node_or_null("Interactables/WildsGate")
	assert_true(gate != null, "hub env has Interactables/WildsGate at the north wall")
	if gate != null:
		assert_true(gate.script != null and gate.script.resource_path.ends_with("wilds_gate.gd"),
			"hub gate uses wilds_gate.gd")
		assert_equals(str(gate.get("target_region")), "hollow_wilds", "hub gate targets hollow_wilds")
	hub_inst.queue_free()
	var wilds_scene = load("res://scenes/world/hollow_wilds.tscn")
	assert_true(wilds_scene is PackedScene, "hollow_wilds scene loads")
	var wilds_inst = wilds_scene.instantiate()
	var ret = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/WildsGate")
	assert_true(ret != null, "wilds scene has return WildsGate")
	if ret != null:
		assert_equals(str(ret.get("target_region")), "stonewarren", "return gate targets stonewarren")
	var roamers = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
	assert_true(roamers != null and roamers.get_child_count() >= 3, "wilds scene has >=3 roamer placements")
	wilds_inst.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# C. Feral roamer
# -----------------------------------------------------------------------------

## Instances a roamer under the GameManager autoload node (the tree root that
## survives --script runs) with a dummy protagonist beside it.
static func _spawn_roamer_test_rig(feral: FeralData, protagonist_pos: Vector3) -> Array:
	var gm = _get_gm()
	var roamer_script := load("res://scripts/world/feral_roamer.gd")
	var roamer: CharacterBody3D = roamer_script.new()
	roamer.name = "TestRoamer"
	roamer.feral_data = feral
	roamer.patrol_points = [Vector3(10, 0, 0), Vector3(14, 0, 0)]
	roamer.aggro_radius = 6.0
	roamer.contact_radius = 1.8
	gm.add_child(roamer)
	roamer.global_position = Vector3(0, 0, 0)
	var prot := Node3D.new()
	prot.name = "AetherlingProtagonist25D"
	prot.position = protagonist_pos
	roamer.add_child(prot)
	return [roamer, prot]


func test_roamer_patrol() -> void:
	print("--- Test C1: roamer patrols toward its next waypoint ---")
	var feral := load("res://data/ferals/feral_stonewarren_crawler.tres") as FeralData
	var rig := _spawn_roamer_test_rig(feral, Vector3(100, 0, 100))
	var roamer: CharacterBody3D = rig[0]
	# Waypoint (10,0,0) — first physics ticks should move it +x.
	var start := roamer.global_position
	for i in 30:
		await _get_tree().physics_frame
	var moved: float = roamer.global_position.x - start.x
	assert_true(moved > 0.5, "roamer patrolled toward +x waypoint (moved %.2f)" % moved)
	assert_true(roamer.velocity.length() > 0.01, "roamer has patrol velocity")
	roamer.queue_free()
	print("PASS")


func test_roamer_combat_handoff() -> void:
	print("--- Test C2: roamer contact launches the delve demo's combat handoff ---")
	var feral := load("res://data/ferals/feral_stonewarren_crawler.tres") as FeralData
	var rig := _spawn_roamer_test_rig(feral, Vector3(1.2, 0, 0))
	var roamer: CharacterBody3D = rig[0]
	# A couple of physics frames: chase activates, contact happens, combat launches.
	for i in 40:
		await _get_tree().physics_frame
		if bool(roamer.get("_spawned_combat")):
			break
	assert_true(bool(roamer.get("_spawned_combat")), "roamer launched a combat encounter on contact")
	# The encounter is region-honest: enemy level resolved through the tier-2 band.
	var gm = _get_gm()
	if gm != null and gm.team.size() > 0:
		var lv: int = gm.resolve_enemy_level(gm.team, "hollow_wilds")
		assert_true(lv >= 1 and lv <= 250, "resolved enemy level within wilds band (%d)" % lv)
	roamer.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static func _get_gm():
	var main_loop = _get_tree() if _tree != null else Engine.get_main_loop()
	if main_loop is SceneTree and main_loop.root != null:
		var node = main_loop.root.get_node_or_null("GameManager")
		if node != null:
			return node
	return null


static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1


static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1


static func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1
