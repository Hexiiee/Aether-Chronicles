extends SceneTree

## =============================================================================
## KIN NPC TRUE-3D RENDERER TEST (Style B - run with --script)
##
## Guards the `use_3d_model` toggle on Npc25D (default ON for NPCs, the 2026-08
## NPC-animation slice):
##   * default path spawns sw_kin_npc.glb under "Model3D" with all 4 clips
##     (idle/talk loops + happy/wave one-shots) rebuilt per-bone — the Blender
##     5.2 glTF exporter collapses quaternion rotation channels, so every bone
##     track is re-authored from _clip_curve() on load,
##   * the 2D procedural billboard is HIDDEN but never freed: sprite present,
##     pixel_size > 0 and world_height == 1.10 still hold on the 3D path,
##   * speak()/stop_speaking() drive the talk loop; emote_happy()/wave() play
##     one-shots with play_action() auto-return to idle,
##   * facing is ROTATION-based (never negative scale),
##   * set_part_modulate() -> Mat_Kin_* tint adapter tints the RIGHT zones and
##     duplicates every zone material PER INSTANCE (no cross-instance bleed),
##   * StonewarrenElder forwards the verbs to its Npc25D child.
##
## Run:  godot --headless --path . --script res://tests/test_kin_npc_3d.gd
## =============================================================================

const Npc25DClass := preload("res://scripts/entities/npc_25d.gd")
const ElderClass := preload("res://scripts/world/stonewarren_elder.gd")

var _passed := 0
var _failed := 0
var _ran := false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false


func _run_all() -> void:
	_run_tests()
	await _test_one_shots_auto_return()
	await _test_elder_wrapper()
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


func _make_npc(use_3d: bool, nation: String = "stonewarren") -> Node:
	var n := Npc25DClass.new()
	n.nation_id = nation
	n.use_3d_model = use_3d
	root.add_child(n)
	return n


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run_tests() -> void:
	print("=== KIN NPC TRUE-3D RENDERER TEST ===")
	_test_3d_model_spawns_keeps_sprite()
	_test_clips_rebuilt_per_bone()
	_test_loop_vs_one_shot_modes()
	_test_speak_verbs()
	_test_facing_is_rotation()
	_test_tint_adapter_slot_mapping()
	_test_material_duplication_per_instance()
	_test_nation_palette_reaches_zones()
	_test_2d_path_untouched()
	print("=== SUMMARY ===")


func _test_3d_model_spawns_keeps_sprite() -> void:
	print("--- default path (use_3d_model = true) spawns GLB, hides not frees sprite ---")
	var n := _make_npc(true)
	_assert(n.model != null, "Model3D instantiated")
	_assert(n.model_player != null, "model AnimationPlayer resolved")
	var sprite := n.get_node_or_null("Sprite")
	_assert(sprite != null, "2D Sprite billboard still exists (never freed)")
	_assert(sprite != null and not (sprite as Node3D).visible, "2D Sprite billboard hidden in 3D mode")
	var shadow := n.get_node_or_null("ShadowMesh")
	_assert(shadow != null and not (shadow as Node3D).visible, "blob ShadowMesh hidden in 3D mode")
	_assert(n.sprite != null and n.sprite.pixel_size > 0.0, "pixels-per-metre still derived (pixel_size > 0)")
	_assert(is_equal_approx(n.world_height, 1.10), "species height contract holds (world_height == 1.10)")
	var frames: SpriteFrames = (sprite as AnimatedSprite3D).sprite_frames
	_assert(frames != null and frames.has_animation(&"idle"), "procedural idle frames still built")
	_assert(frames != null and frames.get_frame_count(&"idle") == 2, "procedural idle has 2 frames")
	if n.model_player != null:
		for anim in [&"idle", &"talk", &"happy", &"wave"]:
			_assert(n.model_player.has_animation(anim), "GLB clip '%s' present" % anim)
	_free(n)


func _test_clips_rebuilt_per_bone() -> void:
	print("--- every clip rebuilt to drive ALL 11 bones (exporter rotation collapse) ---")
	var n := _make_npc(true)
	if n.model_player == null:
		_assert(false, "model_player resolved (aborts rebuild checks)")
		_free(n)
		return
	for clip in Npc25DClass.KIN_CLIP_SPEC.keys():
		var anim: Animation = n.model_player.get_animation(clip)
		var expect_keys: int = Npc25DClass.KIN_CLIP_SPEC[clip].frames
		if anim == null:
			_assert(false, "'%s' clip exists" % clip)
			continue
		var rot_tracks := 0
		var pos_tracks := 0
		var full_rot := 0
		for ti in anim.get_track_count():
			if anim.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				rot_tracks += 1
				if anim.track_get_key_count(ti) == expect_keys:
					full_rot += 1
			elif anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
				pos_tracks += 1
		_assert(rot_tracks == 11, "'%s' drives all 11 bones (%d rotation tracks)" % [clip, rot_tracks])
		_assert(full_rot == 11, "'%s' rotation tracks carry %d keys each, not 2 static rest keys" % [clip, expect_keys])
		_assert(pos_tracks == 1, "'%s' carries the body bob (1 position track)" % clip)
	_free(n)


