class_name ProtagonistGear3D
extends Node3D

# =============================================================================
# PROTAGONIST GEAR VISUAL (grey-box, slice 1)
#
# A floating tier-tinted primitive that shows the player's equipped gear tier
# on the Aetherling protagonist (Section 27.3). Renderer-agnostic: it is a
# simple MeshInstance3D + StandardMaterial3D parented to the protagonist, so it
# works whether the protagonist renders via SpriteFrames or later adopts the
# Skeleton2D rig (bone-attachment is a deferred follow-up). Appearance is driven
# entirely by GearPassiveData.TIER_COLOR / TIER_EMISSION — the same F->SSS+
# ladder the lantern uses.
# =============================================================================

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")

@export var anchor_offset: Vector3 = Vector3(0.0, 0.7, -0.45)

var _mesh: MeshInstance3D = null
var _mat: StandardMaterial3D = null
var _gear_tier: String = ""


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.10
	ring.outer_radius = 0.16
	ring.ring_segments = 16
	_mesh.mesh = ring
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh.material_override = _mat
	_mesh.position = anchor_offset
	add_child(_mesh)
	set_gear_tier("")  # bare by default


## tier: "" = none (hidden); else a GearPassiveData tier string.
func set_gear_tier(tier: String) -> void:
	_gear_tier = tier if tier != null else ""
	if _gear_tier == "" or not GearPassiveDataClass.TIER_COLOR.has(_gear_tier):
		visible = false
		return
	visible = true
	var col: Color = GearPassiveDataClass.tier_color(_gear_tier)
	_mat.albedo_color = col
	var em: float = GearPassiveDataClass.tier_emission(_gear_tier)
	if em > 0.0:
		_mat.emission_enabled = true
		_mat.emission = col
		_mat.emission_energy_multiplier = em
	else:
		_mat.emission_enabled = false


## Delve stance: lower the floating gear so it doesn't clip while burrowing.
func set_delving(delving: bool) -> void:
	if _mesh == null:
		return
	_mesh.position = anchor_offset + Vector3(0.0, -0.25 if delving else 0.0, 0.0)


## Current tier color (for tests / external inspection), or white if hidden.
func get_gear_color() -> Color:
	return _mat.albedo_color if _mat != null else Color.WHITE


## Current tier string ("" if hidden / bare).
func get_gear_tier() -> String:
	return _gear_tier


func _process(delta: float) -> void:
	if visible and _mesh != null:
		_mesh.rotation.y += delta * 1.2
		_mesh.rotation.x = 0.3
