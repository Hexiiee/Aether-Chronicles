@tool
extends SceneTree

## Headless diagnostic: load aetherling.glb, inspect AnimationPlayer tracks,
## and measure per-bone movement across the walk/idle clips to determine if
## legs/body actually animate (or the clip is a near-static pose).

func _initialize() -> void:
	var path := "res://data/assets/aetherling/aetherling.glb"
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("could not load glb")
		quit(1)
		pass
	var root := scene.instantiate()
	current_scene = root
	root.owner = root

	# Defer actual inspection to allow _ready of the gltf to run.
	call_deferred("_inspect", root)
	pass

func _inspect(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		push_error("no AnimationPlayer found under gltf root")
		quit(2)
		return
	print("=== AnimationPlayer: %s ===" % ap.name)
	print("animations: %s" % str(ap.get_animation_list()))
	for anim_name in ap.get_animation_list():
		var a: Animation = ap.get_animation(anim_name)
		print("\n--- clip '%s' ---" % anim_name)
		print("  length=%.3f loop_mode=%d (%s)" % [a.length, a.loop_mode,
			"NONE" if a.loop_mode == Animation.LOOP_NONE else "LINEAR" if a.loop_mode == Animation.LOOP_LINEAR else "PINGPONG"])
		print("  track_count=%d" % a.get_track_count())
		# For each bone track, measure the range of motion from keyframe values.
		for ti in a.get_track_count():
			var tpath := a.track_get_path(ti)
			var ttype := a.track_get_type(ti)
			var nkeys := a.track_get_key_count(ti)
			var kind := "ROT" if ttype == Animation.TYPE_ROTATION_3D else ("POS" if ttype == Animation.TYPE_POSITION_3D else ("VAL:%d"%ttype))
			var span := _motion_span(a, ti)
			print("  track[%d] %s (%s) keys=%d motion_span=%.4f" % [ti, tpath, kind, nkeys, span])
	quit(0)

func _motion_span(a: Animation, ti: int) -> float:
	# Largest absolute difference between consecutive keyframe values
	# (for rotation: angle between quats; for pos/value: vector/number diff).
	var n := a.track_get_key_count(ti)
	if n < 2:
		return 0.0
	var max_span := 0.0
	for k in range(n):
		var va = a.track_get_key_value(ti, k)
		var vb = a.track_get_key_value(ti, (k + 1) % n)
		var d := 0.0
		if va is Quaternion and vb is Quaternion:
			d = va.angle_to(vb)
		elif va is Vector3 and vb is Vector3:
			d = va.distance_to(vb)
		elif va is Vector2 and vb is Vector2:
			d = va.distance_to(vb)
		elif va is float and vb is float:
			d = abs(va - vb)
		max_span = max(max_span, d)
	return max_span
