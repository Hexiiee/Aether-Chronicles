extends Control

const TipData := preload("res://scripts/systems/tip_data.gd")

# =============================================================================
# AETHERWALKER'S CODEX — Contextual Tip Banner
#
# A small, NON-BLOCKING, SKIPPABLE coach-mark. It floats at the top-centre of
# the current scene, never steals input (mouse_filter = IGNORE on the root; the
# close button is the only interactive part), auto-dismisses after a few
# seconds, and can be dismissed early by clicking it. Pure presentation: it
# reads the TipData handed to it by TutorialManager and renders title + short
# explanation only.
# =============================================================================

const AUTO_DISMISS_SECONDS := 6.0

var codex_tip: TipData = null

@onready var title_label: Label = $Panel/VBox/Title
@onready var explanation_label: Label = $Panel/VBox/Explanation
@onready var hint_label: Label = $Panel/VBox/DismissHint
@onready var close_button: Button = $Close

## Typed setter used by TutorialManager. Assigning through a method avoids the
## untyped-instance property-assignment pitfall when the caller holds the banner
## as a generic Node.
func set_tip(t: TipData) -> void:
	codex_tip = t

func _ready() -> void:
	_apply_tip()
	# Whole banner is click-to-dismiss except the close button area.
	if hint_label:
		hint_label.modulate = Color(1, 1, 1, 0.6)
	_connect_close()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18).from(0.0)
	# Auto-dismiss.
	var timer := get_tree().create_timer(AUTO_DISMISS_SECONDS)
	timer.timeout.connect(_dismiss)


func _apply_tip() -> void:
	if codex_tip == null:
		return
	if title_label:
		title_label.text = codex_tip.title
	if explanation_label:
		explanation_label.text = codex_tip.explanation
	# Tint the panel border by category for a quick visual read.
	var accent := _category_color(codex_tip.category)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.09, 0.16, 0.96)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	if $Panel is PanelContainer:
		$Panel.add_theme_stylebox_override("panel", sb)


func _category_color(cat: int) -> Color:
	match cat:
		TipData.Category.PROGRESSION:
			return Color("#9B59B6")
		TipData.Category.COSMETICS:
			return Color("#DA70D6")
		TipData.Category.SOCIAL:
			return Color("#1E90FF")
		TipData.Category.COMBAT:
			return Color("#FF4500")
		TipData.Category.ECONOMY:
			return Color("#F1C40F")
		_:
			return Color("#9B59B6")


func _connect_close() -> void:
	if close_button:
		close_button.focus_mode = Control.FOCUS_NONE
	# Close button is wired to _dismiss via the scene [connection] block, so it
	# is not connected here (double-connect would error).
	# Click anywhere on the banner (except it being a control that eats input)
	# also dismisses. Root is IGNORE-filtered, so we bind on gui_input.
	gui_input.connect(func(_ev): _dismiss())


func _dismiss() -> void:
	if not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.18)
	tw.tween_callback(queue_free)
