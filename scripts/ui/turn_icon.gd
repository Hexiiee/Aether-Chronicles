extends Control
class_name TurnIcon

@onready var icon: TextureRect = $Icon

func set_unit(unit: Dictionary) -> void:
	if icon:
		icon.modulate = ElementData.get_color(unit.hero_data.primary_element)
