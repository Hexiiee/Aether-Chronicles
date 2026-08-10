extends SceneTree

## =============================================================================
## WALL-DELVE CLIMB — vertical traversal integration tests
##
## Proves the shale-cliff ledges and root-wall grip-knots in the Stonewarren kit
## are REAL traversal features, not decoration:
##   A. The hub env registers one ClimbZone per cliff / root wall, and each
##      zone carries the kit geometry's actual handhold heights.
##   B. An input-driven climb (delve + W into a face) attaches, pauses at every
##      ledge at its real height, pulls over the top and stands on the landing.
##   C. SPACE drops off mid-climb.
##
## Style B (extends SceneTree, run via --script) like test_moplet_feet_slot.gd.
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree

const ClimbZoneScript := preload("res://scripts/world/climb_zone.gd")
const ENV_SCENE := "res://scenes/world/stonewarren_env.tscn"
const CLIFF_GRIPS: Array[float] = [1.9, 3.7, 5.5, 7.3]
const WALL_GRIPS: Array[float] = [1.6, 3.0, 4.4, 5.8]

## Outer wall-clock backstop for any climb wait, in milliseconds. The waits below
## are budgeted in PHYSICS TICKS (fixed simulated delta), which is the part that
## makes them deterministic; this deadline exists only so a genuinely wedged
## climb fails in seconds instead of hanging the CI runner forever.
const CLIMB_DEADLINE_MS := 45000

var _ran := false


func _init() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	_tree = self
	await process_frame
	await run_all_tests()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)


# -----------------------------------------------------------------------------
# Deterministic climb waiting
#
# The climb advances inside _physics_climb(), i.e. once per PHYSICS tick with a
# fixed delta of 1/physics_ticks_per_second. Waiting on `process_frame` is
# therefore meaningless as a budget: headless spins idle process frames far
# faster than physics ticks, so a "1200 frame" budget buys an unknown and
# machine-dependent amount of climbing (on CI it bought 6.2 s of the 8.4 s the
# climb needs, and the suite failed at 92/3 while the climb itself was correct).
#
# Instead: wait on `physics_frame`, and derive the tick budget from the hero's
# own tuning and the zone's real geometry, so the budget is exact simulated
# time rather than a magic number. A wall-clock deadline sits outside it purely
# as a hang guard.
# -----------------------------------------------------------------------------

## Physics ticks needed to climb from `from_y` to `to_y` at the hero's own
## climb_speed, including one grip_pause per handhold in between, x2 margin.
static func _climb_tick_budget(hero: Node, zone: Node, from_y: float, to_y: float) -> int:
	var speed: float = maxf(float(hero.get("climb_speed")), 0.001)
	var pause: float = float(hero.get("grip_pause"))
	var holds := 0
	for gy in (zone.grips as Array):
		if float(gy) > from_y and float(gy) <= to_y:
			holds += 1
	var secs: float = maxf(to_y - from_y, 0.0) / speed + float(holds) * pause
	var ticks := int(ceil(secs * float(Engine.physics_ticks_per_second)))
	# x2 headroom absorbs the latch-on frames and per-grip snap rounding; the
	# loop always breaks early on success, so headroom costs nothing when green.
	return ticks * 2 + 120


