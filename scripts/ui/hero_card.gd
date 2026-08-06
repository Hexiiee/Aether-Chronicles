extends Control
class_name HeroCard

signal selected(hero: HeroData)
signal deselected(hero: HeroData)

@onready var name_label: Label = _get_node_by_name("NameLabel") as Label
@onready var element_label: Label = _get_node_by_name("ElementLabel") as Label
@onready var select_button: Button = _get_node_by_name("SelectButton") as Button

var hero: HeroData = null
var is_selected: bool = false

func _get_node_by_name(node_name: String) -> Node:
	var res = get_node_or_null("Panel/Margin/VBox/" + node_name)
	if not res: res = get_node_or_null("Panel/VBox/" + node_name)
	if not res: res = find_child(node_name, true, false)
	return res

# Helper — route element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		return am.get_element_color(int(element))
	return ElementData.get_color(element)

func _ready() -> void:
	if select_button:
		select_button.pressed.connect(_on_select_pressed)

func set_hero(hero_data: HeroData) -> void:
	hero = hero_data
	if name_label:
		name_label.text = hero.display_name
	if element_label:
		var primary = hero.primary_element
		var is_hidden = ElementData.is_hidden(primary)
		var discovered = true
		var gm = get_node_or_null("/root/GameManager")
		if is_hidden and gm != null and "element_discovery" in gm and gm.element_discovery != null:
			discovered = gm.element_discovery.is_discovered(primary)
		if not discovered:
			element_label.text = "???"
			element_label.modulate = Color(0.5, 0.5, 0.5, 1)
		else:
			element_label.text = ElementData.get_element_name(primary)
			element_label.modulate = _element_color(primary)

func set_selected(p_selected: bool) -> void:
	is_selected = p_selected
	if select_button:
		select_button.text = "Deselect" if is_selected else "Select"
	if is_selected:
		modulate = Color(1.2, 1.2, 0.8, 1.0)
	else:
		modulate = Color(1.0, 1.0, 1.0, 1.0)

func _on_select_pressed() -> void:
	is_selected = not is_selected
	set_selected(is_selected)
	if is_selected:
		selected.emit(hero)
	else:
		deselected.emit(hero)
