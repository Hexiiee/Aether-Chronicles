extends Control

# =============================================================================
# GUILD RESOURCE ZONE (Phase 2 — gathering grounds, first slice)
#
# A separate explorable map (not the Guild House World itself) for gathering
# the building materials the free-form builder's BUILD_PIECES costs now need.
# Reuses the dig-for-bricks mechanic as the template, with per-resource flavor:
#   * STONE  — action-chop: walk up to a rock cluster and press E (the reusable
#              GuildResourceNode, resource_key="stone").
#   * TIMBER — action-chop: same node pattern, resource_key="timber".
#   * ORE    — delve-gauge: the protagonist's EXISTING dig gauge (fills by
#              horizontal distance delved, 10 m = full). A full gauge harvests
#              into Ore for the guild pool via dig_harvest_handler — no new
#              gathering system, just a different sink for the same gauge.
#
# All resources land in the SHARED GUILD POOL (GuildData.resources), never the
# personal wallet — building a guild is a guild activity (same sink as the
# legacy Timber-to-treasury nodes). Per-guild instanced: the scene is shared,
# but GuildManager.current identifies the guild, so each guild's stockpile is
# its own.
#
# Reachable only via the Resource Zone Portal in the Guild House (gated on
# being in a guild). Return via the in-world portal or the HUD back button.
# =============================================================================

const GUILD_HOUSE_SCENE_PATH := "res://scenes/world/guild_house.tscn"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: Node3D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _dialogue_timer: float = 0.0
var _active_interactable: Interactable = null

# Dig HUD (the protagonist's gauge, rebuilt here like the delve demo).
var _dig_bar: ProgressBar = null
var _dig_label: Label = null
var _res_label: Label = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)
	_update_region_label()
	_update_status()
	_build_dig_hud()
	if protagonist != null:
		protagonist.set_physics_process(true)
		# Phase 2 — route a full dig gauge into Ore for the guild pool instead of
		# a personal-wallet Brick. The handler returns whether it banked.
		protagonist.dig_harvest_handler = Callable(self, "_harvest_ore")
	var g_mgr = get_node_or_null("/root/GuildManager")
	if g_mgr != null:
		g_mgr.guild_updated.connect(func(_d): _refresh_resource_label())
	_refresh_resource_label()


func _on_back_pressed() -> void:
	if ResourceLoader.exists(GUILD_HOUSE_SCENE_PATH):
		get_tree().change_scene_to_file(GUILD_HOUSE_SCENE_PATH)


func _update_region_label() -> void:
	if region_label == null:
		return
	var g_mgr = get_node_or_null("/root/GuildManager")
	var gname: String = "Your Guild" if g_mgr == null or g_mgr.current == null else g_mgr.current.name
	region_label.text = "⛏️ %s   (Guild Resource Zone)" % gname


func _update_status() -> void:
	if status_label != null:
		status_label.text = "Resource Zone — E = chop Stone/Timber, salvage Cloth from ruins. Delve (D) and walk to fill the Ore gauge, E to harvest it. Gathered materials bank to the guild pool."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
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
	_poll_interactables()
	_refresh_dig_hud()
	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false


## The dig gauge lives on the protagonist; keep the HUD bar in sync.
func _refresh_dig_hud() -> void:
	if protagonist == null or _dig_bar == null or _dig_label == null:
		return
	_dig_bar.value = protagonist.dig_fill
	_dig_label.text = "Ore Gauge %d%%" % int(round(protagonist.dig_fill * 100.0))


## Phase 2 harvest sink: a full dig gauge banks 1 Ore into the shared guild pool.
func _harvest_ore() -> bool:
	var g_mgr = get_node_or_null("/root/GuildManager")
	if g_mgr == null or g_mgr.current == null:
		_show_dialogue("Join a guild to bank Ore here.")
		return false
	g_mgr.add_resource("ore", 1)
	_show_dialogue("Harvested Ore — the dig gauge banks to the guild stockpile.")
	return true


## Generic Interactable group poll — the reusable pattern from the hub/house.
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


## Build the dig gauge + guild resource stockpile HUD (runtime VBox, like the
## delve demo's dig panel but showing the shared-pool counts instead of the
## personal-wallet Brick count).
func _build_dig_hud() -> void:
	if not has_node("HUD"):
		return
	var panel := VBoxContainer.new()
	panel.name = "DigPanel"
	panel.anchors_preset = Control.PRESET_BOTTOM_LEFT
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 12
	panel.offset_top = -130
	panel.offset_right = 320
	panel.offset_bottom = -12

	_dig_label = Label.new()
	_dig_label.name = "DigLabel"
	_dig_label.text = "Ore Gauge 0%"
	panel.add_child(_dig_label)

	_dig_bar = ProgressBar.new()
	_dig_bar.name = "DigBar"
	_dig_bar.max_value = 1.0
	_dig_bar.value = 0.0
	_dig_bar.custom_minimum_size = Vector2(260, 14)
	panel.add_child(_dig_bar)

	_res_label = Label.new()
	_res_label.name = "ResLabel"
	_res_label.text = "Stone: 0   Timber: 0   Ore: 0   Cloth: 0"
	panel.add_child(_res_label)

	get_node("HUD").add_child(panel)


func _refresh_resource_label() -> void:
	if _res_label == null:
		return
	var g_mgr = get_node_or_null("/root/GuildManager")
	if g_mgr == null or g_mgr.current == null:
		_res_label.text = "Stone: 0   Timber: 0   Ore: 0   Cloth: 0"
		return
	_res_label.text = "Stone: %d   Timber: %d   Ore: %d   Cloth: %d" % [
		g_mgr.current.get_resource("stone"),
		g_mgr.current.get_resource("timber"),
		g_mgr.current.get_resource("ore"),
		g_mgr.current.get_resource("cloth"),
	]


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 4.5