func _test_loop_vs_one_shot_modes() -> void:
	print("--- idle/talk loopable; happy/wave one-shots LOOP_NONE ---")
	var n := _make_npc(true)
	if n.model_player == null:
		_assert(false, "model_player resolved (aborts loop-mode checks)")
		_free(n)
		return
	for anim in [&"idle", &"talk"]:
		var clip: Animation = n.model_player.get_animation(anim)
		_assert(clip != null and clip.loop_mode == Animation.LOOP_LINEAR,
			"'%s' loopable (glTF import defaults to LOOP_NONE)" % anim)
	for anim in [&"happy", &"wave"]:
		var clip: Animation = n.model_player.get_animation(anim)
		_assert(clip != null and clip.loop_mode == Animation.LOOP_NONE,
			"'%s' is a one-shot (LOOP_NONE)" % anim)
	_assert(n.play_animation(&"bogus") == false, "unknown clip name falls back safely")
	_free(n)


func _test_speak_verbs() -> void:
	print("--- speak/stop_speaking drive the talk loop ---")
	var n := _make_npc(true)
	if n.model_player == null:
		_assert(false, "model_player resolved (aborts speak checks)")
		_free(n)
		return
	_assert(n.speak(), "speak() starts the talk clip")
	_assert(n.model_player.current_animation == &"talk", "player switched to 'talk'")
	_assert(n.is_speaking(), "is_speaking() true while talk plays")
	n.stop_speaking()
	_assert(n.model_player.current_animation == &"idle", "stop_speaking() settles to idle")
	_assert(not n.is_speaking(), "is_speaking() false after stop")
	_free(n)


func _test_one_shots_auto_return() -> void:
	print("--- emote_happy()/wave() play one-shots and auto-return to idle ---")
	var n := _make_npc(true)
	if n.model_player == null:
		_assert(false, "model_player resolved (aborts one-shot checks)")
		_free(n)
		return
	_assert(n.emote_happy(), "emote_happy() starts the happy one-shot")
	_assert(n.model_player.current_animation == &"happy", "player switched to 'happy'")
	_assert(n.wave(), "wave() starts the wave one-shot")
	_assert(n.model_player.current_animation == &"wave", "player switched to 'wave'")
	_assert(n.play_action(&"bogus") == false, "play_action(unknown) fails")
	_assert(n.model_player.current_animation == &"idle", "unknown action falls back to idle")
	# Let the 1.4 s wave one-shot finish and confirm the auto-return to idle.
	n.model_player.play(&"wave")
	await _wait(1.6)
	if n.model_player.current_animation == &"idle":
		_assert(true, "one-shot auto-returned to idle on finish")
	else:
		_assert(false, "one-shot auto-returned to idle on finish (saw '%s')" % n.model_player.current_animation)
	# A loop passed to play_action plays through without being auto-stopped.
	_assert(n.play_action(&"talk"), "play_action(loop) plays the loop")
	_assert(n.model_player.current_animation == &"talk", "loop action stays on its clip")
	_free(n)


func _test_facing_is_rotation() -> void:
	print("--- facing is rotation-based, never negative scale ---")
	var n := _make_npc(true)
	if n.model == null:
		_assert(false, "model present (aborts facing checks)")
		_free(n)
		return
	n.face_direction(1.0)
	_assert(is_equal_approx(n.model.rotation.y, Npc25DClass.MODEL_FACE_RIGHT),
		"facing right = MODEL_FACE_RIGHT yaw")
	n.face_direction(-1.0)
	_assert(is_equal_approx(n.model.rotation.y, Npc25DClass.MODEL_FACE_LEFT),
		"facing left = MODEL_FACE_LEFT yaw")
	_assert(not is_equal_approx(n.model.rotation.y, Npc25DClass.MODEL_FACE_RIGHT),
		"left/right facings differ (rotation flipped)")
	_assert(n.model.scale.x >= 0.0 and n.model.scale.y >= 0.0 and n.model.scale.z >= 0.0,
		"model scale never negative (no mirrored skin)")
	n.face_direction(0.0)
	_assert(is_equal_approx(n.model.rotation.y, Npc25DClass.MODEL_FACE_LEFT),
		"zero input keeps the current facing (no re-fire)")
	_free(n)


