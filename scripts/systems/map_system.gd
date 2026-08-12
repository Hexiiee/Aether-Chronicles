extends RefCounted
class_name MapSystem

# =============================================================================
# SECTION 27.7 — MINIMAP & WORLD MAP (data/logic layer)
#
# Genshin-style spatial surface for everything the progression systems produce.
# This module models the POI STATE and ICON-STATE DERIVATION plus the
# time-sensitive gating rules (Peddler-only-while-spawned, Feral Siege
# weekends-only). The visual Minimap HUD and fullscreen World Map scene are
# UI glue that CONSUMES this state (same deferral choice as the Peddler's
# countdown widget and the Wish screen — build data/logic first).
#
# POI state is derived from existing authoritative sources:
#   - RegionData        : beacons (one per region), dungeons, boss/calamity
#   - FastTravel        : beacon teleport click behavior (reused, not duplicated)
#   - HollowPeddler      : the Peddler POI exists ONLY while it is spawned
#   - PlayerWallet/flags : discovered + looted chest state (persisted save)
#
# Time-sensitive gating uses injected `now_unix` / `weekday` so tests are
# deterministic (a live game passes Time.get_unix_time_from_system() and the
# real weekday).
# =============================================================================

enum PoiType { SHARD_BEACON, HUNTING_GROUND, DUNGEON, BOSS_SPAWN, PEDDLER, FERAL_SIEGE, CHEST }
enum IconState { UNDISCOVERED, DISCOVERED, LOCKED, ACTIVE, LOST }

# Which icon a POI type maps to (for the UI's icon picker).
const POI_ICON: Dictionary = {
	PoiType.SHARD_BEACON: "lantern",
	PoiType.HUNTING_GROUND: "shard_crystal",
	PoiType.DUNGEON: "gate_rune",
	PoiType.BOSS_SPAWN: "horned_skull",
	PoiType.PEDDLER: "hooded_figure",
	PoiType.FERAL_SIEGE: "breach_portal",
	PoiType.CHEST: "small_chest"
}

# Filter categories for the World Map toggle bar.
const FILTER_DUNGEONS := "dungeons"
const FILTER_BEACONS := "beacons"
const FILTER_PEDDLER := "peddler"


# --- Injected dependencies (wired by the host, typically GameManager) -------
# func(region_id: String) -> bool : is this region discovered/visited?
var is_region_discovered_callback: Callable = Callable()
# func(chest_id: String) -> bool   : has this one-time chest been looted?
var is_chest_looted_callback: Callable = Callable()
# func() -> bool                   : is a boss/calamity currently active?
var is_boss_active_callback: Callable = Callable()
# The live HollowPeddler instance (null when not spawned).
var peddler: RefCounted = null


## Build the full POI list for a given moment. `now_unix` is the real unix
## time; `weekday` is OS weekday (1=Mon..7=Sun, Godot Time.get_datetime_dict's
## "weekday"). The Peddler POI is included ONLY when `peddler` is spawned and
## not expired at `now_unix`.
func build_pois(now_unix: int, weekday: int) -> Array:
	var pois: Array = []

	# Shard Beacons + Hunting Grounds + Dungeons + Boss spawns, one per region.
	for id in RegionData.get_all_region_ids():
		var reg := RegionData.get_region(id)
		var discovered: bool = _is_region_discovered(id)
		var pos := _region_position(id)

		# Shard beacon (lit/dim lantern) — fast travel target.
		pois.append({
			"poi_id": "beacon_%s" % id,
			"type": PoiType.SHARD_BEACON,
			"region_id": id,
			"display_name": RegionData.get_display_name(id) + " Beacon",
			"position": pos,
			"state": IconState.DISCOVERED if discovered else IconState.UNDISCOVERED,
			"fast_travel": discovered
		})

		# Hunting ground (tinted shard crystal) — element + danger tier on hover.
		pois.append({
			"poi_id": "hunt_%s" % id,
			"type": PoiType.HUNTING_GROUND,
			"region_id": id,
			"display_name": RegionData.get_display_name(id) + " Hunting Ground",
			"position": pos,
			"element": RegionData.get_native_element(id),
			"danger_tier": RegionData.get_danger_tier(id),
			"state": IconState.DISCOVERED if discovered else IconState.UNDISCOVERED
		})

		# Dungeon entrance (cracked gate) — grayscale until discovered.
		if RegionData.get_kind(id) == RegionData.Kind.DUNGEON:
			pois.append({
				"poi_id": "dungeon_%s" % id,
				"type": PoiType.DUNGEON,
				"region_id": id,
				"display_name": RegionData.get_display_name(id),
				"position": pos,
				"state": IconState.DISCOVERED if discovered else IconState.LOCKED
			})

		# Boss/Calamity spawn (horned skull) — pulses while a boss is up.
		if RegionData.is_calamity_dungeon(id) or reg.get("base_hazards", []).size() > 0:
			var boss_up: bool = _is_boss_active()
			pois.append({
				"poi_id": "boss_%s" % id,
				"type": PoiType.BOSS_SPAWN,
				"region_id": id,
				"display_name": RegionData.get_display_name(id) + " Spawn",
				"position": pos,
				"state": IconState.ACTIVE if boss_up else IconState.UNDISCOVERED
			})

	# One-time chests (small chest) — looted state persisted by the host.
	for chest_id in _chest_ids():
		pois.append({
			"poi_id": "chest_%s" % chest_id,
			"type": PoiType.CHEST,
			"region_id": "",
			"display_name": "Hidden Cache %s" % chest_id,
			"position": _region_position(chest_id),
			"state": IconState.LOST if _is_chest_looted(chest_id) else IconState.DISCOVERED
		})

	# Feral Siege (breach portal) — grayed Mon..Fri, active Sat/Sun.
	var siege_active: bool = _is_weekend(weekday)
	pois.append({
		"poi_id": "feral_siege",
		"type": PoiType.FERAL_SIEGE,
		"region_id": "",
		"display_name": "Feral Siege",
		"position": Vector2(640, 360),
		"state": IconState.ACTIVE if siege_active else IconState.LOCKED,
		"interactive": siege_active
	})

	# Hollow Peddler (hooded figure) — ONLY while spawned & not expired.
	if peddler != null and not peddler.is_expired(now_unix):
		pois.append({
			"poi_id": "hollow_peddler",
			"type": PoiType.PEDDLER,
			"region_id": peddler.region_id,
			"display_name": "The Hollow Peddler",
			"position": _region_position(peddler.region_id),
			"state": IconState.ACTIVE,
			"countdown_text": peddler.countdown_text(now_unix),
			"life_fraction": peddler.life_fraction(now_unix)
		})

	return pois


