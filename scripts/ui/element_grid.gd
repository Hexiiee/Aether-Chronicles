extends GridContainer
class_name ElementGrid

# NOTE: This script is attached directly to the GridContainer node in main.tscn,
# so `self` IS the grid container – no child path needed.

func _ready() -> void:
	_render_elements()
	_connect_discovery_signal()

func _connect_discovery_signal() -> void:
	if not GameManager or not GameManager.element_discovery:
		return
	if not GameManager.element_discovery.element_discovered.is_connected(_on_element_discovered):
		GameManager.element_discovery.element_discovered.connect(_on_element_discovered)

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
