extends Control

## Placeholder World Map overlay. The hub's "World Map" HUD button and Shard
## Beacon instantiates this scene (res://scenes/ui/map_system.tscn). The real
## World Map is a separate, larger feature (see scripts/systems/map_system.gd
## for the already-existing POI/logic layer); this is a minimal stand-in so the
## button is not a dead load. ESC (handled by the hub's _unhandled_input) closes it.

func _ready() -> void:
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)


func _on_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
