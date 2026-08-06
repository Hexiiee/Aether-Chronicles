extends Resource
class_name ReliquaryLanternSkinData

## =============================================================================
## RELIQUARY LANTERN SKIN DATA
## Cosmetic resource for the Reliquary Lantern hero card holder.
## Uses the F → SSS+ Rarity Ladder (Section 18).
## ZERO-STAT GUARANTEE: Grants 0 combat stats to heroes or player.
## =============================================================================

enum Tier {
	F,        ## Scrap — Gray
	E,        ## Common — Dull Green
	D,        ## Sturdy — Green
	C,        ## Fine — Blue
	B,        ## Superior — Deep Blue
	A,        ## Rare — Purple
	S,        ## Epic — Magenta
	SS,       ## Mythic — Gold
	SSS,      ## Legendary — Bright Amber
	SSS_PLUS  ## Aetherial — Prismatic / Animated
}

const TIER_INFO: Dictionary = {
	Tier.F:        {"label": "Scrap (F)",        "color": "#808080", "price_usd": 0.00},
	Tier.E:        {"label": "Common (E)",       "color": "#4A7C59", "price_usd": 0.49},
	Tier.D:        {"label": "Sturdy (D)",       "color": "#2ECC71", "price_usd": 0.99},
	Tier.C:        {"label": "Fine (C)",         "color": "#3498DB", "price_usd": 1.99},
	Tier.B:        {"label": "Superior (B)",     "color": "#1F4E79", "price_usd": 2.99},
	Tier.A:        {"label": "Rare (A)",         "color": "#9B59B6", "price_usd": 4.99},
	Tier.S:        {"label": "Epic (S)",         "color": "#E91E63", "price_usd": 7.99},
	Tier.SS:       {"label": "Mythic (SS)",      "color": "#F1C40F", "price_usd": 12.99},
	Tier.SSS:      {"label": "Legendary (SSS)",  "color": "#FF9900", "price_usd": 19.99},
	Tier.SSS_PLUS: {"label": "Aetherial (SSS+)", "color": "#FF6EFF", "price_usd": 29.99},
}

@export var skin_id: String = ""
@export var skin_name: String = ""
@export var tier: Tier = Tier.D
@export var frame_color: Color = Color(0.7, 0.55, 0.3)
@export var glass_tint: Color = Color(0.8, 0.95, 1.0, 0.6)
@export var flame_color: Color = Color(0.4, 0.8, 1.0)
@export var flame_energy: float = 1.8
@export var orbit_speed: float = 1.0
@export var particle_color: Color = Color(0.5, 0.85, 1.0, 0.8)
@export_multiline var lore_snippet: String = ""
@export var acquisition_source: String = "Starter Item"

func get_tier_label() -> String:
	var info: Dictionary = TIER_INFO.get(tier, {})
	return info.get("label", "Sturdy (D)")

func get_tier_color() -> String:
	var info: Dictionary = TIER_INFO.get(tier, {})
	return info.get("color", "#2ECC71")

## ZERO-STAT GUARANTEE — Always returns empty dict. No combat stats.
func get_combat_stats() -> Dictionary:
	return {}
