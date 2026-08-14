extends Control

## =============================================================================
## WARDEN'S HOLD INTERIOR — enclosed great hall inside the Stone Stronghold.
##
## A SAFE_ZONE interior region (RegionData + WorldManager.REGION_SCENES).
## Entered via the stronghold's door Interactable (StrongholdGate ->
## enter_region), which lands the player just inside the door. The Warden
## Cinder (StonewarrenElder) lives here as the quest hub, so the "First
## Roamer" greeting / accept / report-back happens indoors now.
##
## Built on the SAME scene structure + gameplay logic as wilds_zone.gd (the
## shared wilds controller), so the spawn-override handoff, camera follow,
## Interactable poll and HUD paths all stay in sync with the wilds zones.
## A WildsGate return gate at the room's exit lands the player back at the
## stronghold's exact exterior door position in Stonewarren.
##
## No feral roamers: this is a held hall, not a hunting ground.
## =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"

@export var region_id: String = "wardens_hold_interior"
@export var welcome_text: String = "The Warden's Hold — Stonewarren's great hall"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var elder: StonewarrenElder = $SubViewportContainer/SubViewport/World3DStage/StonewarrenElder

var _dialogue_timer: float = 0.0
var _pending_interactable: Node = null
var _quest_accept_ui: CanvasLayer = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)

	_update_region_label()

	# Consume any pending scene-swap spawn override: the stronghold door
	# brought the player here and lands them just inside it.
	_apply_spawn_override()

	var gm := _get_gm()
	if gm != null and gm.has_method("register_world_state_node") and protagonist != null:
		gm.register_world_state_node(protagonist)

	if not welcome_text.is_empty():
		_show_dialogue(welcome_text)


func _get_gm() -> Node:
	return get_node_or_null("/root/GameManager")


func _apply_spawn_override() -> void:
	var gm := _get_gm()
	if gm == null or protagonist == null:
		return
	if gm.has_method("consume_world_spawn_override"):
		var spawn: Vector3 = gm.consume_world_spawn_override()
		if spawn != Vector3.ZERO:
			protagonist.global_position = spawn
			(protagonist as CharacterBody3D).velocity = Vector3.ZERO


func _update_region_label() -> void:
	if region_label == null:
		return
	var gm := _get_gm()
	var wm = gm.world_manager if gm != null else null
	if wm != null:
		region_label.text = "🏰 %s   (Safe Haven)" % wm.get_current_region_name()


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Camera follow identical to the hub / wilds zones.
	if camera_3d != null and protagonist != null:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
		# Guard the look basis (see guild_district_world.gd): skip look_at when
		# the camera is (near) directly above the aim to avoid a zero-determinant
		# basis / "det == 0" engine assertion.
		var _cam_aim := protagonist.global_position + Vector3(0, 0.9, 0)
		var _cam_to := _cam_aim - camera_3d.global_position
		if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
			camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))

	_check_interactions()

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false
			if elder != null:
				elder.stop_speaking()

	var gm := _get_gm()
	if gm != null and protagonist != null and gm.has_method("register_world_state_node"):
		gm.world_player_position = protagonist.global_position
		if protagonist.has_method("get_rotation"):
			gm.world_player_facing = protagonist.rotation.y
		gm.world_region_id = gm.get_current_region_id() if gm.has_method("get_current_region_id") else ""


## Reusable Interactable group poll (mirrors wilds_zone.gd) + the elder slot.
func _check_interactions() -> void:
	if protagonist == null:
		return
	var ppos := protagonist.global_position

	# Warden Cinder takes the prompt when the player approaches her dais.
	if elder != null and ppos.distance_to(elder.global_position) < 3.0:
		elder.face_direction(ppos.x - elder.global_position.x)
		if interact_prompt != null:
			interact_prompt.visible = true
			interact_prompt.text = "[E] Speak with Warden Cinder"
		if Input.is_action_just_pressed("char_interact"):
			interact_elder_now()
		return

	var prompt_text := ""
	var best: Node = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var it := node
		if it == null or not it.is_active():
			continue
		var d: float = it.distance_to(ppos)
		if d <= it.interact_radius and d < best_dist:
			best = it
			best_dist = d
	if best != null:
		prompt_text = best.prompt_text
		_pending_interactable = best

	if interact_prompt != null:
		interact_prompt.visible = not prompt_text.is_empty()
		interact_prompt.text = prompt_text

	if _pending_interactable != null and _pending_interactable.is_active() and Input.is_action_just_pressed("char_interact"):
		_pending_interactable.try_interact()
	_pending_interactable = null


## --- Elder / First Roamer quest (single source of truth; moved from the hub) ---

func interact_elder_now() -> void:
	if elder == null:
		return
	var gm := _get_gm()
	var accepted: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false)
	elder.speak()
	if not accepted:
		_show_dialogue(elder.greeting())
		_open_quest_accept_ui()
		return
	var done: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false)
	var rewarded: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, false)
	if done and not rewarded:
		_grant_first_roamer_reward()
	_show_dialogue(elder.greeting())


func accept_first_roamer_quest() -> void:
	var gm := _get_gm()
	if gm != null:
		gm.set_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, true)
	_close_quest_accept_ui()
	if elder != null:
		elder.emote_happy()
	_speak_after_happy()
	_show_dialogue(elder.greeting())


## The happy one-shot plays for KIN_CLIP_SPEC.happy.len (1.4 s); pick the talk
## loop back up after it lands so the accept/reward line reads with a talking
## elder instead of a silent one.
func _speak_after_happy() -> void:
	if elder == null:
		return
	await get_tree().create_timer(1.4).timeout
	if is_instance_valid(elder):
		elder.speak()


func _open_quest_accept_ui() -> void:
	if _quest_accept_ui != null and is_instance_valid(_quest_accept_ui):
		return
	_quest_accept_ui = CanvasLayer.new()
	_quest_accept_ui.name = "QuestAcceptUI"
	_quest_accept_ui.layer = 23
	var panel := Panel.new()
	panel.position = Vector2(660, 520)
	panel.custom_minimum_size = Vector2(600, 120)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	var face := Button.new()
	face.text = "Face the Hollow Wilds"
	face.pressed.connect(accept_first_roamer_quest)
	var decline := Button.new()
	decline.text = "Not yet"
	decline.pressed.connect(_close_quest_accept_ui)
	vbox.add_child(face)
	vbox.add_child(decline)
	panel.add_child(vbox)
	_quest_accept_ui.add_child(panel)
	add_child(_quest_accept_ui)


func _close_quest_accept_ui() -> void:
	if _quest_accept_ui != null and is_instance_valid(_quest_accept_ui):
		_quest_accept_ui.queue_free()
		_quest_accept_ui = null


func _grant_first_roamer_reward() -> void:
	var gm := _get_gm()
	if gm != null and gm.wallet != null:
		gm.wallet.add_coins(250)
		gm.wallet.apply_drop({"shard_element": ElementData.Element.TERRA, "shard_count": 3})
	if gm != null:
		gm.set_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, true)
	if elder != null:
		elder.emote_happy()
	_speak_after_happy()


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 6.0
