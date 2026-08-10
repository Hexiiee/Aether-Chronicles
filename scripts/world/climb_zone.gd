extends Node3D
class_name ClimbZone

## =============================================================================
## CLIMB ZONE — Wall-Delve traversal marker (vertical traversal, kit step)
##
## A tiny placement node dropped in front of a climbable face (shale cliff or
## root wall). The Aetherling protagonist scans nodes in the "climbable" group
## while in Delve stance: when the player walks into a face within `attach_dist`
## it latches on, then W/S climbs along the face. `grips` are the REAL handhold
## heights of the kit geometry (the cliff's ledge boxes and the root wall's
## grip-knot tubes) — the climber pauses at each one, so they are actual usable
## holds, not decoration. `landing` is where the character stands after the
## pull-over at `top_y`.
##
## All coordinates are world space (the hub env sits at the origin, so zone
## position == world position).
## =============================================================================

## X/Z the climber's body centre holds while on the face (y is ignored; the
## climb tracks the character's feet height).
@export var grab := Vector3.ZERO
## Feet Y where the climb finishes and the character pulls over the lip.
@export var top_y := 8.97
## Handhold heights (world Y, ascending) the climber pauses at. These match the
## kit geometry: cliff ledges [1.9, 3.7, 5.5, 7.3], root-wall knots [1.6, 3.0, 4.4, 5.8].
@export var grips: Array[float] = []
## Where the character stands after the dismount (world position).
@export var landing := Vector3.ZERO

func _ready() -> void:
	add_to_group("climbable")
