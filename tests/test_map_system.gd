extends SceneTree

# SECTION 27.7 — MINIMAP & WORLD MAP (live integration test).
# Mirrors the other _live_count_runner suites: static run_all_tests() + assert
# helpers, driven by the scene harness. Asserts POI STATE TRANSITIONS (the
# logic layer the World Map scene consumes) — the visual widgets are deferred
# UI, same as the Peddler countdown / Wish screen.

const MapSystem = preload("res://scripts/systems/map_system.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")
const HollowPeddler = preload("res://scripts/systems/hollow_peddler.gd")

# Weekday constants. Human form 1=Mon..7=Sun (7 == Sunday). Engine form is
# 0=Sun..6=Sat — the real value Time returns — and is covered explicitly below
# so the Sunday regression (it was silently never-open) can never return.
const MON := 1
const FRI := 5
const SAT := 6
const SUN := 7

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT 27.7: MINIMAP & WORLD MAP ===")
	print()
	_test_icon_state_transitions()
	_test_peddler_icon_only_while_spawned()
	_test_feral_siege_weekend_only()
	_test_filter_categories()
	_test_click_behavior()

# --- 1. Icon state transitions: undiscovered -> discovered, chest -> looted -
static func _test_icon_state_transitions() -> void:
	print("T1 icon state transitions")
	# Nothing discovered initially.
	var m := _wired(MapSystem.new(), {}, {}, false)
	var pois := m.build_pois(1_000_000, MON)
	var beacon := _find(pois, "beacon_emberhold")
	_assert(beacon["state"] == MapSystem.IconState.UNDISCOVERED, "beacon undiscovered before visit")
	var dungeon := _find(pois, "dungeon_aether_rift")
	_assert(dungeon["state"] == MapSystem.IconState.LOCKED, "dungeon grayscale (locked) before discovery")

	# After visiting emberhold, its beacon becomes discovered.
	var m2 := _wired(MapSystem.new(), {"emberhold": true}, {}, false)
	var pois2 := m2.build_pois(1_000_000, MON)
	var beacon2 := _find(pois2, "beacon_emberhold")
	_assert(beacon2["state"] == MapSystem.IconState.DISCOVERED, "beacon discovered after visit")
	_assert(beacon2["fast_travel"] == true, "discovered beacon is fast-travelable")

	# Chest: discovered -> looted transitions to LOST (checkmark).
	var m3 := _wired(MapSystem.new(), {}, {"a": false}, false)
	var chest := _find(m3.build_pois(1_000_000, MON), "chest_a")
	_assert(chest["state"] == MapSystem.IconState.DISCOVERED, "chest present before loot")
	var m4 := _wired(MapSystem.new(), {}, {"a": true}, false)
	var chest4 := _find(m4.build_pois(1_000_000, MON), "chest_a")
	_assert(chest4["state"] == MapSystem.IconState.LOST, "chest fades to checkmark (LOST) once looted")

# --- 2. Peddler icon exists ONLY while spawned -----------------------------
static func _test_peddler_icon_only_while_spawned() -> void:
	print("T2 Peddler icon only while spawned")
	# No peddler wired -> no peddler POI.
	var m := _wired(MapSystem.new(), {}, {}, false)
	_assert(_find(m.build_pois(1_000_000, MON), "hollow_peddler").is_empty(), "no peddler POI when absent")

	# Spawned & alive -> peddler POI present with countdown.
	var ped := HollowPeddler.new()
	ped.spawn(2_000_000, 5)
	var m2 := _wired(MapSystem.new(), {}, {}, false)
	m2.peddler = ped
	var p2 := _find(m2.build_pois(2_000_000 + 10, MON), "hollow_peddler")
	_assert(p2 != null, "peddler POI present while spawned")
	_assert(p2["state"] == MapSystem.IconState.ACTIVE, "peddler icon active")
	_assert(p2.has("countdown_text") and p2["countdown_text"] != "", "peddler carries countdown text")
	_assert(m2.is_edge_arrow_poi(p2), "active peddler gets an edge arrow regardless of distance")

	# Expired -> peddler POI disappears (even though the object still exists).
	var m3 := _wired(MapSystem.new(), {}, {}, false)
	m3.peddler = ped
	_assert(_find(m3.build_pois(2_000_000 + 12600 + 1, MON), "hollow_peddler").is_empty(), "peddler POI gone after 3.5h expiry")

