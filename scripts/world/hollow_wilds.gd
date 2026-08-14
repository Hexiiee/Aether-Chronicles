extends Control

## Exploratory camera rig: when a scene swaps its Camera3D for the rig
## (see exploratory_camera.gd), the rig self-drives — skip the legacy follow.
const ExploratoryCameraScript := preload("res://scripts/world/exploratory_camera.gd")

## Preloaded (not global) so frozen-cache --script test runs resolve it.
const RegionCrossingFx := preload("res://scripts/world/region_crossing_fx.gd")

## =============================================================================
## HOLLOW WILDS — the first walkable "Hunting Ground" (MapSystem PoiType.HUNTING_GROUND)
##
## A hostile region just past Stonewarren's north root wall — the wilds the
## Guild doc's "monster breach" fear points at (GAME_DESIGN_SUMMARY §13.4: land
## touched by the Hollow Gate's breath comes back hollowed, feral, hungry). The
## region is pre-existing RegionData "hollow_wilds" (Kind.WILDS, safe_zone false,
## danger_tier 2 — enemy band max 250 vs Stonewarren's 100, "ash" delve medium
## so the Encounter Meter fills faster here).
##
## The scene structure mirrors stonewarren_hub.tscn (Control → SubViewportContainer
## → SubViewport → World3DStage with the env + protagonist + camera, plus a HUD),
## but there is no ceremony/beacon/elder: entry is via the WildsGate interactable
## (or the world-map hunt POI) and WorldManager.enter_region. Danger escalation is
## honest — the tier-2 region band is the real jump; in-scene it is enemy density
## and placement (1 fringe roamer → 2-3 deeper), never invented enemy stats.
##
## Roamers (feral_roamer.gd) and the return gates (wilds_gate.gd, one per
## fringe) live in this scene; the banded env is hollow_wilds_env.tscn
## (wilds_gradient.gd darkens each band toward the central scar). The env also
## carries the tainted watercourse (south-fringe spring → Mid stream → the
## solid corrupted pool with its weave-through stepping-stone ford) and the
## fallen-log / boulder collision — all band-tinted by the same gradient.
## =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var beacon: ShardBeacon = $SubViewportContainer/SubViewport/World3DStage/ShardBeacon
## Optional DiveGate (the zone scene may place one; when present it lets the
## player dive straight into a delve biome from the wilds — the dive returns
## to THIS zone via the gate's recorded origin scene).
@onready var dive_gate: Node = $SubViewportContainer/SubViewport/World3DStage/DiveGate

var _dialogue_timer: float = 0.0
var _pending_interactable: Node = null
var _camera_follow_enabled: bool = true
var _map_overlay: Control = null

## Reach radius for the zone's Shard Beacon (Genshin reach-to-unlock).
const BEACON_RADIUS := 5.0


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)

	_update_region_label()

	# Consume any pending scene-swap spawn override: whichever gate (or the map
	# hunt POI) brought the player here lands them in THIS fringe, not a shared
	# spot. No override = the scene default (north fringe).
	_apply_spawn_override()

	# Exploratory camera rig (if the scene uses one): point it at the hero so
	# it self-drives orbit/zoom/look; legacy scenes skip this and keep lerp.
	if camera_3d is ExploratoryCameraScript:
		camera_3d.attach(protagonist)

	# Feed the protagonist transform into the unified save so a reload drops the
	# player back where they stood (mirrors the hub).
	var gm := _get_gm()
	if gm != null and gm.has_method("register_world_state_node") and protagonist != null:
		gm.register_world_state_node(protagonist)

	# Threshold fade-in: if a WildsGate crossing set a banner, show it while
	# fading up from the dark (skipped headless).
	if gm != null and gm.get("crossing_banner") != "":
		RegionCrossingFx.fade_in_and_banner(get_tree().root, gm.get("crossing_banner"))
		gm.crossing_banner = ""

	# Shard Beacon: a returning player sees it lit to match the persistent flag.
	if beacon != null:
		beacon.refresh()

	# Weather: start the zone on a deterministic sunny baseline (the autoload
	# builds its rain emitter against this zone's stage + tween refs on demand).
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("set_weather"):
		wm.set_weather(wm.Weather.SUNNY, true)

	# Dive Gate: hand it the protagonist and mirror its live prompt into the
	# HUD (same wiring as the delve demo).
	if dive_gate != null:
		dive_gate.set_protagonist(protagonist)
		if interact_prompt != null:
			dive_gate.prompt_changed.connect(func(text: String):
				if interact_prompt != null:
					interact_prompt.text = text)

	# South→north gradient welcome, so the first step reads the danger direction.
	_show_dialogue("The Hollow Wilds — past this wall, Stonewarren's loam turns to ash. The deeper you go, the hungrier it gets. Return gate is south.")


