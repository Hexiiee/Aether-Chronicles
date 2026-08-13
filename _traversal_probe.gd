extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var root: Node = Engine.get_main_loop().root
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(200, 1, 40)
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(0, -0.5, 0)
	root.add_child(body)
	await physics_frame
	await physics_frame
	var prot: Node = load("res://scenes/entities/aetherling_protagonist_25d.tscn").instantiate()
	root.add_child(prot)
	prot.global_position = Vector3(0, 2, 0)
	for i in range(60):
		await physics_frame
		if i % 10 == 9:
			print("f%d y=%.3f floor=%s vy=%.3f" % [i + 1, prot.global_position.y, prot.is_on_floor(), prot.velocity.y])
	quit()