# --- 3. Feral Siege interactive only Sat/Sun --------------------------------
static func _test_feral_siege_weekend_only() -> void:
	print("T3 Feral Siege non-interactive outside Sat/Sun")
	for wd in [MON, FRI]:   # Mon-Fri grayed
		var m := _wired(MapSystem.new(), {}, {}, false)
		var siege := _find(m.build_pois(1_000_000, wd), "feral_siege")
		_assert(siege["state"] == MapSystem.IconState.LOCKED, "siege LOCKED on weekday %d" % wd)
		_assert(siege["interactive"] == false, "siege non-interactive weekday %d" % wd)
		_assert(m.click_poi(siege)["action"] == "locked", "siege click locked weekday %d" % wd)
	for wd in [SAT, SUN]:   # Sat/Sun active (human 1..7 form, SUN == 7)
		var m := _wired(MapSystem.new(), {}, {}, false)
		var siege := _find(m.build_pois(1_000_000, wd), "feral_siege")
		_assert(siege["state"] == MapSystem.IconState.ACTIVE, "siege ACTIVE on weekend %d" % wd)
		_assert(siege["interactive"] == true, "siege interactive weekend %d" % wd)
		_assert(m.click_poi(siege)["action"] == "enter_siege", "siege clickable weekend %d" % wd)
	# Engine-space Sunday (0=Sun) — the value Time actually returns. This loop is
	# the regression guard: before the weekday fix, _is_weekend(0) was false and
	# the Siege never opened on real Sundays.
	for wd in [0, SAT]:   # real-engine Sunday (0) and Saturday (6)
		var m := _wired(MapSystem.new(), {}, {}, false)
		var siege := _find(m.build_pois(1_000_000, wd), "feral_siege")
		_assert(siege["state"] == MapSystem.IconState.ACTIVE, "siege ACTIVE on engine weekday %d (Sunday=0)" % wd)
		_assert(siege["interactive"] == true, "siege interactive on engine weekday %d" % wd)
		_assert(m.click_poi(siege)["action"] == "enter_siege", "siege clickable engine weekday %d" % wd)

# --- 4. Filter categories ------------------------------------------------
static func _test_filter_categories() -> void:
	print("T4 world-map filter toggles")
	var m := _wired(MapSystem.new(), {"emberhold": true}, {}, false)
	var pois := m.build_pois(1_000_000, SAT)
	var dungeons := m.filter_pois(pois, MapSystem.FILTER_DUNGEONS)
	_assert(dungeons.size() > 0, "dungeon filter returns dungeons")
	for d in dungeons:
		_assert(int(d["type"]) == MapSystem.PoiType.DUNGEON, "dungeon filter is dungeons-only")
	var beacons := m.filter_pois(pois, MapSystem.FILTER_BEACONS)
	for b in beacons:
		_assert(int(b["type"]) == MapSystem.PoiType.SHARD_BEACON, "beacon filter is beacons-only")
	var no_ped := m.filter_pois(pois, MapSystem.FILTER_PEDDLER)
	_assert(no_ped.is_empty(), "peddler filter empty when peddler absent")

# --- 5. Click behavior: beacon fast-travel, peddler info-only --------------
static func _test_click_behavior() -> void:
	print("T5 click behavior (beacon teleport / peddler info-only)")
	var m := _wired(MapSystem.new(), {"emberhold": true}, {}, false)
	var beacon := _find(m.build_pois(1_000_000, MON), "beacon_emberhold")
	var click := m.click_poi(beacon)
	_assert(click["action"] == "fast_travel" and click["region_id"] == "emberhold", "discovered beacon fast-travels")
	# Undiscovered beacon -> locked.
	var m2 := _wired(MapSystem.new(), {}, {}, false)
	var undisc := _find(m2.build_pois(1_000_000, MON), "beacon_emberhold")
	_assert(m2.click_poi(undisc)["action"] == "locked", "undiscovered beacon locked")
	# Peddler -> info ping only (no teleport).
	var ped := HollowPeddler.new()
	ped.spawn(3_000_000, 9)
	var m3 := _wired(MapSystem.new(), {}, {}, false)
	m3.peddler = ped
	var pp := _find(m3.build_pois(3_000_000 + 5, MON), "hollow_peddler")
	_assert(m3.click_poi(pp)["action"] == "info_ping", "peddler click is info-only (needs real trip)")

# --- helpers ---------------------------------------------------------------
static func _wired(m: MapSystem, discovered: Dictionary, looted: Dictionary, boss_up: bool) -> MapSystem:
	m.is_region_discovered_callback = func(rid: String) -> bool: return discovered.get(rid, false)
	m.is_chest_looted_callback = func(cid: String) -> bool: return looted.get(cid, false)
	m.is_boss_active_callback = func() -> bool: return boss_up
	return m

static func _find(pois: Array, poi_id: String) -> Dictionary:
	for p in pois:
		if p["poi_id"] == poi_id:
			return p
	return {}
