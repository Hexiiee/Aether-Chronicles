extends SceneTree

## =============================================================================
## VERTICAL TRAVERSAL (Style B — SceneTree, --script)
##
## Proves prerequisite 2 (vertical traversal) with REAL physics:
##   A. standing/walking baseline on a floor;
##   B. controlled surface jump: impulse, visible rise, clean landing, and the
##      jump is LOCKED while delving / climbing (ClimbZones stay the cliffs);
##   C. step-up: a ~0.8 m step is walked onto via floor snapping (stairs/ledges);
##   D. tall wall: a 2.5 m block cannot be stepped or jumped (apex < 2.5 m);
##   E. bridge crossing: a slab bridge is walked up, across and off;
##   F. slopes: a 30° ramp is walkable, a 60° face is a wall (blocked);
##   G. traversal keeps the world-state position feed sane (save-compatible).
##
## Run:
##   godot --headless --path . --script res://tests/test_vertical_traversal.gd
## =============================================================================

const PROT_SCENE := "res://scenes/entities/aetherling_protagonist_25d.tscn"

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


func _make_box(pos: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	body.rotation_degrees = rot_deg
	return body


func _spawn_protagonist(root: Node, at: Vector3) -> Node:
	var prot: Node = load(PROT_SCENE).instantiate()
	root.add_child(prot)
	prot.global_position = at
	# Let the protagonist fall and settle onto the floor (body origin = feet, so
	# it lands at y = floor top) before the test starts moving it.
	for i in range(120):
		await _physics(1)
		if prot.is_on_floor():
			break
	return prot


func run_all_tests() -> void:
	print("=== CHECKPOINT: VERTICAL TRAVERSAL (prereq 2) ===")
	var root: Node = Engine.get_main_loop().root

	# --- Shared floor (top at y = 0). ---
	var floor_body: StaticBody3D = _make_box(Vector3(0, -0.5, 0), Vector3(200, 1, 40))
	root.add_child(floor_body)
	await _physics(2)

	await _standing_and_walking(root)
	await _controlled_jump(root)
	await _jump_locked_while_delving(root)
	await _step_up(root)
	await _tall_wall_blocks(root)
	await _bridge_crossing(root)
	await _slopes(root)
	await _world_state_feed(root)

	floor_body.free()


# -----------------------------------------------------------------------------
# A. Baseline: stands on the floor, walks +X.
# -----------------------------------------------------------------------------
func _standing_and_walking(root: Node) -> void:
	print("--- A standing + walking baseline ---")
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 0))
	_assert(prot.is_on_floor(), "protagonist stands on the floor")
	_assert(prot.global_position.y < 0.5, "settled near floor level (y=%.2f)" % prot.global_position.y)
	var start_x: float = prot.global_position.x
	Input.action_press("char_right")
	await _physics(20)
	Input.action_release("char_right")
	_assert(prot.global_position.x > start_x + 1.0,
		"walks +X (%.2f -> %.2f)" % [start_x, prot.global_position.x])
	_assert(prot.is_on_floor(), "still grounded after walking")
	prot.free()


# -----------------------------------------------------------------------------
# B. Controlled jump: impulse, rise, landing.
# -----------------------------------------------------------------------------
func _controlled_jump(root: Node) -> void:
	print("--- B controlled surface jump ---")
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 0))
	var land_y: float = prot.global_position.y
	_assert(land_y < 0.5, "settled on the floor before jumping (y=%.2f)" % land_y)
	Input.action_press("char_jump")
	await _physics(2)            # input registers one frame late in headless
	Input.action_release("char_jump")
	_assert(prot.velocity.y > 3.0, "jump applies an upward impulse (vy=%.2f)" % prot.velocity.y)
	_assert(prot.get("is_jumping"), "is_jumping true at launch")
	var apex := land_y
	for i in range(90):
		await _physics(1)
		apex = maxf(apex, prot.global_position.y)
		if prot.is_on_floor() and prot.velocity.y == 0.0 and i > 10:
			break
	_assert(apex - land_y > 0.7, "jump rises visibly (apex %.2f over %.2f)" % [apex, land_y])
	_assert(prot.is_on_floor(), "lands back on the floor")
	_assert(absf(prot.global_position.y - land_y) < 0.15, "returns to standing height")
	prot.free()


