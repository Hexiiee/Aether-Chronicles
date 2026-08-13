extends SceneTree

## =============================================================================
## TERRAIN FOUNDATION (Style B — SceneTree, --script)
##
## Proves Aetherfall prerequisite 3 (terrain strategy = Option A: modular
## sculpted terrain meshes) with the generated test bed:
##   A. every foundation piece (slab / ramp / step / valley wall / path) is a
##      StaticBody3D WITH a real CollisionShape3D;
##   B. the ramp is walkable: a protagonist walks from the base up the 45 deg
##      ramp onto the elevated plateau (top at y = 4) and stands on it;
##   C. the valley wall blocks the far edge (character cannot walk through);
##   D. mountain silhouettes are VISUAL-ONLY (no collision) — the backdrop layer;
##   E. the stair flight beside the ramp climbs 4 x 1.0 m risers.
##
## Run:
##   godot --headless --path . --script res://tests/test_terrain_foundation.gd
## =============================================================================

const DEMO_SCENE := "res://scenes/world/terrain_foundation_demo.tscn"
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


func run_all_tests() -> void:
	print("=== CHECKPOINT: TERRAIN FOUNDATION (prereq 3) ===")
	var root: Node = Engine.get_main_loop().root
	var scene: Node = load(DEMO_SCENE).instantiate()
	root.add_child(scene)
	await _physics(2)

	var stage: Node = scene.get_node_or_null("World3DStage")
	_assert(stage != null, "stage node present")

	await _pieces_have_collision(stage)
	await _ramp_to_plateau(root, stage)
	await _valley_wall_blocks(root, stage)
	await _silhouettes_visual_only(stage)
	await _stair_flight(stage)

	scene.free()


# -----------------------------------------------------------------------------
# A. Every solid piece carries real collision.
# -----------------------------------------------------------------------------
func _pieces_have_collision(stage: Node) -> void:
	print("--- A solid pieces carry collision ---")
	var names := [
		"BaseGround", "Plateau", "RampUp", "ValleyWall", "PathStrip",
		"Step1", "Step2", "Step3", "Step4",
	]
	for n in names:
		var piece: Node = stage.get_node_or_null(n)
		_assert(piece != null, "%s present" % n)
		if piece == null:
			continue
		_assert(piece is StaticBody3D, "%s is a StaticBody3D" % n)
		var has_shape := false
		for child in piece.get_children():
			if child is CollisionShape3D:
				has_shape = true
				_assert(child.shape != null, "%s collision has a shape" % n)
		_assert(has_shape, "%s has a collision shape" % n)


# -----------------------------------------------------------------------------
# B. The ramp is walkable onto the elevated plateau.
# -----------------------------------------------------------------------------
func _ramp_to_plateau(root: Node, stage: Node) -> void:
	print("--- B walk the ramp onto the elevated plateau ---")
	var prot: Node = load(PROT_SCENE).instantiate()
	root.add_child(prot)
	prot.global_position = Vector3(0, 2, -4)
	for i in range(120):
		await _physics(1)
		if prot.is_on_floor():
			break
	var base_y: float = prot.global_position.y
	_assert(base_y < 0.5, "settled on the base (y=%.2f)" % base_y)
	Input.action_press("char_right")
	var reached := false
	for i in range(240):
		await _physics(1)
		if prot.global_position.x > 7.5 and prot.global_position.y > 3.5:
			reached = true
			break
	Input.action_release("char_right")
	_assert(reached, "walked up the ramp onto the plateau (x=%.2f y=%.2f)"
		% [prot.global_position.x, prot.global_position.y])
	_assert(prot.is_on_floor(), "standing on the plateau")
	prot.free()


# -----------------------------------------------------------------------------
# C. The valley wall blocks the far edge.
# -----------------------------------------------------------------------------
func _valley_wall_blocks(root: Node, stage: Node) -> void:
	print("--- C valley wall blocks the far edge ---")
	var prot: Node = load(PROT_SCENE).instantiate()
	root.add_child(prot)
	prot.global_position = Vector3(0, 2, 11)
	for i in range(120):
		await _physics(1)
		if prot.is_on_floor():
			break
	Input.action_press("char_back")  # +Z travel (W maps to -Z in this game)
	for i in range(120):
		await _physics(1)
	Input.action_release("char_back")
	_assert(prot.global_position.z < 13.9,
		"wall blocks forward travel (z=%.2f, wall face at ~14)" % prot.global_position.z)
	_assert(prot.global_position.z > 10.5,
		"character actually walked into the wall (z=%.2f, not stuck at spawn)" % prot.global_position.z)
	prot.free()


# -----------------------------------------------------------------------------
# D. Mountain silhouettes are visual-only (no collision).
# -----------------------------------------------------------------------------
func _silhouettes_visual_only(stage: Node) -> void:
	print("--- D mountain silhouettes are visual-only ---")
	for n in ["MountBackA", "MountBackB"]:
		var sil: Node = stage.get_node_or_null(n)
		_assert(sil != null, "%s present" % n)
		if sil == null:
			continue
		var has_collision := false
		for child in sil.get_children():
			if child is CollisionShape3D or child is StaticBody3D:
				has_collision = true
		_assert(not has_collision, "%s carries no collision (backdrop layer)" % n)
		_assert(sil.global_position.z > 25.0, "%s sits beyond the valley wall" % n)


# -----------------------------------------------------------------------------
# E. The stair flight climbs four 1.0 m risers.
# -----------------------------------------------------------------------------
func _stair_flight(stage: Node) -> void:
	print("--- E stair flight risers ascend to the plateau height ---")
	var prev_y := -1.0
	for i in range(4):
		var step: Node = stage.get_node_or_null("Step%d" % (i + 1))
		if step == null:
			_assert(false, "Step%d present" % (i + 1))
			continue
		_assert(step.global_position.y > prev_y, "Step%d rises (y=%.2f)" % [i + 1, step.global_position.y])
		prev_y = step.global_position.y
	_assert(prev_y >= 3.0, "stair flight reaches the plateau base (top riser y=%.2f)" % prev_y)
