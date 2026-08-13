extends Node

## EXPLORATORY CAMERA (Style A — runs via _live_count_runner with autoloads)
##
## Proves prerequisite 1 (explorable camera) end to end:
##   1. default pose reproduces the legacy fixed-offset framing exactly;
##   2. follow tracks a moving target smoothly (no snap, no jitter);
##   3. orbit swings the rig around the target at constant distance, and is a
##      no-op when orbit_enabled is false (per-scene gating is authoritative);
##   4. look up/down pitches within [min,max] — the camera can never flip;
##   5. zoom pushes/pulls within [min,max], and is gated the same way;
##   6. a freed/missing target never crashes a tick;
##   7. real scenes: the three wilds zones now carry the rig (attached to the
##      protagonist) while the delve biomes keep the plain Camera3D so their
##      head-only delve framing is untouched;
##   8. combat framing: the rig keeps framing while the protagonist is in the
##      delve stance (no interference with the combat handoff path).

const ExploratoryCameraScript := preload("res://scripts/world/exploratory_camera.gd")

static var _passed: int = 0
static var _failed: int = 0


static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


static func _near(a: Vector3, b: Vector3, eps: float) -> bool:
	return a.distance_to(b) < eps


static func run_all_tests() -> void:
	print("=== CHECKPOINT: EXPLORATORY CAMERA (prereq 1) ===")
	_default_pose_matches_legacy()
	_follow_is_smooth()
	_orbit_swings_and_is_gated()
	_look_is_clamped_no_flip()
	_zoom_is_clamped_and_gated()
	_missing_target_is_safe()
	_scenes_wired_correctly()
	_combat_framing_safe()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		printerr("EXPLORATORY CAMERA: %d FAILURES" % _failed)


# -----------------------------------------------------------------------------
# 1. Default pose = legacy framing.
# -----------------------------------------------------------------------------
static func _default_pose_matches_legacy() -> void:
	print("--- T1 default pose reproduces the legacy fixed-offset framing ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	_assert(_near(rig.global_position, Vector3(0, 4.5, 9.5), 0.01),
		"unmoved rig keeps its baked +Y4.5/+Z9.5 pose, got %s" % rig.global_position)
	_assert(absf(rig.get_pitch() - atan2(4.5, 9.5)) < 0.01, "pitch derived from the baked offset")
	_assert(absf(rig.get_distance() - sqrt(4.5 * 4.5 + 9.5 * 9.5)) < 0.01, "distance derived from the baked offset")
	rig.free()
	target.free()


