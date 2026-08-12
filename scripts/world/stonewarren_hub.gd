extends Control

## Preloaded (not global) so frozen-cache --script test runs resolve it.
const RegionCrossingFx := preload("res://scripts/world/region_crossing_fx.gd")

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
const SupplyCrateDefense := preload("res://scripts/systems/supply_crate_defense.gd")
const MapSystem := preload("res://scripts/systems/map_system.gd")
const DefenseScheduleManager := preload("res://scripts/systems/defense_schedule_manager.gd")
const GuildPortal := preload("res://scripts/world/guild_portal.gd")

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var beacon: ShardBeacon = $SubViewportContainer/SubViewport/World3DStage/ShardBeacon
@onready var elder: StonewarrenElder = $SubViewportContainer/SubViewport/World3DStage/StonewarrenElder
# Kin NPCs 2 & 3 (The Six Kin, Phase 3): the Mirrorfen trader and Kitehollow
# scout. Deliberately untyped (Node3D) so the hub compiles in headless runs
# without the editor's global-class cache; greeting() is dispatched dynamically.
@onready var trader: Node3D = $SubViewportContainer/SubViewport/World3DStage/MirrorfenTrader
@onready var scout: Node3D = $SubViewportContainer/SubViewport/World3DStage/KitehollowScout
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _dialogue_timer: float = 0.0
var _ceremony: Control = null
var _pending_interactable: Node = null


var _map_overlay: Control = null
var _altar_mesh: MeshInstance3D = null
var _excavated_patches: Dictionary = {}
var _supply_crate: Node3D = null
var _defense: SupplyCrateDefense = null

# Slice 4 visual stubs (placeholder only — see _setup_defense_visuals).
var _enemy_visual_root: Node3D = null
var _defense_hud: CanvasLayer = null
var _hud_crate_bar: ProgressBar = null
var _hud_wave_label: Label = null
var _defense_active: bool = false
var _schedule_mgr: DefenseScheduleManager = null
var _schedule_prompted: bool = false
var _crate_choice_ui: CanvasLayer = null
var _quest_accept_ui: CanvasLayer = null
var _camera_follow_enabled: bool = true

func _ready() -> void:
	for btn in [back_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE
	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)

	_setup_map_hud_button()
	_setup_hero_altar_3d()
	_setup_burrow_patches_3d()
	_setup_supply_crate_3d()
	_setup_defense_visuals()

	# Guild Defense weekend-scheduling orchestrator (Friday-noon beacon prompt).
	_schedule_mgr = DefenseScheduleManager.new()
	_schedule_mgr.name = "DefenseScheduleManager"
	add_child(_schedule_mgr)

	_update_region_label()
	_update_status()

	# A WildsGate return lands the player back at the wall they exited from
	# (per-direction spawn override), not the plaza default.
	_apply_spawn_override()

	# Feed the protagonist and its in-world transform into the unified save so
	# the world "remembers" climb progress, excavated nodes, and where you stood.
	var save_gm := _get_gm()
	if save_gm != null and save_gm.has_method("register_world_state_node") and protagonist != null:
		save_gm.register_world_state_node(protagonist)

	# Region gate feedback: a delve attempt in the safe nation (or any other
	# non-wilds, non-guild land) is refused — tell the player why.
	if protagonist != null and protagonist.has_signal("delve_region_denied"):
		protagonist.delve_region_denied.connect(func():
			_show_dialogue("Stonewarren is safe land — the earth here will not open. Seek the Guild world or the hostile wilds to delve."))

	# Threshold fade-in: a wilds return-gate crossing shows its banner while
	# fading up from the dark (skipped headless).
	if save_gm != null and save_gm.get("crossing_banner") != "":
		RegionCrossingFx.fade_in_and_banner(get_tree().root, save_gm.get("crossing_banner"))
		save_gm.crossing_banner = ""
		# Restore any excavated nodes recorded by a previous session.
		if save_gm.has_method("is_excavated_patch") and save_gm.is_excavated_patch("clay_patch"):
			_excavated_patches["clay_patch"] = true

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


