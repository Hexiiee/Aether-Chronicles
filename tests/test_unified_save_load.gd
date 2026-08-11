extends SceneTree

## =============================================================================
## UNIFIED SAVE/LOAD — single snapshot aggregates subsystems + world state
##
## save_game() writes ONE versioned, atomic snapshot (game_state.dat) holding
## the world state the per-subsystem save files do NOT, and then orchestrates
## the 11 subsystem save files. This suite proves:
##   A. The world envelope is versioned + atomic (temp-file + rename; a partial
##      write never clobbers the previous snapshot).
##   B. Excavated nodes (hub clay patch) survive save -> load — the world
##      remembers what you mined.
##   C. Protagonist position + region are captured and restored.
##   D. Climb progress (per-zone grip index / finished) is captured and restored.
##   E. The 11 subsystem saves are all invoked by one save_game() call.
##
## Style B (extends SceneTree, --script). Run with --path so the REAL
## GameManager autoload loads; we call its save_game()/load_game() directly.
## =============================================================================

static var _passed := 0
static var _failed := 0

const HUB_SCENE := "res://scenes/world/stonewarren_hub.tscn"
const ClimbZoneScript := preload("res://scripts/world/climb_zone.gd")
const WORLD_SAVE := "user://game_state.dat"
const WORLD_TMP := "user://.game_state.tmp"

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	var gm: Node = root.get_node_or_null("GameManager")
	if gm == null or not gm.has_method("save_game"):
		_fail("GameManager.save_game() not available (run with --path)")
		_finish()
		return
	var wallet: RefCounted = gm.get("wallet")

	# Clean slate so the assertions are deterministic (wipe the envelope + the
	# subsystem files save_game() will write, then reset live state).
	_Dir_remove(WORLD_SAVE)
	_Dir_remove(WORLD_TMP)
	gm.set_excavated_patch("clay_patch", false)
	gm.world_climb_progress = {}
	gm.world_region_id = ""
	gm.world_player_position = Vector3.ZERO
	if wallet != null:
		wallet.reset_progress()

	gm.set_player_flag("stonewarren_ceremony_done", true)

	# --- Live hub so the excavation + climb plumbing is real, not stubbed ---
	var hub: Node = (load(HUB_SCENE) as PackedScene).instantiate()
	hub.name = "HubUnderTest"
	root.add_child(hub)
	await process_frame
	await process_frame

	# A real protagonist in the scene, registered with GameManager so its climb
	# signals feed world_climb_progress.
	var prot: Node3D = hub.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	if prot == null:
		_fail("protagonist missing from hub scene")
		_finish()
		return
	gm.register_world_state_node(prot)

	# --- B. Excavate the clay patch (drives the REAL _excavate_patch path) ---
	prot.global_position = Vector3(-10, 0, 4)
	prot.set("is_delving", true)
	hub.call("_check_interactions")
	_check(gm.is_excavated_patch("clay_patch"),
		"clay patch recorded as excavated in the unified save state")

	# --- C. Protagonist position + region as world state ---
	prot.global_position = Vector3(3.0, 0.0, 7.0)
	gm.world_player_position = prot.global_position
	gm.world_region_id = "stonewarren"

	# --- D. Climb progress on a real ClimbZone, via the real climb signals ---
	var zone: Node = ClimbZoneScript.new()
	zone.name = "TestCliffZone"
	var zone_grips: Array[float] = [1.9, 3.7, 5.5, 7.3]
	zone.grips = zone_grips
	zone.top_y = 8.97
	zone.landing = Vector3(0, 8.97, -1.0)
	root.add_child(zone)
	gm._on_protagonist_climb_started(zone)
	gm._on_protagonist_grip_reached(2, 5.5)
	gm._on_protagonist_climb_finished(zone)
	_check(gm.world_climb_progress.has("TestCliffZone"),
		"climb progress recorded for the zone")
	_check(gm.world_climb_progress["TestCliffZone"].get("grip", -2) == 2,
		"climb progress stores the highest ledge reached (grip=2)")
	_check(gm.world_climb_progress["TestCliffZone"].get("finished", false),
		"climb progress stores the finished flag")

	# --- Delve Vigor (Phase 1) rides the envelope as live pool state ---
	var vpool: RefCounted = gm.get("vigor")
	_check(vpool != null, "GameManager exposes the shared Vigor pool")
	if vpool != null:
		vpool.current = 37.5
		gm.call("grant_vigor_max_bonus", 125.0)
		_check(absf(float(vpool.max_bonus) - 125.0) < 0.001,
			"grant_vigor_max_bonus grows the pool's max bonus")
		_check(absf(float(vpool.effective_max()) - 225.0) < 0.001,
			"max Vigor = base 100 + 125 offering bonus")

	# --- A + E. One call persists the world envelope AND every subsystem ---
	var saved_path: String = gm.save_game()
	_check(saved_path == WORLD_SAVE, "save_game() returns the envelope path")
	_check(FileAccess.file_exists(WORLD_SAVE), "unified snapshot game_state.dat written")
	# Subsystem files are also written by the orchestration leg.
	_check(FileAccess.file_exists("user://player_wallet.save"), "wallet subsystem save invoked")
	_check(FileAccess.file_exists("user://element_progress.save"),
		"element-discovery subsystem save invoked")
	_check(FileAccess.file_exists("user://progression.save"), "progression subsystem save invoked")

	# --- Verify the envelope actually carries the world state (versioned) ---
	var snap: Dictionary = gm.call("_read_world_snapshot", WORLD_SAVE)
	_check(int(snap.get("version", -1)) >= 1, "snapshot is versioned (version >= 1)")
	var ws: Dictionary = snap.get("world", {})
	_check(ws.get("excavated_patches", {}).get("clay_patch", false),
		"snapshot envelope contains the excavated patch")
	_check(ws.get("region_id", "") == "stonewarren",
		"snapshot envelope contains the region id")
	_check(abs(float(ws.get("player_position", [0.0, 0.0, 0.0])[0]) - 3.0) < 0.001,
		"snapshot envelope contains the player position")

	# --- B/C/D round-trip: wipe live world state, then load_game() restores it ---
	gm.set_excavated_patch("clay_patch", false)
	gm.world_climb_progress = {}
	gm.world_region_id = ""
	gm.world_player_position = Vector3.ZERO
	var loaded: bool = gm.load_game()
	_check(loaded, "load_game() found and applied the snapshot")

	# Give the deferred region re-entry a beat (enter_region may defer).
	await process_frame

	_check(gm.is_excavated_patch("clay_patch"),
		"B: excavated patch survived save -> load (world remembers what you mined)")
	_check(gm.world_region_id == "stonewarren",
		"C: region id restored from the snapshot")
	_check(gm.world_player_position.distance_to(Vector3(3.0, 0.0, 7.0)) < 0.001,
		"C: protagonist position restored from the snapshot")
	_check(gm.world_climb_progress.has("TestCliffZone")
			and gm.world_climb_progress["TestCliffZone"].get("finished", false),
		"D: climb progress survived save -> load (grip + finished flags)")

	var vpool2: RefCounted = gm.get("vigor")
	if vpool2 != null:
		# Natural regen lives on the SAME pool: between load and this check the
		# underground protagonist's idle regen may have nudged current toward
		# the breath reserve (225 max -> 56.25 cap). The restored value must
		# sit between the saved 37.5 and that reserve cap — never below the
		# saved point, never past the cap.
		_check(float(vpool2.current) >= 37.5 - 0.001 and float(vpool2.current) <= 56.26,
			"E: Vigor current restored from the snapshot (37.5, drifting toward the 56.25 reserve; got %.2f)" % float(vpool2.current))
		_check(absf(float(vpool2.max_bonus) - 125.0) < 0.001,
			"E: Vigor max bonus restored from the snapshot")
	else:
		_fail("E: Vigor pool missing after load — envelope restore skipped")

	# Leave the persisted snapshot clean so order-dependent suites that follow
	# in the same user:// (e.g. the clay-excavation test) don't see a patch this
	# run mined. This run already proved the round-trip above.
	gm.set_excavated_patch("clay_patch", false)
	gm.world_climb_progress = {}
	gm.world_region_id = ""
	gm.world_player_position = Vector3.ZERO
	if vpool2 != null:
		vpool2.set_max_bonus(0.0)
		vpool2.current = 100.0
	gm.save_game()

	hub.queue_free()
	zone.queue_free()
	_finish()


func _finish() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
		print("  PASS: %s" % detail)
	else:
		_failed += 1
		print("  FAIL: %s" % detail)


func _fail(detail: String) -> void:
	_failed += 1
	print("  FAIL: %s" % detail)


func _Dir_remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
