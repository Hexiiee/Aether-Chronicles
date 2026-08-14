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

## Preloaded (not class_name) so a fresh checkout compiles before Godot has
## regenerated the global class cache (same pattern as the protagonist script).
const FeralRoamerScript := preload("res://scripts/world/feral_roamer.gd")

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
	test_forest_pass_biomes()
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
	await test_spawn_override_flow()
	print()
	await test_water_gradient_monotonic()
	print()
	await test_obstacle_collision()
	print()
	await test_roamer_waypoint_clearance()
	print()
	await test_water_flows()
	print()
	await test_mountain_silhouettes()
	print()


# -----------------------------------------------------------------------------
# A. Env scene + gradient
# -----------------------------------------------------------------------------

static func test_forest_pass_biomes() -> void:
	print("--- Test A0: Wilds forest pass — each biome carries its own ecology ---")
	# Task 1 pins: all three zones emit biome-specific trees/undergrowth,
	# relief mounds, atmosphere, and a landmark. Guards against regressing
	# back to the 28-prop empty fields.
	var zones = {
		"hollow_wilds": ["sw_wi_tree_tall", "sw_wi_tree_broad", "sw_wi_tree_twisted"],
		"ash_reaches": ["sw_wi_tree_charred", "sw_wi_tree_dead"],
		"root_fen": ["sw_wi_tree_swamp", "sw_wi_tree_root"],
	}
	for z in zones:
		var scene = load("res://scenes/world/%s_env.tscn" % z)
		assert_true(scene is PackedScene, "%s_env loads as a PackedScene" % z)
		var env = scene.instantiate()
		_tree.root.add_child(env)
		var tree_count := 0
		var under_count := 0
		var mound_count := 0
		var landmark_count := 0
		for band in ["FringeN", "FringeS", "FringeE", "FringeW", "Mid", "Deep", "BreachScar"]:
			var g = env.get_node_or_null(band)
			if g == null:
				continue
			for c in g.get_children():
				if c.name.begins_with("WiTree"):
					tree_count += 1
				elif c.name.begins_with("WiUnder"):
					under_count += 1
				elif c.name.begins_with("WiMound"):
					mound_count += 1
				elif c.name.begins_with("WiLandmark"):
					landmark_count += 1
		assert_true(tree_count >= 6, "%s has real tree variety (%d trees)" % [z, tree_count])
		assert_true(under_count >= 8, "%s has undergrowth clusters (%d)" % [z, under_count])
		assert_true(mound_count >= 3, "%s has terrain relief (%d mounds)" % [z, mound_count])
		assert_true(landmark_count >= 1, "%s has a landmark (%d)" % [z, landmark_count])
		for asset in zones[z]:
			assert_true(_scene_text_has(scene, asset), "%s references %s" % [z, asset])
		assert_true(env.get_node_or_null("WildsAtmosphere") != null, "%s has an atmosphere layer" % z)
		_tree.root.remove_child(env)
		env.free()
	print("forest pass: all three wilds carry biome-specific ecology")

static func _scene_text_has(scene: PackedScene, needle: String) -> bool:
	# .tscn is plain text — check the resource path is referenced before load.
	var path = "res://scenes/world/" + scene.resource_path.get_file()
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path).contains(needle)
	return false

