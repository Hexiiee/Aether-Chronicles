extends Resource
class_name HeroData

## Sentinel value meaning "no secondary element assigned yet"
const NONE_ELEMENT: int = -1

# =============================================================================
# HP POOL SCALE (one-shot fix, 2026-08-06) — see GAME_DESIGN_SUMMARY §8.4a
#
# The 640-point stat budget is an ALLOCATION device: it guarantees every
# element spends the same total, and its job is to fix the *relative* spread
# between elements. It is not a statement about the units combat maths should
# use. HP is the one stat whose combat role differs in kind from the rest —
# ATK/DEF/SPD/CRT are per-hit RATES, HP is a POOL consumed across many hits.
# Budgeting them on one scale made HP (71-117) the same magnitude as ATK
# (78-106), while a hit multiplies ATK by a skill coefficient (authored range
# 0.20-2.20, median 1.40) and the element matrix (up to 1.25x). A median hit
# therefore landed at ~1.2x the target's ENTIRE health bar: measured 65.4%
# of all landed hits were one-shot kills, and a 1v1 lasted 1.6 actions.
#
# This constant converts HP budget points into an HP pool. It is deliberately
# a UNIFORM multiplier: it changes no element's share of the 640 points, no
# element's HP relative to any other, and not one term of the §8.4 damage
# formula. Every §11 static check (matrix symmetry, 2/2 strengths, 640-point
# budget, synergy cap) reads ElementData.BASE_STATS and is untouched.
#
# Value chosen from a full 10x10 sweep against the REAL authored coefficient
# pool (the 150 shipped heroes' slot-0 skills):
#     x1 (old)  65.4% one-shot,  1.6 actions/1v1,  win-rate gap 42.7pts
#     x4         0.1% one-shot,  6.6 actions/1v1,  gap 29.4pts
#     x5         0.0% one-shot,  8.2 actions/1v1,  gap 28.5pts   <-- chosen
#     x6         0.0% one-shot,  9.8 actions/1v1,  gap 30.5pts
#     x8         0.0% one-shot, 12.9 actions/1v1,  gap 35.1pts, 4.3% DRAWS
# x5 is the first scale with zero one-shots, and keeps 3v3 at ~26 actions —
# roughly half the 50-action draw cap, so there is real headroom before the
# cap starts forcing draws (which begin at x8).
# =============================================================================
const HP_POOL_SCALE: float = 5.0

@export var id: String
@export var display_name: String
@export var primary_element: ElementData.Element
## Stored as int so -1 can be used as a "no element" sentinel (NONE_ELEMENT)
@export var secondary_element: int = NONE_ELEMENT
@export var base_hp: int = 100
@export var base_atk: int = 50
@export var base_def: int = 30
@export var base_spd: int = 50
@export var base_eva: int = 50
@export var base_crt: int = 50
@export var base_lck: int = 50
@export var skills: Array[SkillData] = []
@export var hidden_unlock_flag: String = ""
@export var portrait_texture: Texture2D
@export var card_art_texture: Texture2D

## Card visual design metadata (§ hero card design spec, 2026-08-06).
## card_frame_tier: 1 = Standard, 2 = Rare, 3 = Holographic (hidden elements),
##                  4 = Mythic (unison dual-aspect heroes).
## custom_vfx_preset: element-specific particle preset name (e.g. "ember_drift",
##                    "frost_crystallize"). Empty string = use default for element.
## unison_aspect_id: dual-aspect pairing identifier for Tier 4 cards.
##                   "" = none, "infernal" = Pyre+Umbra, "frosttide" = Aqua+Glacies,
##                   "terraharmonic" = Terra+Sona, "voidwind" = Ventus+Aether,
##                   "radiance" = Fulmen+Lux.
@export var card_frame_tier: int = 1
@export var custom_vfx_preset: String = ""
@export var unison_aspect_id: String = ""

func has_secondary_element() -> bool:
	return secondary_element != NONE_ELEMENT and secondary_element != int(primary_element)

func get_elemental_stats() -> Dictionary:
	# duplicate(): ElementData.BASE_STATS is the locked, validated 640-point
	# table. get_total_stats() scales this dictionary in place, so handing back
	# the shared reference would permanently corrupt the balance data.
	var stats = ElementData.get_base_stats(primary_element).duplicate()
	if has_secondary_element():
		var secondary_stats = ElementData.get_base_stats(secondary_element as ElementData.Element)
		for key in secondary_stats.keys():
			stats[key] = int(stats.get(key, 0) * 0.5 + secondary_stats.get(key, 0) * 0.5)
	return stats

