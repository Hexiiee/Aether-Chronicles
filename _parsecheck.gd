extends SceneTree

func _init() -> void:
	var cm = load("res://scripts/systems/combat_manager.gd")
	var ct = load("res://scripts/systems/cadence_timing.gd")
	print("PARSE_OK cm=%s ct=%s" % [cm != null, ct != null])
	quit()
