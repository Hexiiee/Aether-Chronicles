extends Node

var count: int = 0

func _on_element_discovered(element):
	count += 1

func reset_count() -> void:
	count = 0
