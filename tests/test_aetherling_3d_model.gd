extends SceneTree

## =============================================================================
## AETHERLING TRUE-3D RENDERER TEST (Style B - run with --script)
##
## Guards the `use_3d_model` toggle on AetherlingProtagonist25D (default OFF):
##   * default path keeps the 2D billboard/Skeleton2D rig fully intact,
##   * the GLB (data/assets/aetherling/aetherling.glb) spawns under "Model3D"
##     with all 13 clips: idle/walk/run/delve/climb/scared/emote_happy loops
##     + jump/attack/skill_cast/hurt/death/emote_surprised one-shots (loops
##     marked LOOP_LINEAR, one-shots LOOP_NONE with play_action() auto-return),
##   * facing is ROTATION-based (never negative scale),
##   * set_part_modulate() -> Mat_Ae_* tint adapter tints the RIGHT zones and
##     duplicates every zone material PER INSTANCE (no cross-instance bleed).
##
## Run:  godot --headless --path . --script res://tests/test_aetherling_3d_model.gd
## =============================================================================

const ProtagonistClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")
const SCENE := preload("res://scenes/entities/aetherling_protagonist_25d.tscn")

var _passed := 0
var _failed := 0
var _ran := false


func _process(_delta: float) -> bool:
	if _ran:
		return false  # keep iterating while the async one-shot test awaits
	_ran = true
	_run_all()
	return false


func _run_all() -> void:
	_run_tests()
	await _test_3d_one_shot_actions()
	await _test_gameplay_wiring()
	_finish()


