class_name AetherlingDelveDemo
extends Control

## Interactive 2.5D Demo Scene showcasing the Aetherling Moplet Protagonist
## moving through a 3D environment and burrowing in Delve Stance with dirt trails.

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var gender_male_btn: Button = $HUD/ControlsPanel/HBoxContainer/MaleBtn
@onready var gender_female_btn: Button = $HUD/ControlsPanel/HBoxContainer/FemaleBtn
@onready var delve_btn: Button = $HUD/ControlsPanel/HBoxContainer/DelveBtn
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var encounter_bar: ProgressBar = $HUD/EncounterPanel/VBox/EncounterBar
@onready var encounter_label: Label = $HUD/EncounterPanel/VBox/EncounterLabel
@onready var grace_label: Label = $HUD/EncounterPanel/VBox/GraceLabel

func _ready() -> void:
	# Buttons live under layout containers in the demo scene. Make them
	# non-focusable so pressing SPACE (the delve key) while one is focused does
	# NOT also fire its "ui_accept" -> double-toggle the stance. (deliverable 8)
	for btn in [back_btn, gender_male_btn, gender_female_btn, delve_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)
	if gender_male_btn:
		gender_male_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.MALE))
	if gender_female_btn:
		gender_female_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.FEMALE))
	if delve_btn:
		delve_btn.pressed.connect(_on_delve_toggle)

	if protagonist:
		protagonist.stance_changed.connect(_on_stance_changed)
		protagonist.gender_changed.connect(_on_gender_changed)
		protagonist.eruption.connect(_on_eruption)
		protagonist.encounter_meter_changed.connect(_on_meter_changed)

	update_status()
	_on_meter_changed(0.0)

func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	else:
		push_warning("[AetherlingDelveDemo] Main menu scene not found: " + MAIN_MENU_SCENE_PATH)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _select_gender(gender: AetherlingProtagonist25D.Gender) -> void:
	if protagonist:
		protagonist.set_gender(gender)
	update_status()

func _on_delve_toggle() -> void:
	if protagonist:
		protagonist.toggle_delve()
	update_status()

func _on_stance_changed(_is_delving: bool) -> void:
	update_status()

func _on_meter_changed(ratio: float) -> void:
	if encounter_bar:
		encounter_bar.value = ratio
	if encounter_label:
		var pct := int(ratio * 100.0)
		encounter_label.text = "Encounter Meter  %d%%" % pct

func _on_eruption(_encounter_data: Dictionary) -> void:
	if grace_label:
		grace_label.text = "A Feral erupted from the ground!"
		await get_tree().create_timer(2.0).timeout
		if is_instance_valid(grace_label):
			grace_label.text = "Grace — safe to burrow on"

func _on_gender_changed(_is_female: bool) -> void:
	update_status()

func update_status() -> void:
	if not protagonist or not status_label:
		return
	var g_str := "Female Moplet" if protagonist.current_gender == AetherlingProtagonist25D.Gender.FEMALE else "Male Moplet"
	var s_str := "UNDERGROUND (Delve Stance)" if protagonist.is_delving else "SURFACE (Normal Walk)"
	status_label.text = "Protagonist: %s  |  Stance: %s  |  Controls: WASD / Arrow Keys to Move, SPACEBAR to Delve" % [g_str, s_str]

func _process(delta: float) -> void:
	if camera_3d and protagonist:
		# Smooth 3D camera tracking behind Moplet
		var target_cam_pos := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target_cam_pos, 5.0 * delta)

