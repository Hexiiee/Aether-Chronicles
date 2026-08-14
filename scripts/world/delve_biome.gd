extends Control

## =============================================================================
## DELVE BIOME — shared controller for the two generated delve destinations
## (delve_grassland / delve_snow). Entered from a DiveGate with a configured
## `destination_scene`; the gate already swapped the scene, so this controller:
##
##   1. SINK-IN: plays the sink-into-the-earth entrance — the protagonist
##      tween-sinks (scale down + Y drop) with a dirt-burst, the screen fades
##      through the earth, and the delve camera settles into the head-only
##      framing. (Snow biome swaps the dirt burst for a snow-puff.)
##   2. HEAD-ONLY: while delving, the camera sits low (≈0.6 m) close to the
##      head, so the ground plane occludes everything below the neck — you see
##      the head + ears poking up, nothing else.
##   3. EAR PHYSICS: the Aetherling's existing velocity-driven ear spring runs
##      floppier in delve stance (protagonist-side; no work needed here).
##   4. SURFACE: a DelveSurfaceGate (Interactable) returns to the dive demo
##      (or whatever `return_scene` says) with a fade-through + gust.
##
## Scene-agnostic data-driven: the zone scene exports biome_name, biome_tint,
## is_snow and return_scene, so the two biome scenes are just data — no copied
## controller logic.
## =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"
const COMBAT_ARENA_SCENE_PATH := "res://scenes/combat/combat_arena.tscn"
## Preloaded (not global) so frozen-cache --script test runs resolve it.
const RegionCrossingFx := preload("res://scripts/world/region_crossing_fx.gd")

## Shown on the crossing banner when the biome opens.
@export var biome_name: String = "Delve"
## Snow biomes swap the dirt burst for a snow puff.
@export var is_snow: bool = false
## Where the SurfaceGate returns (defaults to the dive demo, the scene you
## dived from).
@export var return_scene: String = "res://scenes/world/aetherling_delve_demo.tscn"
## Per-biome tall-grass encounter table: real FeralData resources the
## EncounterMeter eruption draws from (2-3 per fight, same handoff as the
## demo). Empty = fall back to a scan of res://data/ferals/.
@export var encounter_ferals: Array[Resource] = []
## AudioManager bed key for this biome's delve ambience (delve_grass /
## delve_snow / delve_aether — see audio_manager._build_bed). Empty = the
## region bed keeps playing.
@export var ambient_key: String = ""

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
const DelveSurfaceGateScript := preload("res://scripts/world/delve_surface_gate.gd")
@onready var surface_gate: Node = $SubViewportContainer/SubViewport/World3DStage/SurfaceGate

## Head-only camera framing while delving: low + close, aimed at the head, so
## the ground plane fills the frame below the neck.
const HEAD_CAM_OFFSET := Vector3(0.0, 0.62, 1.35)
const HEAD_AIM_HEIGHT := 0.78

var _sink_tween: Tween = null
var _surface_burst: CPUParticles3D = null
var _pending_interactable: Node = null
var _in_combat: bool = false
var _active_arena: Node = null

# Dig-gauge harvest HUD (the delve loop: move while delving to fill the gauge,
# E to bank a Brick/Floor via the PlayerWallet — same Phase 1 loop as the demo).
var _dig_bar: ProgressBar = null
var _dig_label: Label = null
var _brick_label: Label = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)
	if region_label != null:
		region_label.text = "🜂 %s Delve" % biome_name

	# The dive starts in the earth: force Delve Stance (the region gate allows
	# these biome scenes — see protagonist._delve_region_allowed). If the gate
	# ever refuses (headless unit context has no GameManager -> open anyway),
	# the controller just stays surfaced and the sink still plays.
	if protagonist != null and not protagonist.is_delving:
		protagonist.toggle_delve()

	# Surface gate wiring: its `surfaced` signal drives the return threshold.
	if surface_gate != null:
		surface_gate.surfaced.connect(_on_surface)

	# Delve loop: bind the protagonist's dig gauge to a HUD + harvest action.
	_build_dig_hud()

	# Tall-grass encounters: a full EncounterMeter eruption erupts a real Feral
	# into combat (the demo's exact handoff — combat_arena + CombatManager,
	# real FeralData, EnemyLevelScaler through GameManager). This is the same
	# loop the dive demo runs; here it fires inside EVERY delve biome.
	if protagonist != null:
		protagonist.eruption.connect(_on_eruption)

	# Per-biome delve ambience: the biome's own bed over the region bed.
	if not ambient_key.is_empty():
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("set_delve_bed"):
			am.set_delve_bed(ambient_key)

	# Weather: settle the biome's lighting to a deterministic sunny baseline
	# (the autoload builds its emitter against this scene's stage on demand).
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("set_weather"):
		wm.set_weather(wm.Weather.SUNNY, true)

	_play_sink_in()


