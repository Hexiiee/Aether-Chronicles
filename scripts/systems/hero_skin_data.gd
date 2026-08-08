extends Resource
class_name HeroSkinData

## =============================================================================
## HERO CARD SKIN DATA  (zero-stat cosmetic resource)
## Design: All 150 hero cards can have multiple skins per tier.
## Skins grant ZERO combat stats — hero base_hp, base_atk, base_def, base_spd,
## base_eva, base_crt, base_lck are never read or modified by this resource.
## =============================================================================

enum Tier {
	COMMON,     ## White — cheapest, earnable quickly
	RARE,       ## Blue
	EPIC,       ## Purple
	LEGENDARY,  ## Gold
	AETHERIAL   ## Prismatic — rarest, achievement-gated or top IAP tier
}

## Tier display names and suggested USD prices (real-money purchase).
## Prices are suggestions only — actual billing is handled by the platform SDK.
const TIER_DISPLAY: Dictionary = {
	Tier.COMMON:    {"label": "Common",    "color": "#FFFFFF", "price_usd": 0.99},
	Tier.RARE:      {"label": "Rare",      "color": "#4A90E2", "price_usd": 1.99},
	Tier.EPIC:      {"label": "Epic",      "color": "#9B59B6", "price_usd": 4.99},
	Tier.LEGENDARY: {"label": "Legendary", "color": "#F1C40F", "price_usd": 9.99},
	Tier.AETHERIAL: {"label": "Aetherial", "color": "#FF6EFF", "price_usd": 19.99},
}

## Unique ID, e.g. "pyreknight_ember_awakened"
@export var skin_id: String = ""
## The hero this skin belongs to (matches HeroData.id)
@export var hero_id: String = ""
## Human-readable skin name shown in Wardrobe Journal
@export var skin_name: String = ""
## Visual tier — determines price and rarity badge color
@export var tier: Tier = Tier.COMMON
## Path to alternate card-art texture for this skin
@export var card_art_texture: Texture2D
## Path to alternate 2.5D portrait for this skin
@export var portrait_texture: Texture2D
## Short lore blurb shown in the Wardrobe Journal codex card
@export_multiline var lore_snippet: String = ""
## How this skin can be earned (for the Journal discovery-source badge)
@export var acquisition_source: String = ""
## Whether this skin can appear in the weekly shop rotation
@export var shop_eligible: bool = true
## Whether this skin is gated behind a monthly login reward (cannot be bought directly)
@export var login_reward_exclusive: bool = false

## Returns the USD price for this skin's tier.
func get_price_usd() -> float:
	var info: Dictionary = TIER_DISPLAY.get(tier, {})
	return float(info.get("price_usd", 0.99))

## Returns the display label string for this skin's tier.
func get_tier_label() -> String:
	var info: Dictionary = TIER_DISPLAY.get(tier, {})
	return info.get("label", "Common")

## Returns the hex color string for this tier's badge.
func get_tier_color() -> String:
	var info: Dictionary = TIER_DISPLAY.get(tier, {})
	return info.get("color", "#FFFFFF")

## ZERO-STAT GUARANTEE — always returns an empty dictionary.
## No combat numbers live here; HeroData.get_total_stats() is the only stat source.
func get_combat_stats() -> Dictionary:
	return {}


## Dynamic Tier Bordering System
## Creates a customized StyleBoxFlat border reflecting this skin's rarity tier,
## equipped state, and locked state.
## Tiers:
##   Common (0):    2px border, #A0AAB2 (Silver Slate), 8px corner, 3px shadow
##   Rare (1):      3px border, #4A90E2 (Electric Blue), 10px corner, 6px glow
##   Epic (2):      4px border, #9B59B6 (Royal Amethyst), 12px corner, 9px glow
##   Legendary (3): 5px border, #F1C40F (Celestial Gold), 14px corner, 12px gold glow
##   Aetherial (4): 6px border, #FF6EFF (Prismatic Magenta), 16px corner, 16px radiant aura
func create_tier_border_stylebox(is_equipped: bool = false, is_locked: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var base_color := Color(get_tier_color())

	var border_width := 2
	var corner_radius := 8
	var shadow_size := 3
	var shadow_col := Color(0, 0, 0, 0.3)
	var bg_col := Color(0.12, 0.14, 0.16, 0.88)

	match tier:
		Tier.COMMON:
			border_width = 2
			corner_radius = 8
			shadow_size = 3
			shadow_col = Color(0, 0, 0, 0.35)
			bg_col = Color(0.12, 0.14, 0.16, 0.88)
			base_color = Color("#A0AAB2")
		Tier.RARE:
			border_width = 3
			corner_radius = 10
			shadow_size = 6
			shadow_col = Color(0.29, 0.56, 0.89, 0.45)
			bg_col = Color(0.08, 0.14, 0.22, 0.90)
		Tier.EPIC:
			border_width = 4
			corner_radius = 12
			shadow_size = 9
			shadow_col = Color(0.61, 0.35, 0.71, 0.60)
			bg_col = Color(0.14, 0.08, 0.20, 0.92)
		Tier.LEGENDARY:
			border_width = 5
			corner_radius = 14
			shadow_size = 12
			shadow_col = Color(0.95, 0.77, 0.06, 0.75)
			bg_col = Color(0.20, 0.16, 0.05, 0.94)
		Tier.AETHERIAL:
			border_width = 6
			corner_radius = 16
			shadow_size = 16
			shadow_col = Color(1.0, 0.43, 1.0, 0.85)
			bg_col = Color(0.22, 0.05, 0.22, 0.96)

	if is_equipped:
		border_width += 1
		base_color = base_color.lightened(0.25)
		shadow_size += 4
		shadow_col = shadow_col.blend(Color(0.2, 1.0, 0.4, 0.7))
	elif is_locked:
		base_color = base_color.darkened(0.4)
		base_color.a = 0.55
		bg_col = bg_col.darkened(0.3)
		bg_col.a = 0.65
		shadow_size = 2
		shadow_col = Color(0, 0, 0, 0.2)

	sb.border_color = base_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(corner_radius)
	sb.bg_color = bg_col
	sb.shadow_color = shadow_col
	sb.shadow_size = shadow_size

	return sb