## Pump physics ticks until `cond` holds or the budget/deadline runs out.
## Returns true if `cond` was satisfied. Prints why it gave up when it wasn't.
static func _await_physics_until(tree: SceneTree, cond: Callable, budget_ticks: int, what: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + CLIMB_DEADLINE_MS
	var ticks := 0
	while ticks < budget_ticks:
		if bool(cond.call()):
			return true
		await tree.physics_frame
		ticks += 1
		if Time.get_ticks_msec() > deadline:
			printerr("  TIMEOUT (wall clock, %d ms) waiting for %s after %d physics ticks"
				% [CLIMB_DEADLINE_MS, what, ticks])
			return false
	if bool(cond.call()):
		return true
	printerr("  TIMEOUT (budget %d physics ticks = %.1f s simulated) waiting for %s"
		% [budget_ticks, float(budget_ticks) / float(Engine.physics_ticks_per_second), what])
	return false


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	assert_true(_get_tree() != null and _get_tree().root != null,
		"Live SceneTree present for Wall-Delve tests")
	print("=== WALL-DELVE CLIMB (vertical traversal) ===")

	test_hub_env_climb_zones()
	print()
	await test_climb_end_to_end()
	print()
	await test_climb_abort_drop()
	print()


# -----------------------------------------------------------------------------
# A. The placed cliffs / root walls are wired as climbable, not decorative
# -----------------------------------------------------------------------------

static func test_hub_env_climb_zones() -> void:
	print("--- Test 1: Hub env registers 10 climb zones at the kit's real handhold heights ---")
	var env: Node = load(ENV_SCENE).instantiate()
	var tree := _get_tree()
	tree.root.add_child(env)
	var zones: Array = []
	for n in tree.get_nodes_in_group("climbable"):
		zones.append(n)
	assert_true(zones.size() == 10, "env registers 10 climb zones (6 cliffs + 4 root walls), found %d" % zones.size())

	var cliffs := 0
	var walls := 0
	for n in zones:
		var z = n as ClimbZoneScript
		assert_true(z != null, "climbable node carries the ClimbZone script")
		if z == null:
			continue
		var grips: Array = z.grips
		var is_cliff: bool = grips.size() == CLIFF_GRIPS.size() and abs(grips[0] - CLIFF_GRIPS[0]) < 0.01
		if is_cliff:
			cliffs += 1
			for i in CLIFF_GRIPS.size():
				assert_true(abs(grips[i] - CLIFF_GRIPS[i]) < 0.01,
					"cliff grip %d == %.1f m (found %.1f)" % [i, CLIFF_GRIPS[i], grips[i]])
		else:
			walls += 1
			for i in WALL_GRIPS.size():
				assert_true(abs(grips[i] - WALL_GRIPS[i]) < 0.01,
					"root-wall grip %d == %.1f m (found %.1f)" % [i, WALL_GRIPS[i], grips[i]])
		# Reachability at the protagonist's real scale: the first hold is within
		# a small stretch of the ground (the 1.1 m Moplet latches on from the base).
		assert_true(float(grips[0]) >= 1.0 and float(grips[0]) <= 2.5,
			"first hold %.1f m is reachable from the ground" % grips[0])
		assert_true(float(z.top_y) > float(grips[grips.size() - 1]) + 0.5,
			"climb top (%.1f) sits above the last hold (%.1f)" % [z.top_y, grips[grips.size() - 1]])
		assert_true(abs(float(z.landing.y) - float(z.top_y)) < 0.15,
			"landing y (%.2f) matches the climb top (%.2f)" % [z.landing.y, z.top_y])
	assert_true(cliffs == 6, "6 shale-cliff zones (found %d)" % cliffs)
	assert_true(walls == 4, "4 root-wall zones (found %d)" % walls)
	env.queue_free()


# -----------------------------------------------------------------------------
# B. Real input-driven climb end to end
# -----------------------------------------------------------------------------

static func _build_climb_rig(pos: Vector3, zone_grab: Vector3) -> Dictionary:
	# floor + ClimbZone + protagonist, all under the tree root
	var tree := _get_tree()
	var floor := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6, 0.4, 6)
	cs.shape = bs
	floor.add_child(cs)
	floor.position = Vector3(0, -0.2, 0)
	tree.root.add_child(floor)

	var zone: Node = ClimbZoneScript.new()
	zone.grab = zone_grab
	zone.top_y = 8.97
	zone.grips = CLIFF_GRIPS
	zone.landing = Vector3(0, 8.97, -1.0)
	tree.root.add_child(zone)

	var hero: CharacterBody3D = (load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene).instantiate() as CharacterBody3D
	tree.root.add_child(hero)
	hero.global_position = pos
	return {"hero": hero, "zone": zone, "floor": floor}


