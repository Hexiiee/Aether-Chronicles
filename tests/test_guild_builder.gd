extends Node

# SECTION 21.x — GUILD FREE-FORM BUILDER (grey-box placement system)
#
# Headless logic test of scripts/world/guild_builder.gd. Proves the placement
# SYSTEM (palette state machine, cursor-ray ghost projection is skipped headless,
# validity/overlap rejection, placement, and user:// save->reload round-trip)
# without real art. Bench uses the real guild_bench.tscn; the rest are grey-box
# primitives. Persistence mirrors the GameManager/PlayerWallet store_var pattern.

const GuildBuilder = preload("res://scripts/world/guild_builder.gd")
const GuildResourceNode = preload("res://scripts/world/guild_resource_node.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	_cleanup_saves()
	print("=== CHECKPOINT: GUILD FREE-FORM BUILDER (grey-box placement) ===")
	# A single dedicated test-root keeps the world-factory self-contained: every
	# node the tests create lives under here and is freed wholesale at the end,
	# so the suite never pollutes Engine.get_main_loop().root with leaked
	# SubViewports between runs (the old pattern added worlds straight to root and
	# never freed them — the "world-factory" hang/leak the regression harness hit).
	var test_root := Node.new()
	test_root.name = "GuildBuilderTestRoot"
	Engine.get_main_loop().root.add_child(test_root)
	_test_palette_selection(test_root)
	_test_overlap_rejection(test_root)
	_test_placement_and_undo(test_root)
	_test_save_reload_roundtrip(test_root)
	test_root.queue_free()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


# Build a fake stage + camera so the builder can bind and place nodes. The
# stage is added to a dedicated test root (not Engine.get_main_loop().root) so
# global transforms resolve (otherwise global_position writes are no-ops and
# overlap checks read stale origins) and everything is freed cleanly.
static func _make_world(root: Node) -> Dictionary:
	var stage := Node3D.new()
	stage.name = "World3DStage"
	root.add_child(stage)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 10, 20)
	cam.look_at(Vector3(0, 0, 0), Vector3(0, 1, 0))
	stage.add_child(cam)
	# An obstacle (resource node) that placement must avoid.
	var ob := Node3D.new()
	ob.name = "TimberNodeA"
	ob.set_meta("piece_id", "")
	ob.global_position = Vector3(0, 0, 0)
	stage.add_child(ob)
	var vp := SubViewport.new()
	root.add_child(vp)
	return {"stage": stage, "cam": cam, "vp": vp, "obstacle": ob}


static func _test_palette_selection(root: Node) -> void:
	print("T1 palette selection state machine")
	var b := GuildBuilder.new()
	var w := _make_world(root)
	b.bind(w["stage"], w["cam"], w["vp"], "tg_palette", [])
	_assert(b.get_piece_ids().size() >= 5, "palette should have >=5 pieces (got %d)" % b.get_piece_ids().size())
	_assert(not b.is_in_build_mode(), "should start outside build mode")
	var ok := b.enter_build_mode("bench")
	_assert(ok, "enter_build_mode(bench) should succeed")
	_assert(b.is_in_build_mode(), "should be in build mode after enter")
	_assert(b.get_selected_piece() == "bench", "selected piece should be bench")
	var ok2 := b.enter_build_mode("wall")
	_assert(ok2 and b.get_selected_piece() == "wall", "can switch selected piece to wall")
	var bad := b.enter_build_mode("not_a_piece")
	_assert(not bad, "entering an unknown piece id should fail")
	b.exit_build_mode()
	_assert(not b.is_in_build_mode(), "should leave build mode on exit")
	print("   pieces=%d selected=%s" % [b.get_piece_ids().size(), b.get_selected_piece()])
	b.queue_free()
	_free_world(w)


