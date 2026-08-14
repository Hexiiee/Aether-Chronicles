extends GridContainer
class_name ElementGrid

# NOTE: This script is attached directly to the GridContainer node in main.tscn,
# so `self` IS the grid container – no child path needed.

## Set by the main menu when the burrow visual pass is active. Persisted on the
## grid (not the cards) so a re-render after a discovery keeps the styling.
var _burrow_styled: bool = false

func _ready() -> void:
	_render_elements()
	_connect_discovery_signal()

func _connect_discovery_signal() -> void:
	if not is_inside_tree():
		return
	var gm = get_node_or_null("/root/GameManager")
	if not gm or not "element_discovery" in gm or not gm.element_discovery:
		return
	if not gm.element_discovery.element_discovered.is_connected(_on_element_discovered):
		gm.element_discovery.element_discovered.connect(_on_element_discovered)

func _on_element_discovered(element):
	_render_elements()

func _render_elements() -> void:
	for child in get_children():
		child.free()
	for element in ElementData.get_all():
		var card = preload("res://scenes/ui/element_card.tscn").instantiate()
		add_child(card)
		# Style before set_element so the card's locked/revealed branches pick
		# the burrow colours on the first pass rather than flashing the old look.
		if _burrow_styled and card.has_method("apply_genshin_element_style"):
			card.apply_genshin_element_style()
		if card.has_method("set_element"):
			card.set_element(element)

## Opt this grid into the main-menu burrow visual pass (glowing orb icons,
## carved soil tiles, silhouetted locked orbs). Presentational only — card
## creation, ordering and discovery gating are unchanged.
func apply_genshin_element_style() -> void:
	_burrow_styled = true
	# Widen the grid a little; the orbs read better with breathing room.
	add_theme_constant_override("h_separation", 14)
	add_theme_constant_override("v_separation", 14)
	for child in get_children():
		if child.has_method("apply_genshin_element_style"):
			child.apply_genshin_element_style()
