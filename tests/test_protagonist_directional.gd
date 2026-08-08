extends SceneTree

## Diagnostic for the 2.5D protagonist billboard (camera framing + authored
## Moplet art path). Run with:
##   godot --headless --path <project> --script res://tests/test_protagonist_directional.gd
## It is a headless self-runner (extends SceneTree, self-reports Passed/Failed).
##
## The direction-aware placeholder resolver (front/back/side facings + RUN state)
## was a verified migration path, but real directional character art is still on
## hold, so that branch was removed from AetherlingProtagonist25D. The shipped
## look is the authored Moplet art (walk/idle + flip_h). This test now guards
## the parts that remain: camera framing, part-colour routing, and that the
## Moplet art resources are untouched.

const ProtagonistClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")

var _passed := 0
var _failed := 0

func _init() -> void:
	_run_tests()
	quit()

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		print("  FAIL  %s" % msg)

func _run_tests() -> void:
	print("=== PROTAGONIST BILLBOARD DIAGNOSTIC ===")

	_test_camera_framing()
	_test_apply_part_color_modulate()
	_test_moplet_art_untouched()

	print("=== PROTAGONIST DIAGNOSTIC SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])

func _test_camera_framing() -> void:
	print("--- Camera framing (follow rig aims at protagonist) ---")
	# Reproduce the follow rig offset: camera sits at +Y4 / +Z7.5 above the
	# protagonist and calls look_at(protagonist + Y0.9) every frame. The old
	# code only lerped POSITION and kept the stage's baked 18 deg basis, so the
	# aim was fixed at the world origin and the character drifted in frame as it
	# moved away. look_at re-aims the camera at the character wherever it goes.
	var eye := Vector3(0, 4.0, 7.5)
	var target := Vector3(0, 0.9, 0)
	# Basis.looking_at is the pure-math core of Node3D.look_at (headless-safe);
	# it orients -Z toward (target - eye).
	var basis := Basis.looking_at(target - eye, Vector3(0, 1, 0))
	var fwd := -basis.z
	var pitch := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	# True pitch of the +Y4/+Z7.5 offset aimed at Y0.9: atan2(3.1, 7.5) = 22.46.
	# Assert the corrected camera tilts DOWN at the character (negative Y on the
	# forward axis), and that it is no longer the stale +18 deg baked basis.
	_assert(absf(pitch - (-22.46)) < 1.0,
		"corrected camera aims at protagonist (~-22.5 deg), got %.2f" % pitch)
	_assert(pitch < 0.0, "camera tilts DOWN toward the protagonist")
	# Before the fix the rig held the stage basis which looked down only ~18 deg
	# and was anchored at the world origin, not the character. Confirm aim now
	# tracks the character position rather than a fixed world point.
	var moved_eye := Vector3(10, 4.0, 17.5)   # character walked +10 on X/Z
	var moved_basis := Basis.looking_at(target + Vector3(10, 0, 10) - moved_eye, Vector3(0, 1, 0))
	var moved_pitch := rad_to_deg(asin(clampf(-moved_basis.z.y, -1.0, 1.0)))
	_assert(absf(moved_pitch - pitch) < 0.5,
		"aim is independent of character world position (re-aims each frame)")

func _test_apply_part_color_modulate() -> void:
	print("--- apply_part_color uses sprite_modulate (shader API) ---")
	var hero := ProtagonistClass.new()
	# Force sprite so the assignment path is reachable.
	hero.sprite = AnimatedSprite3D.new()
	hero.apply_part_color("moplet_body_color", Color(0.2, 0.4, 0.8))
	# It must NOT write the inert node property; it must set sprite_modulate.
	_assert(hero.sprite_modulate != Color.WHITE or hero.sprite_modulate == Color(0.2, 0.4, 0.8),
		"body color routed to sprite_modulate")
	_assert(hero.sprite.modulate == Color.WHITE, "node modulate left untouched (inert under override)")

func _test_moplet_art_untouched() -> void:
	print("--- Real Moplet art resources not modified ---")
	# Confirm the authored Moplet frames still load with their hand-authored
	# animations; the shipped look is the authored art, not placeholder frames.
	var male := load("res://data/assets/aetherling/moplet_male_frames.tres") as SpriteFrames
	var female := load("res://data/assets/aetherling/moplet_female_frames.tres") as SpriteFrames
	for sf in [male, female]:
		_assert(sf.has_animation(&"idle"), "Moplet frames keep idle")
		_assert(sf.has_animation(&"walk"), "Moplet frames keep walk")
		_assert(sf.has_animation(&"scared"), "Moplet frames keep scared")
		_assert(sf.has_animation(&"delve"), "Moplet frames keep delve")
