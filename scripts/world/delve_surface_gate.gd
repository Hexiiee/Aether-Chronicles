class_name DelveSurfaceGate
extends Interactable

## =============================================================================
## DELVE SURFACE GATE — the return threshold of a delve biome (delve_grassland /
## delve_snow). A ring on the ground: approach, press [E], and the biome
## controller plays the fade-through + gust and swaps back to the dive demo
## (the scene you dived from). Interactable subclass so the biome controller
## reuses the standard "interactable" group poll (same as the wilds zones).
## =============================================================================

signal surfaced

## Where the gate returns to. The delve biome scenes are reached FROM a DiveGate
## (the dive demo), so the default return is the demo; a scene could override it
## to send the player back to whatever world hosted the gate.
@export var return_scene: String = "res://scenes/world/aetherling_delve_demo.tscn"

## Ring geometry (same kit palette as the DiveGate's ring, ~192 tris).
const RING_MAJOR := 0.8
const RING_MINOR := 0.12
const RING_SEGMENTS := 16
const RING_RING_SEGMENTS := 6
const GLOW_EMERGE := Color(0.35, 0.75, 1.0)   ## lantern cyan — "the surface"


func _init() -> void:
	prompt_text = "[E] Surface back to the world above"
	interact_radius = 3.0


func _ready() -> void:
	add_to_group("interactable")
	_build_geometry()


func try_interact() -> bool:
	if not super.try_interact():
		return false
	surfaced.emit()
	return true


func _build_geometry() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = GLOW_EMERGE
	mat.albedo_color = GLOW_EMERGE

	var ring := MeshInstance3D.new()
	ring.name = "SurfaceRing"
	var torus := TorusMesh.new()
	torus.inner_radius = RING_MAJOR - RING_MINOR
	torus.outer_radius = RING_MAJOR + RING_MINOR
	torus.rings = RING_SEGMENTS
	torus.ring_segments = RING_RING_SEGMENTS
	ring.mesh = torus
	ring.material_override = mat
	add_child(ring)
	# Set transforms AFTER parenting (setting them parentless trips the engine's
	# `_move` base_name assert and aborts _ready — same note as dive_gate.gd).
	ring.position.y = 0.1
	ring.rotation.x = -PI / 2.0
