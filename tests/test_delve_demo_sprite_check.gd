extends SceneTree

## Diagnostic test specifically for aetherling_delve_demo.tscn:
## Checks Visible Collision Shapes project settings, Camera3D active state,
## and Character25D (Moplet) AnimatedSprite3D texture & material rendering status.

func _init() -> void:
	print("=== DELVE DEMO SPECIFIC SPRITE & RENDERING DIAGNOSTIC ===")
	
	# 1. Check ProjectSettings for draw_shapes
	var draw_shapes_setting: bool = ProjectSettings.get_setting("debug/shapes/collision/draw_shapes", false)
	print("1. ProjectSettings debug/shapes/collision/draw_shapes = ", draw_shapes_setting)
	
	# 2. Instantiate aetherling_delve_demo.tscn
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn") as PackedScene
	if not scene:
		printerr("CRITICAL ERROR: Failed to load res://scenes/world/aetherling_delve_demo.tscn")
		quit(1)
		return
		
	var demo_node := scene.instantiate() as Control
	root.add_child(demo_node)
	
	# Give scene a frame to initialize _ready and camera/viewport tree
	call_deferred("_inspect_demo", demo_node, draw_shapes_setting)

func _inspect_demo(demo_node: Control, draw_shapes_setting: bool) -> void:
	var stage = demo_node.find_child("World3DStage", true, false)
	var cam: Camera3D = demo_node.find_child("Camera3D", true, false) as Camera3D
	var protagonist: AetherlingProtagonist25D = demo_node.find_child("AetherlingProtagonist25D", true, false) as AetherlingProtagonist25D
	
	print("\n--- Scene Tree Node Audit ---")
	print("World3DStage node found: ", stage != null)
	print("Camera3D node found: ", cam != null)
	print("Protagonist node found: ", protagonist != null)
	
	if cam:
		print("Camera3D current: ", cam.current)
		print("Camera3D position: ", cam.global_position)
		print("Camera3D fov: ", cam.fov)
		print("Camera3D transform: ", cam.global_transform)

	if protagonist:
		print("\n--- Protagonist (Moplet) Audit ---")
		print("Protagonist visible: ", protagonist.visible)
		print("Protagonist position: ", protagonist.global_position)
		print("Protagonist is_delving: ", protagonist.is_delving)
		print("Protagonist current_gender: ", protagonist.current_gender)
		
		var sprite = protagonist.sprite as AnimatedSprite3D
		print("Sprite (AnimatedSprite3D) found: ", sprite != null)
		if sprite:
			print("  sprite.visible: ", sprite.visible)
			print("  sprite.pixel_size: ", sprite.pixel_size)
			print("  sprite.animation: ", sprite.animation)
			print("  sprite.frame: ", sprite.frame)
			print("  sprite.sprite_frames: ", sprite.sprite_frames != null)
			if sprite.sprite_frames:
				print("  sprite_frames animations: ", sprite.sprite_frames.get_animation_names())
				var frame_tex = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
				print("  current frame texture: ", frame_tex)
			
			print("  sprite.material_override: ", sprite.material_override)
			if sprite.material_override is ShaderMaterial:
				var sm = sprite.material_override as ShaderMaterial
				print("    material_override shader: ", sm.shader != null)
				print("    albedo_texture param: ", sm.get_shader_parameter("albedo_texture"))
				print("    modulate_color param: ", sm.get_shader_parameter("modulate_color"))
				print("    alpha_scissor param: ", sm.get_shader_parameter("alpha_scissor"))

	demo_node.queue_free()
	quit(0)
