extends Control
class_name HeroCard

signal selected(hero: HeroData)
signal deselected(hero: HeroData)

@onready var name_label: Label = $Panel/VBox/NameLabel
@onready var element_label: Label = $Panel/VBox/ElementLabel
@onready var select_button: Button = $Panel/VBox/SelectButton

var hero: HeroData = null
var is_selected: bool = false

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
		var gm = GameManager
		if gm == null:
			gm = get_node_or_null("/root/GameManager") as GameManager
		if is_hidden and gm != null and gm.element_discovery != null:
			discovered = gm.element_discovery.is_discovered(primary)
		if not discovered:
			element_label.text = "???"
			element_label.modulate = Color(0.5, 0.5, 0.5, 1)
		else:
			element_label.text = ElementData.get_element_name(primary)
			element_label.modulate = _element_color(primary)

func _on_select_pressed() -> void:
	is_selected = not is_selected
	if is_selected:
		selected.emit(hero)
		select_button.text = "Deselect"
	else:
		deselected.emit(hero)
		select_button.text = "Select"
