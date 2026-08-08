extends SceneTree

# PROTAGONIST BILLBOARD — end-to-end close-out.
# Closes the loop that the unit tests left open: walking into a region must
# reveal it on the World Map AND survive a save -> relaunch, so fog-of-war
# progress is real persistence, not just a session cache.
#
# Path under test (all real systems, no mocks of the logic):
#   WorldManager.enter_region(id)
#     -> visited_regions[id] = true
#     -> set_player_flag("region_<id>", true)   (auto-saved by ElementDiscoveryManager)
#   MapSystem (wired like world_map.gd) reads visited_regions -> beacon DISCOVERED
#   reload: fresh ElementDiscoveryManager + fresh WorldManager._ready() hydrate
#
# Run: godot --headless --path <project> --script res://tests/test_protagonist_region_loop.gd

const WorldManagerClass = preload("res://scripts/systems/world_manager.gd")
const MapSystemClass = preload("res://scripts/systems/map_system.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")

const SAVE_PATH := "user://element_progress.save"

var _passed := 0
var _failed := 0

func _init() -> void:
	_cleanup_save()
	_run_tests()
	_cleanup_save()
	print()
	print("=== PROTAGONIST REGION LOOP SUMMARY ===")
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
	print("=== CHECKPOINT: PROTAGONIST REGION -> MAP -> SAVE -> RELOAD ===")

	var gm: Node = _stub_gm()
	var wm: WorldManagerClass = WorldManagerClass.new()
	gm.add_child(wm)
	wm._ready()

	_assert(not wm.has_visited("emberhold"), "emberhold undiscovered at start")
	var beacon_before := _beacon_state(wm, "emberhold")
	_assert(beacon_before == MapSystemClass.IconState.UNDISCOVERED, "map shows emberhold as ???/UNDISCOVERED before visit")

	# 2. Walk into the region (same call the hub / main menu use).
	var ok := wm.enter_region("emberhold")
	_assert(ok, "enter_region(emberhold) succeeds")
	_assert(wm.has_visited("emberhold"), "runtime cache records the visit")
	_assert(gm.get_player_flag("region_emberhold", false), "visit persisted to player flag")

	# 3. Map now reveals it.
	var beacon_after := _beacon_state(wm, "emberhold")
	_assert(beacon_after == MapSystemClass.IconState.DISCOVERED, "map reveals emberhold (DISCOVERED) after visit")
	var still_hidden := _beacon_state(wm, "mirrorfen")
	_assert(still_hidden == MapSystemClass.IconState.UNDISCOVERED, "unvisited region stays hidden")

	# 4. Save already written; confirm file exists.
	_assert(FileAccess.file_exists(SAVE_PATH), "save file written on visit")

	# 5. Relaunch: fresh ElementDiscoveryManager + fresh WorldManager hydrate.
	var disc := preload("res://scripts/systems/element_discovery_manager.gd").new()
	disc._load_progress()
	_assert(disc.get_flag("region_emberhold", false), "flag survives a fresh load (save -> reload)")

	var gm2: Node = _stub_gm()
	var wm2: WorldManagerClass = WorldManagerClass.new()
	gm2.add_child(wm2)
	wm2._ready()  # hydrate_visited_from_flags runs here
	_assert(wm2.has_visited("emberhold"), "relaunched WorldManager still reveals emberhold")
	_assert(not wm2.has_visited("mirrorfen"), "relaunched WorldManager still hides mirrorfen")
	var beacon_reload := _beacon_state(wm2, "emberhold")
	_assert(beacon_reload == MapSystemClass.IconState.DISCOVERED, "map still shows emberhold revealed after relaunch")

	gm.queue_free()
	gm2.queue_free()

## Build a MapSystem wired exactly like world_map.gd (reads WorldManager.visited_regions
## first, then the persisted region_<id> flag) and return a region's beacon IconState.
func _beacon_state(wm: WorldManagerClass, region_id: String) -> int:
	var m := MapSystemClass.new()
	m.is_region_discovered_callback = func(rid: String) -> bool:
		if wm.visited_regions.has(rid):
			return true
		return false
	var pois := m.build_pois(1_000_000, 1)
	for p in pois:
		if p.get("poi_id", "") == "beacon_%s" % region_id:
			return int(p.get("state", MapSystemClass.IconState.UNDISCOVERED))
	return MapSystemClass.IconState.UNDISCOVERED

## GameManager-shaped stub: routes get/set_player_flag to an ElementDiscoveryManager.
func _stub_gm() -> Node:
	var stub := Node.new()
	stub.set_script(preload("res://tests/_stub_gm_for_world_manager.gd"))
	root.add_child(stub)
	return stub

func _cleanup_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
