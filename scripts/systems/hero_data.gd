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

func get_total_stats(level: int) -> Dictionary:
	var base = get_elemental_stats()
	var lvl: int = int(clamp(level, 1, 500))
	var growth: float = 1.0
	if lvl <= 100:
		growth = 1.0 + (lvl - 1) * 0.015
	elif lvl <= 300:
		growth = 2.485 + (lvl - 100) * 0.0075
	else:
		growth = 3.985 + (lvl - 300) * 0.0035
	for key in base.keys():
		base[key] = int(base[key] * growth)
	# HP budget points -> HP pool. Applied last so level growth stays a pure
	# multiple of the 640-point allocation (see HP_POOL_SCALE above).
	base["HP"] = int(base.get("HP", 100) * HP_POOL_SCALE)
	return base

func is_hidden() -> bool:
	var hidden = ElementData.is_hidden(primary_element)
	if has_secondary_element():
		hidden = hidden or ElementData.is_hidden(secondary_element as ElementData.Element)
	return hidden

func is_unlocked(player_flags: Dictionary) -> bool:
	if hidden_unlock_flag.is_empty():
		return true
	return player_flags.get(hidden_unlock_flag, false)
