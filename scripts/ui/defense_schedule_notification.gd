extends Control
class_name DefenseScheduleNotification

# =============================================================================
# DEFENSE SCHEDULE NOTIFICATION (Section 21 — Guild Defense weekend scheduling)
#
# In-fiction "Aether Beacon flares" prompt. Presents a title + body and, when
# `slots` is non-empty, a row of slot-choice buttons; selecting one (or closing
# with no choice) invokes the supplied callback. Reuses the spawn pattern of
# ElementDiscoveryNotification (instanced by DefenseScheduleManager under
# current_scene, then queue_free() after the choice). No bare system-dialog look.
# =============================================================================

@onready var title_label: Label = $Panel/Margin/VBox/TitleLabel
@onready var body_label: Label = $Panel/Margin/VBox/BodyLabel
@onready var slot_box: HBoxContainer = $Panel/Margin/VBox/SlotBox
@onready var panel: PanelContainer = $Panel
@onready var animation: AnimationPlayer = $AnimationPlayer

const SLOT_LABELS := {
	"sat_morning": "Sat Morning", "sat_evening": "Sat Evening",
	"sun_morning": "Sun Morning", "sun_evening": "Sun Evening",
}

func show_schedule(title: String, body: String, slots: Array, on_choice: Callable) -> void:
	if title_label != null:
		title_label.text = title
	if body_label != null:
		body_label.text = body

	# Clear any prior buttons, then build one per offered slot.
	if slot_box != null:
		for c in slot_box.get_children():
			c.queue_free()
		for slot in slots:
			var btn := Button.new()
			btn.text = SLOT_LABELS.get(slot, slot)
			btn.focus_mode = Control.FOCUS_NONE
			btn.pressed.connect(func():
				if on_choice.is_valid():
					on_choice.call(slot)
				queue_free()
			)
			slot_box.add_child(btn)
		# A dismiss option for prompts that allow no-choice (reminders).
		if slots.is_empty():
			var close := Button.new()
			close.text = "Acknowledge"
			close.focus_mode = Control.FOCUS_NONE
			close.pressed.connect(func(): queue_free())
			slot_box.add_child(close)

	if panel != null:
		panel.add_theme_stylebox_override("panel", _make_panel_style())
		panel.modulate = Color(1, 1, 1, 0)
	if animation != null:
		animation.play("reveal")
		await animation.animation_finished
	# Leave the panel up if there are slots to choose; otherwise auto-dismiss.
	if slots.is_empty():
		await get_tree().create_timer(3.0).timeout
		queue_free()


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.12, 0.97)
	sb.border_color = Color(0.55, 0.65, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.4, 0.5, 1.0, 0.35)
	sb.shadow_size = 18
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb
