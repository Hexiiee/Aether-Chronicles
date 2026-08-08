extends Resource
class_name GearItem

# =============================================================================
# SECTION 27.3 — STAT-BEARING GEAR ITEM
#
# Distinct from the zero-stat cosmetic LANTERN skins that reuse the same F->SSS+
# tier names (Section 18). These carry combat stats and are merged upward via
# Forge Dust in ForgeManager. Kept on a SEPARATE data class per the MASTER_PROMPT
# rule: "do not conflate the two item types in code."
#
# Substat rerolling is OUT OF SCOPE for this pass (per the prompt): a merged
# item does NOT carry over substats automatically.
# =============================================================================

# Ordered tier ladder (index == tier rank). F=0 ... SSS+=7.
const TIER_ORDER: Array[String] = ["F", "E", "D", "C", "B", "A", "S", "SS", "SSS+"]

const TIER_F := "F"
const TIER_E := "E"
const TIER_D := "D"
const TIER_C := "C"
const TIER_B := "B"
const TIER_A := "A"
const TIER_S := "S"
const TIER_SS := "SS"
const TIER_SSS_PLUS := "SSS+"

@export var item_id: String = ""
@export var display_name: String = ""
@export var tier: String = TIER_F
@export var base_atk: int = 0
@export var base_def: int = 0
@export var base_hp: int = 0
# Substats are captured but NOT carried over on merge (out of scope).
@export var substats: Dictionary = {}
# Passive id (see GearPassiveData). "" = no passive. Mirrors SkillData.id so the
# same combat passive resolver that consumes SkillData PASSIVE entries can later
# consume this.
@export var passive_id: String = ""

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")

## Build a fully-seeded gear item for `tier`: stats from GearPassiveData.TIER_STAT_SEED
## and passive_id from GearPassiveData.TIER_PASSIVE_ID. Unknown tier -> empty item.
static func from_tier(tier: String, item_id: String = "") -> GearItem:
	var g := GearItem.new()
	g.tier = tier
	g.item_id = item_id
	var seed: Dictionary = GearPassiveDataClass.stat_seed(tier)
	g.base_atk = int(seed.get("atk", 0))
	g.base_def = int(seed.get("def", 0))
	g.base_hp = int(seed.get("hp", 0))
	g.passive_id = GearPassiveDataClass.passive_id_for(tier)
	return g


## Rank of a tier name in the ladder, or -1 if unknown.
static func tier_rank(tier_name: String) -> int:
	return TIER_ORDER.find(tier_name)


## The next tier up, or "" if already at the top (SSS+).
static func next_tier(tier_name: String) -> String:
	var idx: int = TIER_ORDER.find(tier_name)
	if idx < 0 or idx >= TIER_ORDER.size() - 1:
		return ""
	return TIER_ORDER[idx + 1]


## True if `tier_name` is a valid, mergeable (not top) tier.
static func is_mergeable_tier(tier_name: String) -> bool:
	return next_tier(tier_name) != ""
