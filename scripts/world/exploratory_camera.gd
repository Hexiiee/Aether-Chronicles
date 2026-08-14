class_name ExploratoryCamera3D
extends Camera3D

## =============================================================================
## EXPLORATORY CAMERA — reusable follow camera with optional orbit / look /
## zoom, per-scene configurable (2026-08-13 Aetherfall prerequisite 1).
##
## Self-driving: when `target` is set it holds the target in frame from a
## yaw/pitch/distance rig pose, smoothed with `follow_smoothing`. With every
## flag off and the node placed at the legacy stage offset, the default pose
## reproduces the existing fixed-offset follow EXACTLY (the camera keeps its
## baked transform because _snap_to_pose() derives yaw/pitch/distance from it).
##
## Per-scene config lives in the .tscn node (exports below). Scenes that do
## NOT use this rig keep their hand-rolled lerp+look_at and are untouched.
##
## Deliberately minimal + dependency-free: no SpringArm, no joystick/pointer
## capture, no interpolation packs. It reads three input actions (added to
## project.godot) and otherwise just follows. Combat is unaffected: the rig
## only reads the target's transform; when a scene swaps to combat_arena the
## whole world scene (and rig) frees naturally.
## =============================================================================

# --- per-scene config --------------------------------------------------------
## Orbit (camera_orbit_left/right) rotates the rig around the target.
@export var orbit_enabled: bool = false
## Zoom (camera_zoom_in/out) pushes/pulls the rig distance.
@export var zoom_enabled: bool = false
## Look (camera_look_up/down) raises/lowers the rig pitch. Kept separate from
## orbit so a scene can allow pitching without full orbiting if desired.
@export var look_enabled: bool = true

## Radians per second for orbit yaw, look pitch, and zoom distance.
@export var orbit_sensitivity: float = 1.6
@export var look_sensitivity: float = 1.1
@export var zoom_sensitivity: float = 4.0

## Pitch clamp (degrees from horizontal). Bounded well inside ±90° so the
## camera can never flip its up vector.
@export var min_pitch_deg: float = -25.0
@export var max_pitch_deg: float = 60.0

## Rig distance clamps (metres).
@export var min_zoom: float = 5.0
@export var max_zoom: float = 16.0

## Frame-rate-independent follow smoothing (higher = snappier; the legacy
## scenes use weight 5.0/s).
@export var follow_smoothing: float = 5.0

## Height above the target's feet the camera looks at.
@export var aim_height: float = 0.9

## Optional explicit default pose. When left ZERO the rig derives its pose
## from the node's baked transform on attach (legacy framing preserved).
@export var default_pitch_deg: float = 0.0
@export var default_yaw_deg: float = 0.0
@export var default_distance: float = 0.0

## The subject to frame (the Aetherling). Attach via attach() or set directly.
var target: Node3D = null

# --- rig state ---------------------------------------------------------------
var _yaw: float = 0.0          # rad around Y; 0 = camera on the +Z side (legacy)
var _pitch: float = 0.0        # rad elevation above horizontal
var _distance: float = 10.5    # rig distance from the target
var _has_pose: bool = false


## Point the camera at a subject. Derives the initial rig pose from either the
## exported defaults or the node's baked transform, so existing framing is kept.
func attach(t: Node3D) -> void:
	target = t
	_snap_to_pose()


func _snap_to_pose() -> void:
	if target == null:
		return
	if default_distance > 0.0:
		_yaw = deg_to_rad(default_yaw_deg)
		_pitch = deg_to_rad(default_pitch_deg)
		_distance = default_distance
	else:
		var off := global_position - target.global_position
		var horiz := Vector2(off.x, off.z).length()
		_distance = clampf(off.length(), min_zoom, max_zoom)
		_pitch = atan2(off.y, maxf(horiz, 0.001))
		_yaw = atan2(off.x, maxf(off.z, 0.001)) if absf(off.z) > 0.001 else (PI / 2.0 if off.x > 0.0 else -PI / 2.0)
		# Clamp the derived pitch into the allowed range. Without this, a camera
		# that starts (nearly) coincident with the target yields _pitch = ±90°,
		# sitting directly above it; look_at() then builds a zero-determinant
		# basis and Godot prints "Condition det == 0 is true" every frame.
		_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_has_pose = true


func _process(delta: float) -> void:
	if target == null or not _has_pose:
		return
	_read_input(delta)
	var desired := _desired_position()
	# Exponential smoothing: frame-rate independent, converges without snap.
	var w := 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired, w)
	# Guard against a degenerate look basis: skip the frame where the camera is
	# (nearly) directly above/below the aim point, which would yield a
	# zero-determinant basis ("det == 0"). The previous orientation persists.
	var aim := target.global_position + Vector3(0, aim_height, 0)
	var to_aim := aim - global_position
	if absf(to_aim.x) > 0.01 or absf(to_aim.z) > 0.01:
		look_at(aim, Vector3.UP)


func _read_input(delta: float) -> void:
	if orbit_enabled:
		var orbit := 0.0
		if Input.is_action_pressed("camera_orbit_left"):
			orbit -= 1.0
		if Input.is_action_pressed("camera_orbit_right"):
			orbit += 1.0
		_yaw += orbit * orbit_sensitivity * delta
	if look_enabled:
		var look := 0.0
		if Input.is_action_pressed("camera_look_up"):
			look += 1.0
		if Input.is_action_pressed("camera_look_down"):
			look -= 1.0
		_pitch = clampf(_pitch + look * look_sensitivity * delta,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	if zoom_enabled:
		var zoom := 0.0
		if Input.is_action_pressed("camera_zoom_in"):
			zoom -= 1.0
		if Input.is_action_pressed("camera_zoom_out"):
			zoom += 1.0
		_distance = clampf(_distance + zoom * zoom_sensitivity * delta,
			min_zoom, max_zoom)


func _desired_position() -> Vector3:
	var horiz := cos(_pitch) * _distance
	return target.global_position \
		+ Vector3(sin(_yaw) * horiz, sin(_pitch) * _distance, cos(_yaw) * horiz)


# --- public driver API (input-independent, used by tests + UI) ---------------
## Orbit the rig. dir: -1 = camera swings left, +1 = swings right. No-op when
## orbit is disabled (so a scene's gating is authoritative, not just cosmetic).
func orbit(dir: float, delta: float) -> void:
	if orbit_enabled:
		_yaw += dir * orbit_sensitivity * delta


## Pitch the rig. dir: +1 = up, -1 = down. Clamped; no-op when look disabled.
func look(dir: float, delta: float) -> void:
	if look_enabled:
		_pitch = clampf(_pitch + dir * look_sensitivity * delta,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


## Zoom the rig. dir: -1 = closer, +1 = farther. Clamped; no-op when zoom off.
func zoom(dir: float, delta: float) -> void:
	if zoom_enabled:
		_distance = clampf(_distance + dir * zoom_sensitivity * delta,
			min_zoom, max_zoom)


## Test/introspection hooks.
func get_yaw() -> float:
	return _yaw


func get_pitch() -> float:
	return _pitch


func get_distance() -> float:
	return _distance