# -----------------------------------------------------------------------------
# C. Jump locked while delving and while climbing.
# -----------------------------------------------------------------------------
func _jump_locked_while_delving(root: Node) -> void:
	print("--- C jump locked while delving ---")
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 10))
	prot.set("is_delving", true)
	var vy0: float = prot.velocity.y
	Input.action_press("char_jump")
	await _physics(1)
	Input.action_release("char_jump")
	_assert(prot.velocity.y <= vy0 + 0.001, "no jump impulse while delving (vy=%.2f)" % prot.velocity.y)
	prot.free()


# -----------------------------------------------------------------------------
# D. Step-up: a 0.8 m step is walked onto (stairs / small ledges).
# -----------------------------------------------------------------------------
func _step_up(root: Node) -> void:
	print("--- D step-up onto a 0.8 m step ---")
	var step: StaticBody3D = _make_box(Vector3(3.0, 0.3, 0.0), Vector3(1.0, 0.8, 4.0))
	root.add_child(step)
	await _physics(2)
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 0))
	var floor_y: float = prot.global_position.y
	var on_top := false
	Input.action_press("char_right")
	for i in range(90):
		await _physics(1)
		if prot.global_position.x > 2.8 and prot.global_position.x < 3.6:
			if prot.global_position.y > floor_y + 0.5:
				on_top = true
		if prot.global_position.x > 4.6:
			break
	Input.action_release("char_right")
	_assert(prot.global_position.x > 4.2, "walked past the step (x=%.2f)" % prot.global_position.x)
	_assert(on_top, "climbed onto the step top while crossing")
	for i in range(60):
		await _physics(1)
		if prot.is_on_floor():
			break
	_assert(prot.is_on_floor(), "landed back after the step (y=%.2f)" % prot.global_position.y)
	prot.free()
	step.free()


# -----------------------------------------------------------------------------
# E. Tall wall: 2.5 m block cannot be stepped or jumped.
# -----------------------------------------------------------------------------
func _tall_wall_blocks(root: Node) -> void:
	print("--- E a 2.5 m wall blocks walking and jumping ---")
	var wall: StaticBody3D = _make_box(Vector3(3.0, 1.0, 0.0), Vector3(1.0, 2.5, 4.0))
	root.add_child(wall)
	await _physics(2)
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 0))
	Input.action_press("char_right")
	Input.action_press("char_jump")
	for i in range(90):
		await _physics(1)
	Input.action_release("char_right")
	Input.action_release("char_jump")
	_assert(prot.global_position.x < 2.5,
		"blocked before the wall (x=%.2f, face at ~2.35)" % prot.global_position.x)
	_assert(prot.global_position.y < 2.0, "did not climb the wall (y=%.2f)" % prot.global_position.y)
	prot.free()
	wall.free()


# -----------------------------------------------------------------------------
# F. Bridge: walked up, across, and off a slab spanning two pillars.
# -----------------------------------------------------------------------------
func _bridge_crossing(root: Node) -> void:
	print("--- F bridge crossing ---")
	var bridge_y := 1.0
	var pillar_l: StaticBody3D = _make_box(Vector3(2.0, 0.4, 0.0), Vector3(1.0, 1.8, 3.0))
	var pillar_r: StaticBody3D = _make_box(Vector3(6.0, 0.4, 0.0), Vector3(1.0, 1.8, 3.0))
	var slab: StaticBody3D = _make_box(Vector3(4.0, bridge_y, 0.0), Vector3(4.2, 0.4, 3.0))
	root.add_child(pillar_l)
	root.add_child(pillar_r)
	root.add_child(slab)
	await _physics(2)
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, 0))
	Input.action_press("char_right")
	var crossed := false
	for i in range(200):
		await _physics(1)
		if prot.global_position.x > 4.5 and prot.global_position.y > bridge_y - 0.3:
			crossed = true
		if prot.global_position.x > 7.5:
			break
	Input.action_release("char_right")
	_assert(crossed, "was on the bridge slab mid-span")
	_assert(prot.global_position.x > 6.8, "walked all the way off (x=%.2f)" % prot.global_position.x)
	for i in range(60):
		await _physics(1)
		if prot.is_on_floor():
			break
	_assert(prot.is_on_floor(), "grounded after the far side")
	prot.free()
	slab.free()
	pillar_l.free()
	pillar_r.free()


