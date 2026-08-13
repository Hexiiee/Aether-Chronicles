extends Resource
class_name RegionData

# =============================================================================
# PHASE 4A — WORLD REGIONS (design doc Section 3.2)
#
# "Elemental Nations buff their native element by +10% all stats when fighting
#  inside their borders."
#
# Authoritative registry of world regions. A region is one of:
#   Kind.NATION  - one of the six elemental nations (Section 13.5).
#                  ONLY nations grant the native-element buff.
#   Kind.WILDS   - unclaimed land between nations. No native element, no buff.
#   Kind.DUNGEON - an instanced dungeon. A dungeon carries a thematic element
#                  used for hazard flavour, but does NOT grant the nation buff:
#                  Section 3.2 scopes the +10% to nation borders only.
#
# Region ids are also the ids used by QuestProgression (on_location_visited /
# on_dungeon_cleared), so "frozen_summit" and "whispering_catacombs" here are
# the same strings Phase 3A already gates on.
# =============================================================================

enum Kind { NATION, WILDS, DUNGEON }

## Sentinel for "this region has no element affinity".
const NONE_ELEMENT: int = -1

## +10% all stats for the native element inside its own nation (Section 3.2).
const NATION_NATIVE_BUFF: float = 0.10

## Multiplier applied when no buff is active.
const NEUTRAL_MULTIPLIER: float = 1.0

## Stat keys produced by HeroData.get_total_stats().
const STAT_KEYS: Array[String] = ["HP", "ATK", "DEF", "SPD", "EVA", "CRT", "LCK"]

## §14.4 terrain media mapping per region, used to drive the Delve Encounter
## Meter's noise multiplier. Keys are the §14.4 medium ids; regions without an
## explicit entry fall back to "loam" (baseline). This is the world->meter link
## for the §14.7 fill-rate model.
const TERRAIN_MEDIUM_BY_REGION: Dictionary = {
	# Nations (safe zones) — calm loam.
	"emberhold": "loam", "mirrorfen": "loam", "stonewarren": "loam",
	"kitehollow": "loam", "voltspire": "loam", "dawnvault": "loam",
	# Wilds — themed by hazard.
	"shadow_abyss": "root_weave", "frozen_peaks": "snow", "sona_valley": "loam",
	"aether_gateway": "stone", "hollow_wilds": "ash", "ash_reaches": "ash",
	"root_fen": "root_weave",
	"aetherfall": "loam",
	"wardens_hold_interior": "stone",
	# Dungeons.
	"gate_verge_warrens": "loam", "whispering_catacombs": "stone",
	"frozen_summit": "snow", "symphony_of_spires": "stone",
	"aether_rift": "stone", "philippines_typhoon": "water",
}


