extends RefCounted
class_name GearPassiveData

# =============================================================================
# SECTION 27.3 — GEAR STAT SEED + PASSIVE TABLE
#
# Single source of truth for the per-tier gear power curve and the passive
# attached to each tier. Mirrors the SkillData passive shape (id / display_name
# / description / coefficient / tags) so the same combat passive resolver that
# consumes SkillData PASSIVE entries can later consume these.
#
# Stat seeding: every item of a tier carries exactly TIER_STAT_SEED[tier].
# Because ForgeManager.upgrade_item() now writes the NEXT tier's seed (not the
# max of two inputs), this table IS the delivered power at each tier.
# =============================================================================

# --- Per-tier base stat seed (absolute ints; one gear slot) ---
const TIER_STAT_SEED: Dictionary = {
	"F":    {"atk": 1,  "def": 1,  "hp": 8},
	"E":    {"atk": 2,  "def": 1,  "hp": 12},
	"D":    {"atk": 3,  "def": 2,  "hp": 19},
	"C":    {"atk": 4,  "def": 3,  "hp": 30},
	"B":    {"atk": 7,  "def": 5,  "hp": 47},
	"A":    {"atk": 11, "def": 8,  "hp": 74},
	"S":    {"atk": 17, "def": 13, "hp": 116},
	"SS":   {"atk": 26, "def": 20, "hp": 182},
	"SSS+": {"atk": 40, "def": 31, "hp": 286},
}

# --- Per-tier passive id ---
const TIER_PASSIVE_ID: Dictionary = {
	"F":    "gear_pass_f",
	"E":    "gear_pass_e",
	"D":    "gear_pass_d",
	"C":    "gear_pass_c",
	"B":    "gear_pass_b",
	"A":    "gear_pass_a",
	"S":    "gear_pass_s",
	"SS":   "gear_pass_ss",
	"SSS+": "gear_pass_sssplus",
}

# --- Passive definitions (SkillData-style). coefficient carries the primary
# magnitude; magnitude2 carries a secondary magnitude where the effect needs
# two numbers (e.g. Mythic Aegis shield + damage reduction). ---
const PASSIVES: Dictionary = {
	"gear_pass_f": {
		"display_name": "Scrap Resilience",
		"description": "+3% DEF.",
		"coefficient": 0.03, "magnitude2": 0.0,
		"tags": ["def", "passive"],
	},
	"gear_pass_e": {
		"display_name": "Worn Edge",
		"description": "+4% ATK.",
		"coefficient": 0.04, "magnitude2": 0.0,
		"tags": ["atk", "passive"],
	},
	"gear_pass_d": {
		"display_name": "Sturdy Frame",
		"description": "+5% max HP.",
		"coefficient": 0.05, "magnitude2": 0.0,
		"tags": ["hp", "passive"],
	},
	"gear_pass_c": {
		"display_name": "Fine Tempo",
		"description": "+6% SPD.",
		"coefficient": 0.06, "magnitude2": 0.0,
		"tags": ["spd", "passive"],
	},
	"gear_pass_b": {
		"display_name": "Superior Ward",
		"description": "-6% damage taken.",
		"coefficient": 0.06, "magnitude2": 0.0,
		"tags": ["damage_reduction", "passive"],
	},
	"gear_pass_a": {
		"display_name": "Rare Surge",
		"description": "+8% CRIT damage.",
		"coefficient": 0.08, "magnitude2": 0.0,
		"tags": ["crit_damage", "passive"],
	},
	"gear_pass_s": {
		"display_name": "Epic Momentum",
		"description": "+10% slot-0 skill coefficient.",
		"coefficient": 0.10, "magnitude2": 0.0,
		"tags": ["skill_coefficient", "passive"],
	},
	"gear_pass_ss": {
		"display_name": "Mythic Aegis",
		"description": "Start battle with a shield = 12% max HP and take 8% less damage.",
		"coefficient": 0.12, "magnitude2": 0.08,
		"tags": ["shield", "damage_reduction", "passive"],
	},
	"gear_pass_sssplus": {
		"display_name": "Aetherial Dominion",
		"description": "+15% ALL stats and amplify one elemental reaction (x1.25).",
		"coefficient": 0.15, "magnitude2": 0.25,
		"tags": ["all_stats", "reaction_amp", "passive"],
	}
}

# --- Tier -> appearance ladder (reused from the lantern's rarity ladder) ------
# Drives the GREY-BOX gear visual: a floating tier-tinted primitive on the
# protagonist. Colours mirror ReliquaryLanternSkinData.TIER_INFO so gear reads on
# the same F->SSS+ rarity scale as the lantern. Gear has 9 tiers (no separate
# SSS vs SSS+), so SSS+ maps to the lantern's prismatic top.
const TIER_COLOR: Dictionary = {
	"F":    "#808080",  # Scrap — Gray
	"E":    "#4A7C59",  # Common — Dull Green
	"D":    "#2ECC71",  # Sturdy — Green
	"C":    "#3498DB",  # Fine — Blue
	"B":    "#1F4E79",  # Superior — Deep Blue
	"A":    "#9B59B6",  # Rare — Purple
	"S":    "#E91E63",  # Epic — Magenta
	"SS":   "#F1C40F",  # Mythic — Gold
	"SSS+": "#FF6EFF",  # Aetherial — Prismatic
}
# Emission ramp so higher tiers actually glow (grey-box stand-in for real art).
const TIER_EMISSION: Dictionary = {
	"F":    0.0,  "E": 0.0,  "D": 0.0,
	"C":    0.15, "B": 0.35, "A": 0.6,
	"S":    1.0,  "SS": 1.6,  "SSS+": 2.4,
}

## Tier appearance colour (Color), or white if unknown.
static func tier_color(tier: String) -> Color:
	return Color.from_string(TIER_COLOR.get(tier, "#FFFFFF"), Color.WHITE)

## Tier emission energy (float), or 0.0 if unknown.
static func tier_emission(tier: String) -> float:
	return float(TIER_EMISSION.get(tier, 0.0))

## Stat seed dict for a tier, or empty if unknown.
static func stat_seed(tier: String) -> Dictionary:
	return TIER_STAT_SEED.get(tier, {})

## Passive id for a tier, or "" if unknown.
static func passive_id_for(tier: String) -> String:
	return TIER_PASSIVE_ID.get(tier, "")

## Full passive definition dict for an id, or empty if unknown.
static func get_passive(id: String) -> Dictionary:
	return PASSIVES.get(id, {})