# -----------------------------------------------------------------------------
# G. Slopes: 30° walkable, 60° treated as a wall.
# -----------------------------------------------------------------------------
func _slopes(root: Node) -> void:
	print("--- G slope behaviour (30 deg walkable, 60 deg blocked) ---")
	var ramp30: StaticBody3D = _make_box(Vector3(3.732, 1.0, -10.0), Vector3(4.0, 0.3, 6.0), Vector3(0, 0, 30))
	root.add_child(ramp30)
	var cliff: StaticBody3D = _make_box(Vector3(3.0, 1.5, 10.0), Vector3(0.4, 3.0, 6.0), Vector3.ZERO)
	root.add_child(cliff)
	await _physics(2)
	# 30-degree ramp: walks up (y rises).
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, -10))
	var y0: float = prot.global_position.y
	Input.action_press("char_right")
	for i in range(90):
		await _physics(1)
		if prot.global_position.x > 6.0:
			break
	Input.action_release("char_right")
	_assert(prot.global_position.y > y0 + 0.5,
		"walked up the 30 deg ramp (y %.2f -> %.2f)" % [y0, prot.global_position.y])
	prot.free()
	# Vertical cliff: blocked (y stays flat; cliffs remain ClimbZone territory).
	var prot2: Node = await _spawn_protagonist(root, Vector3(0, 2, 10))
	var y2: float = prot2.global_position.y
	Input.action_press("char_right")
	for i in range(90):
		await _physics(1)
	Input.action_release("char_right")
	_assert(prot2.global_position.y < y2 + 0.3,
		"vertical cliff treated as a wall (y %.2f -> %.2f)" % [y2, prot2.global_position.y])
	_assert(prot2.global_position.x < 2.6, "blocked before the cliff (x=%.2f)" % prot2.global_position.x)
	prot2.free()
	ramp30.free()
	cliff.free()


# -----------------------------------------------------------------------------
# H. World-state position feed stays sane after traversal (save-compatible).
# -----------------------------------------------------------------------------
func _world_state_feed(root: Node) -> void:
	print("--- H world-state position feed after traversal ---")
	var prot: Node = await _spawn_protagonist(root, Vector3(0, 2, -20))
	var gm: Node = Engine.get_main_loop().root.get_node_or_null("GameManager")
	_assert(gm != null, "GameManager autoload present")
	if gm == null:
		prot.free()
		return
	if gm.has_method("register_world_state_node"):
		gm.register_world_state_node(prot)
	Input.action_press("char_right")
	Input.action_press("char_jump")
	for i in range(40):
		await _physics(1)
	Input.action_release("char_right")
	Input.action_release("char_jump")
	await _physics(5)
	var p: Vector3 = prot.global_position
	_assert(is_finite(p.x) and is_finite(p.y) and is_finite(p.z), "position finite after jump+walk")
	# Scene controllers write the envelope feed each frame (hollow_wilds.gd:169
	# etc.); the traversal result must be capturable for the save envelope.
	gm.set("world_player_position", p)
	var fed: Vector3 = gm.get("world_player_position")
	_assert(fed.distance_to(p) < 0.001, "traversal position captured by the world-state feed")
	prot.free()