func _get_gm() -> Node:
	return get_node_or_null("/root/GameManager")


## Place the protagonist at the gate-provided landing spot (per-fringe entry /
## return) if one is pending, and clear it so it can never fire twice.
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
	var wm = _get_gm().world_manager if _get_gm() != null else null
	if wm != null:
		region_label.text = "🜂 %s   (Hunting Ground — Tier %d)" % [wm.get_current_region_name(), wm.get_danger_tier()]


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _map_overlay != null and is_instance_valid(_map_overlay):
			_map_overlay.queue_free()
			_map_overlay = null
		else:
			_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Camera follow identical to the hub: keep the protagonist in frame from a
	# fixed +Y/+Z offset, re-aimed every frame.
	if camera_3d != null and protagonist != null and _camera_follow_enabled:
		if not (camera_3d is ExploratoryCameraScript):
			var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
			camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
			# Guard the look basis (see guild_district_world.gd): skip look_at
			# when the camera is (near) directly above the aim to avoid a
			# zero-determinant basis / "det == 0" engine assertion.
			var _cam_aim := protagonist.global_position + Vector3(0, 0.9, 0)
			var _cam_to := _cam_aim - camera_3d.global_position
			if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
				camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))

	_check_interactions()

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and dialogue_panel != null:
			dialogue_panel.visible = false

	var gm := _get_gm()
	if gm != null and protagonist != null and gm.has_method("register_world_state_node"):
		gm.world_player_position = protagonist.global_position
		if protagonist.has_method("get_rotation"):
			gm.world_player_facing = protagonist.rotation.y
		gm.world_region_id = gm.get_current_region_id() if gm.has_method("get_current_region_id") else ""


## Reusable Interactable group poll — the return WildsGate is the only
## interactable here; the same poll the hub uses.
func _check_interactions() -> void:
	if protagonist == null:
		return
	var ppos := protagonist.global_position
	var prompt_text := ""

	# Shard Beacon takes precedence when the player is next to it (same slot as
	# the hub's hardcoded beacon branch). Genshin reach-to-unlock: approaching
	# lights it; [E] opens the world map.
	if _check_beacon(ppos):
		return

	# Dive Gate: the second special slot — when the player stands on the gate's
	# ring, [E] starts a dive into the configured delve biome.
	if dive_gate != null and dive_gate.protagonist_in_range():
		if interact_prompt != null:
			interact_prompt.visible = true
			interact_prompt.text = dive_gate.current_prompt()
		if Input.is_action_just_pressed("char_interact"):
			dive_gate.toggle_run()
		return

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


## Beacon proximity handling. Auto-lights ONLY when this zone is the live scene
## (real gameplay — current_scene is the zone root after enter_region's scene
## swap), so headless suites that instance the scene under the tree root never
## write waypoint flags implicitly. Returns true when the beacon owns the
## prompt this frame (the gate poll is skipped).
func _check_beacon(ppos: Vector3) -> bool:
	if beacon == null:
		return false
	if ppos.distance_to(beacon.global_position) > BEACON_RADIUS:
		return false
	if get_tree().current_scene != self:
		return false
	var gm := _get_gm()
	if gm != null and not beacon.is_lit():
		beacon.light_now()
	if interact_prompt != null:
		interact_prompt.visible = true
		interact_prompt.text = "[E] Interact with Shard Beacon (Open Map)"
	if Input.is_action_just_pressed("char_interact"):
		_open_world_map()
	return true


## Open the fullscreen world map as an overlay (mirrors the hub).
func _open_world_map() -> void:
	if _map_overlay != null and is_instance_valid(_map_overlay):
		return
	var map_scene = load("res://scenes/ui/world_map.tscn")
	if map_scene != null:
		_map_overlay = map_scene.instantiate()
		add_child(_map_overlay)


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
	_dialogue_timer = 6.0
