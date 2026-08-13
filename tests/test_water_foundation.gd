extends SceneTree

## =============================================================================
## WATER FOUNDATION (Style B — SceneTree, --script)
##
## Proves Aetherfall prerequisite 4 (reusable water components) with the
## generated test bed:
##   A. every water component (river ford / pool / waterfall) is a MeshInstance3D
##      driven by the EXISTING WaterFlow script (animated uv1_offset, no
##      shaders) with flow configured;
##   B. the wadeable river carries a real StaticBody3D collision (top flush at
##      the surface) while the visual-only pool carries none;
##   C. the waterfall is a vertical QuadMesh sheet with downward flow and a
##      mist CPUParticles3D at its base;
##   D. the pool uses the kit's pooled-taint tint, distinct from the clear
##      spring tint of the river ford;
##   E. the ford is a REAL crossing point: the protagonist walks from the south
##      bank across the river to the north bank without being blocked, and the
##      waterfall sheet has no collision (a ghost at the cliff face).
##
## Run:
##   godot --headless --path . --script res://tests/test_water_foundation.gd
## =============================================================================

const DEMO_SCENE := "res://scenes/world/water_foundation_demo.tscn"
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
	print("=== CHECKPOINT: WATER FOUNDATION (prereq 4) ===\n")
	var root: Node = Engine.get_main_loop().root
	var scene: Node = load(DEMO_SCENE).instantiate()
	root.add_child(scene)
	await _physics(2)

	var stage: Node = scene.get_node_or_null("World3DStage")
	_assert(stage != null, "stage node present")

	await _components_scripted(stage)
	await _collision_presence(stage)
	await _waterfall_sheet(stage)
	await _tint_differentiation(stage)
	await _ford_is_crossable(root, stage)

	scene.free()


# -----------------------------------------------------------------------------
# A. Every water component is a WaterFlow-scripted MeshInstance3D.
# -----------------------------------------------------------------------------
func _components_scripted(stage: Node) -> void:
	print("--- A water components are WaterFlow-scripted ---")
	for n in ["RiverFord", "BasePool", "Waterfall"]:
		var node: Node = stage.get_node_or_null(n)
		_assert(node != null, "%s present" % n)
		if node == null:
			continue
		_assert(node is MeshInstance3D, "%s is a MeshInstance3D" % n)
		_assert(node.get_script() != null, "%s carries the flow script" % n)
		var flow_speed: float = node.get("flow_speed")
		var flow_dir: Vector3 = node.get("flow_direction")
		_assert(typeof(flow_speed) == TYPE_FLOAT and flow_speed > 0.0,
			"%s has a positive flow speed" % n)
		_assert(typeof(flow_dir) == TYPE_VECTOR3 and flow_dir.length() > 0.0,
			"%s has a flow direction" % n)


# -----------------------------------------------------------------------------
# B. Wadeable river has collision; visual-only pool has none.
# -----------------------------------------------------------------------------
func _collision_presence(stage: Node) -> void:
	print("--- B ford has collision, pool is visual-only ---")
	var ford_col: Node = stage.get_node_or_null("RiverFordCol")
	_assert(ford_col != null, "RiverFordCol static body present")
	if ford_col != null:
		_assert(ford_col is StaticBody3D, "RiverFordCol is a StaticBody3D")
		var has_shape := false
		for child in ford_col.get_children():
			if child is CollisionShape3D and child.shape != null:
				has_shape = true
		_assert(has_shape, "RiverFordCol carries a real shape")
		_assert(ford_col.global_position.y <= 0.0,
			"ford collision sits at/below the surface (y=%.2f)" % ford_col.global_position.y)

	var pool_col := stage.get_node_or_null("BasePoolCol")
	_assert(pool_col == null, "BasePool has no collision body (banked water)")


