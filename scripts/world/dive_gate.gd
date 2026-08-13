class_name DiveGate
extends Node3D

## §14.7 Dive Gate — brackets a dive run and stays in FULL SYNC with the
## Aetherling's Encounter Meter and the shared Vigor pool (Phase 4 wiring):
##
##   gate → meter : starting a run resets the meter (a fresh danger gauge);
##   meter → gate : the eruption grace window keeps the gate shut, and the
##                  meter ratio drives the gate's live danger prompt;
##   vigor → gate : the exhaustion lock keeps the gate shut (no delve, no dive);
##   save → gate  : run state rides the GameManager world envelope so an
##                  in-progress run resumes after a reload.
##
## Scene-agnostic: the hosting script (aetherling_delve_demo.gd) hands it the
## protagonist, and it drives that protagonist through the PUBLIC protagonist
## API only (toggle_delve / encounter_meter / vigor). It is a NEW world object,
## not a change to `Interactable` or to any existing hub interactable — the
## env-scene interactable list is untouched by this feature.

signal run_started
signal run_ended
signal prompt_changed(text: String)
signal dive_entering(destination: String)

const DEFAULT_RADIUS := 4.0

## Low-poly ring visual (a torus, ~192 tris) so the gate reads in screenshots
## without dragging the scene budget.
const RING_MAJOR := 0.9
const RING_MINOR := 0.14
const RING_SEGMENTS := 16
const RING_RING_SEGMENTS := 6
const POLE_RADIUS := 0.18
const POLE_HEIGHT := 0.9

@export var gate_radius: float = DEFAULT_RADIUS
## Optional delve-destination scene (e.g. a generated delve biome like
## res://scenes/world/delve_grassland.tscn). When set, starting a dive run
## enters that scene after a short sink delay instead of staying in-world;
## when empty (the demo default), the run stays in the current world. Kept
## optional so the sync contract and existing demo behavior are untouched.
@export var destination_scene: String = ""
@export var prompt_text := "[E] Dive into the earth"
@export var prompt_run_active := "[E] Surface — dive run in progress (danger %d%%)"
@export var prompt_run_resume := "Dive run in progress — danger %d%%"
@export var prompt_grace := "Ambush grace — the earth is quiet; wait it out"
@export var prompt_exhausted := "Too exhausted to dive — find an Ember Vent"

## Ring glow colours per gate state (flat, kit-palette adjacent).
const GLOW_IDLE := Color(0.55, 0.40, 0.22)      ## stone/ember
const GLOW_ACTIVE := Color(0.35, 0.75, 1.0)     ## lantern cyan
const GLOW_GRACE := Color(0.95, 0.80, 0.35)     ## ambush amber
const GLOW_LOCKED := Color(0.20, 0.18, 0.16)    ## dead stone

var run_active: bool = false
var protagonist: AetherlingProtagonist25D = null

var _in_grace: bool = false
var _ring_mat: StandardMaterial3D
var _pole_mat: StandardMaterial3D

func _ready() -> void:
	_build_geometry()
	# Save sync: a run left in progress survives a reload. The gate re-opens in
	# its "in progress" state; the player surfaces (or resumes) with [E].
	var gm := _game_manager()
	if gm != null and gm.get("dive_run_active") == true:
		run_active = true
	_refresh_prompt()


func _process(_delta: float) -> void:
	# Meter-driven visuals: glow follows the live state, prompt follows the
	# meter ratio, so the gate is never stale even mid-eruption.
	if protagonist != null and is_instance_valid(protagonist) and not _in_grace:
		_refresh_prompt()


## Start or end the dive run, depending on the current state. The single
## entry point the demo/hosts call from their interact input.
func toggle_run() -> void:
	if run_active:
		_end_run()
		return
	_start_run()


## The gate's sync gatekeeper. A run can only start when:
##   - no run is already active,
##   - the meter is not in its post-eruption grace window,
##   - the Aetherling's Vigor pool is not exhaustion-locked (delve allowed).
func can_start_run() -> bool:
	if run_active or _in_grace or protagonist == null or not is_instance_valid(protagonist):
		return false
	if protagonist.vigor != null and not protagonist.vigor.can_delve():
		return false
	return true


func can_end_run() -> bool:
	return run_active


