extends RefCounted
class_name WaypointRegistry

# =============================================================================
# §14.9 — MOVEMENT ABILITIES: FAST TRAVEL WAYPOINT REGISTRY
#
# Static, read-only registry of long-range teleport waypoints. Mirrors the
# RegionData.REGIONS pattern from Phase 4A (Section 3.2). A waypoint is only
# *selectable* once the player has physically reached it and "discovered" it;
# discovered state lives in the player's save (ElementDiscoveryManager flags
# under "waypoint_<id>"), so it survives the existing save/load round-trip.
#
# Each waypoint records:
#   display_name : label shown in the fast-travel map/list UI
#   region_id    : the RegionData region it teleports the player INTO
#   position     : world-space anchor the player lands on (Vector2). The future
#                  §13/§14 protagonist reads this when one exists.
#
# This is a DATA module only. Selection UX (which waypoints to show, disabled
# during combat) and the teleport action live in FastTravel.gd.
# =============================================================================

const NONE_POSITION := Vector2.ZERO

static var WAYPOINTS: Dictionary = {
	"emberhold_spire": {
		"display_name": "Emberhold Spire",
		"region_id": "emberhold",
		"position": Vector2(128, 96),
	},
	"mirrorfen_dock": {
		"display_name": "Mirrorfen Landing",
		"region_id": "mirrorfen",
		"position": Vector2(392, 404),
	},
	"stonewarren_gate": {
		"display_name": "Stonewarren Gate",
		"region_id": "stonewarren",
		"position": Vector2(256, 300),
		"world_position": Vector3(7, 0, -3),
	},
	# --- The built wilds zones' Shard Beacons (Genshin reach-to-unlock anchors) ---
	# One per walkable zone, placed at the fringe the player arrives through.
	# Positions aligned with RegionData.MAP_POSITIONS so the world map shows each
	# beacon on its region's authored spot. These are the NON-glide waypoints;
	# the sinkhole below stays a separate secret (glide-gated) spot.
	#
	# world_position is the IN-WORLD landing spot next to the beacon (the same
	# coords as the ShardBeacon node in each zone scene). FastTravel feeds it
	# through the existing spawn-override handoff so a teleport lands the player
	# at the beacon, not the region's default fringe. Vector3.ZERO = no override
	# (use the destination scene's default spawn).
	"hollow_wilds_beacon": {
		"display_name": "Hollow Wilds Beacon",
		"region_id": "hollow_wilds",
		"position": Vector2(256, 180),
		"world_position": Vector3(0, 0, -46),
	},
	"ash_reaches_beacon": {
		"display_name": "Ash Reaches Beacon",
		"region_id": "ash_reaches",
		"position": Vector2(256, 60),
		"world_position": Vector3(0, 0, 47),
	},
	"root_fen_beacon": {
		"display_name": "Root Fen Beacon",
		"region_id": "root_fen",
		"position": Vector2(60, 300),
		"world_position": Vector3(47, 0, 0),
	},
	"aetherfall_beacon": {
		"display_name": "Aetherfall Valley Beacon",
		"region_id": "aetherfall",
		"position": Vector2(330, 260),
		"world_position": Vector3(0, 0, 44),
	},
	# --- Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): glide-gated waypoints (Metroidvania gates) -------------
	# Both are only reachable once the glide ability is unlocked. Discovering or
	# teleporting to them is blocked in FastTravel until "unlocked_glide" is set.
	"hollow_wilds_sinkhole": {
		"display_name": "Hollow Wilds Sinkhole",
		"region_id": "hollow_wilds",
		# Aligned with RegionData.MAP_POSITIONS (the authored world-map layout) so
		# the sinkhole sits in the wilds' real position — north of Stonewarren.
		"position": Vector2(256, 180),
		"glide_required": true,
	},
	"kitehollow_perch": {
		"display_name": "Kitehollow Cliff Perch",
		"region_id": "kitehollow",
		"position": Vector2(392, 196),
		"glide_required": true,
	},
}


## Whether `id` is a registered waypoint.
static func has_waypoint(id: String) -> bool:
	return WAYPOINTS.has(id)


## The raw registry entry for `id` (empty dict when unknown).
static func get_waypoint(id: String) -> Dictionary:
	return WAYPOINTS.get(id, {})


static func get_display_name(id: String) -> String:
	return get_waypoint(id).get("display_name", "Unknown Waypoint")


## The RegionData region a waypoint teleports the player into.
static func get_region_id(id: String) -> String:
	return get_waypoint(id).get("region_id", "")


## The world-space landing anchor for `id`.
static func get_position(id: String) -> Vector2:
	return get_waypoint(id).get("position", NONE_POSITION)


## The in-world landing spot for a fast travel (1 unit = 1 m, glTF Y-up): where
## the destination scene should place the player — normally beside the waypoint's
## ShardBeacon. Vector3.ZERO means "no override — use the scene default spawn".
static func get_world_position(id: String) -> Vector3:
	return get_waypoint(id).get("world_position", Vector3.ZERO)


## Whether reaching this waypoint requires the glide ability (Section 22 - MOVEMENT ABILITIES,
## Metroidvania gate). The sinkhole and cliff perch are flagged; the base
## three waypoints default to false.
static func get_glide_required(id: String) -> bool:
	return get_waypoint(id).get("glide_required", false)


## All registered waypoint ids, in declaration order.
static func get_all_waypoint_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in WAYPOINTS.keys():
		ids.append(id)
	return ids


## The canonical fast-travel waypoint for a region: the first non-glide waypoint
## (i.e. the region's Shard Beacon), so a world-map beacon click travels to the
## beacon rather than a secret glide-gated spot (e.g. the sinkhole). "" when
## the region has no beacon waypoint.
static func get_region_waypoint(region_id: String) -> String:
	for id in WAYPOINTS.keys():
		var wp: Dictionary = WAYPOINTS[id]
		if wp.get("region_id", "") == region_id and not wp.get("glide_required", false):
			return id
	return ""
