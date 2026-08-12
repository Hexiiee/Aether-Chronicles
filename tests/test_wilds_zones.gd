extends SceneTree

## =============================================================================
## WILDS ZONES — multi-zone hunting-ground integration tests
##
## The Hollow Wilds is no longer the only hostile territory: the Ash Reaches
## (tier 3, beyond the scar) and the Root Fen (tier 2, west mire) are generated
## by the same parameterized generator (gen_hollow_wilds_scene.py), share the
## same radial band system / gradient / roamer rules, and connect through the
## proven WildsGate + spawn-override pattern. Covers:
##   A. Regions: entries exist, WILDS kind, not safe, correct danger tiers +
##      enemy bands, delve mediums.
##   B. REGION_SCENES: both zones registered and their scenes load.
##   C. World map: authored MAP_POSITIONS give honest relative layout (wilds
##      north of Stonewarren, reaches beyond the wilds, fen west); per-region
##      entry spawns; hunt POIs click through to enter_hunt.
##   D. Env + gradient: each zone env loads with all bands; the gradient is
##      applied; the tier-3 Ash Reaches deep band is darker than the Hollow
##      Wilds' deep band.
##   E. Gates: ScarGate/FenGate in the wilds lead to the zones with matching
##      spawn points; each zone has its return gate back to the wilds.
##   F. Spawn-override flow: wilds_zone.gd consumes the pending landing spot.
##   G. Roamers: >=8 per zone, patrol works, contact launches the delve
##      combat handoff with a band-honest enemy level (tier 3 caps at 500).
##   H. Waypoint clearance: every roamer patrol point clears every obstacle
##      AABB in its zone.
##
## Run like the other suites (Style B — SceneTree, --script):
##   godot --headless --path . --script res://tests/test_wilds_zones.gd
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

## Preloaded (not class_name) so a fresh checkout compiles before Godot has
## regenerated the global class cache (same pattern as the wilds tests).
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
	assert_true(_tree != null and _tree.root != null, "Live SceneTree present for wilds zone tests")
	print("=== CHECKPOINT: WILDS ZONES (Ash Reaches + Root Fen) ===")
	print()

	test_region_entries()
	print()
	test_region_scenes()
	print()
	test_map_layout()
	print()
	await test_env_and_gradient()
	print()
	await test_gate_wiring()
	print()
	await test_spawn_override_flow()
	print()
	await test_roamer_patrol()
	print()
	await test_roamer_combat_handoff()
	print()
	await test_waypoint_clearance()
	print()
	await test_pass1_environment()
	print()


# -----------------------------------------------------------------------------
# A. Regions
# -----------------------------------------------------------------------------

static func test_region_entries() -> void:
	print("--- Test A: ash_reaches + root_fen regions registered ---")
	assert_true(RegionData.has_region("ash_reaches"), "ash_reaches exists in RegionData")
	assert_true(RegionData.has_region("root_fen"), "root_fen exists in RegionData")
	assert_equals(RegionData.get_kind("ash_reaches"), RegionData.Kind.WILDS, "ash_reaches kind = WILDS")
	assert_equals(RegionData.get_kind("root_fen"), RegionData.Kind.WILDS, "root_fen kind = WILDS")
	assert_false(RegionData.is_safe_zone("ash_reaches"), "ash_reaches is NOT a safe zone")
	assert_false(RegionData.is_safe_zone("root_fen"), "root_fen is NOT a safe zone")
	assert_equals(RegionData.get_danger_tier("ash_reaches"), 3, "ash_reaches danger tier = 3")
	assert_equals(RegionData.get_danger_tier("root_fen"), 2, "root_fen danger tier = 2")
	# Tier bands: 3 -> max 500, 2 -> max 250 (vs hollow_wilds' 250).
	assert_equals(EnemyLevelScaler.compute_enemy_level([500], "ash_reaches"), 500,
		"ash_reaches band max = 500")
	assert_equals(EnemyLevelScaler.compute_enemy_level([500], "root_fen"), 250,
		"root_fen band max = 250")
	assert_equals(RegionData.get_medium("ash_reaches"), "ash", "ash_reaches medium = ash")
	assert_equals(RegionData.get_medium("root_fen"), "root_weave", "root_fen medium = root_weave")
	print("PASS")


# -----------------------------------------------------------------------------
# B. REGION_SCENES
# -----------------------------------------------------------------------------

