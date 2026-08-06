extends SceneTree
func _init():
	call_deferred("_go")
func _go():
	print("MINIMAL DEFERRED RAN")
	quit()