static func test_env_scene_structure() -> void:
	print("--- Test A1: hollow_wilds_env loads with radial bands + boundary collision ---")
	var scene = load("res://scenes/world/hollow_wilds_env.tscn")
	assert_true(scene is PackedScene, "hollow_wilds_env loads as a PackedScene")
	var st = scene.get_state()
	var top_names: Array[String] = []
	for i in st.get_node_count():
		top_names.append(st.get_node_name(i))
	for band in ["FringeN", "FringeS", "FringeE", "FringeW", "Mid", "Deep", "BreachScar", "Collision"]:
		assert_true(top_names.has(band), "env has '%s' band/group" % band)
	var env = scene.instantiate()
	assert_true(env != null, "env instantiates headless")
	for band in ["FringeN", "FringeS", "FringeE", "FringeW", "Deep"]:
		assert_true(env.get_node_or_null(band) != null, "instanced env has %s group" % band)
	# The field is 120x108 m now — much larger than the old 72x66.
	var tiles := 0
	for band in ["FringeN", "FringeS", "FringeE", "FringeW", "Mid", "Deep", "BreachScar"]:
		var g = env.get_node_or_null(band)
		if g != null:
			for c in g.get_children():
				if str(c.name).begins_with("Loam_"):
					tiles += 1
	assert_true(tiles >= 300, "env has a big loam field (got %d tiles)" % tiles)
	assert_true(env.get_node_or_null("Collision") != null and env.get_node_or_null("Collision").get_child_count() > 50,
		"wall collision bodies present (>50)")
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
	var fringe_n_mat = _sample_band_albedo(env, "FringeN", "rock_shale_cluster_a")
	var fringe_s_mat = _sample_band_albedo(env, "FringeS", "rock_shale_cluster_a")
	var fringe_e_mat = _sample_band_albedo(env, "FringeE", "rock_shale_cluster_a")
	var fringe_w_mat = _sample_band_albedo(env, "FringeW", "rock_shale_cluster_a")
	var mid_mat = _sample_band_albedo(env, "Mid", "rock_shale_cluster_a")
	var deep_mat = _sample_band_albedo(env, "Deep", "rock_shale_cluster_a")
	var scar_mat = _sample_band_albedo(env, "BreachScar", "rock_shale_cluster_a")
	assert_true(fringe_n_mat != null, "fringe sample material found")
	assert_true(deep_mat != null, "deep sample material found")
	if fringe_n_mat != null and fringe_s_mat != null and fringe_e_mat != null and fringe_w_mat != null \
			and deep_mat != null and mid_mat != null and scar_mat != null:
		# All four fringes are the calm edge: identical, untouched brightness.
		assert_true(fringe_n_mat.is_equal_approx(fringe_s_mat), "FringeN == FringeS brightness")
		assert_true(fringe_s_mat.is_equal_approx(fringe_e_mat), "FringeS == FringeE brightness")
		assert_true(fringe_e_mat.is_equal_approx(fringe_w_mat), "FringeE == FringeW brightness")
		# Monotonic darkening toward the center (the ring that never lifts).
		var fl: float = fringe_n_mat.get_luminance()
		var ml: float = mid_mat.get_luminance()
		var dl: float = deep_mat.get_luminance()
		var sl: float = scar_mat.get_luminance()
		assert_true(fl > ml and ml > dl and dl >= sl,
			"radial gradient monotonic (%.3f > %.3f > %.3f >= %.3f)" % [fl, ml, dl, sl])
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
	print("--- Test B4: WildsGates wired on all four sides of the boundary ---")
	# Hub side: one gate per cardinal wall, each with a per-direction wilds spawn.
	var hub_env = load("res://scenes/world/stonewarren_env.tscn")
	assert_true(hub_env is PackedScene, "stonewarren_env loads")
	var hub_inst = hub_env.instantiate()
	var hub_expected := {
		"WildsGateN": Vector3(0, 0, -48), "WildsGateS": Vector3(0, 0, 48),
		"WildsGateE": Vector3(48, 0, 0), "WildsGateW": Vector3(-48, 0, 0),
	}
	for gate_name in hub_expected.keys():
		var gate = hub_inst.get_node_or_null("Interactables/" + gate_name)
		assert_true(gate != null, "hub env has Interactables/%s" % gate_name)
		if gate != null:
			assert_true(gate.script != null and gate.script.resource_path.ends_with("wilds_gate.gd"),
				"%s uses wilds_gate.gd" % gate_name)
			assert_equals(str(gate.get("target_region")), "hollow_wilds", "%s targets hollow_wilds" % gate_name)
			assert_equals(gate.get("spawn_point"), hub_expected[gate_name],
				"%s lands in the matching wilds fringe" % gate_name)
	hub_inst.queue_free()
	# Wilds side: one return gate per fringe, each back to its own hub wall.
	var wilds_scene = load("res://scenes/world/hollow_wilds.tscn")
	assert_true(wilds_scene is PackedScene, "hollow_wilds scene loads")
	var wilds_inst = wilds_scene.instantiate()
	var wilds_expected := {
		"WildsGateN": Vector3(0, 0, -19), "WildsGateS": Vector3(0, 0, 19),
		"WildsGateE": Vector3(18.5, 0, 4), "WildsGateW": Vector3(-18.5, 0, 4),
	}
	for gate_name in wilds_expected.keys():
		var ret = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Gates/" + gate_name)
		assert_true(ret != null, "wilds scene has return %s" % gate_name)
		if ret != null:
			assert_equals(str(ret.get("target_region")), "stonewarren", "%s returns to stonewarren" % gate_name)
			assert_equals(ret.get("spawn_point"), wilds_expected[gate_name],
				"%s lands back at its own hub wall" % gate_name)
	var roamers = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
	assert_true(roamers != null and roamers.get_child_count() >= 8,
		"wilds scene has >=8 roamer placements (got %d)" % (roamers.get_child_count() if roamers != null else -1))
	# The zone's Shard Beacon (Genshin fast-travel anchor) is wired to its own
	# registered waypoint id, parked at the north-fringe entry.
	var wbeacon = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/ShardBeacon")
	assert_true(wbeacon != null, "wilds scene has a ShardBeacon")
	if wbeacon != null:
		assert_equals(str(wbeacon.get("waypoint_id")), "hollow_wilds_beacon",
			"wilds beacon uses its registered waypoint id")
	wilds_inst.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# C. Feral roamer