# -----------------------------------------------------------------------------
# C. Waterfall is a vertical QuadMesh sheet with downward flow + mist.
# -----------------------------------------------------------------------------
func _waterfall_sheet(stage: Node) -> void:
	print("--- C waterfall sheet + mist ---")
	var wf: Node = stage.get_node_or_null("Waterfall")
	if wf == null:
		_assert(false, "Waterfall present")
		return
	var mesh := (wf as MeshInstance3D).mesh
	_assert(mesh is QuadMesh, "waterfall mesh is a QuadMesh (vertical sheet)")
	if mesh is QuadMesh:
		_assert(mesh.size.x > 0.0 and mesh.size.y > 0.0,
			"waterfall has width x height (%.1f x %.1f)" % [mesh.size.x, mesh.size.y])
		_assert(absf(mesh.size.x - 8.0) < 0.01 and absf(mesh.size.y - 6.0) < 0.01,
			"waterfall sized 8 x 6 m")
	var dir: Vector3 = wf.get("flow_direction")
	_assert(dir.y < 0.0, "waterfall flows downward (dir=%s)" % dir)
	_assert(absf(wf.global_position.y - 3.0) < 0.01,
		"waterfall centred 3 m up (base at ground level)")

	var mist := stage.get_node_or_null("WaterfallMist")
	_assert(mist != null, "mist particles present at the base")
	if mist != null:
		_assert(mist is CPUParticles3D, "mist is CPUParticles3D")
		_assert(mist.get("emitting") == true, "mist is emitting")
		_assert(mist.global_position.y < wf.global_position.y,
			"mist sits at the base, below the sheet centre")


# -----------------------------------------------------------------------------
# D. Pool tint differs from the clear ford tint (kit pooled-taint read).
# -----------------------------------------------------------------------------
func _tint_differentiation(stage: Node) -> void:
	print("--- D pool taint vs clear ford tint ---")
	var ford := stage.get_node_or_null("RiverFord") as MeshInstance3D
	var pool := stage.get_node_or_null("BasePool") as MeshInstance3D
	if ford == null or pool == null:
		_assert(false, "ford + pool present for tint check")
		return
	var m1 := ford.get_active_material(0) as StandardMaterial3D
	var m2 := pool.get_active_material(0) as StandardMaterial3D
	_assert(m1 != null and m2 != null, "both water materials reachable")
	if m1 == null or m2 == null:
		return
	_assert(not m1.albedo_color.is_equal_approx(m2.albedo_color),
		"pool albedo (%s) differs from ford albedo (%s)"
		% [m2.albedo_color, m1.albedo_color])
	_assert(m2.albedo_color.r < m1.albedo_color.r and m2.albedo_color.b < m1.albedo_color.b,
		"pool reads darker/muddier than the clear spring")


# -----------------------------------------------------------------------------
# E. The ford is a real crossing point; the waterfall is a ghost.
# -----------------------------------------------------------------------------
func _ford_is_crossable(root: Node, stage: Node) -> void:
	print("--- E walk across the ford; waterfall has no collision ---")
	var prot: Node = load(PROT_SCENE).instantiate()
	root.add_child(prot)
	prot.global_position = Vector3(0, 2, -6)
	for i in range(120):
		await _physics(1)
		if prot.is_on_floor():
			break
	Input.action_press("char_back")  # +Z in this game's convention (W = -Z)
	var crossed := false
	for i in range(240):
		await _physics(1)
		if prot.global_position.z > 4.0:
			crossed = true
			break
	Input.action_release("char_back")
	_assert(crossed, "walked across the ford to the north bank (z=%.2f)"
		% prot.global_position.z)
	_assert(prot.is_on_floor(), "still grounded after crossing (ford is wadeable)")
	prot.free()

	var wf: Node = stage.get_node_or_null("Waterfall")
	var ghost := true
	if wf != null:
		for child in wf.get_children():
			if child is StaticBody3D or child is CollisionShape3D:
				ghost = false
		_assert(ghost, "waterfall sheet carries no collision (falls at the cliff face)")
	else:
		_assert(false, "waterfall present for ghost check")
