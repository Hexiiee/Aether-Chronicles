extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _make_box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	return body

func _run() -> void:
	var root: Node = Engine.get_main_loop().root
	print("char_jump known: ", InputMap.has_action("char_jump"))
	var floor_body: StaticBody3D = _make_box(Vector3(0, -0.5, 0), Vector3(200, 1, 40))
	root.add_child(floor_body)
	await physics_frame
	await physics_frame

	# Step-height sweep.
	for h in [0.2, 0.35, 0.5, 0.8, 1.2]:
		var step: StaticBody3D = _make_box(Vector3(3.0, h * 0.5, 0.0), Vector3(1.0, h, 4.0))
		root.add_child(step)
		await physics_frame
		await physics_frame
		var prot: Node = load("res://scenes/entities/aetherling_protagonist_25d.tscn").instantiate()
		root.add_child(prot)
		prot.global_position = Vector3(0, 2, 0)
		for i in range(120):
			await physics_frame
			if prot.is_on_floor():
				break
		Input.action_press("char_right")
		for i in range(90):
			await physics_frame
			if prot.global_position.x > 4.6:
				break
		Input.action_release("char_right")
		print("step %sm: x=%.2f y=%.2f floor=%s" % [h, prot.global_position.x, prot.global_position.y, prot.is_on_floor()])
		prot.free()
		step.free()

	# Jump single frame trace.
	var prot2: Node = load("res://scenes/entities/aetherling_protagonist_25d.tscn").instantiate()
	root.add_child(prot2)
	prot2.global_position = Vector3(0, 2, -8)
	for i in range(120):
		await physics_frame
		if prot2.is_on_floor():
			break
	print("jump base y=%.2f floor=%s" % [prot2.global_position.y, prot2.is_on_floor()])
	Input.action_press("char_jump")
	for i in range(6):
		await physics_frame
		print("  j%d y=%.3f vy=%.3f isjump=%s floor=%s" % [i + 1, prot2.global_position.y, prot2.velocity.y, prot2.get("is_jumping"), prot2.is_on_floor()])
	Input.action_release("char_jump")
	quit()