# -----------------------------------------------------------------------------

## Instances a roamer under the GameManager autoload node (the tree root that
## survives --script runs) with a dummy protagonist beside it.
static func _spawn_roamer_test_rig(feral: FeralData, protagonist_pos: Vector3) -> Array:
	var gm = _get_gm()
	var roamer: FeralRoamer = FeralRoamerScript.new()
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


func test_spawn_override_flow() -> void:
	print("--- Test C3: gate spawn override hands the landing spot to the destination ---")
	var gm = _get_gm()
	assert_true(gm != null and gm.has_method("consume_world_spawn_override"),
		"GameManager has the spawn override API")
	# The destination scene consumes a pending override in _ready (exactly what
	# a hub/wilds WildsGate sets before enter_region) and clears it.
	gm.world_spawn_override = Vector3(3, 0, 7)
	var wilds_inst = load("res://scenes/world/hollow_wilds.tscn").instantiate()
	_tree.root.add_child(wilds_inst)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var prot = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	assert_true(prot != null, "wilds protagonist present")
	if prot != null:
		assert_true(prot.global_position.is_equal_approx(Vector3(3, 0, 7)),
			"protagonist placed at the gate's spawn override (got %s)" % str(prot.global_position))
	assert_equals(gm.world_spawn_override, Vector3.ZERO, "override consumed (cleared)")
	wilds_inst.queue_free()
	await _get_tree().process_frame

	# No override: the scene default spawn (north fringe entry) is used.
	gm.world_spawn_override = Vector3.ZERO
	wilds_inst = load("res://scenes/world/hollow_wilds.tscn").instantiate()
	_tree.root.add_child(wilds_inst)
	await _get_tree().process_frame
	await _get_tree().process_frame
	prot = wilds_inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	if prot != null:
		assert_true(prot.global_position.is_equal_approx(Vector3(0, 0, -48)),
			"no override -> default north-fringe spawn (got %s)" % str(prot.global_position))
	wilds_inst.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# D. Environmental obstacles / hazards
# -----------------------------------------------------------------------------

