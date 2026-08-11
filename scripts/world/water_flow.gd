extends MeshInstance3D
class_name WaterFlow

## =============================================================================
## FLOWING WATER (visual only) — Pass 1 Genshin-style environment.
##
## Animates uv1_offset on the mesh's ACTIVE material so water reads as flowing
## (streams drift along their length, pools swirl slowly) without any shader,
## new geometry, or physics. The band gradient (wilds_gradient.gd) replaces the
## mesh material with a per-instance override — get_active_material() returns
## that override, so the flow still animates the ash-tinted water correctly and
## the gradient logic itself stays untouched.
##
## Pure visual: no collision, no interaction with ground collision or roamer
## patrol loops. Emitted by gen_hollow_wilds_scene.py (wilds zones) and
## gen_env_scene.py (Stonewarren hub stream/pond).
## =============================================================================

## UV-space flow direction per second (streams: along the plane's long axis;
## pools: a slow diagonal so the taint reads as pooling, not racing).
## uv1_offset is a Vector3 in Godot 4; z stays 0.
@export var flow_direction := Vector3(1.0, 0.0, 0.0)
@export var flow_speed := 0.06


func _process(delta: float) -> void:
	var mat := get_active_material(0) as StandardMaterial3D
	if mat == null:
		return
	mat.uv1_offset += flow_direction * flow_speed * delta
