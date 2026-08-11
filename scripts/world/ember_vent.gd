extends Area3D
class_name EmberVent

## =============================================================================
## PHASE 1 — DELVE VIGOR: Ember Vent recharge object
##
## The world's Vigor recharge point (Genshin-style "refill crystal"). Step into
## one and the protagonist's shared Vigor pool fast-refills (clearing the
## exhaustion lock — the ONLY thing that can). Fully code-built: stone rim,
## glowing ember core in the kit's ember amber, rising ember plume, tinted
## light. `is_charging` is driven by body overlap; tests/placement code may
## call force_charge() directly. The refill rate itself lives on VigorPool
## (VENT_REFILL_PER_SEC) so there is one tuning knob.
##
## PHASE 2 — kit prop: the hub env (gen_env_scene.py -> stonewarren_env.tscn)
## instances 9 vents wired to `visual_scene = sw_ember_vent.glb` (a ~2 m stone
## ring with a molten Ember pool, built by build_ember_vent.py). When
## visual_scene is set the kit prop replaces the code-built rim/glow at y=0;
## the collision cylinder, plume and light remain procedural.
## =============================================================================

signal charging_started
signal charging_stopped

## Kit ember amber (matches the Aetherwalker "ember_circlet" colour).
const EMBER := Color(1.0, 0.6, 0.25)
const STONE := Color(0.24, 0.20, 0.16)

@export var radius: float = 1.8

## Optional kit prop: when set, the Stonewarren Ember Vent prop
## (assets/stonewarren_kit/sw_ember_vent.glb) is instanced as the vent's
## visuals at y=0 instead of the code-built stone rim + glow disc. The plume
## and light stay procedural. Phase 2 hub vents set this; the delve demo keeps
## the code-built look.
@export var visual_scene: PackedScene = null

var is_charging: bool = false
var _occupants: Dictionary = {}
var _glow_mat: StandardMaterial3D = null
var _light: OmniLight3D = null


func _ready() -> void:
	add_to_group("ember_vents")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build()


func _build() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 3.4
	col.shape = shape
	col.position = Vector3(0, 1.2, 0)
	add_child(col)

	if visual_scene != null:
		var prop := visual_scene.instantiate()
		prop.position = Vector3(0, 0, 0)
		add_child(prop)
	else:
		var rim := MeshInstance3D.new()
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = radius * 0.55
		rim_mesh.bottom_radius = radius
		rim_mesh.height = 0.5
		var rim_mat := StandardMaterial3D.new()
		rim_mat.albedo_color = STONE
		rim_mat.roughness = 0.9
		rim.mesh = rim_mesh
		rim.position = Vector3(0, 0.18, 0)
		add_child(rim)

		var glow := MeshInstance3D.new()
		var glow_mesh := CylinderMesh.new()
		glow_mesh.top_radius = radius * 0.45
		glow_mesh.bottom_radius = radius * 0.55
		glow_mesh.height = 0.16
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.albedo_color = EMBER
		_glow_mat.emission_enabled = true
		_glow_mat.emission = EMBER
		_glow_mat.emission_energy_multiplier = 1.8
		glow.mesh = glow_mesh
		glow.position = Vector3(0, 0.34, 0)
		add_child(glow)

	var plume := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.35
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, -0.6, 0)
	pm.scale_min = 0.06
	pm.scale_max = 0.14
	pm.color = EMBER
	plume.process_material = pm
	plume.amount = 28
	plume.lifetime = 1.8
	plume.position = Vector3(0, 0.4, 0)
	add_child(plume)

	_light = OmniLight3D.new()
	_light.light_color = EMBER
	_light.light_energy = 1.4
	_light.omni_range = 5.0
	_light.position = Vector3(0, 1.0, 0)
	add_child(_light)


func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	_occupants[body.get_instance_id()] = true
	_update_charging()


func _on_body_exited(body: Node) -> void:
	_occupants.erase(body.get_instance_id())
	_update_charging()


func _update_charging() -> void:
	var charging := not _occupants.is_empty()
	if charging == is_charging:
		return
	is_charging = charging
	if charging:
		charging_started.emit()
	else:
		charging_stopped.emit()


## Direct hook for tests / deterministic placement: charge (or stop) without
## relying on physics body-overlap.
func force_charge(charging: bool) -> void:
	if charging:
		_occupants["forced"] = true
	else:
		_occupants.erase("forced")
	_update_charging()