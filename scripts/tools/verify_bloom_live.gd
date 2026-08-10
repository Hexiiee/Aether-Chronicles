extends SceneTree

## Live verification: the bloomed GLB is now swapped into summon_bloom() for a
## real open-petals model change (not just a light pulse), and the skin tint +
## weave persist across the swap. Loads the real reliquary_lantern_3d.tscn (which
## has both body_model_scene and bloomed_model_scene wired).

const Lantern3DClass := preload("res://scripts/entities/reliquary_lantern_3d.gd")

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var sc := load("res://scenes/entities/reliquary_lantern_3d.tscn") as PackedScene
	assert_true(sc != null, "Lantern scene loads")
	var lantern := sc.instantiate() as Lantern3DClass
	get_root().add_child(lantern)
	await create_timer(0.3).timeout

	# Wire sanity
	assert_true(lantern.body_model_scene != null, "body_model_scene wired (closed GLB)")
	assert_true(lantern.bloomed_model_scene != null, "bloomed_model_scene wired (bloomed GLB)")

	# Before bloom: closed model is the live body
	assert_true(lantern._body_instance != null, "Authored body present before bloom")
	assert_true(lantern._active_model_scene == lantern.body_model_scene,
		"BEFORE bloom: live body IS the closed model")
	assert_true(lantern._active_model_scene != lantern.bloomed_model_scene,
		"BEFORE bloom: live body is NOT the bloomed model")

	# Apply a distinctive SSS+ skin so we can confirm the tint survives the swap
	lantern.apply_skin_by_id("reliquary_lantern_prismatic_voidbloom")
	await create_timer(0.05).timeout
	var before_color: Color = lantern._frame_mat.albedo_color
	var before_weave := lantern._frame_mat.albedo_texture != null
	print("  BEFORE bloom frame_color = %s  weave = %s" % [before_color, "YES" if before_weave else "NONE"])
	assert_true(before_weave, "BEFORE bloom: frame weave bound")

	# Trigger the actual bloom
	lantern.summon_bloom()
	await create_timer(0.8).timeout

	# After bloom: bloomed model is the live body
	assert_true(lantern._active_model_scene == lantern.bloomed_model_scene,
		"AFTER bloom: live body IS the bloomed (open-petals) model")
	assert_true(lantern._active_model_scene != lantern.body_model_scene,
		"AFTER bloom: live body is NO LONGER the closed model")

	# Tint + weave preserved across the swap
	var after_color: Color = lantern._frame_mat.albedo_color
	var after_weave := lantern._frame_mat.albedo_texture != null
	var tint_ok := absf(before_color.r - after_color.r) < 0.001 and absf(before_color.g - after_color.g) < 0.001 and absf(before_color.b - after_color.b) < 0.001
	assert_true(tint_ok, "AFTER bloom: skin frame tint PRESERVED (got %s)" % after_color)
	assert_true(after_weave, "AFTER bloom: frame weave STILL bound (real model, not flat)")

	lantern.queue_free()
	print("\nBLOOM SWAP VERIFY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: " + msg)
	else:
		_failed += 1
		printerr("  FAIL: " + msg)
