extends Control

# =============================================================================
# GUILD HOUSE WORLD (Section 21 — Guild slice, v1)
#
# Grey-box world for the player's own guild. Reachable ONLY via the Guild Portal
# in the hub (which is itself gated on being in a guild). Distinct safe-zone from
# Stonewarren: different label, different ground tint, its own resource nodes and
# a build pad. No Districts, no cross-guild visiting, no multiplayer, no zone
# expansion — per the v1 scope.
#
# Reuses the reusable Interactable group pattern (no hardcoded elif chain):
# every interactive object is a placed Interactable polled by _poll_interactables().
# =============================================================================

const HUB_SCENE_PATH := "res://scenes/world/stonewarren_hub.tscn"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: Node3D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _dialogue_timer: float = 0.0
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
	if ResourceLoader.exists(HUB_SCENE_PATH):
		get_tree().change_scene_to_file(HUB_SCENE_PATH)


func _update_region_label() -> void:
	if region_label == null:
		return
	var guild_mgr = get_node_or_null("/root/GuildManager")
	var gname: String = "Your Guild" if guild_mgr == null or guild_mgr.current == null else guild_mgr.current.name
	region_label.text = "🏰 %s   (Guild House)" % gname


func _update_status() -> void:
	if status_label != null:
		status_label.text = "Guild House — WASD/Arrows to walk. E = interact (harvest resources, place a bench). This is your private guild world."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if camera_3d != null and protagonist != null and _camera_follow_enabled:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
	_poll_interactables()

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false


## Generic Interactable group poll — the reusable replacement for the hub's
## hardcoded elif-chain. Finds the nearest enabled+active Interactable within
## its radius of the player, shows its prompt, and triggers on interact press.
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


## Fallback dialogue used by Interactables that can't find a closer _show_dialogue.
func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 4.5
