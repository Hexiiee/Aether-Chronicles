class_name CombatResultScreen
extends Control

## =============================================================================
## POST-BATTLE RESULT SCREEN
##
## Overlay shown when a battle ends. Displays VICTORY / DEFEAT plus an optional
## subtitle, and a "Return to Menu" button. The arena that spawns it listens for
## `return_requested` and frees itself (revealing the main menu underneath).
## =============================================================================

signal return_requested

# NOTE: these nodes are BUILT programmatically in _ready() (not authored in a
# .tscn), so they cannot be resolved via @onready node paths. They are assigned
# directly inside _ready() below. Declaring @onready $Center/VBox/Title etc.
# would emit "Node not found" errors at _ready() entry (the tree is still empty
# then) and leave the refs null.
var _title: Label
var _subtitle: Label
var _button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Block input to the battlefield underneath.
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.05, 0.08, 0.82)
	add_child(bg)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 24)
	center.add_child(vbox)

	_title = Label.new()
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	vbox.add_child(_title)

	_subtitle = Label.new()
	_subtitle.name = "Subtitle"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_subtitle)

	_button = Button.new()
	_button.name = "ReturnButton"
	_button.text = "Return to Menu"
	_button.add_theme_font_size_override("font_size", 28)
	_button.custom_minimum_size = Vector2(320, 64)
	_button.pressed.connect(_on_button_pressed)
	vbox.add_child(_button)


## result: "victory" | "defeat". subtitle: optional secondary line.
func setup(result: String, subtitle: String = "") -> void:
	if result == "victory":
		_title.text = "VICTORY"
		_title.modulate = Color(1.0, 0.85, 0.3)
	else:
		_title.text = "DEFEAT"
		_title.modulate = Color(0.9, 0.3, 0.3)
	_subtitle.text = subtitle


func _on_button_pressed() -> void:
	return_requested.emit()
