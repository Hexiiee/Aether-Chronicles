extends SceneTree

# SECTION 9 — GUILD DISTRICTS (first slice: 2 bordered walkable plots).
# Regression focus: the read-only guard is the one real safety mechanism that
# prevents a visitor from corrupting another guild's persisted build layout.
#
# Covers:
#   - plot A (own guild) stays fully editable (enter_build_mode succeeds)
#   - plot B (seeded neighbour) renders its saved buildings
#   - entering build mode on plot B is HARD BLOCKED
#   - plot B's save file is NEVER written (read-only guard holds)
#
# Run: godot --headless --path <project> --script res://tests/test_guild_district.gd

const DistrictScene = preload("res://scenes/world/guild_district.tscn")
const GuildBuilder = preload("res://scripts/world/guild_builder.gd")
const NEIGHBOR_GID := "district_neighbor"
const NEIGHBOR_SAVE := "user://guild_buildings_%s.save" % NEIGHBOR_GID
# Plot A falls back to the "noguild" id when no guild is joined. Its save lives in
# user:// and persists across runs, so the test must own its lifecycle (a stale
# save from a prior run would pollute plot A's placement assertions).
const OWN_GID := "noguild"
const OWN_SAVE := "user://guild_buildings_%s.save" % OWN_GID

var _passed := 0
var _failed := 0

func _init() -> void:
	_cleanup_neighbor_save()
	_cleanup_own_save()
	await _run_tests()
	_cleanup_neighbor_save()
	_cleanup_own_save()
	print()
	print("=== GUILD DISTRICT SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		printerr("  FAIL  %s" % msg)

func _run_tests() -> void:
	print("=== CHECKPOINT: GUILD DISTRICT (2-plot slice) ===")
	var inst = DistrictScene.instantiate()
	root.add_child(inst)
	# _ready is deferred (needs to be inside tree); let it run + build plots.
	await process_frame
	await process_frame

	var b_a: GuildBuilder = inst.get_builder_a()
	var b_b: GuildBuilder = inst.get_builder_b()

	_assert(b_a != null and not b_a.is_read_only(), "plot A builder exists and is editable")
	_assert(b_b != null and b_b.is_read_only(), "plot B builder exists and is read-only")

	# --- Plot A: editable as today -------------------------------------------
	var ok_a := b_a.enter_build_mode("bench")
	_assert(ok_a, "plot A can enter build mode")
	if ok_a:
		# Place offset from the plot-center obstacle anchor (plot A origin = +24).
		var placed := b_a.confirm_placement_at(Vector3(29, 0, 0))
		_assert(placed != null, "plot A can place a building")
		b_a.exit_build_mode()

	# --- Plot B: seeded buildings render -------------------------------------
	_assert(b_b.get_placed_count() == 3, "plot B renders 3 seeded neighbour buildings (got %d)" % b_b.get_placed_count())

	# --- Plot B: build mode HARD BLOCKED ------------------------------------
	var ok_b := b_b.enter_build_mode("bench")
	_assert(not ok_b, "plot B build mode is blocked (read-only)")
	var hacked := b_b.confirm_placement_at(Vector3(-24, 0, 0))
	_assert(hacked == null, "plot B placement is rejected even if called directly")

	# --- Plot B: save file NEVER written ------------------------------------
	# Capture the on-disk record count, then attempt mutations that would write
	# on an editable builder. The read-only guard must leave the file untouched.
	var before := _neighbor_count_on_disk()
	# These are no-ops under read_only but exercise the guard paths directly.
	b_b.enter_build_mode("wall")
	b_b.confirm_placement_at(Vector3(-24, 0, -6))
	b_b.undo_last()
	await process_frame
	var after := _neighbor_count_on_disk()
	_assert(after == before, "plot B save file unchanged after attempted mutations (%d -> %d)" % [before, after])
	_assert(FileAccess.file_exists(NEIGHBOR_SAVE), "neighbour save still present (seed intact)")

	inst.queue_free()

func _neighbor_count_on_disk() -> int:
	if not FileAccess.file_exists(NEIGHBOR_SAVE):
		return -1
	var f := FileAccess.open(NEIGHBOR_SAVE, FileAccess.READ)
	if f == null:
		return -1
	var data = f.get_var()
	f.close()
	if data is Array:
		return data.size()
	return -1

func _cleanup_neighbor_save() -> void:
	if FileAccess.file_exists(NEIGHBOR_SAVE):
		DirAccess.remove_absolute(NEIGHBOR_SAVE)


func _cleanup_own_save() -> void:
	if FileAccess.file_exists(OWN_SAVE):
		DirAccess.remove_absolute(OWN_SAVE)