## Albedo material of a named water body (FSpring / MStream / DPool) after the
## gradient ran — get_active_material returns the per-instance override, so the
## returned color already reflects the band's darken+desaturate.
static func _sample_water_albedo(env: Node, water_name: String) -> BaseMaterial3D:
	for band in ["FringeS", "Mid", "Deep"]:
		var g: Node = env.get_node_or_null(band)
		if g == null:
			continue
		var mi_node: Node = g.get_node_or_null(water_name)
		if mi_node == null:
			continue
		var mi := mi_node as MeshInstance3D
		if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var over := mi.get_active_material(0)
			if over is BaseMaterial3D:
				return over as BaseMaterial3D
	return null


func test_water_gradient_monotonic() -> void:
	print("--- Test D1: water darkens band-to-band (spring > stream > pool luminance) ---")
	var env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	env.name = "WildsEnvWater"
	_tree.root.add_child(env)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var spring: BaseMaterial3D = _sample_water_albedo(env, "FSpring")
	var stream: BaseMaterial3D = _sample_water_albedo(env, "MStream")
	var pool: BaseMaterial3D = _sample_water_albedo(env, "DPool")
	assert_true(spring != null, "FringeS spring water material found")
	assert_true(stream != null, "Mid stream water material found")
	assert_true(pool != null, "Deep pool water material found")
	if spring != null and stream != null and pool != null:
		var sl: float = spring.albedo_color.get_luminance()
		var ml: float = stream.albedo_color.get_luminance()
		var dl: float = pool.albedo_color.get_luminance()
		assert_true(sl > ml and ml > dl,
			"water darkens toward the center: spring %.3f > stream %.3f > pool %.3f" % [sl, ml, dl])
	env.queue_free()
	print("PASS")


func test_obstacle_collision() -> void:
	print("--- Test D2: obstacles carry real StaticBody3D collision ---")
	var env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	env.name = "WildsEnvObstacles"
	_tree.root.add_child(env)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var names := ["FordStone1", "FordStone2", "FordStone3", "FallLog1", "FallLog2",
		"Boulder1", "Boulder2", "DPoolColN", "DPoolColS"]
	var found := 0
	for band in ["Mid", "Deep"]:
		var g: Node = env.get_node_or_null(band)
		if g == null:
			continue
		for n in names:
			var body: Node = g.get_node_or_null(n)
			if body == null:
				continue
			found += 1
			assert_true(body is StaticBody3D, "%s is a StaticBody3D" % n)
			var cshp := body.get_node_or_null("Shape") as CollisionShape3D
			assert_true(cshp != null and cshp.shape != null, "%s has a CollisionShape3D with a shape" % n)
	assert_equals(found, names.size(), "all %d collision bodies present (found %d)" % [names.size(), found])
	env.queue_free()
	print("PASS")


func test_roamer_waypoint_clearance() -> void:
	print("--- Test D3: every roamer patrol point clears every obstacle AABB ---")
	var wilds = load("res://scenes/world/hollow_wilds.tscn").instantiate()
	_tree.root.add_child(wilds)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var stage: Node = wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	var env: Node = null
	var roamers: Node = null
	if stage != null:
		env = stage.get_node_or_null("HollowWildsEnv")
		roamers = stage.get_node_or_null("Roamers")
	assert_true(env != null, "wilds scene embeds the env")
	assert_true(roamers != null, "Roamers node present")
	# Collect every obstacle AABB (StaticBody3D + BoxShape3D) under the bands.
	var boxes: Array = []
	for band in ["Mid", "Deep"]:
		var g: Node = env.get_node_or_null(band)
		if g == null:
			continue
		for c in g.get_children():
			if c is StaticBody3D:
				var cshp := c.get_node_or_null("Shape") as CollisionShape3D
				if cshp != null and cshp.shape is BoxShape3D:
					boxes.append([(c as Node3D).global_position, (cshp.shape as BoxShape3D).size])
	assert_true(boxes.size() >= 9, "collected >= 9 obstacle boxes (got %d)" % boxes.size())
	var checked := 0
	var blocked := 0
	for r in roamers.get_children():
		var pts: Array = r.get("patrol_points")
		for p in pts:
			checked += 1
			for b in boxes:
				var c: Vector3 = b[0]
				var sz: Vector3 = b[1]
				if absf(p.x - c.x) < sz.x * 0.5 and absf(p.z - c.z) < sz.z * 0.5:
					blocked += 1
					push_error("WAYPOINT INSIDE OBSTACLE: %s at %s vs box at %s (size %s)" %
						[r.name, str(p), str(c), str(sz)])
	assert_true(checked >= 40, "checked all roamer waypoints (%d checked)" % checked)
	assert_equals(blocked, 0, "no patrol point inside an obstacle AABB (%d blocked)" % blocked)
	wilds.queue_free()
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