static func test_region_scenes() -> void:
	print("--- Test B: REGION_SCENES entries + scenes load ---")
	var gm = _get_gm()
	var wm = gm.world_manager if gm != null else null
	assert_true(wm != null, "WorldManager available under GameManager")
	if wm != null:
		assert_equals(wm.get_region_scene_path("ash_reaches"), "res://scenes/world/ash_reaches.tscn",
			"REGION_SCENES maps ash_reaches")
		assert_equals(wm.get_region_scene_path("root_fen"), "res://scenes/world/root_fen.tscn",
			"REGION_SCENES maps root_fen")
	for path in ["res://scenes/world/ash_reaches.tscn", "res://scenes/world/root_fen.tscn",
			"res://scenes/world/ash_reaches_env.tscn", "res://scenes/world/root_fen_env.tscn"]:
		assert_true(ResourceLoader.exists(path), "scene exists: %s" % path)
		assert_true(load(path) is PackedScene, "loads as PackedScene: %s" % path)
	print("PASS")


# -----------------------------------------------------------------------------
# C. World map
# -----------------------------------------------------------------------------

static func test_map_layout() -> void:
	print("--- Test C: authored world-map layout + entry spawns + hunt POIs ---")
	# Honest relative placement (y-down screen coords; north = smaller y):
	# the wilds sits NORTH of Stonewarren, the reaches further north past the
	# scar, and the fen WEST.
	var stone := MapSystem._region_position("stonewarren")
	var wilds := MapSystem._region_position("hollow_wilds")
	var reaches := MapSystem._region_position("ash_reaches")
	var fen := MapSystem._region_position("root_fen")
	assert_true(wilds.y < stone.y, "hollow_wilds is north of stonewarren (%s vs %s)" % [str(wilds), str(stone)])
	assert_true(reaches.y < wilds.y, "ash_reaches is north of hollow_wilds (%s vs %s)" % [str(reaches), str(wilds)])
	assert_true(fen.x < stone.x, "root_fen is west of stonewarren (%s vs %s)" % [str(fen), str(stone)])
	# Waypoint regions keep their (now aligned) waypoint positions; regions
	# without a waypoint use the authored table.
	assert_equals(stone, Vector2(256, 300), "stonewarren map position")
	assert_equals(reaches, Vector2(256, 60), "ash_reaches authored map position")
	assert_equals(fen, Vector2(60, 300), "root_fen authored map position")
	# Each built zone has a registered beacon waypoint aligned with the layout,
	# and the map beacon-click resolves to it (never the glide-gated sinkhole).
	for wp in ["hollow_wilds_beacon", "ash_reaches_beacon", "root_fen_beacon"]:
		assert_true(WaypointRegistry.has_waypoint(wp), "%s registered" % wp)
	assert_equals(WaypointRegistry.get_region_waypoint("hollow_wilds"), "hollow_wilds_beacon",
		"hollow_wilds beacon (not the sinkhole) is the canonical waypoint")
	assert_equals(WaypointRegistry.get_region_waypoint("ash_reaches"), "ash_reaches_beacon",
		"ash_reaches beacon is the canonical waypoint")
	assert_equals(WaypointRegistry.get_region_waypoint("root_fen"), "root_fen_beacon",
		"root_fen beacon is the canonical waypoint")
	# Entry spawns (the fringe facing where the player came from).
	assert_equals(RegionData.get_entry_spawn("ash_reaches"), Vector3(0, 0, 48),
		"ash_reaches entry spawn = south fringe (from the scar)")
	assert_equals(RegionData.get_entry_spawn("root_fen"), Vector3(48, 0, 0),
		"root_fen entry spawn = east fringe (from the west wall)")
	assert_equals(RegionData.get_entry_spawn("hollow_wilds"), Vector3(0, 0, -48),
		"hollow_wilds entry spawn unchanged")
	# Hunt POIs click through to enter_hunt with the region id.
	var m := MapSystem.new()
	m.is_region_discovered_callback = func(_id: String) -> bool: return true
	var pois := m.build_pois(20260810, 2)
	var found := 0
	for p in pois:
		if p.get("poi_id", "") == "hunt_ash_reaches":
			found += 1
			assert_equals(m.click_poi(p).get("action", ""), "enter_hunt", "ash_reaches hunt POI -> enter_hunt")
			assert_equals(m.click_poi(p).get("region_id", ""), "ash_reaches", "hunt POI carries region_id")
		if p.get("poi_id", "") == "hunt_root_fen":
			found += 1
			assert_equals(m.click_poi(p).get("action", ""), "enter_hunt", "root_fen hunt POI -> enter_hunt")
	assert_equals(found, 2, "both new zone hunt POIs built")
	print("PASS")


