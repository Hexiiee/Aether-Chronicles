extends Node

## =============================================================================
## WEATHER MANAGER — rain / sunny states with a procedural rain emitter and
## day/night environment lighting tweens (2026-08-13 weather follow-up).
##
## Autoload (project.godot). Scene-agnostic: it discovers the live scene's
## WorldEnvironment + sun (a DirectionalLight3D named "SunLight" under the
## World3DStage, the wilds/hub convention) and tween-adjusts them per weather
## state, so every walkable zone (hub, wilds, delve biomes) responds without
## per-scene wiring. No weather assets: the rain emitter is a CPUParticles3D
## with a procedural quad mesh, spawned into the current scene's World3DStage.
##
## States:
##   SUNNY — full day lighting (sun energy up, warm tint, light fog).
##   RAIN  — dimmer cooler sun, heavier fog, a rain curtain + a rain ambient
##           bed in AudioManager (see audio_manager.set_rain).
##   SNOW  — pale cold sun + cool ambient, soft fog, a drifting snow flake
##           curtain + a muffled wind bed (audio_manager.set_snow).
##
## Per-region weather profiles (REGION_WEATHER) configure which states each
## region can present — the same shared system drives every surface + delve
## zone, no per-scene weather copies. weather_allowed() is the single check
## zone controllers use to pick a region-appropriate state.
##
## Headless-safe: all lookups are defensive, the tween is guarded, and state
## can be driven by tests without rendering.
## =============================================================================

signal weather_changed(weather: int)

enum Weather { SUNNY, RAIN, SNOW }

## Per-region weather profiles (Phase 9 — region-specific weather by
## configuration, not duplicated scripts). Unknown regions fall back to the
## DEFAULT_REGION_WEATHER. `delve_snow` is the one existing zone whose
## geography legitimately supports snow; everything else is sunny/rain until a
## colder region exists.
const REGION_WEATHER: Dictionary = {
	"stonewarren": [Weather.SUNNY, Weather.RAIN],
	"hollow_wilds": [Weather.SUNNY, Weather.RAIN],
	"ash_reaches": [Weather.SUNNY, Weather.RAIN],
	"root_fen": [Weather.SUNNY, Weather.RAIN],
	"aetherfall": [Weather.SUNNY, Weather.RAIN],
	"delve_grassland": [Weather.SUNNY, Weather.RAIN],
	"delve_snow": [Weather.SUNNY, Weather.SNOW],
	"delve_aetherfall": [Weather.SUNNY, Weather.RAIN],
	"guild_house": [Weather.SUNNY, Weather.RAIN],
	"guild_resource_zone": [Weather.SUNNY, Weather.RAIN],
}
const DEFAULT_REGION_WEATHER: Array = [Weather.SUNNY, Weather.RAIN]

const SUNNY_ENERGY := 1.0
const SUNNY_COLOR := Color(1.0, 0.92, 0.78)
const SUNNY_AMBIENT_ENERGY := 0.55
const SUNNY_AMBIENT_COLOR := Color(0.55, 0.53, 0.5)
const SUNNY_FOG_DENSITY := 0.008
const SUNNY_FOG_COLOR := Color(0.5, 0.48, 0.44)

const RAIN_ENERGY := 0.42
const RAIN_COLOR := Color(0.72, 0.78, 0.9)
const RAIN_AMBIENT_ENERGY := 0.28
const RAIN_AMBIENT_COLOR := Color(0.34, 0.36, 0.42)
const RAIN_FOG_DENSITY := 0.03
const RAIN_FOG_COLOR := Color(0.3, 0.32, 0.36)

const SNOW_ENERGY := 0.62
const SNOW_COLOR := Color(0.82, 0.87, 0.97)
const SNOW_AMBIENT_ENERGY := 0.42
const SNOW_AMBIENT_COLOR := Color(0.62, 0.66, 0.76)
const SNOW_FOG_DENSITY := 0.02
const SNOW_FOG_COLOR := Color(0.72, 0.78, 0.86)

const TRANSITION_SECONDS := 2.0

## Current weather state (test hook).
var current_weather: int = Weather.SUNNY