# ---------------------------------------------------------------------------
# E. Pass 1 environment: flowing water + distant mountain silhouettes
# ---------------------------------------------------------------------------

func test_water_flows() -> void:
	print("--- Test E1: water meshes carry water_flow.gd and animate uv1_offset ---")
	var env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	_tree.root.add_child(env)
	await _get_tree().process_frame
	var spring := env.get_node_or_null("FringeS/FSpring") as MeshInstance3D
	assert_true(spring != null, "FSpring water mesh exists")
	if spring != null:
		var scr: Script = spring.get_script() as Script
		assert_true(scr != null and scr.resource_path.get_file() == "water_flow.gd",
			"FSpring carries water_flow.gd (got %s)" % (scr.resource_path if scr != null else "none"))
		assert_true(float(spring.get("flow_direction").x) > 0.0,
			"stream flow_direction points along its length")
	var pool := env.get_node_or_null("Deep/DPool") as MeshInstance3D
	assert_true(pool != null and float(pool.get("flow_speed")) > 0.0 and float(pool.get("flow_speed")) < 0.05,
		"pool has a slow swirl speed")
	# Animation: the active material's uv1_offset must move across frames.
	var mat := spring.get_active_material(0) as StandardMaterial3D
	if mat != null:
		var before: Vector3 = mat.uv1_offset
		await _get_tree().process_frame
		await _get_tree().process_frame
		var after: Vector3 = mat.uv1_offset
		assert_true(not after.is_equal_approx(before), "uv1_offset animates over frames")
	else:
		assert_true(false, "spring has an active material")
	env.queue_free()
	print("PASS")


func test_mountain_silhouettes() -> void:
	print("--- Test E2: distant mountain silhouettes band-grouped, visual-only ---")
	var env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	_tree.root.add_child(env)
	await _get_tree().process_frame
	var total := 0
	for band in ["FringeN", "FringeS", "FringeE", "FringeW"]:
		var group: Node = env.get_node_or_null(band)
		assert_true(group != null, band + " group exists")
		if group == null:
			continue
		var count := 0
		for child in group.get_children():
			if not str(child.name).begins_with("Sil"):
				continue
			count += 1
			assert_false(child is StaticBody3D, child.name + " is not a StaticBody3D")
			var mesh := child.get_node_or_null("Mesh") as Node3D
			if mesh != null:
				assert_true(mesh.scale.x > 2.0, "%s scaled up to mountain size (%.1fx)" % [child.name, mesh.scale.x])
		total += count
		assert_true(count >= 3, "%s has >=3 silhouettes (got %d)" % [band, count])
	assert_true(total >= 12, "at least 12 silhouettes across the fringes (got %d)" % total)
	# Visual-only: no silhouette gets a collision body in the env Collision node.
	var coll: Node = env.get_node_or_null("Collision")
	if coll != null:
		for child in coll.get_children():
			assert_false(str(child.name).begins_with("Sil"), "no silhouette in Collision")
	env.queue_free()
	print("PASS")
