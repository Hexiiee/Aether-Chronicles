extends Node
class_name WorldManager

# =============================================================================
# PHASE 4A — WORLD / NATION INTEGRATION (design doc Section 3.2)
#
# Tracks where the player currently is and turns that into combat modifiers:
# "Elemental Nations buff their native element by +10% all stats when fighting
#  inside their borders."
#
# The buff is a property of the LAND, not of the team: any combatant of the
# nation's native element is buffed inside those borders, friend or feral.
# Region ids match QuestProgression location ids, so region_entered can be
# forwarded straight into the Phase 3A unlock conditions.
# =============================================================================

signal region_entered(region_id: String, previous_region_id: String)
signal region_buff_changed(buff_element: int, multiplier: float)

const DEFAULT_REGION: String = "hollow_wilds"

## Region id -> scene file. Each nation registers its hub scene here so a single
## WorldManager call (`enter_region`) both updates world state AND loads the
## matching scene. Nations 2-6 only need to add one line; no hub code changes.
## (Section 13-20 / Stonewarren is the first and template entry.)
const REGION_SCENES: Dictionary = {
	"stonewarren": "res://scenes/world/stonewarren_hub.tscn",
	"voltspire": "res://scenes/world/voltspire_hub.tscn",
	# Hollow Wilds: the first walkable HUNTING_GROUND (danger_tier 2). Entered
	# via the WildsGate interactable at Stonewarren's north root wall, the
	# matching return gate in the wilds fringe, or the world-map hunt POI.
	"hollow_wilds": "res://scenes/world/hollow_wilds.tscn",
	# Ash Reaches (tier 3): entered through the Hollow Wilds' BreachScar
	# (ScarGate) or the world-map hunt POI.
	"ash_reaches": "res://scenes/world/ash_reaches.tscn",
	# Root Fen (tier 2): entered through the Hollow Wilds' west fringe
	# (FenGate) or the world-map hunt POI.
	"root_fen": "res://scenes/world/root_fen.tscn",
	# Warden's Hold Interior: enclosed great hall inside the Stone Stronghold, entered
	# via the stronghold door (StrongholdGate -> enter_region). Safe-zone interior,
	# reuse of the exact wilds-zone region pattern (spawn-override handoff).
	"wardens_hold_interior": "res://scenes/world/wardens_hold_interior.tscn",
	# Aetherfall Valley: the first explorable "Aetherfall" slice — a walkable
	# hunting-ground valley east of the hub (entered via the hub's SE gate, the
	# world-map hunt POI, or the Aetherfall Shard Beacon fast-travel point).
	"aetherfall": "res://scenes/world/aetherfall.tscn",
}

var current_region_id: String = DEFAULT_REGION
## Runtime cache of which regions the player has entered, keyed by region id.
## Backed by persistent `region_<id>` player flags (saved through
## ElementDiscoveryManager) so fog-of-war state survives a relaunch.
var visited_regions: Dictionary = {}


func _ready() -> void:
	_hydrate_visited_from_flags()
	visited_regions[current_region_id] = true


## Load saved region-visit progress into the runtime cache on startup.
func _hydrate_visited_from_flags() -> void:
	var gm := get_parent()
	if gm == null or not gm.has_method("get_player_flag"):
		return
	for id in RegionData.get_all_region_ids():
		if gm.get_player_flag("region_%s" % id, false):
			visited_regions[id] = true


## Persist a region visit into the player-flag save (reuses the existing
## ElementDiscoveryManager save path — no new save logic).
func _set_region_visited_flag(region_id: String) -> void:
	var gm := get_parent()
	if gm != null and gm.has_method("set_player_flag"):
		gm.set_player_flag("region_%s" % region_id, true)


# -----------------------------------------------------------------------------
# REGION TRAVEL
# -----------------------------------------------------------------------------

## Move the player into a region. Returns false (and changes nothing) for an
## unknown region id. Re-entering the current region is a no-op: no signal.
func enter_region(region_id: String) -> bool:
	if not RegionData.has_region(region_id):
		push_warning("WorldManager: unknown region '%s'" % region_id)
		return false
	# Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): a glide-required region is a hard
	# Metroidvania gate — unreachable until the glide ability is unlocked.
	if RegionData.get_glide_required(region_id) and not get_parent().get_player_flag("unlocked_glide", false):
		push_warning("WorldManager: region '%s' requires the glide ability (unlocked_glide)" % region_id)
		return false
	if region_id == current_region_id:
		return true

	var previous := current_region_id
	var previous_buff := RegionData.get_buff_element(previous)
	current_region_id = region_id
	visited_regions[region_id] = true
	_set_region_visited_flag(region_id)

	region_entered.emit(region_id, previous)

	# Region-ambient audio: the AudioManager crossfades its safe/wilds beds to
	# match the new region. Null-guarded so headless suites (which don't run
	# autoloads) and any test harness can never crash on a missing node.
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("set_ambient"):
		am.set_ambient(region_id)

	var new_buff := RegionData.get_buff_element(region_id)
	if new_buff != previous_buff:
		region_buff_changed.emit(new_buff, get_native_buff_multiplier(region_id))

	# Scene transition for regions that have a registered hub scene. Guarded so
	# headless test suites (whose current_scene lives under res://tests/) are
	# never ripped out of their running test; gameplay scenes transition.
	var scene_path := get_region_scene_path(region_id)
	if not scene_path.is_empty() and _should_auto_load_scene():
		if ResourceLoader.exists(scene_path):
			get_tree().change_scene_to_file(scene_path)
		else:
			push_warning("WorldManager: region scene missing: " + scene_path)

	return true


