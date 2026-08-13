extends SceneTree

## =============================================================================
## UNEVEN-GROUND ENEMY NAVIGATION (Style B — SceneTree, --script)
##
## Proves Aetherfall prerequisite 5 with the terrain foundation demo:
##   A. flat patrol is UNCHANGED: a roamer on the base ground loops its
##      waypoints at y ~ 0 (no sinking, no lifting) — the existing flat wilds
##      behaviour stays intact;
##   B. ramp strip: a roamer patrolling an authored waypoint STRIP climbs the
##      45 deg ramp (gravity + move_and_slide ground-following) and stands on
##      the elevated plateau (y = 4), with its patrol index advancing through
##      the strip;
##   C. stair strip: a second roamer climbs the 4 x 1.0 m stair flight via the
##      shared step-up lift (StepUpUtil, same cast-based logic as the Aetherling)
##      and reaches the plateau top;
##   D. no clipping/flying: both roamers finish grounded on the plateau — the
##      only way to the top is walking the terrain, so reaching y ~ 4 while
##      ending is_on_floor() proves they followed the ground rather than
##      drifting at constant height or teleporting.
##
## Strategy: Option A — authored waypoint strips + gravity + shared step-up.
## Region-per-scene + AI-generated scenes make authored chains predictable and
## generator-friendly; no NavigationServer state, no baking, flat scenes
## untouched. FeralData/EnemyLevelScaler/combat handoff are NOT touched.
##
## Run:
##   godot --headless --path . --script res://tests/test_roamer_uneven_terrain.gd
## =============================================================================

const DEMO_SCENE := "res://scenes/world/terrain_foundation_demo.tscn"

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _init() -> void:
	call_deferred("_run_async")


func _run_async() -> void:
	await run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _physics(n: int) -> void:
	for i in range(n):
		await physics_frame


func run_all_tests() -> void:
	print("=== CHECKPOINT: UNEVEN-GROUND ENEMY NAVIGATION (prereq 5) ===\n")
	var root: Node = Engine.get_main_loop().root
	var scene: Node = load(DEMO_SCENE).instantiate()
	root.add_child(scene)
	await _physics(2)

	# --- roamer A: ramp strip up to the plateau (y 0 -> 4) -------------------
	var ramper := _spawn_roamer(root, Vector3(0, 0, -4)) as FeralRoamer
	var ramp_strip: Array[Vector3] = [
		Vector3(0, 0, -4), Vector3(3, 0, -4), Vector3(6, 0, -4),
		Vector3(8, 4, -4), Vector3(12, 4, -4),
	]
	ramper.patrol_points = ramp_strip
	ramper.waypoint_pause = 0.05

	# --- roamer B: stair strip beside the ramp (4 x 1.0 m risers) ------------
	var stepper := _spawn_roamer(root, Vector3(3.2, 0, -8)) as FeralRoamer
	var stair_strip: Array[Vector3] = [
		Vector3(3.2, 0, -8), Vector3(4.3, 1, -8), Vector3(4.9, 2, -8),
		Vector3(5.5, 3, -8), Vector3(6.1, 4, -8), Vector3(8, 4, -8),
	]
	stepper.patrol_points = stair_strip
	stepper.waypoint_pause = 0.05

	# --- roamer C: flat-loop regression on the base ground -------------------
	var floater := _spawn_roamer(root, Vector3(0, 0, 10)) as FeralRoamer
	var flat_loop: Array[Vector3] = [
		Vector3(0, 0, 10), Vector3(3, 0, 10), Vector3(3, 0, 13),
		Vector3(0, 0, 13),
	]
	floater.patrol_points = flat_loop
	floater.waypoint_pause = 0.05

	# --- run all three in parallel -------------------------------------------
	# Each climb roamer is STOPPED the moment it reaches the plateau (its patrol
	# strip loops, and a looping roamer would turn around and descend mid-test).
	var c_min_y := 999.0
	var c_max_y := -999.0
	var ramper_done := false
	var stepper_done := false
	for i in range(1200):
		await _physics(1)
		var ry: float = floater.global_position.y
		c_min_y = minf(c_min_y, ry)
		c_max_y = maxf(c_max_y, ry)
		if not ramper_done and ramper.global_position.x > 10.0 and ramper.global_position.y > 3.5:
			ramper_done = true
			ramper.patrol_points = []
		if not stepper_done and stepper.global_position.x > 7.5 and stepper.global_position.y > 3.5:
			stepper_done = true
			stepper.patrol_points = []
		if ramper_done and stepper_done and i > 300:
			break

	# Let floor contact re-establish after the last step-up lift.
	await _physics(30)

	_assert(c_min_y > -0.05,
		"C flat patrol never sinks through the ground (min y=%.3f)" % c_min_y)
	_assert(c_max_y < 0.15,
		"C flat patrol never lifts off the ground (max y=%.3f)" % c_max_y)
	_assert(floater.is_on_floor(), "C flat roamer stays grounded")

	_assert(ramper_done,
		"B ramp strip: roamer climbed the ramp onto the plateau (x=%.2f y=%.2f)"
		% [ramper.global_position.x, ramper.global_position.y])
	_assert(ramper.is_on_floor(), "B ramp roamer grounded on the plateau")
	_assert(int(ramper.get("_patrol_index")) >= 2,
		"B ramp roamer advanced through the waypoint strip (idx=%d)"
		% int(ramper.get("_patrol_index")))

	_assert(stepper_done,
		"C stair strip: roamer climbed the 4 x 1.0 m flight (x=%.2f y=%.2f)"
		% [stepper.global_position.x, stepper.global_position.y])
	_assert(stepper.is_on_floor(), "C stair roamer grounded on the plateau")
	_assert(int(stepper.get("_patrol_index")) >= 2,
		"C stair roamer advanced through the waypoint strip (idx=%d)"
		% int(stepper.get("_patrol_index")))

	scene.free()


func _spawn_roamer(root: Node, pos: Vector3) -> Node:
	# Roamers are plain FeralRoamer script nodes (no .tscn) — same as the wilds
	# scenes emit.
	var roamer: Node = FeralRoamer.new()
	root.add_child(roamer)
	roamer.global_position = pos
	return roamer
