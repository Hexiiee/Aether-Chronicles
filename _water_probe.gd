extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var root: Node = Engine.get_main_loop().root
	var env: Node = load("res://scenes/world/hollow_wilds_env.tscn").instantiate()
	root.add_child(env)
	await process_frame
	var spring: MeshInstance3D = env.get_node_or_null("FringeS/FSpring")
	if spring == null:
		print("spring missing")
		quit()
		return
	print("spring pos: ", spring.global_position)
	print("basis: ", spring.global_transform.basis)
	var mesh: PlaneMesh = spring.mesh
	print("plane size: ", mesh.size)
	# A point in the plane's local XY: (0.5, 0.5, 0)
	var p1 := spring.global_transform * Vector3(0.5, 0.5, 0)
	# Local X axis + local Y axis in world:
	var lx := spring.global_transform.basis.x
	var ly := spring.global_transform.basis.y
	var lz := spring.global_transform.basis.z
	print("world axes: lx=%s ly=%s lz=%s" % [lx, ly, lz])
	# If the plane spans local X+Y (normal local Z), a vertical offset (0,1,0)
	# stays vertical -> wall. If it spans X+Z (normal local Y), it lies flat.
	print("ly.y=%.2f (1 = vertical sheet, 0 = flat plane)" % ly.y)
	quit()
