extends Control
class_name ElementCard

@onready var panel: PanelContainer = _get_node_by_name("Panel") as PanelContainer
@onready var icon: TextureRect = _get_node_by_name("Icon") as TextureRect
@onready var name_label: Label = _get_node_by_name("NameLabel") as Label
@onready var type_label: Label = _get_node_by_name("TypeLabel") as Label

func _get_node_by_name(node_name: String) -> Node:
	if node_name == "Panel":
		return get_node_or_null("Panel")
	var res = get_node_or_null("Panel/Margin/VBox/" + node_name)
	if not res: res = get_node_or_null("Panel/VBox/" + node_name)
	if not res: res = find_child(node_name, true, false)
	return res

# Helper — route all element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	if is_inside_tree():
		var am = get_node_or_null("/root/AccessibilityManager")
		if am:
			return am.get_element_color(int(element))
	return ElementData.get_color(element)

func set_element(element: ElementData.Element) -> void:
	var is_hidden = ElementData.is_hidden(element)
	var discovered = true
	if is_hidden and is_inside_tree():
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and "element_discovery" in gm and gm.element_discovery != null:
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
