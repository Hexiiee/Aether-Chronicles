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
const GuildDefense := preload("res://scripts/world/guild_defense.gd")
const GuildBuilder := preload("res://scripts/world/guild_builder.gd")
const GuildResourceNode := preload("res://scripts/world/guild_resource_node.gd")
const GuildPlotExpander := preload("res://scripts/world/guild_plot_expander.gd")
const ElementData := preload("res://scripts/systems/element_data.gd")

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: Node3D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var guild_ground: StaticBody3D = $SubViewportContainer/SubViewport/World3DStage/GuildGround
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _dialogue_timer: float = 0.0
var _camera_follow_enabled: bool = true
var _active_interactable: Interactable = null

# Guild Defense event (subclasses SupplyCrateDefense). Created on demand when the
# player interacts with the defendable structure; drives its own real-time loop.
var _defense: GuildDefense = null
var _defense_active: bool = false
var _defense_hud: CanvasLayer = null
var _hud_struct_bar: ProgressBar = null
var _hud_wave_label: Label = null
var _enemy_visual_root: Node3D = null

# Free-form builder (grey-box placement system). Created on entry; bound to the
# World3DStage so placed buildings persist per guild id.
var _builder: GuildBuilder = null
var _build_hud: CanvasLayer = null
var _build_palette: VBoxContainer = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)
	_update_region_label()
	_update_status()
	_setup_defense_visuals()
	_apply_plot_tier(GuildPlotExpander.load_tier(_own_guild_id()))
	_setup_builder()
	_wire_plot_expander()
	if protagonist != null:
		protagonist.set_physics_process(true)


func _on_back_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		gm.wallet.save_progress()
	if _builder != null and _builder.is_in_build_mode():
		_builder.exit_build_mode()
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
	if _builder != null and _builder.is_in_build_mode():
		if event.is_action_pressed("ui_cancel"):
			_builder.exit_build_mode()
			_refresh_build_hud()
			get_viewport().set_input_as_handled()
		elif event.is_action_just_pressed("char_interact"):
			var placed := _builder.confirm_placement()
			if placed == null:
				_show_dialogue("Can't place there — blocked or out of bounds.")
			else:
				_show_dialogue("Placed a %s. (Esc exits build mode.)" % _builder.get_piece_label(_builder.get_selected_piece()))
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_camera_follow_enabled = false
	if camera_3d != null and protagonist != null and _camera_follow_enabled:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
		# Re-aim every frame so the camera pitches to the actual +Y4/+Z7.5
		# offset (~28 deg) instead of keeping the stage's baked 18 deg basis.
		# Without this the protagonist drifts toward the bottom of frame.
		# Guard the look basis (see guild_district_world.gd): skip look_at when
		# the camera is (near) directly above the aim to avoid a zero-determinant
		# basis / "det == 0" engine assertion.
		var _cam_aim := protagonist.global_position + Vector3(0, 0.9, 0)
		var _cam_to := _cam_aim - camera_3d.global_position
		if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
			camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))
	_poll_interactables()
	_tick_defense()
	if _builder != null and _builder.is_in_build_mode():
		_builder._process(delta)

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


# -----------------------------------------------------------------------------
# GUILD DEFENSE EVENT — reuses the SupplyCrateDefense real-time wave engine via
# the GuildDefense subclass. One player defends the guild structure; difficulty
# scales by the guild's opted-in roster count. Triggered by GuildDefenseTrigger.
# -----------------------------------------------------------------------------

func _setup_defense_visuals() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage == null:
		return
	if stage.get_node_or_null("DefenseEnemies") == null:
		_enemy_visual_root = Node3D.new()
		_enemy_visual_root.name = "DefenseEnemies"
		stage.add_child(_enemy_visual_root)
	else:
		_enemy_visual_root = stage.get_node_or_null("DefenseEnemies")

	if _defense_hud == null:
		_defense_hud = CanvasLayer.new()
		_defense_hud.name = "GuildDefenseHUD"
		_defense_hud.layer = 20
		var panel := Panel.new()
		panel.name = "Bar"
		panel.position = Vector2(40, 100)
		panel.custom_minimum_size = Vector2(360, 60)
		_hud_struct_bar = ProgressBar.new()
		_hud_struct_bar.name = "StructBar"
		_hud_struct_bar.custom_minimum_size = Vector2(320, 22)
		_hud_struct_bar.position = Vector2(20, 14)
		_hud_struct_bar.max_value = 100.0
		_hud_struct_bar.value = 100.0
		panel.add_child(_hud_struct_bar)
		_hud_wave_label = Label.new()
		_hud_wave_label.name = "WaveLabel"
		_hud_wave_label.position = Vector2(20, 36)
		panel.add_child(_hud_wave_label)
		_defense_hud.add_child(panel)
		_defense_hud.visible = false
		add_child(_defense_hud)


