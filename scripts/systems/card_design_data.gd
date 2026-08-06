class_name CardDesignData
extends RefCounted

## Card visual design system for Aetherial Chronicles hero cards.
##
## Centralises all element-specific aesthetic data: accent colours, frame
## material descriptions, VFX preset names, and dual-aspect pairing definitions.
## Consumed by HeroCardView to drive frame tinting, particle spawning, shader
## parameter injection, and animation behaviour.
##
## DESIGN PRINCIPLE: This class is pure data — no scene tree references, no
## side effects, no combat/balance dependency. It can be safely imported by
## any UI, editor tool, or test without pulling in autoloads.

# =============================================================================
# Frame Tier Constants
# =============================================================================

## Standard core-element frame.
const TIER_STANDARD: int = 1
## Rare — earned through ascension (3★+).
const TIER_RARE: int = 2
## Holographic — reserved for hidden elements (Umbra, Glacies, Sona, Aether).
const TIER_HOLOGRAPHIC: int = 3
## Mythic — reserved for dual-aspect unison heroes.
const TIER_MYTHIC: int = 4

# =============================================================================
# Element Accent Colours (secondary accent per design spec §1.2)
# =============================================================================

## Secondary accent hex used for particle trails, frame glow, and shader tinting.
## The primary colour lives in ElementData.COLORS; this provides the complementary
## highlight so cards feel richer than a single flat hue.
static var ACCENT_COLORS := {
	ElementData.Element.PYRE:    Color("#FFD700"),
	ElementData.Element.AQUA:    Color("#00FFFF"),
	ElementData.Element.TERRA:   Color("#D2691E"),
	ElementData.Element.VENTUS:  Color("#FFFFFF"),
	ElementData.Element.FULMEN:  Color("#FFF8DC"),
	ElementData.Element.LUX:     Color("#FFA500"),
	ElementData.Element.UMBRA:   Color("#9370DB"),
	ElementData.Element.GLACIES: Color("#B0E0E6"),
	ElementData.Element.SONA:    Color("#FF69B4"),
	ElementData.Element.AETHER:  Color("#EE82EE"),
}

# =============================================================================
# Element Visual Theme Descriptors
# =============================================================================

## Human-readable frame material label used for tooltips / accessibility text.
static var FRAME_MATERIALS := {
	ElementData.Element.PYRE:    "Volcanic Obsidian",
	ElementData.Element.AQUA:    "Lapis Lazuli & Sea Glass",
	ElementData.Element.TERRA:   "Carved Granite & Bronze",
	ElementData.Element.VENTUS:  "Silver & Ivory Feather",
	ElementData.Element.FULMEN:  "Brushed Brass & Insulator",
	ElementData.Element.LUX:     "Celestial Gold Wirework",
	ElementData.Element.UMBRA:   "Shadow-Matter Void Stone",
	ElementData.Element.GLACIES: "Translucent Ice Crystal",
	ElementData.Element.SONA:    "Neon Resonator Chrome",
	ElementData.Element.AETHER:  "Cosmic Galaxy Stone",
}

## Default VFX preset names — used when HeroData.custom_vfx_preset is empty.
static var DEFAULT_VFX_PRESETS := {
	ElementData.Element.PYRE:    "ember_drift",
	ElementData.Element.AQUA:    "caustic_ripple",
	ElementData.Element.TERRA:   "rock_debris",
	ElementData.Element.VENTUS:  "wind_ribbon",
	ElementData.Element.FULMEN:  "electric_arc",
	ElementData.Element.LUX:     "solar_flare",
	ElementData.Element.UMBRA:   "shadow_fog",
	ElementData.Element.GLACIES: "frost_crystallize",
	ElementData.Element.SONA:    "soundwave_pulse",
	ElementData.Element.AETHER:  "gravity_vortex",
}

# =============================================================================
# Dual-Aspect Pairing Registry (§2.4 of game design, §1.2 of card spec)
# =============================================================================

