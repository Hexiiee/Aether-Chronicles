extends SceneTree

## Phase A 2.5D runtime verification suite.
##
## Exercises the Character25D pipeline directly (no rendering required for the
## scaling / shader / flag assertions; instanced scenes are freed after).
##
## Run:
##   godot --headless --path <project> --script res://tests/test_character_25d.gd
##
## Mirrors test_save_load_roundtrip.gd's --script discipline: autoload globals
## are referenced at runtime, inside a deferred first-frame method.

var _passed := 0
var _failed := 0
var _subroot: Node


func _init() -> void:
	call_deferred("_run_tests")


# Matches the project's --script SceneTree convention: the deferred entry point
# takes no args; the SceneTree's own `root` (the root Window) is the add_child
# target. (call_deferred does NOT auto-inject an argument, so passing `root` as
# a parameter would fail with "expected 1 argument, called with 0".)
func _run_tests() -> void:
	var root := self.root
	_subroot = Node.new()
	_subroot.name = "TestSubroot"
	root.add_child(_subroot)
	print("=== CHECKPOINT 2.5D: CHARACTER25D RUNTIME VERIFICATION ===")
	print()

	print("DBG subroot created")
	# These three are coroutines (they `await create_timer`); awaiting them is
	# required so their assertions run on live nodes BEFORE _subroot is freed and
	# the process quits. Calling them without `await` would suspend them, run the
	# teardown prematurely, and then resume them against already-freed objects.
	await _test_scaling_pipeline()
	print("DBG scaling done")
	await _test_shader_material_flags()
	print("DBG shader done")
	await _test_effect_params()
	print("DBG effect done")
	_test_generator_binary_alpha()
	print("DBG generator done")
	await _test_unit_scene()
	print("DBG unit scene done")
	await _test_protagonist_scene()
	print("DBG protagonist scene done")

	_subroot.queue_free()
	_finish()


# --------------------------------------------------------------------------
# 1. pixel_size derived from world_height + opaque bounds (deliverable 3)
# --------------------------------------------------------------------------
func _test_scaling_pipeline() -> void:
	print("--- Scaling pipeline (pixel_size = 1 / PPM) ---")
	var chr := _make_character(128, 128)
	chr.world_height = 2.0
	chr.reference_animation = &"idle"
	chr.set_sprite_frames(_two_frame_frames(128, 128, &"idle"), &"idle")
	await create_timer(0.05).timeout

	var expected_ppm := 128.0 / 2.0
	assert_almost_eq(chr.pixels_per_meter, expected_ppm, 0.001, "pixels_per_meter = opaque_h / world_height")
	assert_almost_eq(chr.sprite.pixel_size, 1.0 / expected_ppm, 0.001, "pixel_size = 1 / PPM")
	assert_almost_eq(chr.get_current_world_height(), 2.0, 0.01, "current world height == world_height")

	# Per-animation override: a shorter animation should get its own pixels/m.
	chr.animation_heights = {"walk": 1.0}
	chr.set_sprite_frames(_two_frame_frames(128, 64, &"walk"), &"walk")
	await create_timer(0.05).timeout
	var expected_walk_ppm := 64.0 / 1.0
	assert_almost_eq(chr.sprite.pixel_size, 1.0 / expected_walk_ppm, 0.001, "per-animation pixel_size uses its own height")
	chr.queue_free()


# --------------------------------------------------------------------------
# 2. alpha-cut flags + shared shader material (deliverables 4 & 5)
# --------------------------------------------------------------------------
func _test_shader_material_flags() -> void:
	print("--- Alpha-cut flags + shared shader material ---")
	var chr := _make_character(128, 128)
	# Set the exposed properties BEFORE frames so the material is built with them.
	chr.alpha_scissor = 0.42
	chr.ambient_lift = 0.3
	chr.billboard_y = true
	chr.set_sprite_frames(_two_frame_frames(128, 128, &"idle"), &"idle")
	await create_timer(0.05).timeout

	assert_equals(int(chr.sprite.alpha_cut), int(SpriteBase3D.ALPHA_CUT_DISCARD), "sprite alpha_cut = DISCARD")
	assert_almost_eq(chr.sprite.alpha_scissor_threshold, 0.42, 0.001, "sprite alpha_scissor_threshold mirrors property")
	assert_true(chr.sprite.material_override is ShaderMaterial, "sprite uses a ShaderMaterial override")
	var sm := chr.sprite.material_override as ShaderMaterial
	assert_true(sm.shader != null, "shader assigned")
	assert_almost_eq(float(sm.get_shader_parameter("alpha_scissor")), 0.42, 0.001, "shader alpha_scissor param pushed")
	assert_almost_eq(float(sm.get_shader_parameter("ambient_lift")), 0.3, 0.001, "shader ambient_lift param pushed")
	assert_true(bool(sm.get_shader_parameter("billboard_y")), "shader billboard_y param pushed")
	chr.queue_free()


