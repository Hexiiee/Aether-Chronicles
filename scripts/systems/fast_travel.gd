extends RefCounted
class_name FastTravel

# =============================================================================
# §14.9 — MOVEMENT ABILITIES: FAST TRAVEL LOGIC
#
# Logic module only (no UI/input glue). Mirrors the Phase 3A unlock-flag
# pattern: discovering a waypoint writes a "waypoint_<id>" flag into the
# player's save (ElementDiscoveryManager.set_flag), so it survives the
# existing save/load round-trip used by test_save_load_roundtrip.gd.
#
# Teleport is BLOCKED while combat is active (GameManager.combat_active),
# matching the design's "disabled during combat/raids" note. The selection
# list still renders during combat — the button is just disabled at travel
# time via can_travel_to().
#
# The visual glue (a map UI + a falling body landing at the recorded position)
# attaches once the §13/§14 protagonist exists. This module models the state
# and performs the region change via WorldManager through GameManager.
# =============================================================================

const WAYPOINT_FLAG_PREFIX := "waypoint_"

var last_travel_waypoint: String = ""
var last_travel_region: String = ""
var last_travel_position: Vector2 = Vector2.ZERO

## Resolve the GameManager autoload safely. The autoload has no `class_name`
## (its name collides with the singleton), so we fetch it by its registered
## singleton name rather than relying on the bare global identifier, which is
## not resolvable at compile time from a non-autoload module.
static func _gm() -> Object:
	var tree = Engine.get_main_loop()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameManager")
	return null


static func _flag_name(id: String) -> String:
	return WAYPOINT_FLAG_PREFIX + id


## Resolve a travel target to a waypoint id. A waypoint id passes through
## unchanged; a REGION id (what the world-map beacon POIs hand over — they are
## keyed by region, one beacon per region) maps to the region's canonical
## beacon waypoint via WaypointRegistry.get_region_waypoint (the non-glide
## one, never the secret sinkhole). "" for an unknown id or a region without
## a beacon waypoint.
static func _resolve(id: String) -> String:
	if WaypointRegistry.has_waypoint(id):
		return id
	return WaypointRegistry.get_region_waypoint(id)


## Record that the player has physically reached `id`. Persists via the
## existing save system. Returns false for an unknown waypoint id, or if the
## waypoint requires glide and the ability is not yet unlocked (Section 22 - MOVEMENT ABILITIES,
## Metroidvania gate — the sinkhole / cliff perch cannot even be discovered
## until the player can glide).
func discover_waypoint(id: String) -> bool:
	if not WaypointRegistry.has_waypoint(id):
		return false
	if WaypointRegistry.get_glide_required(id) and not _gm().get_player_flag("unlocked_glide", false):
		return false
	_gm().element_discovery.set_flag(_flag_name(id), true)
	return true


## Whether `id` has been discovered (read from the persistent save flags).
func is_discovered(id: String) -> bool:
	return _gm().element_discovery.get_flag(_flag_name(id), false)


## Every registered waypoint the player has discovered, in registry order.
func get_discovered_waypoints() -> Array[String]:
	var out: Array[String] = []
	for id in WaypointRegistry.get_all_waypoint_ids():
		if is_discovered(id):
			out.append(id)
	return out


## Waypoints currently selectable in the fast-travel UI: discovered ones only.
func get_available_waypoints() -> Array[String]:
	return get_discovered_waypoints()


## True if `id` can be travelled to right now: discovered AND not in combat.
## Glide-required waypoints additionally need the glide ability unlocked.
## `id` may be a waypoint id or a region id (resolved to its beacon waypoint).
func can_travel_to(id: String) -> bool:
	var resolved := _resolve(id)
	if resolved.is_empty():
		return false
	if not is_discovered(resolved):
		return false
	if _gm().combat_active:
		return false
	if WaypointRegistry.get_glide_required(resolved) and not _gm().get_player_flag("unlocked_glide", false):
		return false
	return true


## Teleport to a discovered waypoint (or a region — resolved to its beacon
## waypoint). Returns false if undiscovered, or if combat is active (blocked).
## On success, changes the active region via WorldManager and records the
## landing position.
##
## Landing: the waypoint's authored world_position is handed to the destination
## scene through the existing spawn-override handoff (the same one the wilds
## gates use), so a teleport drops the player beside the beacon instead of the
## region's default fringe. Only set when the region actually changes (a
## same-region re-travel must not leave a stale override for the next scene
## swap) and never when the waypoint has no world_position.
func travel_to(id: String) -> bool:
	if not can_travel_to(id):
		return false
	var resolved := _resolve(id)
	if resolved.is_empty():
		return false
	var region_id := WaypointRegistry.get_region_id(resolved)
	if region_id.is_empty():
		return false
	var gm := _gm()
	var current: String = gm.get_current_region_id() if gm.has_method("get_current_region_id") else ""
	var world_landing: Vector3 = WaypointRegistry.get_world_position(resolved)
	if region_id != current and world_landing != Vector3.ZERO and gm.has_method("consume_world_spawn_override"):
		gm.world_spawn_override = world_landing
	if not gm.travel_to(region_id):
		gm.world_spawn_override = Vector3.ZERO
		return false
	last_travel_waypoint = resolved
	last_travel_region = region_id
	last_travel_position = WaypointRegistry.get_position(resolved)
	return true