# -----------------------------------------------------------------------------
# LEVEL CURVE — Lv 1..1000 (Section 27.1a)
#
# Tiers 1-3 (Lv 1-500) are VALIDATED and must not change: they peak at 4.679x
# at Lv500, safely under the 5.0x design cap, and every existing combat test
# assumes this exact function.
#
# Tiers 4-5 (Lv 501-1000) were RECOMPUTED (2026-08-07) from the unverified
# placeholders (0.15%/0.05%) because those exceeded the 5.0x cap (5.179x). The
# chosen values land Lv1000 peak at 4.929x — just under the old Lv500 cap, a
# real but modest endgame bump. Because DEF scales with ATK, damage stays
# linear in `growth`, so the <100000 overflow guard holds (verified: worst-case
# Lv1000 single hit ~2394 << 100000).
# -----------------------------------------------------------------------------
const LEVEL_TIER_4_GROWTH := 0.0007   # +0.07%/level, Lv 501-750 (RECOMPUTED)
const LEVEL_TIER_5_GROWTH := 0.0003   # +0.03%/level, Lv 751-1000 (RECOMPUTED)
const HERO_LEVEL_CAP_MAX := 1000      # raised from 500 (Section 27.1a)
const PROTAGONIST_LEVEL_FOR_MAX_HERO_CAP := 200  # new milestone (Freewing Mantle stays at 100)

func get_total_stats(level: int) -> Dictionary:
	var base = get_elemental_stats()
	var lvl: int = int(clamp(level, 1, HERO_LEVEL_CAP_MAX))
	var growth: float = 1.0
	if lvl <= 100:
		growth = 1.0 + (lvl - 1) * 0.015
	elif lvl <= 300:
		growth = 2.485 + (lvl - 100) * 0.0075
	elif lvl <= 500:
		growth = 3.985 + (lvl - 300) * 0.0035
	elif lvl <= 750:
		growth = 4.679 + (lvl - 500) * LEVEL_TIER_4_GROWTH
	else:
		growth = 4.679 + 250.0 * LEVEL_TIER_4_GROWTH + (lvl - 750) * LEVEL_TIER_5_GROWTH
	for key in base.keys():
		base[key] = int(base[key] * growth)
	# HP budget points -> HP pool. Applied last so level growth stays a pure
	# multiple of the 640-point allocation (see HP_POOL_SCALE above).
	base["HP"] = int(base.get("HP", 100) * HP_POOL_SCALE)
	return base

# -----------------------------------------------------------------------------
# EXP REQUIRED FOR LEVEL (Section 27.1)
#
# IMPORTANT: this is the INVERSE shape of the stat curve. The stat curve gives
# DIMINISHING RETURNS (growth % shrinks per level); the EXP curve gives
# INCREASING COST (required EXP rises per level) so late levels feel earned.
# Do NOT reuse the stat-growth formula here. Cost rises geometrically so the
# Lv1000 grind is meaningful without being infinite.
# -----------------------------------------------------------------------------
const EXP_BASE_COST := 100          # EXP to go Lv1 -> Lv2
const EXP_COST_GROWTH := 1.06       # each level costs 6% more than the previous

## Total EXP required to advance FROM `level` TO `level+1`.
static func exp_required_for_level(level: int) -> int:
	var lvl: int = int(clamp(level, 1, HERO_LEVEL_CAP_MAX))
	if lvl >= HERO_LEVEL_CAP_MAX:
		return 0
	return int(round(EXP_BASE_COST * pow(EXP_COST_GROWTH, lvl - 1)))

## Cumulative EXP from Lv1 to reach `level` (used for banking/display).
static func cumulative_exp_to_level(level: int) -> int:
	var target: int = int(clamp(level, 1, HERO_LEVEL_CAP_MAX))
	var total := 0
	for l in range(1, target):
		total += exp_required_for_level(l)
	return total

func is_hidden() -> bool:
	var hidden = ElementData.is_hidden(primary_element)
	if has_secondary_element():
		hidden = hidden or ElementData.is_hidden(secondary_element as ElementData.Element)
	return hidden

func is_unlocked(player_flags: Dictionary) -> bool:
	if hidden_unlock_flag.is_empty():
		return true
	return player_flags.get(hidden_unlock_flag, false)