var _emitter: CPUParticles3D = null
var _emitter_mat: StandardMaterial3D = null
var _tween: Tween = null
var _env: Environment = null
var _sun: DirectionalLight3D = null
var _stage: Node = null


func _process(_delta: float) -> void:
	# Re-anchor the rain curtain over the player every frame (it lives in the
	# stage but must follow the protagonist so rain always falls on-screen).
	if _emitter != null and _emitter.visible and _stage != null:
		var prot := _find_protagonist()
		if prot != null:
			var pos: Vector3 = prot.global_position
			_emitter.global_position = Vector3(pos.x, pos.y + 14.0, pos.z)


## Set the weather, tweening the live scene's environment + sun to match and
## toggling the rain emitter + AudioManager rain bed. `immediate` jumps without
## a tween (used by scenes on _ready and by headless tests).
func set_weather(w: int, immediate: bool = false) -> void:
	if w == current_weather and _env == null and _sun == null:
		return
	current_weather = w
	_refresh_refs()
	var targets := _targets_for(w)

	if _env != null:
		_tween_env(targets, immediate)
	if _sun != null:
		_tween_sun(targets, immediate)

	# Weather curtain: visible + emitting only while rain or snow is up; the
	# emitter is reconfigured (streaks vs flakes) per state.
	if _emitter != null:
		_configure_emitter(w)
		var has_fall := w == Weather.RAIN or w == Weather.SNOW
		_emitter.visible = has_fall
		_emitter.emitting = has_fall

	# Weather ambient bed (AudioManager layer over the region bed): rain and
	# snow are mutually exclusive states of the one weather layer.
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("set_rain") and am.has_method("set_snow"):
		am.set_rain(w == Weather.RAIN)
		am.set_snow(w == Weather.SNOW)

	weather_changed.emit(w)


## Current weather as a readable string (test/hook helper).
func get_weather_name() -> String:
	match current_weather:
		Weather.RAIN:
			return "rain"
		Weather.SNOW:
			return "snow"
		_:
			return "sunny"


## Is the rain curtain live? (test hook)
func is_raining() -> bool:
	return current_weather == Weather.RAIN


## Is the snow curtain live? (test hook)
func is_snowing() -> bool:
	return current_weather == Weather.SNOW


## Phase 9 — can `region_id` present weather state `w`? Zone controllers call
## this instead of inventing per-scene weather logic; unknown regions get the
## safe default (sunny/rain).
func weather_allowed(region_id: String, w: int) -> bool:
	var opts: Array = REGION_WEATHER.get(region_id, DEFAULT_REGION_WEATHER)
	return w in opts


## The weather profile for a region (test/hook helper).
func get_region_profile(region_id: String) -> Array:
	return REGION_WEATHER.get(region_id, DEFAULT_REGION_WEATHER)


## Find + build the scene refs if missing. Called on demand so the manager
## works regardless of when it joins the tree relative to the live scene.
func _refresh_refs() -> void:
	var stage := _find_stage()
	if stage != null and stage != _stage:
		_stage = stage
		_env = null
		_sun = null
		for child in stage.get_children():
			if child is WorldEnvironment:
				_env = child.environment
			elif child is DirectionalLight3D and child.name == "SunLight":
				_sun = child
		_build_emitter()


func _find_stage() -> Node:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return null
	# The stage is a Node3D child of the current scene's SubViewport
	# (Control wrapper convention: SubViewportContainer/SubViewport/World3DStage).
	return tree.current_scene.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage")


func _find_protagonist() -> Node3D:
	if _stage == null:
		return null
	return _stage.get_node_or_null("AetherlingProtagonist25D") as Node3D


## Build the procedural rain curtain once per stage: a wide flat spawn box of
## small quads falling fast with a downward velocity cone. Reuses the emitter
## node across weather toggles.
func _build_emitter() -> void:
	if _emitter != null or _stage == null:
		return
	var p := CPUParticles3D.new()
	p.name = "WeatherRain"
	p.emitting = false
	p.visible = false
	p.amount = 900
	p.lifetime = 1.3
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22.0, 0.5, 14.0)
	p.direction = Vector3(0, -1, 0)
	p.spread = 4.0
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 26.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.05
	p.color = Color(0.75, 0.82, 0.95, 0.5)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.04, 0.24)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.82, 0.95, 0.55)
	mesh.material = m
	p.mesh = mesh
	_emitter_mat = m
	_stage.add_child(p)
	p.global_position = Vector3(0, 14.0, 0)
	_emitter = p