func _finish() -> void:
	print("\nPassed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		print("  FAIL  %s" % msg)


func _run_tests() -> void:
	print("=== AETHERLING TRUE-3D RENDERER TEST ===")
	_test_default_2d_path_intact()
	_test_3d_model_spawns()
	_test_3d_animations_loopable()
	_test_3d_facing_is_rotation()
	_test_tint_adapter_slot_mapping()
	_test_material_duplication_per_instance()
	_test_apply_part_color_routes()
	print("=== SUMMARY ===")


func _make_protagonist(use_3d: bool) -> Node:
	var p := SCENE.instantiate()
	p.use_3d_model = use_3d
	root.add_child(p)
	return p


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()


func _test_default_2d_path_intact() -> void:
	print("--- default path (use_3d_model = false) is untouched ---")
	var p := _make_protagonist(false)
	var sprite := p.get_node_or_null("Sprite")
	var vp := p.get_node_or_null("RigViewport")
	_assert(p.model == null, "no 3D model on the default path")
	_assert(p.model_player == null, "no model AnimationPlayer on the default path")
	_assert(sprite != null and (sprite as Node3D).visible, "2D Sprite billboard still visible")
	_assert(vp is SubViewport and (vp as SubViewport).render_target_update_mode != SubViewport.UPDATE_DISABLED,
		"RigViewport still rendering (rig path live)")
	_assert(p.get("rig") != null, "Skeleton2D rig resolved by the default path")
	_assert(p.play_animation(&"idle"), "2D path still plays idle through the rig")
	_free(p)


func _test_3d_model_spawns() -> void:
	print("--- use_3d_model = true spawns the GLB ---")
	var p := _make_protagonist(true)
	_assert(p.model != null, "Model3D instantiated")
	_assert(p.model_player != null, "model AnimationPlayer resolved")
	var sprite := p.get_node_or_null("Sprite")
	var vp := p.get_node_or_null("RigViewport")
	_assert(sprite == null or not (sprite as Node3D).visible, "2D billboard hidden in 3D mode")
	_assert(vp is SubViewport and (vp as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"RigViewport rendering stopped in 3D mode")
	if p.model_player != null:
		for anim in [&"idle", &"walk", &"run", &"delve", &"climb", &"scared",
				&"emote_happy", &"jump", &"attack", &"skill_cast", &"hurt",
				&"death", &"emote_surprised"]:
			_assert(p.model_player.has_animation(anim), "GLB clip '%s' present" % anim)
	_assert(p.model != null and p.model.find_children("*", "MeshInstance3D", true, false).size() == 11,
		"all 11 Mat_Ae_* zone meshes present")
	_free(p)


func _test_3d_animations_loopable() -> void:
	print("--- 3D clips play; loops LOOP_LINEAR, one-shots LOOP_NONE ---")
	var p := _make_protagonist(true)
	if p.model_player == null:
		_assert(false, "model_player resolved (aborts animation checks)")
		_free(p)
		return
	for anim in [&"idle", &"walk", &"run", &"delve", &"climb", &"scared", &"emote_happy"]:
		_assert(p.play_animation(anim), "play_animation(%s) succeeds" % anim)
		_assert(p.model_player.current_animation == anim, "player switched to '%s'" % anim)
		var clip: Animation = p.model_player.get_animation(anim)
		_assert(clip.loop_mode == Animation.LOOP_LINEAR,
			"'%s' loopable (glTF import defaults to LOOP_NONE)" % anim)
	for anim in [&"jump", &"attack", &"skill_cast", &"hurt", &"death", &"emote_surprised"]:
		var clip: Animation = p.model_player.get_animation(anim)
		_assert(clip != null and clip.loop_mode == Animation.LOOP_NONE,
			"'%s' is a one-shot (LOOP_NONE)" % anim)
	_assert(p.play_animation(&"bogus") == false, "unknown clip name falls back safely")
	_free(p)


func _test_3d_one_shot_actions() -> void:
	print("--- play_action plays one-shots and auto-returns to idle ---")
	var p := _make_protagonist(true)
	if p.model_player == null:
		_assert(false, "model_player resolved (aborts play_action checks)")
		_free(p)
		return
	_assert(p.play_action(&"jump"), "play_action(jump) starts the one-shot")
	_assert(p.model_player.current_animation == &"jump", "player switched to 'jump'")
	_assert(p.play_action(&"bogus") == false, "play_action(unknown) fails")
	_assert(p.model_player.current_animation == &"idle", "unknown action falls back to idle")
	# Let the 0.75 s jump finish and confirm the auto-return to idle fires.
	p.model_player.play(&"jump")
	await _wait(0.9)
	if p.model_player.current_animation == &"idle":
		_assert(true, "one-shot auto-returned to idle on finish")
	else:
		_assert(false, "one-shot auto-returned to idle on finish (saw '%s')" % p.model_player.current_animation)
	# A loop passed to play_action plays through without being auto-stopped.
	_assert(p.play_action(&"emote_happy"), "play_action(loop) plays the loop")
	_assert(p.model_player.current_animation == &"emote_happy", "loop action stays on its clip")
	_free(p)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## GAMEPLAY WIRING: the loop clips are driven by real movement/climb states and
## the one-shots by their gameplay triggers (all no-ops on the 2D path, so only
## the 3D path is exercised here):
##   * run          -> char_sprint while moving (3D only; 2D rig has no run)
##   * climb        -> is_climbing (wall-delve)
##   * jump         -> char_jump on the floor
##   * skill_cast   -> summon_hero() (Reliquary Lantern bloom)
func _test_gameplay_wiring() -> void:
	print("--- gameplay clips are wired to their triggers (3D path) ---")

	# Sprint -> run. No GameManager in headless tests means vigor stays null and
	# _can_sprint() is open, so holding char_sprint + a direction is enough.
	var p := _make_protagonist(true)
	if p.model_player == null:
		_assert(false, "model_player resolved (aborts wiring checks)")
		_free(p)
		return
	Input.action_press("char_sprint")
	Input.action_press("char_right")
	await _wait(0.2)
	_assert(p.is_sprinting, "sprint engaged from char_sprint + move input")
	_assert(p.model_player.current_animation == &"run",
		"sprinting plays the 'run' clip (saw '%s')" % p.model_player.current_animation)
	Input.action_release("char_sprint")
	await _wait(0.2)
	_assert(p.model_player.current_animation == &"walk",
		"releasing sprint drops back to 'walk' (saw '%s')" % p.model_player.current_animation)
	Input.action_release("char_right")
	await _wait(0.2)
	_assert(p.model_player.current_animation == &"idle",
		"stopping returns to 'idle' (saw '%s')" % p.model_player.current_animation)

	# Climb -> dedicated climb clip on the 3D path.
	p.is_climbing = true
	p.update_visuals()
	_assert(p.model_player.current_animation == &"climb",
		"wall-delve plays the 'climb' clip (saw '%s')" % p.model_player.current_animation)
	p.is_climbing = false
	p.update_visuals()

	# skill_cast -> summon_hero() (Lantern raise leads the bloom; the lantern
	# may be null in the headless scene, which only skips the bloom itself).
	p.summon_hero()
	_assert(p.model_player.current_animation == &"skill_cast",
		"summon_hero() plays the 'skill_cast' clip (saw '%s')" % p.model_player.current_animation)
	# Let the 1.25 s skill_cast one-shot finish; it auto-returns to idle.
	await _wait(1.4)
	_assert(p.model_player.current_animation == &"idle",
		"skill_cast auto-returned to idle (saw '%s')" % p.model_player.current_animation)

	# Jump -> char_jump while grounded. Needs a real floor for is_on_floor();
	# spawn above it and wait for the protagonist to settle before pressing.
	var floor_body := StaticBody3D.new()
	floor_body.name = "WiringFloor"
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	(floor_shape.shape as BoxShape3D).size = Vector3(8, 0.5, 8)
	floor_body.add_child(floor_shape)
	floor_body.global_position = Vector3(0, -0.26, 0)
	root.add_child(floor_body)
	p.global_position = Vector3(0, 1.0, 0)
	await _wait(0.5)
	Input.action_press("char_jump")
	await _wait(0.05)
	Input.action_release("char_jump")
	_assert(p.model_player.current_animation == &"jump",
		"char_jump plays the 'jump' one-shot (saw '%s')" % p.model_player.current_animation)
	await _wait(1.0)
	_assert(p.model_player.current_animation == &"idle",
		"jump auto-returned to idle after landing (saw '%s')" % p.model_player.current_animation)
	_free(floor_body)
	_free(p)


func _test_3d_facing_is_rotation() -> void:
	print("--- facing is rotation-based, never negative scale ---")
	var p := _make_protagonist(true)
	if p.model == null:
		_assert(false, "model present (aborts facing checks)")
		_free(p)
		return
	p.face_direction(1.0)
	_assert(is_equal_approx(p.model.rotation.y, ProtagonistClass.MODEL_FACE_RIGHT),
		"facing right = MODEL_FACE_RIGHT yaw")
	p.face_direction(-1.0)
	_assert(is_equal_approx(p.model.rotation.y, ProtagonistClass.MODEL_FACE_LEFT),
		"facing left = MODEL_FACE_LEFT yaw (180 deg flip)")
	_assert(not is_equal_approx(p.model.rotation.y, ProtagonistClass.MODEL_FACE_RIGHT),
		"left/right facings differ (rotation flipped)")
	_assert(p.model.scale.x >= 0.0 and p.model.scale.y >= 0.0 and p.model.scale.z >= 0.0,
		"model scale never negative (no mirrored skin)")
	p.face_direction(0.0)
	_assert(is_equal_approx(p.model.rotation.y, ProtagonistClass.MODEL_FACE_LEFT),
		"zero input keeps the current facing (no re-fire)")
	_free(p)


func _test_tint_adapter_slot_mapping() -> void:
	print("--- set_part_modulate -> Mat_Ae_* slot mapping ---")
	var p := _make_protagonist(true)
	if p.model == null:
		_assert(false, "model present (aborts tint checks)")
		_free(p)
		return
	var body_mat := p._model_mats.get("Mat_Ae_Body") as StandardMaterial3D
	var arm_mat := p._model_mats.get("Mat_Ae_Arm") as StandardMaterial3D
	var tail_mat := p._model_mats.get("Mat_Ae_Tail") as StandardMaterial3D
	var eye_mat := p._model_mats.get("Mat_Ae_Eyes") as StandardMaterial3D
	var ear_mat := p._model_mats.get("Mat_Ae_Ear") as StandardMaterial3D
	_assert(body_mat != null and arm_mat != null and tail_mat != null,
		"body slot resolved Body+Arm+Tail zone materials")
	var ear_before: Color = ear_mat.albedo_color
	var green := Color(0.1, 0.8, 0.2)
	var blue := Color(0.2, 0.3, 0.9)
	p.set_part_modulate("body", green)
	p.set_part_modulate("eye", blue)
	_assert(body_mat != null and body_mat.albedo_color.is_equal_approx(green),
		"Mat_Ae_Body tinted by 'body' slot")
	_assert(arm_mat != null and arm_mat.albedo_color.is_equal_approx(green),
		"Mat_Ae_Arm tinted by 'body' slot (body skin group)")
	_assert(tail_mat != null and tail_mat.albedo_color.is_equal_approx(green),
		"Mat_Ae_Tail tinted by 'body' slot (body skin group)")
	_assert(eye_mat != null and eye_mat.albedo_color.is_equal_approx(blue),
		"Mat_Ae_Eyes tinted by 'eye' slot")
	_assert(ear_mat != null and ear_mat.albedo_color.is_equal_approx(ear_before),
		"'eye'/'body' tints did not bleed into Mat_Ae_Ear")
	_assert(p._model_mats.size() == 8, "all 8 Mat_Ae_* zones duplicated per instance")
	_free(p)


func _test_material_duplication_per_instance() -> void:
	print("--- zone materials are duplicated PER INSTANCE (no cross-instance bleed) ---")
	var a := _make_protagonist(true)
	var b := _make_protagonist(true)
	if a.model == null or b.model == null:
		_assert(false, "both models present (aborts duplication checks)")
		_free(a)
		_free(b)
		return
	a.set_part_modulate("body", Color(1.0, 0.0, 0.0))
	var a_body := a._model_mats.get("Mat_Ae_Body") as StandardMaterial3D
	var b_body := b._model_mats.get("Mat_Ae_Body") as StandardMaterial3D
	_assert(a_body != null and b_body != null, "both instances own a Mat_Ae_Body")
	_assert(a_body != b_body, "instances do NOT share the Mat_Ae_Body material")
	_assert(a_body != null and a_body.albedo_color.is_equal_approx(Color(1.0, 0.0, 0.0)),
		"instance A tinted red")
	_assert(b_body != null and not b_body.albedo_color.is_equal_approx(Color(1.0, 0.0, 0.0)),
		"instance B did not inherit A's tint")
	_free(a)
	_free(b)


func _test_apply_part_color_routes() -> void:
	print("--- apply_part_color reaches the GLB zones through the adapter ---")
	var p := _make_protagonist(true)
	if p.model == null:
		_assert(false, "model present (aborts wardrobe routing checks)")
		_free(p)
		return
	var head := p._model_mats.get("Mat_Ae_Head") as StandardMaterial3D
	var head_before: Color = head.albedo_color
	p.apply_part_color("moplet_ear_color", Color(0.5, 0.1, 0.7))
	var ear := p._model_mats.get("Mat_Ae_Ear") as StandardMaterial3D
	_assert(ear != null and ear.albedo_color.is_equal_approx(Color(0.5, 0.1, 0.7)),
		"ear colour reached Mat_Ae_Ear")
	p.apply_part_color("moplet_sigil_color", Color(0.9, 0.9, 0.1))
	var sigil := p._model_mats.get("Mat_Ae_Sigil") as StandardMaterial3D
	_assert(sigil != null and sigil.albedo_color.is_equal_approx(Color(0.9, 0.9, 0.1)),
		"sigil colour reached Mat_Ae_Sigil")
	p.apply_part_color("moplet_blush_color", Color(1.0, 0.5, 0.6))
	var blush := p._model_mats.get("Mat_Ae_Blush") as StandardMaterial3D
	_assert(blush != null and blush.albedo_color.is_equal_approx(Color(1.0, 0.5, 0.6)),
		"blush colour reached Mat_Ae_Blush")
	_assert(head.albedo_color.is_equal_approx(head_before),
		"head zone untouched by wardrobe slots (no wardrobe slot maps to it)")
	_free(p)
