extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _make_box(pos: Vector3, size: Vector3, rot: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	body.rotation_degrees = rot
	return body

func _run() -> void:
	var root: Node = Engine.get_main_loop().root
	var floor_body: StaticBody3D = _make_box(Vector3(0, -0.5, 0), Vector3(200, 1, 40), Vector3.ZERO)
	root.add_child(floor_body)
	var ramp: StaticBody3D = _make_box(Vector3(3.732, 1.0, -10.0), Vector3(4.0, 0.3, 6.0), Vector3(0, 0, 30))
	root.add_child(ramp)
	await physics_frame
	await physics_frame
	var prot: Node = load("res://scenes/entities/aetherling_protagonist_25d.tscn").instantiate()
	root.add_child(prot)
	prot.global_position = Vector3(0, 2, -10)
	for i in range(120):
		await physics_frame
		if prot.is_on_floor():
			break
	print("base y=%.2f x=%.2f floor=%s" % [prot.global_position.y, prot.global_position.x, prot.is_on_floor()])
	Input.action_press("char_right")
	for i in range(90):
		await physics_frame
		if i % 10 == 9:
			print("  w%d x=%.2f y=%.2f floor=%s slides=%d" % [i + 1, prot.global_position.x, prot.global_position.y, prot.is_on_floor(), prot.get_slide_collision_count()])
	Input.action_release("char_right")
	print("end x=%.2f y=%.2f floor=%s" % [prot.global_position.x, prot.global_position.y, prot.is_on_floor()])
	quit()
