extends Node

## Screenshot / visual-regression harness for the 2.5D stack.
##
## Runs as a real SCENE in a WINDOWED (non-headless) engine instance so the
## rasteriser actually produces pixels. `--headless` uses the dummy rendering
## driver and would save an empty image, so never run this harness headless.
##
## Environment variables:
##   SHOT_SCENE  res:// path of the scene to instance and photograph (required)
##   SHOT_OUT    absolute output .png path (required)
##   SHOT_WARMUP number of process frames to settle before capture (default 45)
##   SHOT_ACTION optional named setup routine applied before capture:
##                 "delve"       -> put the Aetherling protagonist in Delve stance
##                 "overlap"     -> push 2.5D units into an overlapping cluster
##                                  (proves sprite/sprite depth sorting)
##                 "spin"        -> yaw the stage camera 35 degrees around the
##                                  subject (proves billboarding still faces us)
##   SHOT_LABEL  optional text burned into stdout for run correlation
##
## Usage:
##   $env:SHOT_SCENE="res://scenes/world/aetherling_delve_demo.tscn"
##   $env:SHOT_OUT="C:/.../docs/screenshots/before_delve_surface.png"
##   & <godot> --path . "res://tools/screenshot_runner.tscn"

const DEFAULT_WARMUP := 45

var _target: Node = null


func _ready() -> void:
	var watchdog := get_tree().create_timer(60.0)
	watchdog.timeout.connect(func() -> void:
		printerr("SHOT WATCHDOG: forced quit after 60s")
		get_tree().quit(3)
	)

	var scene_path := OS.get_environment("SHOT_SCENE")
	var out_path := OS.get_environment("SHOT_OUT")
	var label := OS.get_environment("SHOT_LABEL")
	var action := OS.get_environment("SHOT_ACTION")
	var warmup := DEFAULT_WARMUP
	var warmup_env := OS.get_environment("SHOT_WARMUP")
	if warmup_env != "":
		warmup = int(warmup_env)

	if scene_path == "" or out_path == "":
		printerr("SHOT ERROR: SHOT_SCENE and SHOT_OUT are both required")
		get_tree().quit(2)
		return

	if not ResourceLoader.exists(scene_path):
		printerr("SHOT ERROR: missing scene %s" % scene_path)
		get_tree().quit(2)
		return

	var packed: PackedScene = load(scene_path)
	_target = packed.instantiate()
	add_child(_target)

	# Settle: physics, _ready chains, tweens, particle warm-up, TAA history.
	for i in warmup:
		await get_tree().process_frame

	if action != "":
		_apply_action(action)
		for i in 20:
			await get_tree().process_frame

	await RenderingServer.frame_post_draw

	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var err := img.save_png(out_path)
	if err != OK:
		printerr("SHOT ERROR: save_png failed (%d) for %s" % [err, out_path])
		get_tree().quit(4)
		return

	print("SHOT OK label=%s scene=%s action=%s size=%dx%d out=%s" % [
		label, scene_path, action, img.get_width(), img.get_height(), out_path
	])
	_dump_probe()
	get_tree().quit(0)


## Emits machine-readable facts about the photographed 2.5D characters so the
## screenshot is backed by numbers, not just eyeballing.
func _dump_probe() -> void:
	for node in _find_all(_target):
		if node is CharacterBody3D:
			var sprite := _find_sprite(node)
			if sprite == null:
				continue
			var tex_h := _sprite_texture_height(sprite)
			var world_h := float(tex_h) * sprite.pixel_size
			print("SHOT PROBE node=%s class=%s sprite=%s pixel_size=%.6f tex_h=%d world_h=%.3f alpha_cut=%d billboard=%d mat_override=%s" % [
				node.name,
				node.get_class(),
				sprite.get_class(),
				sprite.pixel_size,
				tex_h,
				world_h,
				int(sprite.alpha_cut),
				int(sprite.billboard),
				str(sprite.material_override != null),
			])


func _apply_action(action: String) -> void:
	# Equip a specific lantern skin before capture, e.g. SHOT_ACTION="lantern:lantern_f_01_scrap_tin".
	# Drives the protagonist's ReliquaryLantern3D so live skin/tier verification
	# can be photographed directly.
	if action.begins_with("lantern:"):
		var skin_id := action.substr("lantern:".length())
		for node in _find_all(_target):
			if node is ReliquaryLantern3D:
				(node as ReliquaryLantern3D).apply_skin_by_id(skin_id)
		return
	match action:
		"delve":
			for node in _find_all(_target):
				if node.has_method("toggle_delve"):
					node.call("toggle_delve")
		"overlap":
			# Collapse every 2.5D unit toward the stage centre so the sprites
			# physically intersect. Under alpha-blended rendering this produces
			# the classic "sprite in front punches a transparent hole through the
			# sprite behind it" artefact; under alpha-cut it sorts correctly.
			var units: Array[Node] = []
			for node in _find_all(_target):
				if node is CharacterBody3D and _find_sprite(node) != null:
					units.append(node)
			for i in units.size():
				var n: Node3D = units[i]
				n.global_position = Vector3(-1.2 + i * 0.45, n.global_position.y, -0.6 + i * 0.5)
				if "base_position_3d" in n:
					n.set("base_position_3d", n.global_position)
		"spin":
			for node in _find_all(_target):
				if node is Camera3D:
					var cam: Camera3D = node
					var pivot := Vector3(0.0, 1.0, 0.0)
					var offset := cam.global_position - pivot
					offset = offset.rotated(Vector3.UP, deg_to_rad(35.0))
					cam.global_position = pivot + offset
					cam.look_at(pivot, Vector3.UP)
		_:
			printerr("SHOT WARN: unknown SHOT_ACTION '%s'" % action)


func _find_sprite(root: Node) -> SpriteBase3D:
	for child in root.get_children():
		if child is SpriteBase3D:
			return child
	return null


func _sprite_texture_height(sprite: SpriteBase3D) -> int:
	if sprite is Sprite3D:
		var t: Texture2D = (sprite as Sprite3D).texture
		return t.get_height() if t != null else 0
	if sprite is AnimatedSprite3D:
		var a: AnimatedSprite3D = sprite
		if a.sprite_frames == null:
			return 0
		var anim := a.animation
		if not a.sprite_frames.has_animation(anim):
			return 0
		if a.sprite_frames.get_frame_count(anim) == 0:
			return 0
		var t2 := a.sprite_frames.get_frame_texture(anim, a.frame)
		return t2.get_height() if t2 != null else 0
	return 0


func _find_all(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out
