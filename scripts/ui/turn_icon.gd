extends Control
class_name TurnIcon

@onready var icon: TextureRect = $Icon
var highlight: Panel = null
var _element_color: Color = Color.BLACK

func _ready() -> void:
	_ensure_highlight()

func set_unit(unit: Dictionary) -> void:
	if unit == null or not unit.has("hero_data"):
		return
	_element_color = ElementData.get_color(unit.hero_data.primary_element)
	if icon != null:
		icon.modulate = _element_color

## Highlight the unit whose turn is currently pending (gold border + full-white
## tint + slight scale-up) so the turn order reads as live, not static.
func set_active(active: bool) -> void:
	_ensure_highlight()
	if highlight != null:
		highlight.visible = active
	if icon != null:
		icon.modulate = Color.WHITE if active else _element_color
	# NOTE: a per-icon `scale` bump is intentionally avoided — the parent
	# HBoxContainer re-sorts children and resets their scale to (1,1), so the
	# gold border (highlight) + full-white tint carry the "active" read instead.

func _ensure_highlight() -> void:
	if highlight != null:
		return
	highlight = Panel.new()
	highlight.name = "Highlight"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(1.0, 0.85, 0.3, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	highlight.add_theme_stylebox_override("panel", sb)
	highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(highlight)
	move_child(highlight, 0)
	highlight.visible = false