static func test_climb_end_to_end() -> void:
	print("--- Test 2: Delve + walk into the face -> climb all 4 ledges -> pull over the top ---")
	var tree := _get_tree()
	var rig := _build_climb_rig(Vector3(0, 0.2, 0), Vector3(0, 0, -1.0))
	var hero: CharacterBody3D = rig["hero"]
	var zone: Node = rig["zone"]
	await tree.physics_frame
	await tree.physics_frame

	# Surface: walking into the wall does NOT latch (no attach without delve).
	# Waited in PHYSICS frames: the latch check lives in _physics_process, so a
	# process-frame wait could "pass" simply because no physics tick ever ran.
	Input.action_press("char_forward")
	await tree.physics_frame
	await tree.physics_frame
	assert_true(hero.get("is_climbing") == false, "surface walking does not latch onto a climb face")
	Input.action_release("char_forward")

	# Delve + walk into the wall.
	hero.call("toggle_delve")
	var grips_hit: Array = []
	var started := [false]
	var finished := [false]
	hero.connect("grip_reached", func(_i, y): grips_hit.append(y))
	hero.connect("climb_started", func(_z): started[0] = true)
	hero.connect("climb_finished", func(_z): finished[0] = true)

	Input.action_press("char_forward")
	var budget := _climb_tick_budget(hero, zone, hero.global_position.y, float(zone.top_y))
	var reached_top: bool = await _await_physics_until(
		tree, func(): return finished[0], budget, "the climb to top out")
	Input.action_release("char_forward")
	if not reached_top:
		printerr("  climb stalled at y=%.2f of %.2f with %d/%d grips used"
			% [hero.global_position.y, float(zone.top_y), grips_hit.size(), CLIFF_GRIPS.size()])

	assert_true(started[0], "climb_started fired (latched onto the face)")
	assert_true(hero.get("is_climbing") == false, "climb ended")
	assert_true(finished[0], "climb_finished fired — reached the top")
	assert_true(grips_hit.size() == 4, "all 4 ledges used as holds (used %d)" % grips_hit.size())
	var ordered := true
	for i in CLIFF_GRIPS.size():
		if i >= grips_hit.size() or abs(float(grips_hit[i]) - CLIFF_GRIPS[i]) > 0.02:
			ordered = false
	assert_true(ordered, "ledges hit in order at their real heights: %s" % str(grips_hit))
	var pos: Vector3 = hero.global_position
	assert_true(pos.distance_to(Vector3(0, 8.97, -1.0)) < 0.3,
		"dismounted onto the top landing (%s)" % str(pos))
	assert_true(hero.get("is_delving") == false, "stood up on top (delve stance exited)")

	hero.queue_free()
	zone.queue_free()
	rig["floor"].queue_free()


# -----------------------------------------------------------------------------
# C. Abort mid-climb
# -----------------------------------------------------------------------------

static func test_climb_abort_drop() -> void:
	print("--- Test 3: SPACE drops off mid-climb ---")
	var tree := _get_tree()
	var rig := _build_climb_rig(Vector3(0, 0.2, 0), Vector3(0, 0, -1.0))
	var hero: CharacterBody3D = rig["hero"]
	var zone: Node = rig["zone"]
	await tree.physics_frame
	await tree.physics_frame
	hero.call("toggle_delve")
	var started := [false]
	var aborted := [false]
	hero.connect("climb_started", func(_z): started[0] = true)
	hero.connect("climb_aborted", func(): aborted[0] = true)
	Input.action_press("char_forward")
	# Climb just past the first ledge (1.9 m) before dropping off. Same
	# physics-tick budgeting as Test 2 — no magic frame count.
	const DROP_AT_Y := 1.7
	var budget := _climb_tick_budget(hero, zone, hero.global_position.y, DROP_AT_Y)
	var got_high_enough: bool = await _await_physics_until(
		tree,
		func(): return started[0] and float(hero.global_position.y) >= DROP_AT_Y,
		budget,
		"the climber to reach %.1f m" % DROP_AT_Y)
	assert_true(got_high_enough, "climbed to %.1f m before the drop (at %.2f m)"
		% [DROP_AT_Y, hero.global_position.y])
	Input.action_press("char_delve")   # SPACE
	# The abort runs inside _physics_climb, so wait PHYSICS frames (process
	# frames can pass without a physics tick on high-refresh displays).
	await tree.physics_frame
	await tree.physics_frame
	assert_true(started[0], "climb started before the drop")
	assert_true(aborted[0], "climb_aborted fired on SPACE")
	assert_true(hero.get("is_climbing") == false, "dropped off the wall (is_climbing false)")
	Input.action_release("char_delve")
	Input.action_release("char_forward")
	hero.queue_free()
	zone.queue_free()
	rig["floor"].queue_free()
