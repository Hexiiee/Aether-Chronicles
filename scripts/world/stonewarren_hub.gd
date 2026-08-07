extends Control

## =============================================================================
## STONEWARREN HUB — the FIRST of six nation regions (Phase 7 / opening)
##
## A real, walkable safe-zone hub. The player walks the Aetherling protagonist
## (Upright Walk stance) in a 3D stage, meets the Stonewarren Warden (dialogue),
## and on first visit plays the Hero Gift Ceremony (random fate roll OR browse
## all 150). Confirming the gift adds the hero to the roster, plays the existing
## Lantern-bloom VFX, and lights the Shard Beacon (registered fast-travel).
##
## Region entry goes through WorldManager.enter_region("stonewarren") — the
## native Terra buff (+10% all stats) is active here by RegionData design, and
## is verified by test_stonewarren_hub.gd.
##
## REUSABLE PATTERN: this scene is the template for nations 2-6. They swap the
## scene file, the Warden, the beacon waypoint_id, and (later) the geometry —
## none of the entry/ceremony/beacon wiring is Stonewarren-specific.
## =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"
const CEREMONY_SCENE_PATH := "res://scenes/world/hero_gift_ceremony.tscn"
const CEREMONY_FLAG := "stonewarren_ceremony_done"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var beacon: ShardBeacon = $SubViewportContainer/SubViewport/World3DStage/ShardBeacon
@onready var elder: StonewarrenElder = $SubViewportContainer/SubViewport/World3DStage/StonewarrenElder
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _dialogue_timer: float = 0.0
var _ceremony: Control = null


func _ready() -> void:
	for btn in [back_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE
	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)

	_update_region_label()
	_update_status()

	if beacon != null:
		beacon.refresh()

	var gm := _get_gm()
	var ceremony_done: bool = gm != null and gm.get_player_flag(CEREMONY_FLAG, false)
	if not ceremony_done:
		_launch_ceremony()
	elif beacon != null:
		# Returning visit: beacon should already be lit from the first run.
		beacon.refresh()


func _get_gm() -> Node:
	return get_node_or_null("/root/GameManager")


func _update_region_label() -> void:
	if region_label == null:
		return
	var wm = _get_gm().world_manager if _get_gm() != null else null
	if wm != null:
		region_label.text = "🏠 %s   (Safe Zone)" % wm.get_current_region_name()


func _update_status() -> void:
	if status_label != null:
		status_label.text = "Stonewarren — walk with WASD / Arrows. SPACE = Delve. E = speak with the Warden. One corner of a much larger world."


func _launch_ceremony() -> void:
	if _ceremony != null:
		return
	var scene = load(CEREMONY_SCENE_PATH)
	if scene == null:
		return
	if protagonist != null:
		protagonist.set_physics_process(false)
	_ceremony = scene.instantiate()
	add_child(_ceremony)
	if _ceremony.has_signal("hero_chosen"):
		_ceremony.hero_chosen.connect(_on_hero_chosen)
	if _ceremony.has_signal("ceremony_cancelled"):
		_ceremony.ceremony_cancelled.connect(_on_ceremony_cancelled)


func _on_hero_chosen(hero: HeroData) -> void:
	var gm := _get_gm()
	if gm != null:
		gm.add_to_team(hero)
		gm.set_player_flag(CEREMONY_FLAG, true)

	# Lantern bloom — reuse the existing ReliquaryLantern3D.summon_bloom() VFX.
	if protagonist != null:
		protagonist.summon_hero()

	# Light the Shard Beacon (registers the stonewarren fast-travel waypoint).
	if beacon != null:
		beacon.light_now()

	# Let the bloom play briefly, then clear the modal overlay.
	if _ceremony != null:
		_ceremony.visible = false
	var t := get_tree().create_timer(1.4)
	t.timeout.connect(func():
		if _ceremony != null and is_instance_valid(_ceremony):
			_ceremony.queue_free()
			_ceremony = null
		if protagonist != null:
			protagonist.set_physics_process(true)
	)


func _on_ceremony_cancelled() -> void:
	pass


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if _ceremony != null and is_instance_valid(_ceremony):
		return   # ceremony owns input while open
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if camera_3d != null and protagonist != null:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)

	# Elder interaction (dialogue-only flavour; ceremony already delivered the beat).
	if protagonist != null and elder != null:
		var dist := protagonist.global_position.distance_to(elder.global_position)
		var near := dist < 3.0
		if interact_prompt != null:
			interact_prompt.visible = near
		if near and _dialogue_timer <= 0.0 and Input.is_action_just_pressed("char_interact"):
			_show_dialogue(elder.greeting())

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 4.0