## Filter the POI list by a World Map toggle category.
func filter_pois(pois: Array, category: String) -> Array:
	match category:
		FILTER_DUNGEONS:
			return pois.filter(func(p): return p["type"] == PoiType.DUNGEON)
		FILTER_BEACONS:
			return pois.filter(func(p): return p["type"] == PoiType.SHARD_BEACON)
		FILTER_PEDDLER:
			return pois.filter(func(p): return p["type"] == PoiType.PEDDLER)
		_:
			return pois


## Click behavior for a POI: beacons fast-travel (reuses FastTravel), the
## Peddler is info-only (needs a real trip), everything else is non-teleport.
## Returns a result describing the action the UI should take.
func click_poi(poi: Dictionary) -> Dictionary:
	match int(poi.get("type", -1)):
		PoiType.SHARD_BEACON:
			if not poi.get("fast_travel", false):
				return {"action": "locked"}
			# Beacon POIs are keyed by region; FastTravel.travel_to resolves the
			# region to its canonical beacon waypoint (never the glide sinkhole).
			return {"action": "fast_travel", "region_id": poi.get("region_id", "")}
		PoiType.PEDDLER:
			return {"action": "info_ping"}   # directional ping only, no teleport
		PoiType.HUNTING_GROUND:
			# Open-world hunting grounds are walkable scenes now (the Hollow
			# Wilds is the first) — clicking the POI enters the region like a
			# beacon, but via WorldManager (scene + region state together).
			return {"action": "enter_hunt", "region_id": poi.get("region_id", "")}
		PoiType.FERAL_SIEGE:
			if not poi.get("interactive", false):
				return {"action": "locked"}   # Mon-Fri
			return {"action": "enter_siege"}
		_:
			return {"action": "info"}


## Whether a directional edge-arrow should be shown for this POI (off-screen
## AND time-sensitive). The spec names the active Peddler specifically.
func is_edge_arrow_poi(poi: Dictionary) -> bool:
	return int(poi.get("type", -1)) == PoiType.PEDDLER and poi.get("state", -1) == IconState.ACTIVE


# -----------------------------------------------------------------------------
# INTERNAL
# -----------------------------------------------------------------------------

func _is_region_discovered(region_id: String) -> bool:
	if is_region_discovered_callback.is_valid():
		return is_region_discovered_callback.call(region_id)
	return false


func _is_chest_looted(chest_id: String) -> bool:
	if is_chest_looted_callback.is_valid():
		return is_chest_looted_callback.call(chest_id)
	return false


func _is_boss_active() -> bool:
	if is_boss_active_callback.is_valid():
		return is_boss_active_callback.call()
	return false


static func _is_weekend(weekday: int) -> bool:
	# FIX (2026-08-09): Godot's Time.get_datetime_dict_from_system()["weekday"]
	# returns the Time.Weekday enum, which is 0=Sunday .. 6=Saturday — NOT
	# 1=Monday..7=Sunday as the old comment claimed. The previous
	# `weekday == 6 or weekday == 7` matched Saturday (6) but tested a 7 that
	# never occurs and silently MISSED Sunday (0), so the Weekend Feral Siege
	# (and every gate reusing this predicate) never opened on Sundays.
	#
	# Accept BOTH conventions at the boundary so existing callers that inject a
	# 1..7 value still behave, but the canonical engine value is the real 0..6
	# space. Weekend = Sat (6) or Sun (0 / 7).
	return weekday == 6 or weekday == 0 or weekday == 7


static func _chest_ids() -> Array[String]:
	# Placeholder one-time chest set; expand as content lands.
	return ["a", "b", "c"]


static func _region_position(region_id: String) -> Vector2:
	# Waypoint positions first (a fast-travel waypoint's map spot — authored in
	# the same coordinate style as MAP_POSITIONS, so both agree), then the
	# authored world-map layout (RegionData.MAP_POSITIONS), then a deterministic
	# hash pseudo-position as a last-resort so the map always has spatial layout.
	for wp in WaypointRegistry.get_all_waypoint_ids():
		if WaypointRegistry.get_region_id(wp) == region_id:
			return WaypointRegistry.get_position(wp)
	var authored := RegionData.get_map_position(region_id)
	if authored != Vector2.ZERO:
		return authored
	var h := region_id.hash()
	return Vector2(float(h & 0xFFFF), float((h >> 16) & 0xFFFF))