func _start_run() -> bool:
	if not can_start_run():
		_refresh_prompt()
		return false
	# Enter the earth through the public API; if the lock refuses the delve
	# at the last instant (edge case), the run does not start.
	if not protagonist.is_delving:
		protagonist.toggle_delve()
		if not protagonist.is_delving:
			_refresh_prompt()
			return false
	run_active = true
	# gate → meter: a fresh run means a fresh danger gauge.
	var meter := protagonist.encounter_meter
	if meter != null:
		meter.reset()
	_sync_save(true)
	_notify_codex("first_dive_gate_used")
	run_started.emit()
	_refresh_prompt()
	# Optional destination: a configured delve biome takes over from the
	# in-world run — the destination scene plays the sink-into-the-earth
	# entrance (delve_biome.gd), so this is just the scene handoff. The origin
	# scene is recorded in GameManager so the biome's surface gate returns HERE
	# (per-zone return, not the demo default).
	if not destination_scene.is_empty() and ResourceLoader.exists(destination_scene):
		_record_origin()
		dive_entering.emit(destination_scene)
		# Short beat lets the emitted run_started + prompt land, then swap.
		get_tree().create_timer(0.12).timeout.connect(func():
			if is_instance_valid(self) and not destination_scene.is_empty():
				get_tree().change_scene_to_file(destination_scene))
	return true


func _end_run() -> void:
	if not run_active:
		return
	run_active = false
	_sync_save(false)
	if protagonist != null and is_instance_valid(protagonist) and protagonist.is_delving:
		protagonist.toggle_delve()
	run_ended.emit()
	_refresh_prompt()


## Signal wiring happens once, whenever the protagonist becomes known (set by
## the host scene after both are ready — the demo, or tests).
func set_protagonist(p: AetherlingProtagonist25D) -> void:
	if protagonist == p:
		return
	if protagonist != null and is_instance_valid(protagonist):
		_disconnect_protagonist(protagonist)
	protagonist = p
	if p == null:
		return
	if not p.stance_changed.is_connected(_on_stance_changed):
		p.stance_changed.connect(_on_stance_changed)
	if not p.eruption.is_connected(_on_eruption):
		p.eruption.connect(_on_eruption)
	if not p.encounter_meter_changed.is_connected(_on_meter_changed):
		p.encounter_meter_changed.connect(_on_meter_changed)
	var meter := p.encounter_meter
	if meter != null:
		# meter → gate: grace locks the gate; its end reopens it.
		if not meter.grace_started.is_connected(_on_grace_started):
			meter.grace_started.connect(_on_grace_started)
		if not meter.grace_ended.is_connected(_on_grace_ended):
			meter.grace_ended.connect(_on_grace_ended)
	_refresh_prompt()


func _disconnect_protagonist(p: AetherlingProtagonist25D) -> void:
	if p.stance_changed.is_connected(_on_stance_changed):
		p.stance_changed.disconnect(_on_stance_changed)
	if p.eruption.is_connected(_on_eruption):
		p.eruption.disconnect(_on_eruption)
	if p.encounter_meter_changed.is_connected(_on_meter_changed):
		p.encounter_meter_changed.disconnect(_on_meter_changed)
	var meter := p.encounter_meter
	if meter != null:
		if meter.grace_started.is_connected(_on_grace_started):
			meter.grace_started.disconnect(_on_grace_started)
		if meter.grace_ended.is_connected(_on_grace_ended):
			meter.grace_ended.disconnect(_on_grace_ended)


func protagonist_in_range() -> bool:
	if protagonist == null or not is_instance_valid(protagonist):
		return false
	return global_position.distance_to(protagonist.global_position) <= gate_radius


func current_prompt() -> String:
	# Grace dominates: the eruption window locks the gate even mid-run, and the
	# prompt must say so (the run branch below would otherwise mask it).
	if _in_grace:
		return prompt_grace
	if run_active:
		var ratio := _meter_ratio()
		if ratio >= 0.999:
			return "ERUPTION! A Feral breaks the earth — battle!"
		return prompt_run_resume % int(ratio * 100.0)
	if protagonist != null and is_instance_valid(protagonist) \
			and protagonist.vigor != null and not protagonist.vigor.can_delve():
		return prompt_exhausted
	var ratio := _meter_ratio()
	return prompt_text if ratio < 0.999 else "The earth is ready — [E] Dive (danger 100%%)"