# -----------------------------------------------------------------------------
# D. Env + gradient
# -----------------------------------------------------------------------------

func test_env_and_gradient() -> void:
	print("--- Test D: zone envs load, bands present, tier-3 darker gradient ---")
	for zone in ["ash_reaches", "root_fen"]:
		var env = load("res://scenes/world/%s_env.tscn" % zone).instantiate()
		env.name = "ZoneEnv" + zone.to_upper()
		_tree.root.add_child(env)
		await _get_tree().process_frame
		await _get_tree().process_frame
		for band in ["FringeN", "FringeS", "FringeE", "FringeW", "Mid", "Deep", "BreachScar"]:
			assert_true(env.get_node_or_null(band) != null, "%s env has %s band" % [zone, band])
		env.queue_free()
		await _get_tree().process_frame
	# The tier-3 Ash Reaches deep band is darker than the Hollow Wilds' deep
	# band (same kit asset, per-instance band factor 0.5 vs 0.62).
	var wilds_env = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	_tree.root.add_child(wilds_env)
	var reaches_env = load("res://scenes/world/ash_reaches_env.tscn").instantiate()
	_tree.root.add_child(reaches_env)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var wilds_deep: Color = _sample_band_albedo(wilds_env, "Deep", "rock_shale_cluster_a")
	var reaches_deep: Color = _sample_band_albedo(reaches_env, "Deep", "rock_shale_cluster_a")
	assert_true(wilds_deep != Color.BLACK and reaches_deep != Color.BLACK,
		"deep band materials sampled for both zones")
	if wilds_deep != Color.BLACK and reaches_deep != Color.BLACK:
		assert_true(reaches_deep.get_luminance() < wilds_deep.get_luminance(),
			"ash_reaches deep band darker than hollow_wilds (%.3f < %.3f)" %
			[reaches_deep.get_luminance(), wilds_deep.get_luminance()])
	wilds_env.queue_free()
	reaches_env.queue_free()
	await _get_tree().process_frame
	print("PASS")


## Albedo of the first mesh under a band whose mesh resource_path contains
## `substr` (fallback: first mesh). Same kit asset across zones -> the band
## factor is what differs. Mirrors test_hollow_wilds._sample_band_albedo.
static func _sample_band_albedo(env: Node, band: String, substr: String = "") -> Color:
	var group := env.get_node_or_null(band)
	if group == null:
		return Color.BLACK
	var fallback: Color = Color.BLACK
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
				if fallback == Color.BLACK:
					fallback = (mat as BaseMaterial3D).albedo_color
				continue
			return (mat as BaseMaterial3D).albedo_color
	return fallback


# -----------------------------------------------------------------------------
# E. Gates
# -----------------------------------------------------------------------------

func test_gate_wiring() -> void:
	print("--- Test E: ScarGate/FenGate in the wilds + per-zone return gates ---")
	var wilds = load("res://scenes/world/hollow_wilds.tscn").instantiate()
	_tree.root.add_child(wilds)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var gates = wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Gates")
	assert_true(gates != null, "wilds Gates node present")
	if gates != null:
		var scar = gates.get_node_or_null("ScarGate")
		assert_true(scar != null, "ScarGate present in the wilds")
		if scar != null:
			assert_equals(str(scar.get("target_region")), "ash_reaches", "ScarGate -> ash_reaches")
			assert_equals(scar.get("spawn_point"), Vector3(0, 0, 48), "ScarGate lands in the reaches' south fringe")
		var fen = gates.get_node_or_null("FenGate")
		assert_true(fen != null, "FenGate present in the wilds")
		if fen != null:
			assert_equals(str(fen.get("target_region")), "root_fen", "FenGate -> root_fen")
			assert_equals(fen.get("spawn_point"), Vector3(48, 0, 0), "FenGate lands in the fen's east fringe")
	wilds.queue_free()
	await _get_tree().process_frame
	# Each zone has its return gate back to the wilds at the matching spot.
	var expected := {
		"ash_reaches": {"gate": "WildsGateS", "spawn": Vector3(0, 0, -1.5)},
		"root_fen": {"gate": "WildsGateE", "spawn": Vector3(-55.5, 0, -8)},
	}
	for zone in expected.keys():
		var inst = load("res://scenes/world/%s.tscn" % zone).instantiate()
		_tree.root.add_child(inst)
		await _get_tree().process_frame
		await _get_tree().process_frame
		var zgates = inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Gates")
		assert_true(zgates != null, "%s has Gates" % zone)
		if zgates != null:
			var ret = zgates.get_node_or_null(expected[zone]["gate"])
			assert_true(ret != null, "%s has %s" % [zone, expected[zone]["gate"]])
			if ret != null:
				assert_equals(str(ret.get("target_region")), "hollow_wilds", "%s return gate -> hollow_wilds" % zone)
				assert_equals(ret.get("spawn_point"), expected[zone]["spawn"],
					"%s return gate lands back at its wilds spot" % zone)
		inst.queue_free()
		await _get_tree().process_frame
	print("PASS")