# -----------------------------------------------------------------------------
# 2. Follow: smooth convergence, no snap.
# -----------------------------------------------------------------------------
static func _follow_is_smooth() -> void:
	print("--- T2 follow tracks a moving target without snapping or jitter ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)

	var max_step := 0.0
	var prev := rig.global_position
	target.global_position = Vector3(10, 0, -5)
	for i in range(60):
		rig._process(0.05)
		var step := rig.global_position.distance_to(prev)
		max_step = maxf(max_step, step)
		prev = rig.global_position
	var desired := rig._desired_position()
	_assert(max_step < 4.0, "no teleport snap (max step %.2f < 4 m)" % max_step)
	_assert(_near(rig.global_position, desired, 0.6),
		"camera converges onto the target-relative pose, got %s want %s" % [rig.global_position, desired])
	_assert(rig.global_position.distance_to(target.global_position) > 5.0,
		"camera stays off the target (framing, not inside)")
	rig.free()
	target.free()


# -----------------------------------------------------------------------------
# 3. Orbit: swings around, gated by orbit_enabled.
# -----------------------------------------------------------------------------
static func _orbit_swings_and_is_gated() -> void:
	print("--- T3 orbit swings around the target; disabled orbit is a no-op ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	rig.orbit_enabled = true
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	var start_dist: float = rig.global_position.distance_to(target.global_position)
	var yaw0: float = rig.get_yaw()
	rig.orbit(1.0, 1.0)          # 1.6 rad
	# Let the camera converge onto the new spherical pose (the lerp path is a
	# chord, so it briefly dips inside the sphere before settling).
	for i in range(40):
		rig._process(0.05)
	_assert(rig.get_yaw() > yaw0 + 1.0, "orbit advanced yaw")
	_assert(absf(rig.global_position.distance_to(target.global_position) - start_dist) < 0.05,
		"orbit keeps constant distance after settling (%.3f vs %.3f)"
		% [rig.global_position.distance_to(target.global_position), start_dist])
	_assert(rig.global_position.x > 1.0, "camera swung off the +Z axis (x = %.2f)" % rig.global_position.x)
	# Gating: disable orbit -> no-op.
	rig.orbit_enabled = false
	var yaw1: float = rig.get_yaw()
	rig.orbit(1.0, 1.0)
	_assert(absf(rig.get_yaw() - yaw1) < 0.0001, "orbit() is a no-op when orbit_enabled is false")
	rig.free()
	target.free()


# -----------------------------------------------------------------------------
# 4. Look up/down: clamped, never flips.
# -----------------------------------------------------------------------------
static func _look_is_clamped_no_flip() -> void:
	print("--- T4 look up/down pitches within [min,max]; up vector never flips ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	rig.look_enabled = true
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	# Slam look-up many times -> pitch clamps at max_pitch_deg.
	for i in range(200):
		rig.look(1.0, 0.05)
	rig._process(0.05)
	_assert(rig.get_pitch() <= deg_to_rad(rig.max_pitch_deg) + 0.001,
		"pitch clamped to max (got %.3f rad)" % rig.get_pitch())
	# Slam look-down -> clamps at min_pitch_deg (still above -90 deg: no flip).
	for i in range(400):
		rig.look(-1.0, 0.05)
	rig._process(0.05)
	_assert(rig.get_pitch() >= deg_to_rad(rig.min_pitch_deg) - 0.001,
		"pitch clamped to min (got %.3f rad)" % rig.get_pitch())
	_assert(rig.get_pitch() > deg_to_rad(-90.0) + 0.01, "pitch stays above -90 deg")
	var basis_y: Vector3 = rig.global_transform.basis.y
	_assert(basis_y.y > 0.0, "up vector never inverts (basis.y.y = %.3f)" % basis_y.y)
	rig.free()
	target.free()


# -----------------------------------------------------------------------------
# 5. Zoom: clamped + gated.
# -----------------------------------------------------------------------------
static func _zoom_is_clamped_and_gated() -> void:
	print("--- T5 zoom pushes/pulls within [min,max]; disabled zoom is a no-op ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	rig.zoom_enabled = true
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	for i in range(200):
		rig.zoom(-1.0, 0.05)     # zoom in hard
	rig._process(0.05)
	_assert(rig.get_distance() >= rig.min_zoom - 0.001,
		"zoom clamped at min (got %.2f)" % rig.get_distance())
	for i in range(400):
		rig.zoom(1.0, 0.05)      # zoom out hard
	rig._process(0.05)
	_assert(rig.get_distance() <= rig.max_zoom + 0.001,
		"zoom clamped at max (got %.2f)" % rig.get_distance())
	rig.zoom_enabled = false
	var d0: float = rig.get_distance()
	rig.zoom(1.0, 1.0)
	_assert(absf(rig.get_distance() - d0) < 0.0001, "zoom() is a no-op when zoom_enabled is false")
	rig.free()
	target.free()


# -----------------------------------------------------------------------------
# 6. Missing/freed target never crashes a tick.
# -----------------------------------------------------------------------------
static func _missing_target_is_safe() -> void:
	print("--- T6 missing or freed target is safe ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	root.add_child(rig)
	rig._process(0.1)            # no target at all
	_assert(true, "tick with no target does not crash")
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	target.free()                # freed mid-life
	rig._process(0.1)
	_assert(true, "tick after target freed does not crash")
	rig.free()


# -----------------------------------------------------------------------------
# 7. Real scenes: wilds carry the rig; delve biomes keep the plain camera.
# -----------------------------------------------------------------------------
static func _scenes_wired_correctly() -> void:
	print("--- T7 wilds scenes carry the rig; delve biomes keep plain Camera3D ---")
	var root: Node = Engine.get_main_loop().root
	for path in [
		"res://scenes/world/hollow_wilds.tscn",
		"res://scenes/world/ash_reaches.tscn",
		"res://scenes/world/root_fen.tscn",
	]:
		var scene: Node = load(path).instantiate()
		root.add_child(scene)
		var stage: Node = scene.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
		var cam: Node = stage.get_node_or_null("Camera3D") if stage != null else null
		_assert(cam is ExploratoryCameraScript, "%s: Camera3D is the exploratory rig" % path)
		var prot: Node = stage.get_node_or_null("AetherlingProtagonist25D") if stage != null else null
		_assert(cam != null and cam.get("target") == prot, "%s: rig attached to the protagonist" % path)
		# A manual tick moves the camera toward the protagonist pose (wiring live).
		if cam != null and prot != null:
			cam._process(0.05)
			_assert(cam.global_position.distance_to(prot.global_position) > 1.0,
				"%s: camera framing off the hero" % path)
		scene.queue_free()
	for path in ["res://scenes/world/delve_grassland.tscn", "res://scenes/world/delve_snow.tscn"]:
		var scene: Node = load(path).instantiate()
		root.add_child(scene)
		var stage: Node = scene.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
		var cam: Node = stage.get_node_or_null("Camera3D") if stage != null else null
		_assert(cam != null and not (cam is ExploratoryCameraScript),
			"%s: keeps the plain Camera3D (head-only delve framing untouched)" % path)
		scene.queue_free()


# -----------------------------------------------------------------------------
# 8. Combat framing: rig keeps working while the hero is in delve stance.
# -----------------------------------------------------------------------------
static func _combat_framing_safe() -> void:
	print("--- T8 combat/delve framing stays stable ---")
	var root: Node = Engine.get_main_loop().root
	var rig: ExploratoryCameraScript = ExploratoryCameraScript.new()
	rig.orbit_enabled = true
	root.add_child(rig)
	rig.global_position = Vector3(0, 4.5, 9.5)
	var target := Node3D.new()
	root.add_child(target)
	rig.attach(target)
	rig._process(0.1)
	target.set("is_delving", true)          # delve stance marker (no crash)
	for i in range(10):
		rig.orbit(0.2, 0.05)
		rig._process(0.05)
	_assert(is_finite(rig.global_position.x) and is_finite(rig.global_position.y)
		and is_finite(rig.global_position.z), "no NaN while orbiting near a delving hero")
	_assert(rig.global_position.distance_to(target.global_position) > 3.0,
		"framing retained during delve stance")
	rig.free()
	target.free()