## The threshold entrance: fade through the earth, sink the protagonist (scale
## down + Y drop) with a dirt/snow burst, then settle the head-only camera.
func _play_sink_in() -> void:
	# Dust/snow puff at the protagonist's feet while the earth closes over.
	if protagonist != null and DisplayServer.get_name() != "headless":
		_surface_burst = _build_burst()
		add_child(_surface_burst)
		_surface_burst.global_position = protagonist.global_position + Vector3(0, 0.05, 0)
		_surface_burst.emitting = true

	# Cross the threshold: fade to dark, sink, fade back up with a banner.
	var root := get_tree().root
	RegionCrossingFx.fade_to_dark(root, 0.25)
	if protagonist != null:
		_sink_tween = create_tween()
		_sink_tween.tween_property(protagonist, "scale", Vector3(0.55, 0.55, 0.55), 0.3) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_sink_tween.parallel().tween_property(protagonist, "global_position:y", -0.18, 0.3) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_sink_tween.tween_callback(func():
			if is_instance_valid(protagonist):
				protagonist.scale = Vector3.ONE
				protagonist.global_position.y = 0.0)
	await get_tree().create_timer(0.3).timeout
	# Guard: the scene can be freed (test teardown) while the entrance plays.
	if not is_inside_tree():
		return
	RegionCrossingFx.fade_in_and_banner(root, "%s Delve" % biome_name, 0.45)

	# Head-only settle: the camera glides down into the low head framing.
	if camera_3d != null and protagonist != null and is_instance_valid(camera_3d) \
			and is_instance_valid(protagonist):
		var cam_tween := create_tween()
		cam_tween.tween_property(camera_3d, "global_position",
			protagonist.global_position + HEAD_CAM_OFFSET, 0.5) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_surface() -> void:
	# Surface threshold: fade through the earth + gust, then back to the host.
	# The return scene is the origin the DiveGate recorded (per-zone return for
	# wilds dive gates), falling back to this scene's default (the demo).
	var root := get_tree().root
	RegionCrossingFx.fade_to_dark(root, 0.3)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("play_gust"):
		gm.play_gust()
	elif get_node_or_null("/root/AudioManager") != null:
		get_node("/root/AudioManager").play_gust()
	var dest := return_scene
	if gm != null and not gm.get("dive_return_scene").is_empty():
		dest = gm.get("dive_return_scene")
	await get_tree().create_timer(0.3).timeout
	if ResourceLoader.exists(dest):
		get_tree().change_scene_to_file(dest)


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Head-only follow: keep the camera pinned to the head framing, re-aimed
	# every frame at the head height (the ground occludes below the neck).
	if camera_3d != null and protagonist != null:
		var target := protagonist.global_position + HEAD_CAM_OFFSET
		camera_3d.global_position = camera_3d.global_position.lerp(target, 6.0 * delta)
		# Guard against a degenerate basis: before the camera lerps off the
		# protagonist's column, the look direction is near-vertical and parallel to
		# `up`, so look_at() yields a zero-determinant basis (Godot prints
		# "det == 0"). Skip those few frames; the previous orientation persists,
		# which is strictly better than a garbage basis.
		var aim := protagonist.global_position + Vector3(0, HEAD_AIM_HEIGHT, 0)
		var to_aim := aim - camera_3d.global_position
		if absf(to_aim.x) > 0.01 or absf(to_aim.z) > 0.01:
			camera_3d.look_at(aim, Vector3(0, 1, 0))

	if not _in_combat:
		_check_interactions()

	if status_label != null and protagonist != null:
		var delving := "DELVING — head above the earth" if protagonist.is_delving else "SURFACED"
		status_label.text = "%s Delve — %s  |  WASD to move, E at the glowing ring to surface" % [biome_name, delving]