# -----------------------------------------------------------------------------
# F. Spawn override
# -----------------------------------------------------------------------------

func test_spawn_override_flow() -> void:
	print("--- Test F: wilds_zone consumes the pending spawn override ---")
	var gm = _get_gm()
	assert_true(gm != null and gm.has_method("consume_world_spawn_override"),
		"GameManager has the spawn override API")
	gm.world_spawn_override = Vector3(5, 0, -9)
	var inst = load("res://scenes/world/ash_reaches.tscn").instantiate()
	_tree.root.add_child(inst)
	await _get_tree().process_frame
	await _get_tree().process_frame
	var prot = inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	assert_true(prot != null, "ash_reaches protagonist present")
	if prot != null:
		assert_true(prot.global_position.is_equal_approx(Vector3(5, 0, -9)),
			"protagonist placed at the gate's spawn override (got %s)" % str(prot.global_position))
	assert_equals(gm.world_spawn_override, Vector3.ZERO, "override consumed (cleared)")
	inst.queue_free()
	await _get_tree().process_frame
	# No override -> the scene default (the zone's entry fringe).
	gm.world_spawn_override = Vector3.ZERO
	inst = load("res://scenes/world/ash_reaches.tscn").instantiate()
	_tree.root.add_child(inst)
	await _get_tree().process_frame
	await _get_tree().process_frame
	prot = inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	if prot != null:
		assert_true(prot.global_position.is_equal_approx(Vector3(0, 0, 48)),
			"no override -> ash_reaches default south-fringe spawn (got %s)" % str(prot.global_position))
	inst.queue_free()
	await _get_tree().process_frame
	print("PASS")


# -----------------------------------------------------------------------------
# G. Roamers
# -----------------------------------------------------------------------------

## Instances a roamer under the GameManager autoload node (the tree root that
## survives --script runs) with a dummy protagonist beside it.
static func _spawn_roamer_test_rig(feral_path: String, protagonist_pos: Vector3) -> Array:
	var gm = _get_gm()
	var roamer: FeralRoamer = FeralRoamerScript.new()
	roamer.name = "ZoneTestRoamer"
	roamer.feral_data = load(feral_path) as FeralData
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
	print("--- Test G1: zone roamers patrol toward their next waypoint ---")
	var rig := _spawn_roamer_test_rig("res://data/ferals/feral_stonewarren_crawler.tres", Vector3(100, 0, 100))
	var roamer: CharacterBody3D = rig[0]
	var start := roamer.global_position
	for i in 30:
		await _get_tree().physics_frame
	var moved: float = roamer.global_position.x - start.x
	assert_true(moved > 0.5, "zone roamer patrolled toward +x waypoint (moved %.2f)" % moved)
	roamer.queue_free()
	# Scene placements: >=8 roamers per zone.
	for zone in ["ash_reaches", "root_fen"]:
		var inst = load("res://scenes/world/%s.tscn" % zone).instantiate()
		_tree.root.add_child(inst)
		await _get_tree().process_frame
		var roamers = inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
		var roamer_count := -1
		if roamers != null:
			roamer_count = roamers.get_child_count()
		assert_true(roamers != null and roamer_count >= 8,
			"%s has >=8 roamer placements (got %d)" % [zone, roamer_count])
		inst.queue_free()
		await _get_tree().process_frame
	print("PASS")


