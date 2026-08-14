extends Control

# =============================================================================
# GUILD DISTRICT WORLD (Section 9 — Cross-Guild Visibility, first playable slice)
#
# Reachable ONLY via the Guild District Portal placed in the Guild House
# (guild_district_portal.gd). Hosts the verified GuildDistrict plot system
# (scripts/world/guild_district.gd) as a self-contained 3D stage and wraps it in
# the standard world shell: a protagonist to walk with, camera follow, a back
# button to the Guild House, and the reusable Interactable poll (so the plots'
# own interactables, if any, work without new branches).
#
# The GuildDistrict node owns its own Camera3D + ground (see guild_district.tscn);
# this world just drives the camera follow and navigation on top of it.
# =============================================================================

const GUILD_HOUSE_SCENE_PATH := "res://scenes/world/guild_house.tscn"
const GuildDistrict := preload("res://scenes/world/guild_district.tscn")

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/GuildDistrict/Camera3D
@onready var district: Node3D = $SubViewportContainer/SubViewport/GuildDistrict
@onready var protagonist: Node3D = $SubViewportContainer/SubViewport/GuildDistrict/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _camera_follow_enabled: bool = true
var _active_interactable: Interactable = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)
	_update_region_label()
	_update_status()
	if protagonist != null:
		protagonist.set_physics_process(true)


func _on_back_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		gm.wallet.save_progress()
	if ResourceLoader.exists(GUILD_HOUSE_SCENE_PATH):
		get_tree().change_scene_to_file(GUILD_HOUSE_SCENE_PATH)


func _update_region_label() -> void:
	if region_label == null:
		return
	var guild_mgr = get_node_or_null("/root/GuildManager")
	var gname: String = "the District" if guild_mgr == null or guild_mgr.current == null else guild_mgr.current.name
	region_label.text = "🏘️ %s   (Guild District)" % gname


func _update_status() -> void:
	if status_label != null:
		status_label.text = "Guild District — walk between your plot (green) and a neighbouring guild's plot (red, view-only). E = interact. Esc = back to Guild House."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if camera_3d != null and protagonist != null and _camera_follow_enabled:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
		# Guard the look basis: when the camera ends up (nearly) directly above
		# the aim point the look direction is parallel to up and look_at() builds
		# a zero-determinant basis (Godot prints "det == 0"). Skip those frames;
		# the previous orientation persists (benign, no visual break).
		var _cam_aim := protagonist.global_position + Vector3(0, 0.9, 0)
		var _cam_to := _cam_aim - camera_3d.global_position
		if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
			camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))
	_poll_interactables()


## Generic Interactable group poll — same reusable pattern as guild_house.gd.
func _poll_interactables() -> void:
	if protagonist == null:
		return
	var ppos := protagonist.global_position
	var best: Interactable = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var it := node as Interactable
		if it == null or not it.is_active():
			continue
		var d: float = it.distance_to(ppos)
		if d <= it.interact_radius and d < best_dist:
			best = it
			best_dist = d

	_active_interactable = best
	if interact_prompt != null:
		var show := best != null
		interact_prompt.visible = show
		if show:
			interact_prompt.text = best.prompt_text

	if best != null and Input.is_action_just_pressed("char_interact"):
		best.try_interact()


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