## Place the protagonist at the gate-provided landing spot (e.g. returning from
## the wilds' east fringe lands you inside the east cliff) if one is pending,
## then clear it so it can never fire twice.
func _apply_spawn_override() -> void:
	var gm := _get_gm()
	if gm == null or protagonist == null:
		return
	if gm.has_method("consume_world_spawn_override"):
		var spawn: Vector3 = gm.consume_world_spawn_override()
		if spawn != Vector3.ZERO:
			protagonist.global_position = spawn
			(protagonist as CharacterBody3D).velocity = Vector3.ZERO


func _setup_map_hud_button() -> void:
	var hbox: HBoxContainer = get_node_or_null("HUD/TopPanel/HBoxContainer") as HBoxContainer
	if hbox != null and hbox.get_node_or_null("MapButton") == null:
		var map_btn := Button.new()
		map_btn.name = "MapButton"
		map_btn.text = "🗺️ World Map"
		map_btn.custom_minimum_size = Vector2(130, 40)
		map_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		map_btn.focus_mode = Control.FOCUS_NONE
		map_btn.pressed.connect(_open_world_map)
		hbox.add_child(map_btn)


func _setup_hero_altar_3d() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage != null and stage.get_node_or_null("HeroAltar") == null:
		var altar := Node3D.new()
		altar.name = "HeroAltar"
		altar.position = Vector3(0, 0, -8)

		var ped := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.2
		cyl.bottom_radius = 1.6
		cyl.height = 0.8
		ped.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.48, 0.38, 0.28)
		mat.roughness = 0.7
		ped.material_override = mat
		ped.position = Vector3(0, 0.4, 0)
		altar.add_child(ped)

		var orb := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.45
		sph.height = 0.9
		orb.mesh = sph
		var orb_mat := StandardMaterial3D.new()
		orb_mat.albedo_color = Color(0.85, 0.55, 0.22, 0.85)
		orb_mat.emission_enabled = true
		orb_mat.emission = Color(0.9, 0.6, 0.2)
		orb_mat.emission_energy_multiplier = 2.0
		orb.material_override = orb_mat
		orb.position = Vector3(0, 1.2, 0)
		altar.add_child(orb)

		var label := Label3D.new()
		label.text = "Hero Gift Altar"
		label.position = Vector3(0, 2.0, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 32
		altar.add_child(label)

		stage.add_child(altar)


func _setup_burrow_patches_3d() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage != null and stage.get_node_or_null("BurrowPatches") == null:
		var root := Node3D.new()
		root.name = "BurrowPatches"

		var patch1 := MeshInstance3D.new()
		patch1.name = "SoftClayPatch"
		var cyl1 := CylinderMesh.new()
		cyl1.top_radius = 2.5
		cyl1.bottom_radius = 2.5
		cyl1.height = 0.05
		patch1.mesh = cyl1
		var m1 := StandardMaterial3D.new()
		m1.albedo_color = Color(0.32, 0.22, 0.12)
		m1.roughness = 1.0
		patch1.material_override = m1
		patch1.position = Vector3(-10, 0.03, 4)
		root.add_child(patch1)

		# If a previous session already mined this patch, show it depleted so
		# the world visibly "remembers" the excavation (save-backed state).
		var gm := _get_gm()
		if gm != null and gm.has_method("is_excavated_patch") and gm.is_excavated_patch("clay_patch"):
			m1.albedo_color = Color(0.18, 0.13, 0.08)
			m1.roughness = 0.9

		var l1 := Label3D.new()
		l1.text = "Soft Clay Patch (Delve Area)"
		l1.position = Vector3(-10, 1.2, 4)
		l1.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l1.font_size = 24
		l1.modulate = Color(0.9, 0.8, 0.5)
		root.add_child(l1)

		stage.add_child(root)


func _setup_supply_crate_3d() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage != null and stage.get_node_or_null("SupplyCrate") == null:
		var crate := Node3D.new()
		crate.name = "SupplyCrate"
		crate.position = Vector3(0, 0, 0)

		var box := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(1.6, 1.6, 1.6)
		box.mesh = cube
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.4, 0.2)
		mat.roughness = 0.6
		box.material_override = mat
		box.position = Vector3(0, 0.8, 0)
		crate.add_child(box)

		var label := Label3D.new()
		label.text = "Supply Crate"
		label.position = Vector3(0, 2.2, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		crate.add_child(label)

		stage.add_child(crate)
	_supply_crate = stage.get_node_or_null("SupplyCrate") if stage != null else null


# Slice 4 placeholder visuals: a 3D container for per-enemy boxes and a CanvasLayer
# HUD (crate HP bar + wave counter). Hidden until a defense run starts.
func _setup_defense_visuals() -> void:
	var stage := get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage != null and stage.get_node_or_null("DefenseEnemies") == null:
		_enemy_visual_root = Node3D.new()
		_enemy_visual_root.name = "DefenseEnemies"
		stage.add_child(_enemy_visual_root)

	_defense_hud = CanvasLayer.new()
	_defense_hud.name = "DefenseHUD"
	_defense_hud.layer = 20
	var panel := Panel.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size = Vector2(0, 64)
	panel.size = Vector2(get_viewport().size.x if get_viewport() != null else 1920, 64)
	_defense_hud.add_child(panel)

	_hud_wave_label = Label.new()
	_hud_wave_label.position = Vector2(16, 18)
	_hud_wave_label.add_theme_font_size_override("font_size", 22)
	panel.add_child(_hud_wave_label)

	_hud_crate_bar = ProgressBar.new()
	_hud_crate_bar.position = Vector2(220, 20)
	_hud_crate_bar.size = Vector2(360, 26)
	_hud_crate_bar.max_value = 1.0
	_hud_crate_bar.show_percentage = false
	panel.add_child(_hud_crate_bar)

	var crate_text := Label.new()
	crate_text.text = "Crate"
	crate_text.position = Vector2(170, 22)
	crate_text.add_theme_font_size_override("font_size", 18)
	panel.add_child(crate_text)

	_defense_hud.visible = false
	add_child(_defense_hud)


func _update_region_label() -> void:
	if region_label == null:
		return
	var wm = _get_gm().world_manager if _get_gm() != null else null
	if wm != null:
		region_label.text = "🏠 %s   (Safe Zone)" % wm.get_current_region_name()


func _update_status() -> void:
	if status_label != null:
		status_label.text = "Stonewarren — WASD to walk. SPACE = Delve burrowing; burrow into a cliff/root wall and hold W to climb (S down, SPACE drops). E = interact with Warden Cinder, Rill the Trader, Wisp the Scout, Beacon, or Hero Altar."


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

	if protagonist != null:
		protagonist.summon_hero()

	if beacon != null:
		beacon.light_now()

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
	if _ceremony != null and is_instance_valid(_ceremony):
		_ceremony.queue_free()
		_ceremony = null
	if protagonist != null:
		protagonist.set_physics_process(true)


# --- Slice 4: Solo Supply Crate Defense ---------------------------------------
# Single-lane, solo loop. Difficulty scales by how many guild members opted in
# for the weekend (GuildManager.current.members), per the v1 plan. No networking.
func _launch_defense() -> void:
	if protagonist != null:
		protagonist.set_physics_process(false)
	if _defense != null and is_instance_valid(_defense):
		_defense.queue_free()
	_defense = SupplyCrateDefense.new()
	add_child(_defense)

	var gm := _get_gm()
	var team: Array = gm.team if (gm != null and gm.team.size() > 0) else []
	var elements: Array = []
	if gm != null and gm.has_method("get_team_elements"):
		elements = gm.get_team_elements()
	if elements.is_empty():
		elements = [ElementData.Element.TERRA]
	var region: String = gm.get_current_region_id() if gm != null else "stonewarren"

	# Opted-in turnout: this guild member's own session, scaled by guild roster
	# who opted in for the weekend (v1 uses full member count as the proxy).
	var opted_in: int = 1
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr != null and guild_mgr.current != null:
		opted_in = guild_mgr.current.member_count()

	var wallet = gm.wallet if gm != null else null
	_defense.configure(opted_in, "Normal", region, team, elements, wallet, null)
	_defense.defense_ended.connect(_on_defense_ended)
	_defense.start_defense()
	_begin_defense_camera()
	_show_dialogue("Supply Crate Defense started! Waves: %d. Defend until the crate falls or all waves clear." % _defense.get_total_waves())
	if protagonist != null:
		protagonist.set_physics_process(true)



# --- Crate interaction: weekend gate + in-guild choice (Section 21 follow-up) ---
# Mirrors the GuildDefenseTrigger weekend gate (MapSystem._is_weekend). Off-window
# shows the same "opens Saturday and Sunday" message instead of launching.
# Injectable override for deterministic tests (1..7, -1 = live clock).
var _override_weekday: int = -1

func _is_weekend_now() -> bool:
	if _override_weekday >= 1 and _override_weekday <= 7:
		return MapSystem._is_weekend(_override_weekday)
	# Live Godot weekday is 0=Sun..6=Sat; normalize into 1=Mon..7=Sun so the
	# real clock agrees with an injected override and Sunday counts as weekend.
	var d := Time.get_datetime_dict_from_system()
	return MapSystem._is_weekend(7 if int(d.get("weekday", 1)) <= 0 else int(d.get("weekday", 1)))

# Pure gate decision (testable without launching defense):
#   "off_window" -> weekend gate blocks; "solo" -> launch straight; "choice" -> ask.
func _crate_gate_result() -> String:
	if not _is_weekend_now():
		return "off_window"
	var gm = get_node_or_null("/root/GuildManager")
	var in_guild: bool = gm != null and gm.current != null
	if not in_guild:
		return "solo"
	return "choice"

func _on_crate_interact() -> void:
	var result := _crate_gate_result()
	if result == "off_window":
		_show_dialogue("Supply Crate Defense is a weekend event � it opens Saturday and Sunday. Check back then!")
		return
	if result == "solo":
		# Guildless players: straight to solo defense, unchanged behavior.
		_launch_defense()
		return
	_show_crate_choice()

# Choice prompt: Defend Solo vs Defend in Guild World. Solo = today's behavior
# (weekend-gated). Guild World = teleport via GuildPortal's scene-load path.
func _show_crate_choice() -> void:
	# Reuse the dialogue panel for the prompt; the two responses are buttons added
	# to a small choice HUD so the player picks without a second scene.
	_show_dialogue("Defend the Supply Crate � solo, or head to your Guild House to defend there?")
	_open_crate_choice_ui()

func _open_crate_choice_ui() -> void:
	if _crate_choice_ui != null and is_instance_valid(_crate_choice_ui):
		return
	_crate_choice_ui = CanvasLayer.new()
	_crate_choice_ui.name = "CrateChoiceUI"
	_crate_choice_ui.layer = 22
	var panel := Panel.new()
	panel.position = Vector2(660, 520)
	panel.custom_minimum_size = Vector2(600, 120)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	var solo := Button.new(); solo.text = "Defend Solo"; solo.focus_mode = Control.FOCUS_NONE
	solo.pressed.connect(func():
		_close_crate_choice_ui()
		_launch_defense()
	)
	var guild := Button.new(); guild.text = "Defend in Guild World"; guild.focus_mode = Control.FOCUS_NONE
	guild.pressed.connect(func():
		_close_crate_choice_ui()
		_travel_to_guild_house()
	)
	vbox.add_child(solo)
	vbox.add_child(guild)
	panel.add_child(vbox)
	_crate_choice_ui.add_child(panel)
	add_child(_crate_choice_ui)

func _close_crate_choice_ui() -> void:
	if _crate_choice_ui != null and is_instance_valid(_crate_choice_ui):
		_crate_choice_ui.queue_free()
	_crate_choice_ui = null

# Teleport to the Guild House World reusing GuildPortal's exact scene-load path.
# Does NOT auto-launch guild defense � the player reaches the trigger normally.
func _travel_to_guild_house() -> void:
	var gm = _get_gm()
	if gm != null and gm.wallet != null:
		gm.wallet.save_progress()
	if ResourceLoader.exists(GuildPortal.GUILD_HOUSE_SCENE):
		get_tree().change_scene_to_file(GuildPortal.GUILD_HOUSE_SCENE)

# Throttled Friday-noon beacon prompt (once per Friday). Delegates to the
# DefenseScheduleManager which shows the in-fiction choice + handles vote/pref.
func _maybe_friday_schedule_prompt() -> void:
	if _schedule_mgr == null or _schedule_prompted:
		return
	var slots := _schedule_mgr.maybe_trigger_friday_prompt()
	if slots.is_empty():
		return
	_schedule_prompted = true
	_schedule_mgr.show_schedule_prompt(func(_slot): pass)

func _on_defense_ended(victory: bool, waves_survived: int, total_waves: int) -> void:
	var msg: String = "Defense %s! Survived %d/%d waves." % ["WON" if victory else "LOST", waves_survived, total_waves]
	_show_dialogue(msg)
	_end_defense_camera()
	if _defense != null and is_instance_valid(_defense):
		_defense.queue_free()
		_defense = null


# --- Slice 4 placeholder camera + visual sync --------------------------------
# On defense start: park the player beside the crate and aim the camera down the
# lane (the assault runs from +Z toward the crate at the origin) so the base is
# in view without the player having to spin the camera manually.
func _begin_defense_camera() -> void:
	_defense_active = true
	_camera_follow_enabled = false
	if protagonist != null:
		protagonist.global_position = Vector3(4.0, 0.0, 6.0)
	if camera_3d != null:
		camera_3d.global_position = Vector3(10.0, 9.0, 16.0)
		camera_3d.look_at(Vector3(0, 0.8, 6.0), Vector3(0, 1, 0))
	if _defense_hud != null:
		_defense_hud.visible = true
		_sync_defense_visuals()


func _end_defense_camera() -> void:
	_defense_active = false
	_camera_follow_enabled = true
	if _defense_hud != null:
		_defense_hud.visible = false
	_clear_enemy_visuals()


# Sync a colored box per live enemy (keyed by the enemy Dictionary's instance
# id) and refresh the HUD crate/wave readouts. Placeholder only.
func _sync_defense_visuals() -> void:
	if _defense == null or not is_instance_valid(_defense):
		return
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
			mat.albedo_color = ElementData.get_color(int(e["element"]))
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = 0.4
			box.material_override = mat
			_enemy_visual_root.add_child(box)
		if box != null:
			box.global_position = e["pos"] + Vector3(0, 0.7, 0)
	# Remove boxes for enemies that are gone.
	if _enemy_visual_root != null:
		for child in _enemy_visual_root.get_children():
			var id_str: String = child.name.trim_prefix("Enemy")
			if not seen.has(int(id_str)):
				child.queue_free()

	if _hud_crate_bar != null and _hud_wave_label != null:
		var hp: float = _defense.get_crate_hp()
		var maxhp: float = _defense.get_crate_max_hp()
		_hud_crate_bar.max_value = maxhp
		_hud_crate_bar.value = hp
		_hud_wave_label.text = "Wave %d / %d" % [_defense.get_wave(), _defense.get_total_waves()]


func _clear_enemy_visuals() -> void:
	if _enemy_visual_root != null:
		for child in _enemy_visual_root.get_children():
			child.queue_free()


func _open_world_map() -> void:
	if _map_overlay != null and is_instance_valid(_map_overlay):
		return
	var map_scene = load("res://scenes/ui/world_map.tscn")
	if map_scene != null:
		_map_overlay = map_scene.instantiate()
		add_child(_map_overlay)


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if _ceremony != null and is_instance_valid(_ceremony):
		return
	if event.is_action_pressed("ui_cancel"):
		if _map_overlay != null and is_instance_valid(_map_overlay):
			_map_overlay.queue_free()
			_map_overlay = null
		else:
			_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _defense_active and _defense != null and is_instance_valid(_defense):
		_sync_defense_visuals()
	elif camera_3d != null and protagonist != null and _camera_follow_enabled:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
		# Re-aim every frame so the camera pitches to the actual +Y4/+Z7.5
		# offset (~28 deg) instead of keeping the stage's baked 18 deg basis.
		# Without this the protagonist drifts toward the bottom of frame.
		camera_3d.look_at(protagonist.global_position + Vector3(0, 0.9, 0), Vector3(0, 1, 0))

	_check_interactions()
	_maybe_friday_schedule_prompt()

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false

	# Keep the unified save's world-state envelope current: where the player is
	# standing and which region they're in, so a reload drops them back exactly.
	var gm := _get_gm()
	if gm != null and protagonist != null and gm.has_method("register_world_state_node"):
		gm.world_player_position = protagonist.global_position
		if protagonist.has_method("get_rotation"):
			gm.world_player_facing = protagonist.rotation.y
		var rid: String = gm.get_current_region_id() if gm.has_method("get_current_region_id") else ""
		if rid != null:
			gm.world_region_id = rid


func _check_interactions() -> void:
	if protagonist == null:
		return

	var ppos := protagonist.global_position
	var prompt_text := ""
	var target_action := ""

	# Check Elder
	if elder != null and ppos.distance_to(elder.global_position) < 3.0:
		prompt_text = "[E] Speak with Warden Cinder"
		target_action = "elder"

	# Check Mirrorfen Trader (kin 2/6)
	elif trader != null and ppos.distance_to(trader.global_position) < 3.0:
		prompt_text = "[E] Speak with Rill the Trader"
		target_action = "trader"

	# Check Kitehollow Scout (kin 3/6)
	elif scout != null and ppos.distance_to(scout.global_position) < 3.0:
		prompt_text = "[E] Speak with Wisp the Scout"
		target_action = "scout"

	# Check Beacon
	elif beacon != null and ppos.distance_to(beacon.global_position) < 3.2:
		prompt_text = "[E] Interact with Shard Beacon (Open Map)"
		target_action = "beacon"

	# Check Hero Altar
	elif ppos.distance_to(Vector3(0, 0, -8)) < 3.2:
		prompt_text = "[E] Inspect Hero Gift Altar"
		target_action = "altar"

	# Check Supply Crate (Solo Defense — Slice 4)
	elif _supply_crate != null and ppos.distance_to(_supply_crate.global_position) < 3.5:
		if _defense != null and _defense.is_running():
			prompt_text = "Supply Crate Defense in progress..."
		else:
			prompt_text = "[E] Defend the Supply Crate"
		target_action = "crate"

	# Check Soft Clay Burrow Patch
	elif ppos.distance_to(Vector3(-10, 0, 4)) < 3.5:
		if protagonist.is_delving:
			prompt_text = "⛏️ Sub-surface Excavation Active (Clay Patch)"
			if not _excavated_patches.get("clay_patch", false):
				_excavate_patch("clay_patch")
		else:
			prompt_text = "[SPACE] Delve into Soft Clay Patch"
		target_action = "clay"

	# --- Reusable Interactable group poll (Guild Portal, etc.) ---
	# The legacy objects above keep their hardcoded checks; any NEW interactable
	# (GuildPortal) is polled here instead of adding another elif branch. Only
	# considered when no legacy target already claimed the prompt.
	if target_action.is_empty():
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
		if best != null:
			prompt_text = best.prompt_text
			# Stash the node so the interact handler below can fire it.
			_pending_interactable = best

	if interact_prompt != null:
		interact_prompt.visible = not prompt_text.is_empty()
		interact_prompt.text = prompt_text

	if not target_action.is_empty() and Input.is_action_just_pressed("char_interact"):
		match target_action:
			"elder":
				interact_elder_now()
			"trader":
				if trader != null:
					_show_dialogue(trader.greeting())
			"scout":
				if scout != null:
					_show_dialogue(scout.greeting())
			"beacon":
				if beacon != null:
					beacon.light_now()
				_open_world_map()
			"altar":
				_launch_ceremony()
			"crate":
				if _defense == null or not _defense.is_running():
					_launch_defense()
	elif _pending_interactable != null and _pending_interactable.is_active() and Input.is_action_just_pressed("char_interact"):
		_pending_interactable.try_interact()
	_pending_interactable = null


func _excavate_patch(patch_id: String) -> void:
	_excavated_patches[patch_id] = true
	var gm := _get_gm()
	if gm != null and gm.has_method("set_excavated_patch"):
		gm.set_excavated_patch(patch_id, true)
	if gm != null and gm.wallet != null:
		# PlayerWallet's canonical grant paths: add_coins() for soft currency and
		# apply_drop() for element shards (there is no add_hero_shards helper).
		gm.wallet.add_coins(250)
		gm.wallet.apply_drop({"shard_element": ElementData.Element.TERRA, "shard_count": 3})
	_show_dialogue("⛏️ Excavation Success! Unearthed 250 Coins and 3 Terra Shards from Stonewarren clay.")


# =============================================================================
# "First Roamer" quest (2026-08-11 L2 slice) — hook -> accept -> objective
# (best a Hollow Wilds roamer, see feral_roamer.gd) -> report-back reward.
# Dialogue lives in the Elder; the hub owns the accept choice and the grant.
# =============================================================================

## Public elder interaction entry point: hook + accept choice before the quest,
## progress/report-back + reward afterwards. Also the headless test seam (tests
## call this instead of synthesizing input).
func interact_elder_now() -> void:
	if elder == null:
		return
	var gm := _get_gm()
	var accepted: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false)
	if not accepted:
		_show_dialogue(elder.greeting())
		_open_quest_accept_ui()
		return
	var done: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false)
	var rewarded: bool = gm != null and gm.get_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, false)
	if done and not rewarded:
		_grant_first_roamer_reward()
	_show_dialogue(elder.greeting())


