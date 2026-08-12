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
## Preloaded (not global) so frozen-cache --script test runs resolve it.
const RegionCrossingFx := preload("res://scripts/world/region_crossing_fx.gd")

## Shown on the crossing banner when the biome opens.
@export var biome_name: String = "Delve"
## Snow biomes swap the dirt burst for a snow puff.
@export var is_snow: bool = false
## Where the SurfaceGate returns (defaults to the dive demo, the scene you
## dived from).
@export var return_scene: String = "res://scenes/world/aetherling_delve_demo.tscn"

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
	var root := get_tree().root
	RegionCrossingFx.fade_to_dark(root, 0.3)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("play_gust"):
		gm.play_gust()
	elif get_node_or_null("/root/AudioManager") != null:
		get_node("/root/AudioManager").play_gust()
	await get_tree().create_timer(0.3).timeout
	if ResourceLoader.exists(return_scene):
		get_tree().change_scene_to_file(return_scene)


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
		camera_3d.look_at(protagonist.global_position + Vector3(0, HEAD_AIM_HEIGHT, 0), Vector3(0, 1, 0))

	_check_interactions()

	if status_label != null and protagonist != null:
		var delving := "DELVING — head above the earth" if protagonist.is_delving else "SURFACED"
		status_label.text = "%s Delve — %s  |  WASD to move, E at the glowing ring to surface" % [biome_name, delving]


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
