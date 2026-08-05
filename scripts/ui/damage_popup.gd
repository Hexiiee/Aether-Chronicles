extends Control
class_name DamagePopup

@onready var label: Label = $Label
@onready var tween: Tween

func show_damage(popup_position: Vector2, amount: int, element: ElementData.Element) -> void:
	global_position = popup_position
	if label:
		label.text = str(amount)
		label.modulate = ElementData.get_color(element)
	tween = create_tween()
	tween.tween_property(self, "position", popup_position + Vector2(0, -50), 0.8)
	tween.tween_property(self, "modulate:a", 0.0, 0.8)
	tween.tween_callback(queue_free)
