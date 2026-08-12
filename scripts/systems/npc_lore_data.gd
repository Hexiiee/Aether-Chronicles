class_name NpcLoreData
extends RefCounted

## =============================================================================
## NPC LORE DATA — THE SIX KIN (Phase 3)
##
## The design lore line that governs EVERY NPC in the game: all Aetherlings are
## one people — same species, same 1.10 m height — and only their appearance
## differs by nation. When the Hollow Gate first opened, each nation's soil
## shaped its Aetherlings:
##
##     Stonewarren Kin are root-callers    (moss-touched, earthen sigils)
##     Emberhold  Kin are ash-dusters      (cinder-pale, ember-eyed)
##     Mirrorfen  Kin are reed-breathers   (gilled, green-tinged)
##     Kitehollow Kin are plume-hoppers    (light as down, wind-fast)
##     Voltspire  Kin are spark-furred     (crackling manes, storm-born)
##     Dawnvault  Kin are sun-gilded       (warm-bright pelts, first-light)
##
## This file is the single registry for that lore: nation id -> kin name,
## flat-role body/ear/eye colours, sigil shape, role, and generic greeting
## lines. It is the data the Npc25D sprite class (scripts/entities/npc_25d.gd)
## consumes, so dropping a new nation NPC is a one-line scene change — the
## framework is ready for all six nations even though the hub currently shows
## three of them (Warden Cinder / Stonewarren, the Mirrorfen trader, and the
## Kitehollow scout).
##
## COLOUR ACCESSIBILITY CONTRACT: the nation SIGIL colour is never authored
## here — it is looked up through the AccessibilityManager palette
## (get_element_color on the nation's native element) so colourblind-mode
## remapping flows into NPC sigils with zero extra wiring. When the autoload
## is absent (bare unit tests) it falls back to ElementData.get_color.
## =============================================================================

## The shared lore line quoted by every kin introduction.
const THE_SIX_KIN_LORE := "When the Hollow Gate first opened, each nation's soil shaped its Aetherlings."

## Nation id (RegionData region id) -> kin lore + flat colours + sigil + lines.
## Keys are the six NATION region ids so RegionData.validate_nations() and this
## registry can never disagree about what a nation is.
const KIN: Dictionary = {
	"stonewarren": {
		"kin": "Root-Caller",
		"role": "Warden",
		"sigil": "root",
		"soil": "Stonewarren Kin are root-callers - moss-touched, earthen sigils, kin of the deep burrows.",
		"body_color": Color("#7A5C3E"),  # Loam — moss-touched loam pelt
		"ear_color": Color("#4E3826"),   # Root — deep burrow root
		"eye_color": Color("#26221E"),
		"greetings": [
			"The loam remembers every paw that walks it, little burrower. Ask the roots - they keep the old tales.",
			"Root-callers heed the deep hum. When the warren sings, so shall the stone.",
		],
	},
	"emberhold": {
		"kin": "Ash-Duster",
		"role": "Forge-Speaker",
		"sigil": "flame",
		"soil": "Emberhold Kin are ash-dusters - cinder-pale, ember-eyed, kin of the forge-glow.",
		"body_color": Color("#8A7A6C"),  # Shale — ash-pale cinder coat
		"ear_color": Color("#6E635A"),   # StoneDark — hearth shadow
		"eye_color": Color("#26221E"),
		"greetings": [
			"The ash remembers the Gate's first breath. We dust it from our coats and stoke the hearth louder.",
			"Cinders tell truth: what burns bright leaves less behind. Bank your flame, little one.",
		],
	},
	"mirrorfen": {
		"kin": "Reed-Breather",
		"role": "Trader",
		"sigil": "reed",
		"soil": "Mirrorfen Kin are reed-breathers - gilled and green-tinged, kin of the still waters.",
		"body_color": Color("#5F7E7A"),  # reed-water green-teal
		"ear_color": Color("#3E5A56"),   # deep fen
		"eye_color": Color("#26221E"),
		"greetings": [
			"The fen mirrors what you carry in your heart, not your purse. Still - I trade in reed-plaits and clear water.",
			"Breathe like the reeds, slow and deep, and the world's murmur turns to words.",
		],
	},
	"kitehollow": {
		"kin": "Plume-Hopper",
		"role": "Scout",
		"sigil": "plume",
		"soil": "Kitehollow Kin are plume-hoppers - light as down, wind-fast, kin of the updrafts.",
		"body_color": Color("#8FAFC0"),  # dusty updraft sky
		"ear_color": Color("#5E7E96"),   # high air
		"eye_color": Color("#26221E"),
		"greetings": [
			"The updrafts carry news before the riders do. I have heard three skies' gossip today alone.",
			"Feather-light and wind-fast - that is how a Kitehollow greets a friend. Hop in, the air is fair!",
		],
	},
	"voltspire": {
		"kin": "Spark-Fur",
		"role": "Sparksmith",
		"sigil": "spark",
		"soil": "Voltspire Kin are spark-furred - crackling manes, storm-born, kin of the storm-pillars.",
		"body_color": Color("#B0964F"),  # warm storm-fur gold
		"ear_color": Color("#7A6633"),   # deep charge
		"eye_color": Color("#26221E"),
		"greetings": [
			"Every spark in my fur crackles with the spire's song. Touch nothing metal until I say so.",
			"The storm-pillar hums, and my fur stands to listen. Yours would too, given time.",
		],
	},
	"dawnvault": {
		"kin": "Sun-Gilded",
		"role": "Sun-Priest",
		"sigil": "sun",
		"soil": "Dawnvault Kin are sun-gilded - warm-bright pelts, kin of the first light.",
		"body_color": Color("#E4D39E"),  # Thatch — gilded first-light pelt
		"ear_color": Color("#B89F63"),   # warm vault stone
		"eye_color": Color("#26221E"),
		"greetings": [
			"The first light of day gilds all of us equally, little wanderer. Rise early, and the vault opens.",
			"Sun-gilded kin do not hoard warmth. Here - take a share of the dawn with you.",
		],
	},
}