## Reconfigure the shared emitter between rain streaks and snow flakes. The
## node is built once per stage (see _build_emitter); this is pure parameter
## swap so there is never a second weather system per scene.
func _configure_emitter(w: int) -> void:
	if _emitter == null:
		return
	if w == Weather.SNOW:
		_emitter.color = Color(0.92, 0.95, 1.0, 0.8)
		_emitter.initial_velocity_min = 1.0
		_emitter.initial_velocity_max = 2.0
		_emitter.gravity = Vector3(0, -0.7, 0)
		_emitter.spread = 22.0
		_emitter.scale_amount_min = 0.05
		_emitter.scale_amount_max = 0.09
		if _emitter_mat != null:
			_emitter_mat.albedo_color = Color(0.92, 0.95, 1.0, 0.85)
	else:
		_emitter.color = Color(0.75, 0.82, 0.95, 0.5)
		_emitter.initial_velocity_min = 22.0
		_emitter.initial_velocity_max = 26.0
		_emitter.gravity = Vector3(0, -9.8, 0)
		_emitter.spread = 4.0
		_emitter.scale_amount_min = 0.03
		_emitter.scale_amount_max = 0.05
		if _emitter_mat != null:
			_emitter_mat.albedo_color = Color(0.75, 0.82, 0.95, 0.55)


func _targets_for(w: int) -> Dictionary:
	if w == Weather.RAIN:
		return {
			"sun_energy": RAIN_ENERGY, "sun_color": RAIN_COLOR,
			"ambient_energy": RAIN_AMBIENT_ENERGY, "ambient_color": RAIN_AMBIENT_COLOR,
			"fog_density": RAIN_FOG_DENSITY, "fog_color": RAIN_FOG_COLOR,
		}
	if w == Weather.SNOW:
		return {
			"sun_energy": SNOW_ENERGY, "sun_color": SNOW_COLOR,
			"ambient_energy": SNOW_AMBIENT_ENERGY, "ambient_color": SNOW_AMBIENT_COLOR,
			"fog_density": SNOW_FOG_DENSITY, "fog_color": SNOW_FOG_COLOR,
		}
	return {
		"sun_energy": SUNNY_ENERGY, "sun_color": SUNNY_COLOR,
		"ambient_energy": SUNNY_AMBIENT_ENERGY, "ambient_color": SUNNY_AMBIENT_COLOR,
		"fog_density": SUNNY_FOG_DENSITY, "fog_color": SUNNY_FOG_COLOR,
	}


func _tween_env(t: Dictionary, immediate: bool) -> void:
	if _env == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if immediate:
		_env.ambient_light_energy = t["ambient_energy"]
		_env.ambient_light_color = t["ambient_color"]
		_env.fog_density = t["fog_density"]
		_env.fog_light_color = t["fog_color"]
		return
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(_env, "ambient_light_energy", t["ambient_energy"], TRANSITION_SECONDS)
	_tween.parallel().tween_property(_env, "ambient_light_color", t["ambient_color"], TRANSITION_SECONDS)
	_tween.parallel().tween_property(_env, "fog_density", t["fog_density"], TRANSITION_SECONDS)
	_tween.parallel().tween_property(_env, "fog_light_color", t["fog_color"], TRANSITION_SECONDS)


func _tween_sun(t: Dictionary, immediate: bool) -> void:
	if _sun == null:
		return
	if immediate:
		_sun.light_energy = t["sun_energy"]
		_sun.light_color = t["sun_color"]
		return
	# Reuse the same tween if it exists (env + sun share the transition).
	if _tween == null or not _tween.is_valid():
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(_sun, "light_energy", t["sun_energy"], TRANSITION_SECONDS)
	_tween.parallel().tween_property(_sun, "light_color", t["sun_color"], TRANSITION_SECONDS)
