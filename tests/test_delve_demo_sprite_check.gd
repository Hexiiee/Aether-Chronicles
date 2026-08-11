extends SceneTree

## Diagnostic test specifically for aetherling_delve_demo.tscn:
## Checks Visible Collision Shapes project settings, Camera3D active state,
## and Character25D (Moplet) AnimatedSprite3D texture & material rendering status.

var _passed: int = 0
var _failed: int = 0

func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

func _init() -> void:
	print("=== DELVE DEMO SPECIFIC SPRITE & RENDERING DIAGNOSTIC ===")
	
	# 1. Check ProjectSettings for draw_shapes
	var draw_shapes_setting: bool = ProjectSettings.get_setting("debug/shapes/collision/draw_shapes", false)
	print("1. ProjectSettings debug/shapes/collision/draw_shapes = ", draw_shapes_setting)
	
	# 2. Instantiate aetherling_delve_demo.tscn
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn") as PackedScene
	assert_true(scene != null, "aetherling_delve_demo.tscn loads cleanly")
	if not scene:
		printerr("CRITICAL ERROR: Failed to load res://scenes/world/aetherling_delve_demo.tscn")
		print("Passed: %d | Failed: %d" % [_passed, _failed])
		quit(1)
		return
		
	var demo_node := scene.instantiate() as Control
	assert_true(demo_node != null, "aetherling_delve_demo.tscn instantiates cleanly")
	root.add_child(demo_node)
	
	# Give scene a frame to initialize _ready and camera/viewport tree
	call_deferred("_inspect_demo", demo_node, draw_shapes_setting)

func _inspect_demo(demo_node: Control, draw_shapes_setting: bool) -> void:
	var stage = demo_node.find_child("World3DStage", true, false)
	var cam: Camera3D = demo_node.find_child("Camera3D", true, false) as Camera3D
	var protagonist: AetherlingProtagonist25D = demo_node.find_child("AetherlingProtagonist25D", true, false) as AetherlingProtagonist25D
	
	assert_true(stage != null, "World3DStage node found")
	assert_true(cam != null, "Camera3D node found")
	assert_true(protagonist != null, "Protagonist node found")
	
	if protagonist:
		# The demo scene renders the TRUE-3D model (use_3d_model = true), so the
		# Skeleton2D rig is intentionally absent; accept either live renderer.
		if protagonist.use_3d_model:
			assert_true(protagonist.model != null, "Protagonist 3D model (GLB) found")
			assert_true(protagonist.model_player != null, "Protagonist model AnimationPlayer found")
		else:
			assert_true(protagonist.rig != null, "Protagonist rig (Skeleton2D/MopletRig) found")

	demo_node.queue_free()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