## Scene file registered for `region_id`, or "" if none.
func get_region_scene_path(region_id: String) -> String:
	return REGION_SCENES.get(region_id, "")


## Enter a region AND load its registered hub scene (the UI entry point used by
## the main menu / opening flow). Returns false if the region is unknown;
## otherwise the region state is updated and, if a scene is registered, the
## scene is swapped in. Equivalent to enter_region for state, plus the scene.
func enter_region_scene(region_id: String) -> bool:
	if not RegionData.has_region(region_id):
		push_warning("WorldManager: unknown region '%s'" % region_id)
		return false
	return enter_region(region_id)


## True only when it is safe to replace the running scene: the tree exists and
## the current scene is NOT a test script (keeps the test harness intact).
func _should_auto_load_scene() -> bool:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	var path := tree.current_scene.scene_file_path
	if path.is_empty():
		return false
	# Never rip a running test/harness scene out from under itself. The live
	# assertion-count runner (res://_live_count_runner.tscn) is itself a scene
	# launched by the test harness; swapping the tree mid-test strands the
	# runner's awaiting coroutine and the process hangs instead of quitting.
	var file := path.get_file()
	if path.contains("/tests/") or file == "_live_count_runner.tscn":
		return false
	return true


func has_visited(region_id: String) -> bool:
	return visited_regions.get(region_id, false)


func get_current_region() -> Dictionary:
	return RegionData.get_region(current_region_id)


func get_current_region_name() -> String:
	return RegionData.get_display_name(current_region_id)


func is_in_safe_zone() -> bool:
	return RegionData.is_safe_zone(current_region_id)


func get_danger_tier() -> int:
	return RegionData.get_danger_tier(current_region_id)


# -----------------------------------------------------------------------------
# BUFF QUERIES
# All of these default to the current region when region_id is omitted.
# -----------------------------------------------------------------------------

func _resolve(region_id: String) -> String:
	return current_region_id if region_id.is_empty() else region_id


## Element that receives the nation buff here (RegionData.NONE_ELEMENT if none).
func get_buff_element(region_id: String = "") -> int:
	return RegionData.get_buff_element(_resolve(region_id))


## The multiplier the buffed element enjoys here (1.10 in a nation, else 1.0).
func get_native_buff_multiplier(region_id: String = "") -> float:
	var buff_element := get_buff_element(region_id)
	if buff_element == RegionData.NONE_ELEMENT:
		return RegionData.NEUTRAL_MULTIPLIER
	return RegionData.get_stat_multiplier(_resolve(region_id), buff_element)


## Stat multiplier a specific element gets here: 1.10 or 1.0.
func get_stat_multiplier(element: int, region_id: String = "") -> float:
	return RegionData.get_stat_multiplier(_resolve(region_id), element)


func is_buffed(element: int, region_id: String = "") -> bool:
	return not is_equal_approx(get_stat_multiplier(element, region_id), RegionData.NEUTRAL_MULTIPLIER)


## Buff a stat block for `element` in this region. Returns a new dictionary.
func apply_region_buff(stats: Dictionary, element: int, region_id: String = "") -> Dictionary:
	return RegionData.apply_region_buff(_resolve(region_id), element, stats)


## UI/log-friendly snapshot of what the land is doing to combat right now.
func get_buff_summary(region_id: String = "") -> Dictionary:
	var resolved := _resolve(region_id)
	var buff_element := RegionData.get_buff_element(resolved)
	var has_buff := buff_element != RegionData.NONE_ELEMENT
	return {
		"region_id": resolved,
		"display_name": RegionData.get_display_name(resolved),
		"kind": RegionData.get_kind(resolved),
		"safe_zone": RegionData.is_safe_zone(resolved),
		"danger_tier": RegionData.get_danger_tier(resolved),
		"buff_element": buff_element,
		"buff_element_name": ElementData.get_element_name(buff_element) if has_buff else "",
		"multiplier": get_native_buff_multiplier(resolved),
		"bonus_percent": RegionData.NATION_NATIVE_BUFF * 100.0 if has_buff else 0.0,
		"description": "%s: %s heroes fight at +%d%% all stats" % [
			RegionData.get_display_name(resolved),
			ElementData.get_element_name(buff_element),
			int(RegionData.NATION_NATIVE_BUFF * 100.0)
		] if has_buff else "%s: no elemental favour" % RegionData.get_display_name(resolved)
	}


func reset() -> void:
	current_region_id = DEFAULT_REGION
	visited_regions.clear()
	visited_regions[current_region_id] = true
	var gm := get_parent()
	if gm != null and gm.has_method("set_player_flag"):
		for id in RegionData.get_all_region_ids():
			gm.set_player_flag("region_%s" % id, false)
