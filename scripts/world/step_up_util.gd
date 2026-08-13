class_name StepUpUtil
extends RefCounted

## =============================================================================
## STEP-UP LIFT — shared ledge/step traversal for ground creatures.
##
## CharacterBody3D.move_and_slide() in Godot 4 has NO built-in step-up: a
## creature walking into a stair riser or ledge face stops dead (empirically
## even a 0.2 m lip blocks it). This is the cast-based lift used by the
## Aetherling protagonist (scripts/entities/aetherling_protagonist_25d.gd,
## _try_step_up) extracted into a shared utility so FeralRoamer and any future
## ground creature climb authored steps/ledges without duplicating the logic.
##
## Ground rules (identical to the protagonist's proven version):
##   * only fires when the body is GROUNDED and moving horizontally — the
##     caller guards that;
##   * a forward ray at shin height confirms the block is a near-VERTICAL face
##     (normal.y low). Steep-but-walkable ramps (normal.y high) are NOT lifted
##     — they keep their floor_max_angle behaviour;
##   * clearance spheres at step height (above the body and half a metre ahead)
##     prevent the lift from shoving the creature into a ceiling or wall;
##   * the lift is an instant y += step_height — it reads as a hop, matching
##     the protagonist, and costs no extra physics work.
##
## Step height is per-creature: the Aetherling uses 1.2 m, a squat feral uses
## 1.0 m. Keep authored risers within the creature's height.
## =============================================================================

## Cast the lift for `body` stepping in `move_dir`. Returns true when a lift
## was applied (useful for tests/telemetry).
static func try_step_up(body: CharacterBody3D, move_dir: Vector3, step_height: float) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if step_height <= 0.0 or move_dir.length() < 0.01:
		return false
	var space := body.get_world_3d().direct_space_state

	# Forward ray at shin height — confirm the block is a near-vertical face
	# (a step riser / ledge face), not a steep slope.
	var from := body.global_position + Vector3(0, 0.05, 0)
	var to := from + move_dir.normalized() * 0.7
	var ray := PhysicsRayQueryParameters3D.create(from, to)
	ray.collision_mask = body.collision_mask
	ray.exclude = [body]
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return false
	if (hit["normal"] as Vector3).y >= 0.35:
		# A ramp/steep floor: not a wall — let move_and_slide handle it.
		return false

	# Clearance at step height directly above the body.
	var sphere := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	sphere.shape = shape
	sphere.collision_mask = body.collision_mask
	sphere.exclude = [body]
	sphere.transform = Transform3D(Basis.IDENTITY,
		body.global_position + Vector3(0, step_height + 0.45, 0))
	if not space.intersect_shape(sphere, 8).is_empty():
		return false

	# Landing spot at step height, half a metre ahead.
	sphere.transform = Transform3D(Basis.IDENTITY,
		body.global_position + move_dir.normalized() * 0.5
		+ Vector3(0, step_height + 0.45, 0))
	if not space.intersect_shape(sphere, 8).is_empty():
		return false

	body.global_position.y += step_height
	return true