# -----------------------------------------------------------------------------
# GUILD FREE-FORM BUILDER — grey-box placement system (GuildBuilder).
# Triggered by GuildBuildTrigger; reuses the same Interactable pattern.
# -----------------------------------------------------------------------------

func _own_guild_id() -> String:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr != null and guild_mgr.current != null:
		return guild_mgr.current.guild_id
	return "noguild"


func _setup_builder() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	var subvp := get_node_or_null("SubViewportContainer/SubViewport")
	if stage == null or subvp == null:
		return
	var gid := _own_guild_id()

	_builder = GuildBuilder.new()
	_builder.name = "GuildBuilder"
	add_child(_builder)

	# Obstacles: anything already in the world the player shouldn't build on.
	var obstacles: Array = []
	for n in stage.get_children():
		if n is Node3D and (n is GuildResourceNode or n.name == "BuildPad" or n.name == "GuildDefenseTrigger"):
			obstacles.append({"pos": n.global_position, "radius": 1.5})
	# Bind with the plot's expanded buildable extents (tier-driven), so a grown
	# plot actually lets the player build further out.
	var spec: Dictionary = GuildPlotExpander.tier_spec(GuildPlotExpander.load_tier(gid))
	_builder.bind(stage, camera_3d, subvp, gid, obstacles, float(spec["build_half_x"]), float(spec["build_half_z"]))
	_builder.build_mode_changed.connect(func(_a, _p): _refresh_build_hud())
	_builder.piece_placed.connect(func(_id, _pos): _refresh_build_hud())

	_setup_build_hud()


## Phase 2 — plot expansion: resize the physical ground + collision to the tier's
## half-extents and re-bind the builder so its buildable bounds match. Called on
## entry (restores a persisted tier) and on each GuildPlotExpander expansion.
func _apply_plot_tier(tier: int) -> void:
	var spec: Dictionary = GuildPlotExpander.tier_spec(tier)
	var gx: float = float(spec["ground_half_x"]) * 2.0
	var gz: float = float(spec["ground_half_z"]) * 2.0
	if guild_ground != null:
		var mi := guild_ground.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if mi != null:
			var m := BoxMesh.new()
			m.size = Vector3(gx, 0.4, gz)
			mi.mesh = m
		var cs := guild_ground.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if cs != null:
			var s := BoxShape3D.new()
			s.size = Vector3(gx, 0.4, gz)
			cs.shape = s
	if _builder != null:
		_builder._ground_half_x = float(spec["build_half_x"])
		_builder._ground_half_z = float(spec["build_half_z"])


## Phase 2 — hook the placed PlotExpander's expansion signal so the ground +
## builder grow the moment a tier is paid for (no reload required).
func _wire_plot_expander() -> void:
	var expander = get_node_or_null("SubViewportContainer/SubViewport/World3DStage/PlotExpander")
	if expander != null and expander.has_signal("plot_expanded"):
		expander.plot_expanded.connect(_apply_plot_tier)


func _setup_build_hud() -> void:
	if _build_hud != null:
		return
	_build_hud = CanvasLayer.new()
	_build_hud.name = "GuildBuildHUD"
	_build_hud.layer = 21
	_build_hud.visible = false

	var panel := Panel.new()
	panel.name = "Palette"
	panel.position = Vector2(40, 180)
	panel.custom_minimum_size = Vector2(240, 60)
	_build_palette = VBoxContainer.new()
	_build_palette.name = "Pieces"
	_build_palette.add_theme_constant_override("separation", 6)
	panel.add_child(_build_palette)

	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "Pick a piece, move cursor, [E] place, [Esc] exit"
	hint.position = Vector2(0, 34)
	panel.add_child(hint)

	_build_hud.add_child(panel)
	add_child(_build_hud)


## Called by GuildBuildTrigger when the player interacts with the build station.
func _launch_guild_build() -> void:
	if _builder == null:
		return
	# Default to the first piece so entering build mode is immediate.
	var first_id: String = _builder.get_piece_ids()[0] if _builder.get_piece_ids().size() > 0 else ""
	if first_id == "":
		return
	_builder.enter_build_mode(first_id)
	_refresh_build_hud()
	_show_dialogue("Build Mode: %s selected. Move the cursor, [E] to place, [Esc] to exit." % _builder.get_piece_label(first_id))


func _refresh_build_hud() -> void:
	if _build_hud == null or _build_palette == null or _builder == null:
		return
	var active := _builder.is_in_build_mode()
	_build_hud.visible = active
	if not active:
		return
	# Rebuild the palette each refresh so the selected piece is highlighted.
	for c in _build_palette.get_children():
		c.queue_free()
	var selected := _builder.get_selected_piece()
	for pid in _builder.get_piece_ids():
		var btn := Button.new()
		btn.text = _builder.get_piece_label(pid)
		btn.focus_mode = Control.FOCUS_NONE
		if pid == selected:
			btn.text = "> " + btn.text
		btn.pressed.connect(func():
			_builder.enter_build_mode(pid)
			_refresh_build_hud()
		)
		_build_palette.add_child(btn)


