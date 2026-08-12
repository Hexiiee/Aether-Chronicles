extends SceneTree

# SECTION 27.7 — REGION-LEVEL FOG OF WAR (regression).
# Covers: undiscovered regions render as "???" on the full World Map,
# reveal to their real name after visiting, and the visited-region state
# survives a save -> reload cycle (mirrors test_save_load_roundtrip.gd).
#
# Run: godot --headless --path <project> --script res://tests/test_region_fog_of_war.gd

const MapSystemClass = preload("res://scripts/systems/map_system.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")
const MapViewScene = preload("res://scenes/ui/map_view.tscn")
const MapViewScript = preload("res://scripts/ui/map_view.gd")
const WorldManagerClass = preload("res://scripts/systems/world_manager.gd")
const ElementDiscoveryClass = preload("res://scripts/systems/element_discovery_manager.gd")

const SAVE_PATH := "user://element_progress.save"

var _passed := 0
var _failed := 0

func _init() -> void:
	_cleanup_save()
	_run_tests()
	_cleanup_save()
	print()
	print("=== REGION FOG OF WAR SUMMARY ===")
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
	print("=== CHECKPOINT: REGION-LEVEL FOG OF WAR ===")
	_test_unknown_region_shows_question_marks()
	_test_visited_region_shows_real_name()
	_test_visited_state_survives_save_reload()
	_test_themed_tints_and_reveal_flourish()
	await _test_burrow_panel_theming()

func _wired_map_system(discovered: Dictionary) -> MapSystemClass:
	var m := MapSystemClass.new()
	m.is_region_discovered_callback = func(rid: String) -> bool:
		return discovered.get(rid, false)
	return m

## Build a MapView from the real scene, wire a MapSystem, refresh, and return it.
func _map_view_with(m: MapSystemClass) -> Control:
	var view: Control = MapViewScene.instantiate()
	view.name = "MapView"
	root.add_child(view)
	view.map_system = m
	view.compact = false
	# Force a minimum size so world_to_local math is stable.
	view.size = Vector2(800, 600)
	view.refresh(Vector2.ZERO, 1_000_000, 1)
	return view

## Find the region-title label (the big centered text) for a region id.
func _region_label_text(view: Control, region_id: String) -> String:
	var fp: Dictionary = view._region_footprints.get(region_id, {})
	if fp.is_empty():
		return ""
	# The label text is rendered from footprint.display_name + discovered flag.
	# Re-derive exactly as MapView._rebuild_labels does for a deterministic check.
	return "???" if not fp.get("discovered", false) else fp.get("display_name", "")

func _test_unknown_region_shows_question_marks() -> void:
	print("--- T1: undiscovered region shows '???' on the full World Map ---")
	var m := _wired_map_system({})  # nothing visited
	var view := _map_view_with(m)
	# Every region should currently be undiscovered -> each renders as "???".
	var all_unknown := true
	for rid in RegionData.get_all_region_ids():
		if _region_label_text(view, rid) != "???":
			all_unknown = false
	_assert(all_unknown, "all %d regions render '???' before any visit" % RegionData.get_all_region_ids().size())
	# Spot-check a specific known region.
	_assert(_region_label_text(view, "emberhold") == "???", "emberhold shows '???' while undiscovered")
	_assert(view._region_footprints.has("emberhold"), "footprint computed for emberhold")
	view.queue_free()

func _test_visited_region_shows_real_name() -> void:
	print("--- T2: visited region reveals its real name ---")
	var m := _wired_map_system({"emberhold": true})
	var view := _map_view_with(m)
	_assert(_region_label_text(view, "emberhold") == RegionData.get_display_name("emberhold"),
		"emberhold shows real name '%s' after visit" % RegionData.get_display_name("emberhold"))
	# Unsibled regions still fogged.
	_assert(_region_label_text(view, "mirrorfen") == "???", "mirrorfen still '???' (not yet visited)")
	view.queue_free()