## Tall-grass eruption handoff (mirrors aetherling_delve_demo.gd): a full
## EncounterMeter fires a real Feral into combat_arena via CombatManager.
func _on_eruption(encounter_data: Dictionary) -> void:
	_launch_feral_encounter(encounter_data)


## Build a real feral battle from the eruption and switch into the combat
## scene. Returns true if the arena was launched. Falls back to a status note
## if the battle scene or combatants are unavailable, so the loop never
## silently dies.
func _launch_feral_encounter(encounter_data: Dictionary) -> bool:
	if _in_combat:
		return false
	if not ResourceLoader.exists(COMBAT_ARENA_SCENE_PATH):
		_set_status("A Feral erupted — but no battle scene is available.")
		return false

	var arena: Node = load(COMBAT_ARENA_SCENE_PATH).instantiate()
	var combat_manager: CombatManager = arena as CombatManager
	if combat_manager == null:
		arena.queue_free()
		_set_status("A Feral erupted — but the battle failed to start.")
		return false

	var enemy_team := _build_feral_team()
	var player_team := _build_player_team()
	if enemy_team.is_empty() or player_team.is_empty():
		arena.queue_free()
		_set_status("A Feral erupted — not enough combatants to fight.")
		return false

	# Swap the delve view for the battle arena (same path main_menu + demo use).
	if has_node("SubViewportContainer"):
		$SubViewportContainer.visible = false
	if has_node("HUD"):
		$HUD.visible = false
	add_child(arena)
	_active_arena = arena
	_in_combat = true
	_set_status("A Feral erupted from the earth — battle!")

	var region_id := ""
	var difficulty := "Normal"
	var enemy_lvl := 1
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		region_id = gm.world_manager.current_region_id if gm.world_manager != null else ""
		enemy_lvl = gm.resolve_enemy_level(player_team, region_id)
		difficulty = gm.get_selected_difficulty() if gm.has_method("get_selected_difficulty") else "Normal"
	combat_manager.start_combat(player_team, enemy_team, 1, region_id, difficulty, enemy_lvl)
	# Burrow Ambush first-strike: the player's team opens the fight.
	if encounter_data.get("first_strike", false):
		combat_manager.player_first_strike = true

	combat_manager.combat_ended.connect(_on_combat_ended)
	var combat_ui := arena.get_node_or_null("CombatUI")
	if combat_ui != null and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)
	return true


## Restore the delve view once the battle concludes; the player can keep
## burrowing and trigger the next eruption.
func _on_combat_ended(_result: String) -> void:
	if _active_arena != null:
		_active_arena.queue_free()
		_active_arena = null
	_in_combat = false
	if has_node("SubViewportContainer"):
		$SubViewportContainer.visible = true
	if has_node("HUD"):
		$HUD.visible = true
	_set_status("Safe to burrow on — Delve again to hunt more Ferals.")


## 2-3 FeralData drawn from this biome's encounter table (real data, no
## invented stats); falls back to a scan of res://data/ferals/ like the demo.
func _build_feral_team() -> Array:
	var pool: Array = []
	for res in encounter_ferals:
		if res is FeralData:
			pool.append(res)
	if pool.is_empty():
		var dir := DirAccess.open("res://data/ferals/")
		if dir != null:
			dir.list_dir_begin()
			var file := dir.get_next()
			while file != "":
				if file.ends_with(".tres") or file.ends_with(".res"):
					var res = load("res://data/ferals/" + file)
					if res is FeralData:
						pool.append(res)
				file = dir.get_next()
	if pool.is_empty():
		return []
	pool.shuffle()
	var size := randi_range(2, 3)
	var team: Array = []
	for i in range(min(size, pool.size())):
		team.append(pool[i])
	return team