static func _test_overlap_rejection(root: Node) -> void:
	print("T2 overlap / bounds rejection")
	var b := GuildBuilder.new()
	var w := _make_world(root)
	# Obstacle at origin with radius 1.5 -> placing within ~2.2m must fail.
	b.bind(w["stage"], w["cam"], w["vp"], "tg_overlap", [{"pos": Vector3(0, 0, 0), "radius": 1.5}])
	b.enter_build_mode("bench")
	# Force the ghost to a rejected spot by calling the private validity check.
	var rejected_near := not b._is_valid_placement(Vector3(1.0, 0, 0))
	_assert(rejected_near, "placement on top of obstacle should be rejected")
	var ok_far := b._is_valid_placement(Vector3(10, 0, 10))
	_assert(ok_far, "placement far from obstacles should be valid")
	var rejected_oob := not b._is_valid_placement(Vector3(100, 0, 100))
	_assert(rejected_oob, "placement out of bounds should be rejected")
	# After one real placement, a second overlapping it must be rejected.
	var g := b.confirm_placement_at(Vector3(10, 0, 10))
	_assert(g != null, "first placement at (10,0,10) should succeed")
	var rejected_stack := not b._is_valid_placement(Vector3(10, 0, 10))
	_assert(rejected_stack, "second placement overlapping existing building should be rejected")
	b.exit_build_mode()
	b.queue_free()
	_free_world(w)


static func _test_placement_and_undo(root: Node) -> void:
	print("T3 placement adds a node; undo removes it")
	var b := GuildBuilder.new()
	var w := _make_world(root)
	b.bind(w["stage"], w["cam"], w["vp"], "tg_undo", [])
	# 'bench' is a no-cost piece (Phase 2 gave 'wall' a 2-Stone cost and 'banner'
	# a 1-Cloth cost from the guild pool, which this headless suite has no guild
	# for).
	b.enter_build_mode("bench")
	var before := b.get_placed_count()
	var node := b.confirm_placement_at(Vector3(-12, 0, 5))
	_assert(node != null, "placement should return a node")
	_assert(b.get_placed_count() == before + 1, "placed count should increment")
	# The node should actually exist under the stage.
	var found := false
	for c in w["stage"].get_children():
		if c == node:
			found = true
	_assert(found, "placed node should be parented to the stage")
	var undone := b.undo_last()
	_assert(undone, "undo_last should succeed")
	_assert(b.get_placed_count() == before, "placed count should return to baseline after undo")
	b.exit_build_mode()
	b.queue_free()
	_free_world(w)


static func _test_save_reload_roundtrip(root: Node) -> void:
	print("T4 save -> reload round-trips placed set (user:// per guild id)")
	var gid := "rt_guild"
	var b1 := GuildBuilder.new()
	var w1 := _make_world(root)
	b1.bind(w1["stage"], w1["cam"], w1["vp"], gid, [])
	b1.enter_build_mode("bench")
	b1.confirm_placement_at(Vector3(5, 0, 5))
	b1.confirm_placement_at(Vector3(-5, 0, 8))
	b1.exit_build_mode()
	var saved_count := b1.get_placed_count()
	_assert(saved_count == 2, "should have placed 2 buildings (got %d)" % saved_count)
	b1.queue_free()
	_free_world(w1)

	# Simulate a fresh session: new builder, same guild id, same stage shape.
	var b2 := GuildBuilder.new()
	var w2 := _make_world(root)
	b2.bind(w2["stage"], w2["cam"], w2["vp"], gid, [])
	_assert(b2.get_placed_count() == saved_count, "reloaded builder should restore placed count (got %d, want %d)" % [b2.get_placed_count(), saved_count])
	var recs := b2.get_placed_records()
	var has_bench := false
	for r in recs:
		if r.get("piece_id") == "bench":
			has_bench = true
	_assert(has_bench, "reloaded records should include the bench piece")
	b2.queue_free()
	_free_world(w2)
	# Cleanup the save file so the test is deterministic across runs.
	var path := "user://guild_buildings_%s.save" % gid
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Wipe any leftover builder save files so a crashed prior run cannot pollute
## the validity/persistence assertions (each test uses its own guild id anyway).
static func _cleanup_saves() -> void:
	for gid in ["tg_palette", "tg_overlap", "tg_undo", "rt_guild"]:
		var p := "user://guild_buildings_%s.save" % gid
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Free every node a _make_world() call created. The stage/camera/obstacle are
## children of `stage`; the SubViewport is a sibling on the test root. Freeing
## the tree roots frees their subtrees.
static func _free_world(w: Dictionary) -> void:
	if w.has("vp") and is_instance_valid(w["vp"]):
		w["vp"].queue_free()
	if w.has("stage") and is_instance_valid(w["stage"]):
		w["stage"].queue_free()
