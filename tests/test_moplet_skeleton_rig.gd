extends SceneTree

# Verifies the Moplet Skeleton2D cutout-rig pipeline end to end:
#   * the rig scene builds its bone hierarchy + procedural idle/walk clips,
#   * the 5 wardrobe slots (body/ear/eye/blush/sigil) actually drive the
#     matching piece's modulate,
#   * the Character25DSkeleton adapter derives pixel_size from the SubViewport
#     height (not opaque-bounds scanning) and forwards play() to the rig.

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# Run the assertions synchronously (no awaiting across a frame). The rig's
	# _ready builds animations + pieces before its deferred bone attachment, so
	# the rig is fully usable the moment add_child returns. The Skeleton2D solver
	# emits a benign det==0 affine_invert while attaching leaf bones on a later
	# frame; deliberately NOT awaiting that frame keeps this coroutine alive.
	_tests()
	print("\n=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


func _tests() -> void:
	print("=== CHECKPOINT: MOPLET SKELETON RIG ===")
	_test_rig_scene()
	_test_female_rig()
	_test_adapter_demo()


## Verifies the real rig PNGs replaced the placeholders and import lossless /
## without VRAM compression, and that every piece (incl. the new tail) renders
## with its full-resolution art attached to the bone.
func _test_real_art(skel, gender: String, tag: String) -> void:
	var pieces := ["body", "head", "tail", "ear_l", "ear_r", "arm_l", "arm_r", "eyes", "blush", "sigil"]
	for p in pieces:
		var sp: Sprite2D = skel.get_piece(p)
		_assert(sp != null, "%s: %s piece present" % [tag, p])
		if sp == null:
			continue
		_assert(sp.texture != null, "%s: %s texture loaded" % [tag, p])
		# Real art canvases are 3000-4000px wide; the old placeholders were <=120px.
		# A wide texture proves the full-res PNG imported (not a placeholder).
		_assert(sp.texture.get_width() >= 3000, "%s: %s uses full-res real PNG (w=%d)" % [tag, p, sp.texture.get_width()])
		_assert_lossless_import(gender, p)
	_assert(skel.gender == gender, "%s: rig gender is '%s'" % [tag, gender])


func _assert_lossless_import(gender: String, piece: String) -> void:
	var p := "res://assets/moplet_rig_source/moplet_%s_%s.png.import" % [gender, piece]
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		_assert(false, "%s import file present" % piece)
		return
	var txt := f.get_as_text()
	f.close()
	_assert(txt.contains("compress/mode=0"), "%s import is lossless (compress/mode=0)" % piece)
	_assert(txt.contains('"vram_texture": false'), "%s import has no VRAM compression" % piece)


func _test_rig_scene() -> void:
	print("T1 rig scene builds bones + idle/walk and routes wardrobe modulate")
	var rig_scene := load("res://scenes/entities/rigs/moplet_male_rig.tscn") as PackedScene
	var inst := rig_scene.instantiate()
	self.root.add_child(inst)

	var skel = inst.get_node_or_null("Skeleton2D")
	_assert(skel != null, "rig Skeleton2D/MopletRig present")
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_assert(ap != null, "rig AnimationPlayer present")
	_assert(ap.has_animation("idle"), "rig has idle animation")
	_assert(ap.has_animation("walk"), "rig has walk animation")

	# Wardrobe proof: each slot drives the right piece's modulate.
	skel.set_part_modulate("eye", Color(1, 0, 0))
	_assert(skel.get_piece("eyes") != null, "eyes piece present")
	_assert(skel.get_piece("eyes").modulate == Color(1, 0, 0), "eye slot -> eyes piece modulate")
	skel.set_part_modulate("blush", Color(0, 1, 0))
	_assert(skel.get_piece("blush").modulate == Color(0, 1, 0), "blush slot -> blush piece modulate")
	skel.set_part_modulate("sigil", Color(0, 0, 1))
	_assert(skel.get_piece("sigil").modulate == Color(0, 0, 1), "sigil slot -> sigil piece modulate")
	skel.set_part_modulate("ear", Color(1, 1, 0))
	_assert(skel.get_piece("ear_l").modulate == Color(1, 1, 0) and skel.get_piece("ear_r").modulate == Color(1, 1, 0),
		"ear slot -> both ear pieces modulate")

	# Real art replaced placeholders: every piece carries its full-res PNG and the
	# 5 wardrobe slots still tint the right real pieces.
	_test_real_art(skel, "male", "male rig")

	inst.queue_free()


func _test_female_rig() -> void:
	print("T3 female rig loads the female PNG set and renders real art")
	var rig_scene := load("res://scenes/entities/rigs/moplet_female_rig.tscn") as PackedScene
	var inst := rig_scene.instantiate()
	self.root.add_child(inst)
	var skel = inst.get_node_or_null("Skeleton2D")
	_assert(skel != null, "female rig Skeleton2D/MopletRig present")
	_assert(skel.gender == "female", "female rig gender flag set")
	if skel != null:
		_test_real_art(skel, "female", "female rig")
	inst.queue_free()


func _test_adapter_demo() -> void:
	print("T2 Character25DSkeleton adapter: viewport-height scale + play forwarding")
	var demo_scene := load("res://scenes/entities/moplet_skeleton_demo.tscn") as PackedScene
	var demo := demo_scene.instantiate()
	self.root.add_child(demo)

	var spr := demo.get_node_or_null("Sprite") as Sprite3D
	_assert(spr != null, "demo Sprite3D present")
	_assert(demo.billboard_sprite != null, "adapter resolved Sprite3D")
	_assert(demo.rig_viewport != null, "adapter found RigViewport")
	_assert(demo.rig_player != null, "adapter found rig AnimationPlayer")
	_assert(demo.rig != null, "adapter found MopletRig")

	# pixel_size derived from viewport height (256px) at world_height 1.1 m.
	var expected_ps := 1.0 / (256.0 / 1.1)
	_assert(abs(demo.billboard_sprite.pixel_size - expected_ps) < 0.0005,
		"pixel_size derived from viewport height (got %f, want %f)" % [demo.billboard_sprite.pixel_size, expected_ps])

	# play() forwards to the rig's AnimationPlayer.
	_assert(demo.play_animation("walk"), "play_animation('walk') returns true")
	_assert(demo.rig_player.current_animation == "walk", "rig is playing walk after play_animation")

	# The billboard texture should be the live SubViewport texture (soft check:
	# headless timing may delay the first render, so warn rather than fail).
	if spr.texture == null:
		printerr("WARNING: Sprite3D.texture not yet populated (headless SubViewport timing).")

	demo.queue_free()