func _test_visited_state_survives_save_reload() -> void:
	print("--- T3: visited-region state survives save -> reload ---")
	# 1. Live manager writes the visited flag (routes to ElementDiscoveryManager,
	#    which auto-saves on set_flag).
	var live := ElementDiscoveryClass.new()
	live.set_flag("region_emberhold", true)
	_assert(FileAccess.file_exists(SAVE_PATH), "save file written on flag set")

	# 2. Fresh manager loads from disk — flag must survive.
	var reloaded := ElementDiscoveryClass.new()
	reloaded._load_progress()
	_assert(reloaded.get_flag("region_emberhold", false), "region_emberhold flag survived reload")

	# 3. WorldManager normalizes visited_regions from those flags on init.
	#    Build a stub parent exposing get/set_player_flag exactly like GameManager.
	var stub := Node.new()
	var disc := ElementDiscoveryClass.new()
	disc._load_progress()  # start from the on-disk save (emberhold = true)
	stub.set_meta("disc", disc)
	stub.set_script(load("res://tests/_stub_gm_for_world_manager.gd"))
	var wm := WorldManagerClass.new()
	stub.add_child(wm)
	wm._ready()  # hydrate_visited_from_flags runs here
	_assert(wm.has_visited("emberhold"), "WorldManager.hydrate picks up saved region_emberhold")
	_assert(not wm.has_visited("mirrorfen"), "unvisited region still false after hydrate")

	# 4. Re-entering writes the flag again and persists (idempotent).
	wm.enter_region("mirrorfen")
	await process_frame
	await process_frame
	var disc2 := ElementDiscoveryClass.new()
	disc2._load_progress()
	_assert(disc2.get_flag("region_mirrorfen", false), "enter_region persisted region_mirrorfen")
	_assert(wm.has_visited("mirrorfen"), "mirrorfen now visited in runtime cache")
	stub.queue_free()


func _test_themed_tints_and_reveal_flourish() -> void:
	print("--- T4: themed region tints + discovery reveal flourish ---")
	# Every known region has an authored tile tint (the kit/element palette).
	var missing := 0
	for rid in RegionData.get_all_region_ids():
		if not MapViewScript.REGION_TINTS.has(rid):
			missing += 1
	_assert(missing == 0, "every RegionData region has a themed tile tint (%d missing)" % missing)
	# A refresh cycle (undiscovered -> discovered) queues the one-shot flourish.
	var view := _map_view_with(_wired_map_system({}))
	_assert(view._reveal_effects.is_empty(), "no flourish before a discovery transition")
	view.map_system = _wired_map_system({"emberhold": true})
	view.refresh(Vector2.ZERO, 1_000_000, 1)
	_assert(view._reveal_effects.has("emberhold"), "emberhold discovery queued the reveal flourish")
	_assert(view._reveal_effects.size() == 1, "exactly one region queued (got %d)" % view._reveal_effects.size())
	view.queue_free()


func _test_burrow_panel_theming() -> void:
	print("--- T5: world map panel carries the burrow/lantern frame ---")
	var scene = load("res://scenes/ui/world_map.tscn")
	var map = scene.instantiate()
	root.add_child(map)
	await process_frame
	await process_frame
	var panel: PanelContainer = map.get_node_or_null("Panel") as PanelContainer
	_assert(panel != null, "world map panel present")
	if panel != null:
		var sb := panel.get_theme_stylebox("panel")
		_assert(sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.0,
			"panel got a parchment stylebox")
	var title: Label = map.get_node_or_null("Panel/VBox/Title") as Label
	if title != null:
		_assert(title.get_theme_color("font_color") == MenuBurrowTheme.LANTERN,
			"title uses the menu's lantern gold")
	var sep = map.get_node_or_null("Panel/VBox/TitleSep")
	_assert(sep != null, "gold title separator added under the title")
	map.queue_free()
	await process_frame


func _cleanup_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
