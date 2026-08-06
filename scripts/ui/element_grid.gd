extends GridContainer
class_name ElementGrid

# NOTE: This script is attached directly to the GridContainer node in main.tscn,
# so `self` IS the grid container – no child path needed.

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
		if card.has_method("set_element"):
			card.set_element(element)