# --------------------------------------------------------------------------
# 3. Effect API is shader-driven (deliverable 5)
# --------------------------------------------------------------------------
func _test_effect_params() -> void:
	print("--- Effect API -> shader uniforms ---")
	var chr := _make_character(128, 128)
	chr.set_sprite_frames(_two_frame_frames(128, 128, &"idle"), &"idle")
	await create_timer(0.05).timeout
	var sm := chr.sprite.material_override as ShaderMaterial

	chr.sprite_modulate = Color(0.2, 1.0, 0.2, 1.0)
	assert_color_eq(Color(sm.get_shader_parameter("modulate_color")), chr.sprite_modulate, "sprite_modulate -> modulate_color")
	chr.tint_color = Color(1.0, 0.0, 0.0, 1.0)
	chr.tint_amount = 0.5
	assert_color_eq(Color(sm.get_shader_parameter("tint_color")), chr.tint_color, "tint_color -> shader")
	assert_almost_eq(float(sm.get_shader_parameter("tint_amount")), 0.5, 0.001, "tint_amount -> shader")
	chr.dissolve = 0.25
	assert_almost_eq(float(sm.get_shader_parameter("dissolve")), 0.25, 0.001, "dissolve -> shader (alpha-cut fade)")

	chr.flash(Color(1.0, 0.2, 0.2, 1.0), 0.01, 0.05)
	# Sample mid-flash: attack (0.01s) lifts flash_amount to 1.0, then decay (0.05s)
	# returns it to 0 by 0.06s. Checking at the end would always read 0, so sample
	# while the tween is still in flight.
	await create_timer(0.03).timeout
	assert_true(chr.flash_amount > 0.0, "flash() drives flash_amount via tween")
	chr.queue_free()


# --------------------------------------------------------------------------
# 4. Procedural generator outputs binary alpha (deliverable 6 + alpha-cut)
# --------------------------------------------------------------------------
func _test_generator_binary_alpha() -> void:
	print("--- PlaceholderSpriteGenerator: binary alpha + 2-frame idle ---")
	var hero := PlaceholderSpriteGenerator.create_hero_frames("Pyre")
	assert_true(hero is SpriteFrames, "create_hero_frames returns SpriteFrames")
	assert_true(hero.has_animation(&"idle"), "hero frames have idle")
	assert_equals(hero.get_frame_count(&"idle"), 2, "hero idle has 2 frames (animation-ready)")
	var tex := hero.get_frame_texture(&"idle", 0)
	assert_true(tex != null, "hero frame texture non-null")
	var img := tex.get_image()
	assert_true(img != null, "hero frame image decompressible")
	# corner -> transparent, centre -> opaque: binary alpha, so alpha-cut is lossless.
	assert_almost_eq(img.get_pixel(0, 0).a, 0.0, 0.001, "hero corner alpha == 0 (binary)")
	assert_almost_eq(img.get_pixel(int(img.get_width()/2), int(img.get_height()/2)).a, 1.0, 0.001, "hero centre alpha == 1 (binary)")

	var mon := PlaceholderSpriteGenerator.create_monster_frames("Umbra")
	assert_true(mon.has_animation(&"idle"), "monster frames have idle")
	assert_equals(mon.get_frame_count(&"idle"), 2, "monster idle has 2 frames")
	# SpriteFrames are RefCounted; let the engine reclaim them (do NOT .free()).