static var REGIONS: Dictionary = {
	# --- The six elemental nations (Section 13.5) -------------------------
	"emberhold": {
		"display_name": "Emberhold",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.PYRE,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"mirrorfen": {
		"display_name": "Mirrorfen",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.AQUA,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"stonewarren": {
		"display_name": "Stonewarren",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.TERRA,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"kitehollow": {
		"display_name": "Kitehollow",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.VENTUS,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"voltspire": {
		"display_name": "Voltspire",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.FULMEN,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"dawnvault": {
		"display_name": "Dawnvault",
		"kind": Kind.NATION,
		"native_element": ElementData.Element.LUX,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"shadow_abyss": {
		"display_name": "Shadow Abyss Trenches",
		"kind": Kind.WILDS,
		"native_element": ElementData.Element.UMBRA,
		"safe_zone": false,
		"danger_tier": 4,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": ["shadow_mist"]
	},
	"frozen_peaks": {
		"display_name": "Frozen Summit Tundra",
		"kind": Kind.WILDS,
		"native_element": ElementData.Element.GLACIES,
		"safe_zone": false,
		"danger_tier": 4,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": ["blizzard_chill"]
	},
	"aetherfall": {
		"display_name": "Aetherfall Valley",
		"kind": Kind.WILDS,
		"native_element": ElementData.Element.AETHER,
		"safe_zone": false,
		"danger_tier": 2,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	"sona_valley": {
		"display_name": "Resonant Sona Valley",
		"kind": Kind.WILDS,
		"native_element": ElementData.Element.SONA,
		"safe_zone": false,
		"danger_tier": 4,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": ["harmonic_vibration"]
	},
	"aether_gateway": {
		"display_name": "Cosmic Aether Gateway",
		"kind": Kind.WILDS,
		"native_element": ElementData.Element.AETHER,
		"safe_zone": false,
		"danger_tier": 5,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": ["gravity_anomaly"]
	},

	# --- Unclaimed land ---------------------------------------------------
	"hollow_wilds": {
		"display_name": "The Hollow Wilds",
		"kind": Kind.WILDS,
		"native_element": NONE_ELEMENT,
		"safe_zone": false,
		"danger_tier": 2,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	# The Ash Reaches: tier-3 breach land beyond the Hollow Wilds' scar — where
	# the Gate's breath pooled and hardened to ash (generated by
	# gen_hollow_wilds_scene.py, same radial system, darker bands).
	"ash_reaches": {
		"display_name": "The Ash Reaches",
		"kind": Kind.WILDS,
		"native_element": NONE_ELEMENT,
		"safe_zone": false,
		"danger_tier": 3,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},
	# The Root Fen: tier-2 mire west of Stonewarren — blighted water collecting
	# in the roots below the western ridge (same radial system, wetter).
	"root_fen": {
		"display_name": "The Root Fen",
		"kind": Kind.WILDS,
		"native_element": NONE_ELEMENT,
		"safe_zone": false,
		"danger_tier": 2,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},

	# Warden's Hold Interior: enclosed great hall inside the Stone Stronghold.
	# SAFE_ZONE interior region entered via the stronghold door Interactable
	# (StrongholdGate -> enter_region). Reuses the wilds-zone enter_region /
	# spawn-override pattern. No feral roamers; Warden Cinder (StonewarrenElder)
	# lives here as the quest hub.
	"wardens_hold_interior": {
		"display_name": "The Warden's Hold",
		"kind": Kind.DUNGEON,
		"native_element": NONE_ELEMENT,
		"safe_zone": true,
		"danger_tier": 1,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": []
	},

	# --- Ordinary dungeon (no hidden-element scaling) ---------------------
	"gate_verge_warrens": {
		"display_name": "Gate-Verge Warrens",
		"kind": Kind.DUNGEON,
		"native_element": NONE_ELEMENT,
		"safe_zone": false,
		"danger_tier": 2,
		"hidden_dungeon": false,
		"calamity_dungeon": false,
		"base_hazards": ["feral_burrows"]
	},

	# --- Hidden dungeons (hazard difficulty scales, Section 3.2) ----------
	"whispering_catacombs": {
		"display_name": "Whispering Catacombs",
		"kind": Kind.DUNGEON,
		"native_element": ElementData.Element.UMBRA,
		"safe_zone": false,
		"danger_tier": 3,
		"hidden_dungeon": true,
		"calamity_dungeon": false,
		"base_hazards": ["collapsing_floor"]
	},
	"frozen_summit": {
		"display_name": "Frozen Summit",
		"kind": Kind.DUNGEON,
		"native_element": ElementData.Element.GLACIES,
		"safe_zone": false,
		"danger_tier": 3,
		"hidden_dungeon": true,
		"calamity_dungeon": false,
		"base_hazards": ["whiteout_gale"]
	},
	"symphony_of_spires": {
		"display_name": "Symphony of Spires",
		"kind": Kind.DUNGEON,
		"native_element": ElementData.Element.SONA,
		"safe_zone": false,
		"danger_tier": 4,
		"hidden_dungeon": true,
		"calamity_dungeon": false,
		"base_hazards": ["dissonant_pulse"]
	},
	"aether_rift": {
		"display_name": "Aether Rift",
		"kind": Kind.DUNGEON,
		"native_element": ElementData.Element.AETHER,
		"safe_zone": false,
		"danger_tier": 5,
		"hidden_dungeon": true,
		"calamity_dungeon": false,
		"base_hazards": ["unstable_footing"],
		# Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): the ONLY approach to the Aether Rift is a
		# series of gaps crossable solely by gliding — a required Metroidvania gate.
		"glide_required": true
	},
	"philippines_typhoon": {
		"display_name": "Philippines Typhoon Dungeon",
		"kind": Kind.DUNGEON,
		"native_element": NONE_ELEMENT,
		"safe_zone": false,
		"danger_tier": 5,
		"hidden_dungeon": true,
		"calamity_dungeon": true,
		"base_hazards": ["storm_surge"]
	}
}


# -----------------------------------------------------------------------------
# WORLD MAP LAYOUT & ENTRIES
# -----------------------------------------------------------------------------

## Authored world-map layout (screen-style coords, y-down; the shared MapView
## auto-fits bounds). This is the STYLIZED node map — honest relative
## placement (the wilds north of Stonewarren, the reaches beyond the scar,
## the fen west) without true scaled geography, which is a later milestone.
## Waypoint positions (WaypointRegistry) take precedence for regions that have
## one — they are authored in the same coordinate style so both agree.
const MAP_POSITIONS: Dictionary = {
	# Stonewarren is the hub anchor; north = smaller y.
	"stonewarren": Vector2(256, 300),
	"hollow_wilds": Vector2(256, 180),   # due north of the hub
	"ash_reaches": Vector2(256, 60),     # further north, past the scar
	"root_fen": Vector2(60, 300),        # west of the hub
	# The other five nations, ringed around Stonewarren.
	"mirrorfen": Vector2(392, 404),
	"kitehollow": Vector2(392, 196),
	"voltspire": Vector2(120, 196),
	"dawnvault": Vector2(548, 300),
	"emberhold": Vector2(-36, 300),
	# Outer wilds.
	"shadow_abyss": Vector2(24, 560),
	"frozen_peaks": Vector2(548, 96),
	"sona_valley": Vector2(24, 40),
	"aether_gateway": Vector2(640, 300),
	"wardens_hold_interior": Vector2(256, 360),
	"aetherfall": Vector2(330, 260),   # the valley east of the hub (SE gate)
	# Dungeons sit near their region.
	"gate_verge_warrens": Vector2(256, 420),
	"whispering_catacombs": Vector2(64, 560),
	"frozen_summit": Vector2(512, 128),
	"symphony_of_spires": Vector2(64, 72),
	"aether_rift": Vector2(620, 300),
	"philippines_typhoon": Vector2(620, 560),
}

## Canonical world-map hunt-POI landing spot per region (the fringe facing
## where the player came from). Falls back to the Hollow Wilds' north fringe.
const ENTRY_SPAWNS: Dictionary = {
	"hollow_wilds": Vector3(0, 0, -48),  # from the hub's north gate
	"ash_reaches": Vector3(0, 0, 48),    # from the wilds' scar (south fringe)
	"root_fen": Vector3(48, 0, 0),       # from the wilds' west wall (east fringe)
	"wardens_hold_interior": Vector3(0, 0, 4),
	"aetherfall": Vector3(0, 0, 52),   # south meadow entry (the forest path head)
}

## World-map coordinates for a region (authored layout; Vector2.ZERO when
## unset, which keeps the legacy hash fallback in MapSystem).
static func get_map_position(region_id: String) -> Vector2:
	return MAP_POSITIONS.get(region_id, Vector2.ZERO)

## Canonical entry spawn when entering a region from the world map.
static func get_entry_spawn(region_id: String) -> Vector3:
	return ENTRY_SPAWNS.get(region_id, Vector3(0, 0, -48))


# -----------------------------------------------------------------------------
# LOOKUPS
# -----------------------------------------------------------------------------

static func has_region(region_id: String) -> bool:
	return REGIONS.has(region_id)


static func get_region(region_id: String) -> Dictionary:
	return REGIONS.get(region_id, {})


static func get_display_name(region_id: String) -> String:
	return get_region(region_id).get("display_name", "Unknown Region")


static func get_kind(region_id: String) -> int:
	return get_region(region_id).get("kind", Kind.WILDS)


## Thematic element of a region (a nation's worshipped shard, a dungeon's
## sealed shard). Returns NONE_ELEMENT when the region has no affinity.
static func get_native_element(region_id: String) -> int:
	return get_region(region_id).get("native_element", NONE_ELEMENT)


## The element that actually receives the +10% buff here. Only nations grant it,
## so a hidden dungeon's thematic element returns NONE_ELEMENT.
static func get_buff_element(region_id: String) -> int:
	if get_kind(region_id) != Kind.NATION:
		return NONE_ELEMENT
	return get_native_element(region_id)


static func is_safe_zone(region_id: String) -> bool:
	return get_region(region_id).get("safe_zone", false)


static func get_danger_tier(region_id: String) -> int:
	return get_region(region_id).get("danger_tier", 1)


## §14.4 — terrain medium for a region, used to drive the Encounter Meter's
## noise multiplier (see EncounterMeter.apply_region_context). Falls back to
## "loam" for unknown regions.
static func get_medium(region_id: String) -> String:
	return TERRAIN_MEDIUM_BY_REGION.get(region_id, "loam")


## Enemy level band per danger_tier (design discussion 2026-08-07). Enemies track
## the average level of the player's active party, CLAMPED to this per-zone band,
## so progression is gated by *which zone you enter* (danger_tier) while the
## difficulty tier (DifficultyManager) stays a separate risk/reward dial. Band
## maxima scale with the Lv1000 hero cap: tier 5 reaches the full 1000.
## Values are named constants for retuning.
const ENEMY_BAND_MIN_BY_TIER: Dictionary = {1: 1, 2: 1, 3: 1, 4: 1, 5: 1}
const ENEMY_BAND_MAX_BY_TIER: Dictionary = {1: 100, 2: 250, 3: 500, 4: 750, 5: 1000}

## [min, max] enemy level allowed in a region. Defaults to tier 1's band.
static func get_enemy_level_band(region_id: String) -> Array:
	var tier: int = get_danger_tier(region_id)
	var mn: int = int(ENEMY_BAND_MIN_BY_TIER.get(tier, 1))
	var mx: int = int(ENEMY_BAND_MAX_BY_TIER.get(tier, 100))
	return [mn, mx]


static func is_hidden_dungeon(region_id: String) -> bool:
	return get_region(region_id).get("hidden_dungeon", false)


static func is_calamity_dungeon(region_id: String) -> bool:
	return get_region(region_id).get("calamity_dungeon", false)


static func get_base_hazards(region_id: String) -> Array:
	return get_region(region_id).get("base_hazards", []).duplicate()


## Whether reaching this region requires the glide ability (Section 22 - MOVEMENT ABILITIES,
## gate). Only the Aether Rift is flagged; all other regions default to false.
static func get_glide_required(region_id: String) -> bool:
	return get_region(region_id).get("glide_required", false)


## §16.1 — Freewing Mantle flight restriction. Flight is FORBIDDEN in regions
## flagged `flight_restricted` (the Weekend Feral Siege keeps its tower-defense
## mode grounded). Safe-zone settlements still permit a LOW ceiling (handled by
## get_region -> "safe_zone" + FreewingFlight.get_ceiling), so this flag is the
## stricter, all-or-nothing case. Only the siege zone is flagged; all other
## regions default to false.
static func get_flight_restricted(region_id: String) -> bool:
	return get_region(region_id).get("flight_restricted", false)


static func get_all_region_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in REGIONS.keys():
		ids.append(id)
	return ids


static func get_region_ids_by_kind(kind: int) -> Array[String]:
	var ids: Array[String] = []
	for id in REGIONS.keys():
		if REGIONS[id].get("kind", Kind.WILDS) == kind:
			ids.append(id)
	return ids


static func get_nation_ids() -> Array[String]:
	return get_region_ids_by_kind(Kind.NATION)


static func get_dungeon_ids() -> Array[String]:
	return get_region_ids_by_kind(Kind.DUNGEON)


static func get_hidden_dungeon_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in get_dungeon_ids():
		if is_hidden_dungeon(id):
			ids.append(id)
	return ids


## Reverse lookup: which nation worships this element? "" when none.
static func get_nation_for_element(element: int) -> String:
	for id in get_nation_ids():
		if get_native_element(id) == element:
			return id
	return ""


# -----------------------------------------------------------------------------
# BUFF MATH (Section 3.2)
# -----------------------------------------------------------------------------

## Stat multiplier for `element` while fighting inside `region_id`.
## 1.10 for a nation's native element inside its own borders, 1.0 otherwise.
static func get_stat_multiplier(region_id: String, element: int) -> float:
	if region_id.is_empty() or not has_region(region_id):
		return NEUTRAL_MULTIPLIER
	var buff_element := get_buff_element(region_id)
	if buff_element == NONE_ELEMENT:
		return NEUTRAL_MULTIPLIER
	if buff_element != element:
		return NEUTRAL_MULTIPLIER
	return NEUTRAL_MULTIPLIER + NATION_NATIVE_BUFF


## Apply a flat multiplier to every numeric stat in a stat dictionary.
## Integer stats stay integers (rounded to nearest); floats stay floats;
## non-numeric entries pass through untouched. Returns a new dictionary.
static func apply_stat_multiplier(stats: Dictionary, multiplier: float) -> Dictionary:
	var out: Dictionary = {}
	for key in stats.keys():
		var value = stats[key]
		if value is int:
			out[key] = int(round(value * multiplier))
		elif value is float:
			out[key] = value * multiplier
		else:
			out[key] = value
	return out


## Convenience: buff a stat block for `element` as if fighting in `region_id`.
static func apply_region_buff(region_id: String, element: int, stats: Dictionary) -> Dictionary:
	var mult := get_stat_multiplier(region_id, element)
	if is_equal_approx(mult, NEUTRAL_MULTIPLIER):
		return stats.duplicate()
	return apply_stat_multiplier(stats, mult)


# -----------------------------------------------------------------------------
# VALIDATION (mirrors ElementMatrix.validate_* style, Section 11)
# -----------------------------------------------------------------------------

## Exactly six nations, one per core element, no duplicates, no hidden natives.
static func validate_nations() -> bool:
	var nations := get_nation_ids()
	var core := ElementData.get_all_core()
	if nations.size() != core.size():
		push_warning("RegionData: expected %d nations, found %d" % [core.size(), nations.size()])
		return false
	var seen: Dictionary = {}
	for id in nations:
		var element := get_native_element(id)
		if element == NONE_ELEMENT:
			push_warning("RegionData: nation '%s' has no native element" % id)
			return false
		if ElementData.is_hidden(element):
			push_warning("RegionData: nation '%s' has a hidden native element" % id)
			return false
		if seen.has(element):
			push_warning("RegionData: element %s is native to more than one nation" % ElementData.get_element_name(element))
			return false
		seen[element] = id
	for element in core:
		if not seen.has(element):
			push_warning("RegionData: core element %s has no nation" % ElementData.get_element_name(element))
			return false
	return true


## Every region entry carries the full key set with sane values.
static func validate_regions() -> bool:
	var required := ["display_name", "kind", "native_element", "safe_zone", "danger_tier", "hidden_dungeon", "calamity_dungeon", "base_hazards"]
	for id in REGIONS.keys():
		for key in required:
			if not REGIONS[id].has(key):
				push_warning("RegionData: region '%s' is missing key '%s'" % [id, key])
				return false
		if is_hidden_dungeon(id) and get_kind(id) != Kind.DUNGEON:
			push_warning("RegionData: region '%s' is flagged hidden_dungeon but is not a dungeon" % id)
			return false
		if is_calamity_dungeon(id) and not is_hidden_dungeon(id):
			push_warning("RegionData: calamity dungeon '%s' must also be a hidden dungeon" % id)
			return false
	return true
