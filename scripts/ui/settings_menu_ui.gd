extends Control

## =============================================================================
## SettingsMenuUI — Interactive Settings & Accessibility Control Center
## Interfaces directly with AccessibilityManager singleton.
## =============================================================================

@onready var colorblind_option: OptionButton = $Panel/VBox/ColorblindHBox/ColorblindOption
@onready var font_scale_slider: HSlider = $Panel/VBox/FontScaleHBox/FontScaleSlider
@onready var font_scale_val_label: Label = $Panel/VBox/FontScaleHBox/FontScaleValLabel
@onready var simplified_controls_check: CheckBox = $Panel/VBox/SimplifiedControlsCheck
@onready var high_contrast_check: CheckBox = $Panel/VBox/HighContrastCheck
@onready var contextual_tips_check: CheckBox = $Panel/VBox/ContextualTipsCheck
@onready var close_button: Button = $Panel/VBox/CloseButton

func _ready() -> void:
	_populate_options()
	_load_current_settings()
	_wire_signals()

func _populate_options() -> void:
	colorblind_option.clear()
	colorblind_option.add_item("Normal (Full Spectrum)", 0)
	colorblind_option.add_item("Protanopia (Red-Blind)", 1)
	colorblind_option.add_item("Deuteranopia (Green-Blind)", 2)
	colorblind_option.add_item("Tritanopia (Blue-Blind)", 3)
	colorblind_option.add_item("Monochrome (Grayscale)", 4)

func _load_current_settings() -> void:
	if not is_inside_tree():
		return
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		colorblind_option.selected = am.get_colorblind_mode()
		var scale_val: float = am.get_text_scale()
		font_scale_slider.value = scale_val
		font_scale_val_label.text = "%.2fx" % scale_val
		simplified_controls_check.button_pressed = am.get_simplified_controls()
		high_contrast_check.button_pressed = am.get_high_contrast()
		var tm = get_node_or_null("/root/TutorialManager")
		if tm:
			contextual_tips_check.button_pressed = tm.contextual_tips_enabled

func _wire_signals() -> void:
	colorblind_option.item_selected.connect(_on_colorblind_selected)
	font_scale_slider.value_changed.connect(_on_font_scale_changed)
	simplified_controls_check.toggled.connect(_on_simplified_toggled)
	high_contrast_check.toggled.connect(_on_high_contrast_toggled)
	contextual_tips_check.toggled.connect(_on_contextual_tips_toggled)
	if close_button:
		close_button.focus_mode = Control.FOCUS_NONE
		close_button.pressed.connect(_on_close_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_close_pressed()
		get_viewport().set_input_as_handled()

func _on_colorblind_selected(index: int) -> void:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		am.set_colorblind_mode(index)

func _on_font_scale_changed(val: float) -> void:
	font_scale_val_label.text = "%.2fx" % val
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		am.set_text_scale(val)

func _on_simplified_toggled(pressed: bool) -> void:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		am.set_simplified_controls(pressed)

func _on_high_contrast_toggled(pressed: bool) -> void:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		am.set_high_contrast(pressed)

## Contextual tips toggle. Disables the non-blocking banners for experienced
## players; the Codex itself stays available regardless of this setting.
func _on_contextual_tips_toggled(pressed: bool) -> void:
	var tm = get_node_or_null("/root/TutorialManager")
	if tm:
		tm.set_contextual_tips_enabled(pressed)

func _on_close_pressed() -> void:
	queue_free()