# --------------------------------------------------------------------------
# 5. Instanced Unit25D scene (deliverable 2 + 3 in the real scene)
# --------------------------------------------------------------------------
func _test_unit_scene() -> void:
	print("--- Instanced Unit25D scene ---")
	var scene := load("res://scenes/entities/unit_25d.tscn") as PackedScene
	assert_true(scene != null, "unit_25d.tscn loads")

	var hero := scene.instantiate() as Unit25D
	hero.element_name = "Pyre"
	hero.is_enemy = false
	_subroot.add_child(hero)
	await create_timer(0.15).timeout
	assert_true(hero.sprite is AnimatedSprite3D, "Unit25D sprite is AnimatedSprite3D (migration)")
	assert_true(hero.sprite.material_override is ShaderMaterial, "Unit25D uses shared shader")
	assert_almost_eq(hero.get_current_world_height(), 1.8, 0.05, "hero world height ~= 1.8 m (was invisible before Phase A)")
	hero.queue_free()
	await create_timer(0.05).timeout

	var enemy := scene.instantiate() as Unit25D
	enemy.element_name = "Umbra"
	enemy.is_enemy = true
	_subroot.add_child(enemy)
	await create_timer(0.15).timeout
	assert_almost_eq(enemy.get_current_world_height(), 2.1, 0.05, "enemy world height ~= 2.1 m")
	enemy.queue_free()
	await create_timer(0.05).timeout


# --------------------------------------------------------------------------
# 6. Instanced AetherlingProtagonist25D scene (deliverable 2 + 8)
# --------------------------------------------------------------------------
func _test_protagonist_scene() -> void:
	print("--- Instanced AetherlingProtagonist25D scene ---")
	var scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	assert_true(scene != null, "aetherling_protagonist_25d.tscn loads")

	var a := scene.instantiate() as AetherlingProtagonist25D
	_subroot.add_child(a)
	await create_timer(0.15).timeout
	assert_true(a.rig != null, "protagonist rig (Skeleton2D/MopletRig) wired")
	assert_true(a.billboard_sprite != null and a.billboard_sprite.material_override is ShaderMaterial, "protagonist uses shared shader")
	assert_almost_eq(a.get_current_world_height(), 1.1, 0.05, "Moplet surface world height ~= 1.1 m (was 3.28 m before)")

	# Delve toggle (deliverable 8): edge-triggered, swaps to delve animation.
	var before := a.is_delving
	a.toggle_delve()
	await create_timer(0.05).timeout
	assert_true(a.is_delving != before, "toggle_delve flips stance")
	assert_equals(a.rig_player.current_animation, &"delve", "delve stance plays 'delve' animation")
	assert_almost_eq(a.ground_offset, -0.1, 0.001, "delve stance lowers ground_offset (burrowed)")
	a.queue_free()
	await create_timer(0.05).timeout


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------
func _make_character(tex_w: int, tex_h: int) -> Character25D:
	var chr := Character25D.new()
	chr.name = "TestChar"
	var spr := AnimatedSprite3D.new()
	spr.name = "Sprite"
	chr.add_child(spr)
	_subroot.add_child(chr)
	return chr


func _two_frame_frames(w: int, h: int, anim: StringName) -> SpriteFrames:
	# Opaque to the FULL canvas so Image.get_used_rect() == (0,0,w,h); this
	# mirrors the real Moplet art (which fills its canvas) and makes the
	# opaque-height == texture-height, as the scaling math assumes.
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var sf := SpriteFrames.new()
	sf.add_animation(anim)
	sf.set_animation_speed(anim, 2)
	sf.add_frame(anim, tex)
	sf.add_frame(anim, tex)
	sf.set_animation_loop(anim, true)
	return sf


func _finish() -> void:
	print()
	print("=== 2.5D TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		call_deferred("quit", 1)
	else:
		call_deferred("quit")


func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: %s (got %s, expected %s)" % [message, str(actual), str(expected)])
	else:
		_passed += 1


func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: %s" % message)
	else:
		_passed += 1


func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: %s" % message)
	else:
		_passed += 1


func assert_almost_eq(actual: float, expected: float, tol: float, message: String) -> void:
	if abs(actual - expected) > tol:
		_failed += 1
		push_error("ASSERT FAILED: %s (got %f, expected %f +- %f)" % [message, actual, expected, tol])
	else:
		_passed += 1


func assert_color_eq(actual: Color, expected: Color, message: String) -> void:
	if actual.is_equal_approx(expected):
		_passed += 1
	else:
		_failed += 1
		push_error("ASSERT FAILED: %s (got %s, expected %s)" % [message, str(actual), str(expected)])
