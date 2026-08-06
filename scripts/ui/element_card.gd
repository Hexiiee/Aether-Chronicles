extends Control
class_name ElementCard

@onready var panel: PanelContainer = $Panel
@onready var icon: TextureRect = $Panel/VBox/Icon
@onready var name_label: Label = $Panel/VBox/NameLabel
@onready var type_label: Label = $Panel/VBox/TypeLabel

# Helper — route all element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		return am.get_element_color(int(element))
	return ElementData.get_color(element)

func set_element(element: ElementData.Element) -> void:
	var is_hidden = ElementData.is_hidden(element)
	var discovered = true
	var gm = GameManager
	if gm == null:
		gm = get_node_or_null("/root/GameManager") as GameManager
	if is_hidden and gm != null and gm.element_discovery != null:
		discovered = gm.element_discovery.is_discovered(element)

	if not discovered:
		_set_locked_state()
	else:
		_set_revealed_state(element, is_hidden)

func _set_locked_state() -> void:
	if icon:
		icon.texture = null
		icon.modulate = Color(0.3, 0.3, 0.3, 1)
	if name_label:
		name_label.text = "???"
	if type_label:
		type_label.text = "Locked"
		type_label.modulate = Color(1, 0.3, 1, 1)

func _set_revealed_state(element: ElementData.Element, is_hidden: bool) -> void:
	var elem_color := _element_color(element)
	if icon:
		var icon_path = ElementData.get_icon_path(element)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path)
			icon.modulate = elem_color
		else:
			icon.modulate = elem_color
			icon.texture = null
	if name_label:
		name_label.text = ElementData.get_element_name(element)
	if type_label:
		if is_hidden:
			type_label.text = "Hidden Element"
			type_label.modulate = elem_color.lightened(0.3)
		else:
			type_label.text = "Core Element"
			type_label.modulate = elem_color.lightened(0.2)
