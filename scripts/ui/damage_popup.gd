extends Control
class_name DamagePopup

@onready var label: Label = $Label
@onready var tween: Tween

# Helper — route element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		return am.get_element_color(int(element))
	return ElementData.get_color(element)

func show_damage(popup_position: Vector2, amount: int, element: ElementData.Element) -> void:
	global_position = popup_position
	if label:
		label.text = str(amount)
		label.modulate = _element_color(element)
	tween = create_tween()
	tween.tween_property(self, "position", popup_position + Vector2(0, -50), 0.8)
	tween.tween_property(self, "modulate:a", 0.0, 0.8)
	tween.tween_callback(queue_free)