## Player's active team (GameManager.team), or a fallback of up to 3 heroes
## from res://data/heroes/ when no team is set.
func _build_player_team() -> Array:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.team.size() >= 1:
		return gm.team.duplicate()
	var pool: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "" and pool.size() < 3:
			if file.ends_with(".tres") or file.ends_with(".res"):
				var res = load("res://data/heroes/" + file)
				if res is HeroData:
					pool.append(res)
			file = dir.get_next()
	return pool


func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


## Standard interactable poll (same as the wilds zones): the SurfaceGate is the
## only interactable here.
func _check_interactions() -> void:
	if protagonist == null:
		return
	var ppos := protagonist.global_position
	var prompt_text := ""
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
		_pending_interactable = best

	if interact_prompt != null:
		interact_prompt.visible = not prompt_text.is_empty()
		interact_prompt.text = prompt_text

	if _pending_interactable != null and _pending_interactable.is_active() and Input.is_action_just_pressed("char_interact"):
		_pending_interactable.try_interact()
	_pending_interactable = null


## Build the dig-gauge + Brick/Floor HUD as a runtime bottom-left VBox (same
## pattern as the delve demo; no .tscn edit).
func _build_dig_hud() -> void:
	if not has_node("HUD"):
		return
	var panel := VBoxContainer.new()
	panel.name = "DigPanel"
	panel.anchors_preset = Control.PRESET_BOTTOM_LEFT
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 12
	panel.offset_top = -110
	panel.offset_right = 270
	panel.offset_bottom = -12

	_dig_label = Label.new()
	_dig_label.name = "DigLabel"
	_dig_label.text = "Dig Gauge 0%"
	panel.add_child(_dig_label)

	_dig_bar = ProgressBar.new()
	_dig_bar.name = "DigBar"
	_dig_bar.max_value = 1.0
	_dig_bar.value = 0.0
	_dig_bar.custom_minimum_size = Vector2(240, 14)
	panel.add_child(_dig_bar)

	_brick_label = Label.new()
	_brick_label.name = "BrickLabel"
	_brick_label.text = "Bricks: 0   Floor pieces: 0"
	panel.add_child(_brick_label)

	get_node("HUD").add_child(panel)

	if protagonist != null:
		protagonist.dig_gauge_changed.connect(_on_dig_gauge_changed)
		protagonist.dig_harvested.connect(_on_dig_harvested)
	_on_dig_gauge_changed(0.0)
	_refresh_resource_counts()


func _on_dig_gauge_changed(ratio: float) -> void:
	if _dig_bar != null:
		_dig_bar.value = ratio
	if _dig_label != null:
		_dig_label.text = "Dig Gauge %d%%  (E to harvest Brick)" % int(ratio * 100.0)


func _on_dig_harvested(_bricks: int) -> void:
	if status_label != null:
		status_label.text = "%s Delve — harvested a Brick from the dig gauge!" % biome_name
	_refresh_resource_counts()


func _refresh_resource_counts() -> void:
	if _brick_label == null:
		return
	var bricks := 0
	var floors := 0
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		bricks = gm.wallet.bricks
		floors = gm.wallet.floor_pieces
	_brick_label.text = "Bricks: %d   Floor pieces: %d" % [bricks, floors]


## One-shot dirt or snow puff at the sink point.
func _build_burst() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "SinkBurst"
	p.one_shot = true
	p.emitting = false
	p.amount = 40 if not is_snow else 30
	p.lifetime = 0.8
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.spread = 55.0
	p.gravity = Vector3(0, -2.5, 0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.22
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.18, 0.18)
	mesh.material = StandardMaterial3D.new()
	var m: StandardMaterial3D = mesh.material
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if is_snow:
		m.albedo_color = Color(0.9, 0.94, 1.0, 0.9)
	else:
		m.albedo_color = Color(0.42, 0.30, 0.18, 0.9)
	p.mesh = mesh
	return p