func _test_tint_adapter_slot_mapping() -> void:
	print("--- set_part_modulate -> Mat_Kin_* slot mapping ---")
	var n := _make_npc(true)
	if n.model == null:
		_assert(false, "model present (aborts tint checks)")
		_free(n)
		return
	var body_mat := n._model_mats.get("Mat_Kin_Body") as StandardMaterial3D
	var ear_mat := n._model_mats.get("Mat_Kin_Ear") as StandardMaterial3D
	var eye_mat := n._model_mats.get("Mat_Kin_Eye") as StandardMaterial3D
	var sigil_mat := n._model_mats.get("Mat_Kin_Sigil") as StandardMaterial3D
	_assert(body_mat != null and ear_mat != null and eye_mat != null and sigil_mat != null,
		"all 4 Mat_Kin_* zones duplicated")
	var ear_before: Color = ear_mat.albedo_color
	var green := Color(0.1, 0.8, 0.2)
	var blue := Color(0.2, 0.3, 0.9)
	n.set_part_modulate("body", green)
	n.set_part_modulate("eye", blue)
	_assert(body_mat.albedo_color.is_equal_approx(green), "Mat_Kin_Body tinted by 'body' slot")
	_assert(eye_mat.albedo_color.is_equal_approx(blue), "Mat_Kin_Eye tinted by 'eye' slot")
	_assert(ear_mat.albedo_color.is_equal_approx(ear_before), "'body'/'eye' tints did not bleed into Mat_Kin_Ear")
	_free(n)


func _test_material_duplication_per_instance() -> void:
	print("--- zone materials are duplicated PER INSTANCE (no cross-instance bleed) ---")
	var a := _make_npc(true)
	var b := _make_npc(true)
	if a.model == null or b.model == null:
		_assert(false, "both models present (aborts duplication checks)")
		_free(a)
		_free(b)
		return
	a.set_part_modulate("body", Color(1.0, 0.0, 0.0))
	var a_body := a._model_mats.get("Mat_Kin_Body") as StandardMaterial3D
	var b_body := b._model_mats.get("Mat_Kin_Body") as StandardMaterial3D
	_assert(a_body != null and b_body != null, "both instances own a Mat_Kin_Body")
	_assert(a_body != b_body, "instances do NOT share the Mat_Kin_Body material")
	_assert(a_body.albedo_color.is_equal_approx(Color(1.0, 0.0, 0.0)), "instance A tinted red")
	_assert(not b_body.albedo_color.is_equal_approx(Color(1.0, 0.0, 0.0)), "instance B did not inherit A's tint")
	_free(a)
	_free(b)


func _test_nation_palette_reaches_zones() -> void:
	print("--- nation palette reaches the Mat_Kin_* zones on spawn ---")
	var n := _make_npc(true, "mirrorfen")
	if n.model == null:
		_assert(false, "model present (aborts palette checks)")
		_free(n)
		return
	var body_mat := n._model_mats.get("Mat_Kin_Body") as StandardMaterial3D
	var ear_mat := n._model_mats.get("Mat_Kin_Ear") as StandardMaterial3D
	_assert(body_mat != null and body_mat.albedo_color.is_equal_approx(n.body_color),
		"Mat_Kin_Body matches the nation body palette")
	_assert(ear_mat != null and ear_mat.albedo_color.is_equal_approx(n.ear_color),
		"Mat_Kin_Ear matches the nation ear palette")
	_free(n)


func _test_2d_path_untouched() -> void:
	print("--- use_3d_model = false keeps the live billboard ---")
	var n := _make_npc(false)
	_assert(n.model == null, "no 3D model on the 2D path")
	_assert(n.model_player == null, "no model AnimationPlayer on the 2D path")
	var sprite := n.get_node_or_null("Sprite")
	_assert(sprite != null and (sprite as Node3D).visible, "2D Sprite billboard visible on the 2D path")
	_assert(n.play_animation(&"idle"), "2D path still plays idle through the billboard")
	_assert(n.speak() == false, "speak() is a no-op on the 2D path")
	_assert(n.emote_happy() == false, "emote_happy() is a no-op on the 2D path")
	_free(n)


func _test_elder_wrapper() -> void:
	print("--- StonewarrenElder forwards the animation verbs to its Npc25D ---")
	var elder := ElderClass.new()
	root.add_child(elder)
	var npc := elder.get_node_or_null(^"Npc25D")
	_assert(npc != null, "Elder built its Npc25D child")
	if npc == null:
		_free(elder)
		return
	await _wait(0.2)
	_assert(npc.model != null, "Elder's Npc25D runs the true-3D renderer by default")
	_assert(elder.speak(), "elder.speak() forwards to the talk clip")
	_assert(npc.is_speaking(), "elder talk reached the child model player")
	elder.stop_speaking()
	_assert(npc.model_player != null and npc.model_player.current_animation == &"idle",
		"elder.stop_speaking() settles the child to idle")
	_assert(elder.wave(), "elder.wave() forwards")
	_assert(npc.model_player != null and npc.model_player.current_animation == &"wave",
		"elder wave reached the child")
	elder.face_direction(1.0)
	_assert(npc.model != null and is_equal_approx(npc.model.rotation.y, Npc25DClass.MODEL_FACE_RIGHT),
		"elder.face_direction() yaws the child model")
	_free(elder)
