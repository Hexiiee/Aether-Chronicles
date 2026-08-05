extends Control
class_name UnitCard

signal selected(unit: Dictionary)
signal deselected(unit: Dictionary)

@onready var name_label: Label = $Panel/VBox/NameLabel
@onready var element_icon: TextureRect = $Panel/VBox/ElementIcon
@onready var hp_bar: ProgressBar = $Panel/VBox/HPBar
@onready var hp_text: Label = $Panel/VBox/HPText
@onready var status_label: Label = $Panel/VBox/StatusLabel

var unit: Dictionary = {}
var is_player: bool = false

func set_unit(unit_data: Dictionary, player: bool) -> void:
	unit = unit_data
	is_player = player
	_update_display()

func _update_display() -> void:
	if name_label:
		name_label.text = unit.hero_data.display_name
	if element_icon:
		var color = ElementData.get_color(unit.hero_data.primary_element)
		element_icon.modulate = color
	update_hp(unit.hp, unit.max_hp)
	if status_label:
		status_label.text = "Alive" if unit.alive else "Defeated"

func update_hp(current: int, maximum: int) -> void:
	if hp_bar:
		hp_bar.max_value = maximum
		hp_bar.value = current
	if hp_text:
		hp_text.text = "%d/%d" % [current, maximum]

func highlight(enabled: bool) -> void:
	if enabled:
		$Panel.modulate = Color(1.5, 1.5, 1.5)
	else:
		$Panel.modulate = Color.WHITE

func set_selected(is_selected: bool) -> void:
	if is_selected:
		$Panel.modulate = Color(0.7, 1.0, 0.7)
	else:
		$Panel.modulate = Color.WHITE

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if unit.alive:
			if is_player:
				selected.emit(unit)
			else:
				selected.emit(unit)
		else:
			deselected.emit(unit)