## Maps a dual-aspect ID to its component elements and display metadata.
## Used by Tier 4 Mythic card rendering to pick dual gradient colours and
## the unison emblem texture.
static var DUAL_ASPECTS := {
	"infernal": {
		"display_name": "Infernal",
		"elements": [ElementData.Element.PYRE, ElementData.Element.UMBRA],
		"primary_color": Color("#FF4500"),
		"secondary_color": Color("#4B0082"),
		"bonus": "+25% All Stats",
	},
	"frosttide": {
		"display_name": "Frosttide",
		"elements": [ElementData.Element.AQUA, ElementData.Element.GLACIES],
		"primary_color": Color("#1E90FF"),
		"secondary_color": Color("#E0FFFF"),
		"bonus": "+25% All Stats",
	},
	"terraharmonic": {
		"display_name": "Terraharmonic",
		"elements": [ElementData.Element.TERRA, ElementData.Element.SONA],
		"primary_color": Color("#8B4513"),
		"secondary_color": Color("#DA70D6"),
		"bonus": "+25% All Stats",
	},
	"voidwind": {
		"display_name": "Voidwind",
		"elements": [ElementData.Element.VENTUS, ElementData.Element.AETHER],
		"primary_color": Color("#87CEEB"),
		"secondary_color": Color("#9400D3"),
		"bonus": "+25% All Stats",
	},
	"radiance": {
		"display_name": "Radiance",
		"elements": [ElementData.Element.FULMEN, ElementData.Element.LUX],
		"primary_color": Color("#FFD700"),
		"secondary_color": Color("#FFFACD"),
		"bonus": "+15% All Stats",
	},
}


# =============================================================================
# Lookup Helpers
# =============================================================================

## Returns the accent colour for an element, or Color.WHITE if unknown.
static func get_accent_color(element: ElementData.Element) -> Color:
	return ACCENT_COLORS.get(element, Color.WHITE)


## Returns the primary + accent colour pair for an element as [primary, accent].
static func get_color_pair(element: ElementData.Element) -> Array[Color]:
	var primary := ElementData.get_color(element)
	var accent := get_accent_color(element)
	return [primary, accent]


## Returns the default VFX preset string for an element.
static func get_vfx_preset_for_element(element: ElementData.Element) -> String:
	return DEFAULT_VFX_PRESETS.get(element, "")


## Returns the VFX preset string for a hero. Uses the hero's custom preset if
## set, otherwise falls back to the element default.
static func get_vfx_preset(hero: HeroData) -> String:
	if hero.custom_vfx_preset != "":
		return hero.custom_vfx_preset
	return get_vfx_preset_for_element(hero.primary_element)


## Returns the dual-aspect unison pairing key ("infernal", "frosttide", etc.)
## if the given primary + secondary elements match a known dual-aspect pair.
static func get_unison_pair_key(p_elem: ElementData.Element, s_elem: int) -> String:
	if s_elem == -1 or s_elem == int(p_elem):
		return ""
	var sec_elem := s_elem as ElementData.Element
	for key in DUAL_ASPECTS.keys():
		var elems: Array = DUAL_ASPECTS[key]["elements"]
		if (elems[0] == p_elem and elems[1] == sec_elem) or (elems[0] == sec_elem and elems[1] == p_elem):
			return key
	return ""


## Returns the dual-aspect data dictionary for an aspect ID, or null if invalid.
static func get_dual_aspect(aspect_id: String) -> Variant:
	return DUAL_ASPECTS.get(aspect_id, null)


## Returns true if the given element should default to Tier 3 (Holographic)
## frames — i.e. it is a hidden element.
static func is_holographic_element(element: ElementData.Element) -> bool:
	return ElementData.is_hidden(element)


## Determines the recommended frame tier for a hero based on element + aspect.
## This is the DEFAULT; HeroData.card_frame_tier can override it.
static func get_recommended_tier(hero: HeroData) -> int:
	if hero.unison_aspect_id != "" and DUAL_ASPECTS.has(hero.unison_aspect_id):
		return TIER_MYTHIC
	if is_holographic_element(hero.primary_element):
		return TIER_HOLOGRAPHIC
	return TIER_STANDARD


## Returns the frame material label for accessibility/tooltip use.
static func get_frame_material(element: ElementData.Element) -> String:
	return FRAME_MATERIALS.get(element, "Unknown Material")