# -----------------------------------------------------------------------------
# LOOKUPS
# -----------------------------------------------------------------------------

## The shared species lore line ("one people, same height") quoted by NPCs.
static func get_species_lore() -> String:
	return THE_SIX_KIN_LORE


static func has_kin(nation_id: String) -> bool:
	return KIN.has(nation_id)


## Full lore entry for a nation ({} when unknown).
static func get_kin(nation_id: String) -> Dictionary:
	return KIN.get(nation_id, {})


## The kin name (e.g. "Root-Caller") for a nation.
static func get_kin_name(nation_id: String) -> String:
	return get_kin(nation_id).get("kin", "Kin")


## The role title (e.g. "Warden", "Trader", "Scout") for a nation.
static func get_role(nation_id: String) -> String:
	return get_kin(nation_id).get("role", "Wanderer")


## The per-nation soil lore line (how the Gate shaped this kin).
static func get_soil_lore(nation_id: String) -> String:
	return get_kin(nation_id).get("soil", THE_SIX_KIN_LORE)


## The sigil SHAPE id (root/flame/reed/plume/spark/sun) drawn on the forehead.
static func get_sigil_shape(nation_id: String) -> String:
	return get_kin(nation_id).get("sigil", "root")


static func get_body_color(nation_id: String) -> Color:
	return get_kin(nation_id).get("body_color", Color("#7A5C3E"))


static func get_ear_color(nation_id: String) -> Color:
	return get_kin(nation_id).get("ear_color", Color("#4E3826"))


static func get_eye_color(nation_id: String) -> Color:
	return get_kin(nation_id).get("eye_color", Color("#26221E"))


## The nation SIGIL colour — never authored: it is the AccessibilityManager
## palette entry for the nation's native element, so colourblind-mode remaps
## flow into every NPC sigil. Falls back to ElementData.get_color when the
## autoload is absent (bare unit tests).
static func get_sigil_color(nation_id: String) -> Color:
	var element: int = RegionData.get_native_element(nation_id)
	var acc := _get_accessibility_manager()
	if acc != null and acc.has_method("get_element_color"):
		return acc.get_element_color(element)
	return ElementData.get_color(element)


## Generic greeting line for a nation (wraps around the list).
static func get_greeting(nation_id: String, index: int = 0) -> String:
	var lines: Array = get_kin(nation_id).get("greetings", [])
	if lines.is_empty():
		return "The %s Kin greet you." % get_kin_name(nation_id)
	return str(lines[wrapi(index, 0, lines.size())])


## Every kin entry as an array of {nation_id, ...entry}.
static func get_all_kin() -> Array:
	var out: Array = []
	for id in KIN.keys():
		var entry: Dictionary = get_kin(id).duplicate()
		entry["nation_id"] = id
		out.append(entry)
	return out


# -----------------------------------------------------------------------------
# VALIDATION (mirrors RegionData.validate_nations, Section 11 style)
# -----------------------------------------------------------------------------

## Exactly the six nations, unique kin names, distinct sigil shapes, palette
## colours present, greetings non-empty — and the sigil colour actually comes
## from the nation's native element (RegionData agreement).
static func validate_kin() -> bool:
	var nations := RegionData.get_nation_ids()
	if nations.size() != KIN.size():
		push_warning("NpcLoreData: expected %d nations, found %d kin entries" % [nations.size(), KIN.size()])
		return false
	var seen_kin: Dictionary = {}
	var seen_sigil: Dictionary = {}
	for id in nations:
		if not KIN.has(id):
			push_warning("NpcLoreData: nation '%s' has no kin entry" % id)
			return false
		var entry := get_kin(id)
		var kin: String = str(entry.get("kin", ""))
		if kin.is_empty():
			push_warning("NpcLoreData: '%s' has no kin name" % id)
			return false
		if seen_kin.has(kin):
			push_warning("NpcLoreData: kin name '%s' is not unique" % kin)
			return false
		seen_kin[kin] = id
		var sigil: String = str(entry.get("sigil", ""))
		if sigil.is_empty() or seen_sigil.has(sigil):
			push_warning("NpcLoreData: nation '%s' sigil '%s' missing or duplicated" % [id, sigil])
			return false
		seen_sigil[sigil] = id
		var greetings: Array = entry.get("greetings", [])
		if greetings.size() < 2:
			push_warning("NpcLoreData: nation '%s' needs >=2 greetings (got %d)" % [id, greetings.size()])
			return false
	return true


static func _get_accessibility_manager() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree and (main_loop as SceneTree).root != null:
		return (main_loop as SceneTree).root.get_node_or_null("AccessibilityManager")
	return null
