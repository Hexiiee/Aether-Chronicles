class_name AetherlingDelveDemo
extends Control

## Interactive 2.5D Demo Scene showcasing the Aetherling Moplet Protagonist
## moving through a 3D environment and burrowing in Delve Stance with dirt trails.

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var gender_male_btn: Button = $HUD/ControlsPanel/HBoxContainer/MaleBtn
@onready var gender_female_btn: Button = $HUD/ControlsPanel/HBoxContainer/FemaleBtn
@onready var delve_btn: Button = $HUD/ControlsPanel/HBoxContainer/DelveBtn
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel

func _ready() -> void:
	# Buttons live under an HBoxContainer in the demo scene. Also make them
	# non-focusable so pressing SPACE (the delve key) while one is focused does
	# NOT also fire its "ui_accept" -> double-toggle the stance. (deliverable 8)
	for btn in [gender_male_btn, gender_female_btn, delve_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if gender_male_btn:
		gender_male_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.MALE))
	if gender_female_btn:
		gender_female_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.FEMALE))
	if delve_btn:
		delve_btn.pressed.connect(_on_delve_toggle)

	if protagonist:
		protagonist.stance_changed.connect(_on_stance_changed)
		protagonist.gender_changed.connect(_on_gender_changed)
		
	update_status()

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