## The full sync contract, rendered as one line: gate state + meter ratio +
## vigor lock are all live at once. Used by the HUD label and by the
## automated play-through's SHOT PROBE printout.
func sync_probe_line() -> String:
	var meter := protagonist.encounter_meter if protagonist != null else null
	var ratio := meter.get_ratio() if meter != null else 0.0
	var vigor_str := "n/a"
	if protagonist != null and protagonist.vigor != null:
		vigor_str = "%.0f/%.0f lock=%s" % [
			protagonist.vigor.current, protagonist.vigor.effective_max(),
			str(protagonist.vigor.is_exhausted())]
	return "GATE run=%s grace=%s meter=%d%% vigor=%s" % [
		str(run_active), str(_in_grace), int(ratio * 100.0), vigor_str]


func _meter_ratio() -> float:
	if protagonist == null or not is_instance_valid(protagonist):
		return 0.0
	return protagonist.encounter_meter.get_ratio() if protagonist.encounter_meter != null else 0.0


func _on_stance_changed(delving: bool) -> void:
	# gate ↔ meter: surfacing (manual toggle OR the exhaustion forced-stand)
	# ends the run — you cannot be in the earth and out of it at once.
	if run_active and not delving:
		_end_run()
	else:
		_refresh_prompt()


func _on_eruption(_data: Dictionary) -> void:
	_refresh_prompt()


func _on_meter_changed(_ratio: float) -> void:
	_refresh_prompt()


func _on_grace_started(_duration: float) -> void:
	_in_grace = true
	_refresh_prompt()


func _on_grace_ended() -> void:
	_in_grace = false
	_refresh_prompt()


func _refresh_prompt() -> void:
	var text := current_prompt()
	prompt_changed.emit(text)
	_update_glow()


func _update_glow() -> void:
	var col: Color = GLOW_IDLE
	if run_active:
		col = GLOW_ACTIVE
	elif _in_grace:
		col = GLOW_GRACE
	elif protagonist != null and is_instance_valid(protagonist) \
			and protagonist.vigor != null and not protagonist.vigor.can_delve():
		col = GLOW_LOCKED
	if _ring_mat != null:
		_ring_mat.emission = Color(col.r, col.g, col.b)
		_ring_mat.albedo_color = col
	if _pole_mat != null:
		_pole_mat.emission = Color(col.r * 0.4, col.g * 0.4, col.b * 0.4)
		_pole_mat.albedo_color = col * 0.6


func _sync_save(run_active_value: bool) -> void:
	var gm := _game_manager()
	if gm != null:
		gm.set("dive_run_active", run_active_value)


func _record_origin() -> void:
	## Record the scene a dive left from so the delve biome's surface gate can
	## return HERE (per-zone return) instead of the demo default. Session-only.
	var gm := _game_manager()
	if gm != null and get_tree().current_scene != null:
		gm.dive_return_scene = get_tree().current_scene.scene_file_path


func _game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _notify_codex(key: String) -> void:
	var tm := get_node_or_null("/root/TutorialManager")
	if tm != null and tm.has_method("notify"):
		tm.notify(key)


func _build_geometry() -> void:
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.emission_enabled = true
	_ring_mat.emission = GLOW_IDLE

	var ring := MeshInstance3D.new()
	ring.name = "GateRing"
	var torus := TorusMesh.new()
	torus.inner_radius = RING_MAJOR - RING_MINOR
	torus.outer_radius = RING_MAJOR + RING_MINOR
	torus.rings = RING_SEGMENTS
	torus.ring_segments = RING_RING_SEGMENTS
	ring.mesh = torus
	ring.material_override = _ring_mat
	add_child(ring)
	# Transforms are set AFTER parenting (setting them on a parentless Node3D
	# trips the engine's `_move` base_name assert and aborts _ready).
	ring.position.y = 0.12
	ring.rotation.x = -PI / 2.0

	_pole_mat = StandardMaterial3D.new()
	_pole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pole_mat.emission_enabled = true
	_pole_mat.emission = GLOW_IDLE * 0.4

	var pole := MeshInstance3D.new()
	pole.name = "GatePole"
	var cyl := CylinderMesh.new()
	cyl.top_radius = POLE_RADIUS
	cyl.bottom_radius = POLE_RADIUS
	cyl.height = POLE_HEIGHT
	pole.mesh = cyl
	pole.material_override = _pole_mat
	add_child(pole)
	pole.position.y = POLE_HEIGHT / 2.0

	var col := CollisionShape3D.new()
	col.name = "GateRadius"
	var sphere := SphereShape3D.new()
	sphere.radius = gate_radius
	col.shape = sphere
	add_child(col)