func _launch_guild_defense() -> void:
	if _defense_active:
		return
	if protagonist != null:
		protagonist.set_physics_process(false)
	if _defense != null and is_instance_valid(_defense):
		_defense.queue_free()
	_defense = GuildDefense.new()
	add_child(_defense)

	var gm := get_node_or_null("/root/GameManager")
	var team: Array = gm.team if (gm != null and gm.team.size() > 0) else []
	var elements: Array = []
	if gm != null and gm.has_method("get_team_elements"):
		elements = gm.get_team_elements()
	if elements.is_empty():
		elements = [ElementData.Element.TERRA]
	var region: String = gm.get_current_region_id() if gm != null else "guild_house"

	# Opted-in roster proxy: full guild member count (no weekend-flag model yet).
	var opted_in: int = 1
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr != null and guild_mgr.current != null:
		opted_in = guild_mgr.current.member_count()

	var wallet = gm.wallet if gm != null else null
	_defense.configure(opted_in, "Normal", region, team, elements, wallet, null)
	_defense.defense_ended.connect(_on_guild_defense_ended)
	_defense.start_defense()
	_begin_defense_camera()
	_show_dialogue("Guild Defense started! Waves: %d. Defend the structure until it falls or all waves clear." % _defense.get_total_waves())
	if protagonist != null:
		protagonist.set_physics_process(true)


func _on_guild_defense_ended(victory: bool, waves_survived: int, total_waves: int) -> void:
	var msg: String = "Guild Defense %s! Survived %d/%d waves." % ["WON" if victory else "LOST", waves_survived, total_waves]
	_show_dialogue(msg)
	_end_defense_camera()
	if _defense != null and is_instance_valid(_defense):
		_defense.queue_free()
		_defense = null


func _begin_defense_camera() -> void:
	_defense_active = true
	_camera_follow_enabled = false
	if protagonist != null:
		protagonist.global_position = Vector3(4.0, 0.0, 6.0)
	if camera_3d != null:
		camera_3d.global_position = Vector3(10.0, 9.0, 16.0)
		# Guard the look basis (see guild_district_world.gd): skip look_at when
		# the aim is (near) directly below the camera to avoid a zero-determinant
		# basis / "det == 0" engine assertion.
		var _cam_aim := Vector3(0, 0.8, 6.0)
		var _cam_to := _cam_aim - camera_3d.global_position
		if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
			camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))
	if _defense_hud != null:
		_defense_hud.visible = true
		_sync_defense_visuals()


func _end_defense_camera() -> void:
	_defense_active = false
	_camera_follow_enabled = true
	if _defense_hud != null:
		_defense_hud.visible = false
	_clear_enemy_visuals()


func _sync_defense_visuals() -> void:
	if _defense == null or not is_instance_valid(_defense):
		return
	if _hud_struct_bar != null:
		_hud_struct_bar.max_value = _defense.get_structure_max_hp()
		_hud_struct_bar.value = _defense.get_structure_hp()
	if _hud_wave_label != null:
		_hud_wave_label.text = "Wave %d / %d" % [_defense.get_wave(), _defense.get_total_waves()]
	var snap: Array = _defense.get_enemy_snapshot()
	var seen := {}
	for s in snap:
		var e: Dictionary = s
		var key: int = e["ref"].hash()
		seen[key] = true
		var box: MeshInstance3D = _enemy_visual_root.get_node_or_null("Enemy%d" % key) if _enemy_visual_root != null else null
		if box == null and _enemy_visual_root != null:
			box = MeshInstance3D.new()
			box.name = "Enemy%d" % key
			var cube := BoxMesh.new()
			cube.size = Vector3(1.0, 1.4, 1.0)
			box.mesh = cube
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.8, 0.2, 0.2)
			box.material_override = mat
			_enemy_visual_root.add_child(box)
		if box != null:
			box.global_position = e["pos"]
	if _enemy_visual_root != null:
		for child in _enemy_visual_root.get_children():
			if not seen.has(child.name.to_int()) and child.name.begins_with("Enemy"):
				child.queue_free()


func _clear_enemy_visuals() -> void:
	if _enemy_visual_root != null:
		for child in _enemy_visual_root.get_children():
			child.queue_free()


## Drive defense visuals while the event is live (called from _process).
func _tick_defense() -> void:
	if _defense_active and _defense != null and is_instance_valid(_defense):
		_sync_defense_visuals()


## Fallback dialogue used by Interactables that can't find a closer _show_dialogue.
func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 4.5
