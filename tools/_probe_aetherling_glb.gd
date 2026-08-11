extends SceneTree

## One-shot probe: dump the imported aetherling.glb scene structure so the
## controller code can bind to the real node/material names.

var _ran := false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	var ps := load("res://data/assets/aetherling/aetherling.glb") as PackedScene
	if ps == null:
		print("PROBE FAIL: glb did not load")
		quit(1)
		return true
	var root := ps.instantiate()
	print("PROBE root=", root.name, " type=", root.get_class())
	_dump(root, 0)
	root.free()
	quit(0)
	return true


func _dump(node: Node, depth: int) -> void:
	print("%s%s [%s]" % ["  ".repeat(depth), node.name, node.get_class()])
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			return
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m != null:
				print("%s  surf%d material name='%s' res=%s" % ["  ".repeat(depth + 1), i, m.resource_name, m.resource_path])
	if node is AnimationPlayer:
		var ap := node as AnimationPlayer
		for a in ap.get_animation_list():
			var anim := ap.get_animation(a)
			print("%s  anim '%s' len=%.3f loop=%d tracks=%d" % ["  ".repeat(depth + 1), a, anim.length, int(anim.loop_mode), anim.get_track_count()])
	for c in node.get_children():
		_dump(c, depth + 1)