func test_roamer_combat_handoff() -> void:
	print("--- Test G2: zone roamer contact launches the delve combat handoff (tier-3 band) ---")
	var rig := _spawn_roamer_test_rig("res://data/ferals/feral_stonewarren_crawler.tres", Vector3(1.2, 0, 0))
	var roamer: CharacterBody3D = rig[0]
	for i in 40:
		await _get_tree().physics_frame
		if bool(roamer.get("_spawned_combat")):
			break
	assert_true(bool(roamer.get("_spawned_combat")), "zone roamer launched a combat encounter on contact")
	var gm = _get_gm()
	if gm != null and gm.team.size() > 0:
		var lv: int = gm.resolve_enemy_level(gm.team, "ash_reaches")
		assert_true(lv >= 1 and lv <= 500, "tier-3 resolved enemy level within band (%d)" % lv)
	roamer.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# H. Waypoint clearance
# -----------------------------------------------------------------------------

func test_waypoint_clearance() -> void:
	print("--- Test H: every zone roamer patrol point clears every obstacle AABB ---")
	for zone in ["ash_reaches", "root_fen"]:
		var inst = load("res://scenes/world/%s.tscn" % zone).instantiate()
		_tree.root.add_child(inst)
		await _get_tree().process_frame
		await _get_tree().process_frame
		var stage = inst.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
		var env: Node = null
		var roamers: Node = null
		if stage != null:
			env = stage.get_node_or_null("HollowWildsEnv")
			roamers = stage.get_node_or_null("Roamers")
		assert_true(env != null, "%s embeds its env" % zone)
		assert_true(roamers != null, "%s has Roamers" % zone)
		if env == null or roamers == null:
			inst.queue_free()
			continue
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
		assert_true(boxes.size() >= 8, "%s collected >=8 obstacle boxes (got %d)" % [zone, boxes.size()])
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
						push_error("WAYPOINT INSIDE OBSTACLE (%s): %s at %s vs box at %s" % [zone, r.name, str(p), str(c)])
		assert_true(checked >= 40, "%s checked all roamer waypoints (%d)" % [zone, checked])
		assert_equals(blocked, 0, "%s: no patrol point inside an obstacle AABB (%d blocked)" % [zone, blocked])
		inst.queue_free()
		await _get_tree().process_frame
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


# ---------------------------------------------------------------------------
# E. Pass 1 environment: silhouettes + flowing water in every zone
# ---------------------------------------------------------------------------

func test_pass1_environment() -> void:
	print("--- Test E: every zone gets mountain silhouettes + flowing water ---")
	for zone in ["hollow_wilds", "ash_reaches", "root_fen"]:
		var env = load("res://scenes/world/%s_env.tscn" % zone).instantiate()
		_tree.root.add_child(env)
		await _get_tree().process_frame
		# Mountain silhouettes: >=3 per fringe, visual-only, scaled up.
		var total := 0
		for band in ["FringeN", "FringeS", "FringeE", "FringeW"]:
			var g: Node = env.get_node_or_null(band)
			if g == null:
				continue
			var count := 0
			for c in g.get_children():
				if str(c.name).begins_with("Sil"):
					count += 1
					var mesh := c.get_node_or_null("Mesh") as Node3D
					if mesh != null:
						assert_true(mesh.scale.x > 2.0, "%s/%s silhouette scaled up" % [zone, c.name])
			total += count
			assert_true(count >= 3, "%s/%s has >=3 silhouettes (got %d)" % [zone, band, count])
		assert_true(total >= 12, "%s has >=12 silhouettes (got %d)" % [zone, total])
		# Water: every water mesh carries water_flow.gd and animates.
		var water_seen := 0
		for mi_node in env.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_node as MeshInstance3D
			if mi.get_script() == null:
				continue
			var scr: Script = mi.get_script() as Script
			if scr != null and scr.resource_path.get_file() == "water_flow.gd":
				water_seen += 1
				assert_true(float(mi.get("flow_speed")) > 0.0, "%s water has a flow speed" % mi.name)
		assert_true(water_seen >= 2, "%s has >=2 animated water bodies (got %d)" % [zone, water_seen])
		env.queue_free()
		await _get_tree().process_frame
	print("PASS")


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
