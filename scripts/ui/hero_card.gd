extends Control
class_name HeroCard

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")

signal selected(hero: HeroData)
signal deselected(hero: HeroData)

@onready var name_label: Label = _get_node_by_name("NameLabel") as Label
@onready var element_label: Label = _get_node_by_name("ElementLabel") as Label
@onready var stars_label: Label = _get_node_by_name("StarsLabel") as Label
@onready var select_button: Button = _get_node_by_name("SelectButton") as Button
@onready var gear_swatch: ColorRect = _get_node_by_name("GearSwatch") as ColorRect
@onready var gear_tier_label: Label = _get_node_by_name("GearTierLabel") as Label
@onready var panel: PanelContainer = _get_node_by_name("Panel") as PanelContainer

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
	var primary = hero.primary_element
	var is_hidden = ElementData.is_hidden(primary)
	var discovered = true
	var gm = get_node_or_null("/root/GameManager")
	if is_hidden and gm != null and "element_discovery" in gm and gm.element_discovery != null:
		discovered = gm.element_discovery.is_discovered(primary)
	if name_label:
		name_label.text = hero.display_name
	if element_label:
		if not discovered:
			element_label.text = "???"
			element_label.modulate = Color(0.5, 0.5, 0.5, 1)
		else:
			element_label.text = ElementData.get_element_name(primary)
			element_label.modulate = _element_color(primary)
	_apply_element_frame(primary, not discovered)
	_apply_rarity_stars()
	_refresh_gear_badge()

## Genshin-style card frame: a translucent navy plate with a glowing
## element-coloured border (brighter for higher tiers) so every hero reads as a
## distinct elemental unit at a glance.
func _apply_element_frame(element: ElementData.Element, locked: bool) -> void:
	if panel == null:
		return
	var elem := _element_color(element) if not locked else Color(0.5, 0.5, 0.55, 1)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.19, 0.92)
	sb.border_color = elem
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.shadow_color = elem
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 2)
	panel.add_theme_stylebox_override("panel", sb)

## Rarity stars from card_frame_tier (1 = Standard … 3+ = Holographic/Mythic),
## gold for the top tiers, warm bronze otherwise — the Genshin rarity read.
func _apply_rarity_stars() -> void:
	if stars_label == null or hero == null:
		return
	var tier: int = hero.card_frame_tier
	stars_label.visible = true
	stars_label.text = "★".repeat(clampi(tier, 1, 5))
	stars_label.modulate = Color(1.0, 0.84, 0.4, 1) if tier >= 3 else Color(0.78, 0.64, 0.36, 1)
	stars_label.add_theme_font_size_override("font_size", 18)

## Drive the gear badge from the hero's currently equipped gear tier
## (Section 27.3), resolved through ProgressionManager.get_equipped_gear().
func _refresh_gear_badge() -> void:
	var tier := ""
	if hero != null and hero.id != "":
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and gm.get("progression") != null:
			tier = gm.progression.get_equipped_gear(hero.id)
	set_gear_tier(tier)

## tier: "" = none (badge hidden); else a GearPassiveData tier string. Safe to
## call directly (tests / external drivers) without a live GameManager.
func set_gear_tier(tier: String) -> void:
	if gear_swatch == null or gear_tier_label == null:
		return
	if tier == "" or not GearPassiveDataClass.TIER_COLOR.has(tier):
		gear_swatch.visible = false
		gear_tier_label.visible = false
		return
	gear_swatch.visible = true
	gear_tier_label.visible = true
	var col: Color = GearPassiveDataClass.tier_color(tier)
	gear_swatch.color = col
	gear_tier_label.text = "Gear %s" % tier
	gear_tier_label.modulate = col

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
