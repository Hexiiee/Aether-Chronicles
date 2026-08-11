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