## Accept the "First Roamer" quest (accept button + tests). Idempotent.
func accept_first_roamer_quest() -> void:
	var gm := _get_gm()
	if gm != null:
		gm.set_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, true)
	_close_quest_accept_ui()
	_show_dialogue(elder.greeting())


## Crate-style two-button accept choice, no new UI scene (mirrors
## _open_crate_choice_ui). Reused dialogue panel + a small button HUD.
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
	face.focus_mode = Control.FOCUS_NONE
	face.pressed.connect(accept_first_roamer_quest)
	var wait := Button.new()
	wait.text = "Not yet"
	wait.focus_mode = Control.FOCUS_NONE
	wait.pressed.connect(_close_quest_accept_ui)
	vbox.add_child(face)
	vbox.add_child(wait)
	panel.add_child(vbox)
	_quest_accept_ui.add_child(panel)
	add_child(_quest_accept_ui)


func _close_quest_accept_ui() -> void:
	if _quest_accept_ui != null and is_instance_valid(_quest_accept_ui):
		_quest_accept_ui.queue_free()
	_quest_accept_ui = null


## Report-back reward, clay-patch precedent (250 Coins + 3 Terra Shards).
func _grant_first_roamer_reward() -> void:
	var gm := _get_gm()
	if gm != null and gm.wallet != null:
		gm.wallet.add_coins(250)
		gm.wallet.apply_drop({"shard_element": ElementData.Element.TERRA, "shard_count": 3})
	if gm != null:
		gm.set_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, true)


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 4.5
