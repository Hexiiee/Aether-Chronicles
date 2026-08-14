extends Resource
class_name ElementData

enum Element {
	PYRE,
	AQUA,
	TERRA,
	VENTUS,
	FULMEN,
	LUX,
	UMBRA,
	GLACIES,
	SONA,
	AETHER
}

static var NAMES := {
	Element.PYRE: "Pyre",
	Element.AQUA: "Aqua",
	Element.TERRA: "Terra",
	Element.VENTUS: "Ventus",
	Element.FULMEN: "Fulmen",
	Element.LUX: "Lux",
	Element.UMBRA: "Umbra",
	Element.GLACIES: "Glacies",
	Element.SONA: "Sona",
	Element.AETHER: "Aether"
}

static var COLORS := {
	Element.PYRE: Color("#FF4500"),
	Element.AQUA: Color("#1E90FF"),
	Element.TERRA: Color("#8B4513"),
	Element.VENTUS: Color("#87CEEB"),
	Element.FULMEN: Color("#FFD700"),
	Element.LUX: Color("#FFFACD"),
	Element.UMBRA: Color("#4B0082"),
	Element.GLACIES: Color("#E0FFFF"),
	Element.SONA: Color("#DA70D6"),
	Element.AETHER: Color("#9400D3")
}

# Real element badge art, produced from generated source via
# tools/process_element_icons.gd (black bg stripped -> transparent, padded for
# the circular element-grid masks, normalized to 1024x1024 RGBA).
static var ICONS := {
	Element.PYRE: "res://assets/elements/icons/pyre.png",
	Element.AQUA: "res://assets/elements/icons/aqua.png",
	Element.TERRA: "res://assets/elements/icons/terra.png",
	Element.VENTUS: "res://assets/elements/icons/ventus.png",
	Element.FULMEN: "res://assets/elements/icons/fulmen.png",
	Element.LUX: "res://assets/elements/icons/lux.png",
	Element.UMBRA: "res://assets/elements/icons/umbra.png",
	Element.GLACIES: "res://assets/elements/icons/glacies.png",
	Element.SONA: "res://assets/elements/icons/sona.png",
	Element.AETHER: "res://assets/elements/icons/aether.png"
}

# Promoted from the candidate rebalance table (test_candidate_rebalance_sweep.gd)
# after it measured a narrower overall spread (gap 16.53 pt vs the prior
# 27.08 pt) across a full 10x10 1v1 sweep. Shipped via Phase B step 1.
static var BASE_STATS := {
	# Rebalanced 2026-08-07: compressed the live-stat spread to ~2 pts so every
	# row shares the same 552-pt live-stat subtotal (EVA held at 88). This closes
	# the live best-worst win-rate gap from 10.86 pt -> 3.86 pt (verified,
	# hp_scale=5.0, 400 battles/pair, seed 20260806). Pyre keeps the highest CRT
	# and Terra the highest DEF for thematic identity. Matrix/formula/resonance
	# and the 640-pt budget are unchanged.
	Element.PYRE: { HP = 92, ATK = 94, DEF = 90, SPD = 97, EVA = 88, CRT = 99, LCK = 80 },
	Element.AQUA: { HP = 94, ATK = 93, DEF = 90, SPD = 97, EVA = 88, CRT = 98, LCK = 80 },
	Element.TERRA: { HP = 93, ATK = 94, DEF = 91, SPD = 96, EVA = 88, CRT = 98, LCK = 80 },
	Element.VENTUS: { HP = 93, ATK = 94, DEF = 89, SPD = 98, EVA = 88, CRT = 98, LCK = 80 },
	Element.FULMEN: { HP = 93, ATK = 95, DEF = 90, SPD = 97, EVA = 88, CRT = 98, LCK = 79 },
	Element.LUX: { HP = 93, ATK = 94, DEF = 90, SPD = 97, EVA = 88, CRT = 97, LCK = 81 },
	Element.UMBRA: { HP = 92, ATK = 95, DEF = 90, SPD = 97, EVA = 88, CRT = 98, LCK = 80 },
	Element.GLACIES: { HP = 94, ATK = 94, DEF = 90, SPD = 96, EVA = 88, CRT = 98, LCK = 80 },
	Element.SONA: { HP = 93, ATK = 93, DEF = 90, SPD = 97, EVA = 88, CRT = 98, LCK = 81 },
	Element.AETHER: { HP = 93, ATK = 94, DEF = 90, SPD = 98, EVA = 88, CRT = 98, LCK = 79 }
}

static var UNLOCK_CONDITIONS := {
	Element.UMBRA: "Complete the Whispering Catacombs",
	Element.GLACIES: "Capture an Umbra hero and visit the Frozen Summit",
	Element.SONA: "Win 10 battles with 3+ different elements in your team",
	Element.AETHER: "Defeat the Philippines Typhoon Dungeon on any difficulty"
}

static func get_element_name(element: Element) -> String:
	return NAMES.get(element, "Unknown")

static func get_color(element: Element) -> Color:
	return COLORS.get(element, Color.WHITE)

static func get_icon_path(element: Element) -> String:
	return ICONS.get(element, "")

# Element key-art banners (1920x1080-ish, 16:9), shown full-screen behind the
# discovery-reveal popup. Produced as <element>_banner.jpeg under
# assets/elements/banners/. Stored as JPEG (Godot loads it natively); the
# discovery scene letterboxes it via KEEP_ASPECT_CENTERED so nothing is cropped.
static var BANNERS := {
	Element.PYRE: "res://assets/elements/banners/pyre_banner.jpeg",
	Element.AQUA: "res://assets/elements/banners/aqua_banner.jpeg",
	Element.TERRA: "res://assets/elements/banners/terra_banner.jpeg",
	Element.VENTUS: "res://assets/elements/banners/ventus_banner.jpeg",
	Element.FULMEN: "res://assets/elements/banners/fulmen_banner.jpeg",
	Element.LUX: "res://assets/elements/banners/lux_banner.jpeg",
	Element.UMBRA: "res://assets/elements/banners/umbra_banner.jpeg",
	Element.GLACIES: "res://assets/elements/banners/glacies_banner.jpeg",
	Element.SONA: "res://assets/elements/banners/sona_banner.jpeg",
	Element.AETHER: "res://assets/elements/banners/aether_banner.jpeg"
}

static func get_banner_path(element: Element) -> String:
	return BANNERS.get(element, "")

static func get_base_stats(element: Element) -> Dictionary:
	return BASE_STATS.get(element, {})

static func is_hidden(element: Element) -> bool:
	return element >= Element.UMBRA

static func is_unlocked(element: Element, player_flags: Dictionary) -> bool:
	if not is_hidden(element):
		return true
	match element:
		Element.UMBRA:
			return player_flags.get("unlocked_umbra", false)
		Element.GLACIES:
			return player_flags.get("unlocked_glacies", false)
		Element.SONA:
			return player_flags.get("unlocked_sona", false)
		Element.AETHER:
			return player_flags.get("unlocked_aether", false)
	return false

static func get_all_core() -> Array[Element]:
	return [Element.PYRE, Element.AQUA, Element.TERRA, Element.VENTUS, Element.FULMEN, Element.LUX]

static func get_all_hidden() -> Array[Element]:
	return [Element.UMBRA, Element.GLACIES, Element.SONA, Element.AETHER]

static func get_all() -> Array[Element]:
	return [Element.PYRE, Element.AQUA, Element.TERRA, Element.VENTUS, Element.FULMEN, Element.LUX, Element.UMBRA, Element.GLACIES, Element.SONA, Element.AETHER]
