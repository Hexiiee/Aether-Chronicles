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
