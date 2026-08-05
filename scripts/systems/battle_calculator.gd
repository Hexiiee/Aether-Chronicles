extends Resource
class_name BattleCalculator

# =============================================================================
# DAMAGE FORMULA
# FinalDamage = max(BaseDamage * ElementMultiplier * (1 + CritChance * (CritDamage - 1)) * (1 + SynergyBonus) - Defense, BaseDamage * ElementMultiplier * 0.25, 1.0)
# Defense = DEF * 0.5, with soft cap: final damage >= 25% of pre-defense raw damage, minimum 1.0
# =============================================================================

static func calculate_damage(
	attacker_stats: Dictionary,
	defender_stats: Dictionary,
	skill_coefficient: float,
	attacker_element: ElementData.Element,
	defender_element: ElementData.Element,
	crit_chance: float,
	crit_damage: float,
	synergy_bonus: float
) -> float:
	var base_damage = attacker_stats.get("ATK", 50) * skill_coefficient
	var elem_mult = ElementMatrix.get_multiplier(attacker_element, defender_element)
	# Crit formula: 1 + CritChance * (CritDamage - 1.0)
	# Note: Section 2.3 text says "1 + CritChance * CritDamage" but that double-counts base damage.
	# The code sample in Section 8.4 uses (1.0 + crit_chance * (crit_dmg - 1.0)), which is correct.
	var pre_defense = base_damage * elem_mult * (1.0 + crit_chance * (crit_damage - 1.0)) * (1.0 + synergy_bonus)
	var defense = defender_stats.get("DEF", 30) * 0.5
	var final = max(pre_defense - defense, pre_defense * 0.25, 1.0)
	return final

# =============================================================================
# §5a — DEAD-STAT REMEDIATION (Evasion / Luck)
# These helpers are ADDITIVE: the §8.4 ATK/DEF/matrix/crit/synergy math in
# calculate_damage() above is untouched. Evasion is a gate applied BEFORE the
# damage formula runs; Luck reward scaling is a post-battle, out-of-combat bonus.
# =============================================================================

# -----------------------------------------------------------------------------
# EVASION (EVA)
# EvasionChance = EVA / 1000, capped at 25% (deliberately below CRT's 75% cap:
# full damage negation is a larger swing than bonus crit damage).
# Rolled per incoming hit, BEFORE calculate_damage(). On a dodge the hit deals
# 0 damage and applies no reaction status.
# -----------------------------------------------------------------------------

const MAX_EVASION_CHANCE := 0.25

static func get_evasion_chance(eva_stat: int) -> float:
	return clamp(eva_stat / 1000.0, 0.0, MAX_EVASION_CHANCE)

## Roll evasion for a single incoming hit. `rng` is supplied by the caller so
## the outcome is reproducible in tests. Returns true when the hit is dodged.
static func roll_evasion(eva_stat: int, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < get_evasion_chance(eva_stat)

## Resolve one incoming hit, applying the evasion gate before the §8.4 formula.
## Returns {"dodged": bool, "damage": float}. When dodged, damage is 0.0 and no
## reaction multiplier is present. The existing calculate_damage() path is called
## verbatim on a non-dodge — the §8.4 math is never modified.
static func resolve_hit(
	attacker_stats: Dictionary,
	defender_stats: Dictionary,
	skill_coefficient: float,
	attacker_element: ElementData.Element,
	defender_element: ElementData.Element,
	crit_chance: float,
	crit_damage: float,
	synergy_bonus: float,
	defender_eva: int,
	rng: RandomNumberGenerator
) -> Dictionary:
	if roll_evasion(defender_eva, rng):
		return {"dodged": true, "damage": 0.0}
	var dmg = calculate_damage(
		attacker_stats, defender_stats, skill_coefficient,
		attacker_element, defender_element, crit_chance, crit_damage, synergy_bonus
	)
	return {"dodged": false, "damage": dmg}

# -----------------------------------------------------------------------------
# LUCK (LCK) — post-battle reward scaling
# Total PARTY LCK nudges reward QUALITY (currency/shard amount) only. It never
# touches combat power, damage, or crit. Modest and strictly bounded:
#   avg_party_lck = mean of surviving party LCK values
#   factor        = clamp((avg_party_lck - LUCK_REWARD_FLOOR) / LUCK_REWARD_DIVISOR, 0, LUCK_REWARD_CAP)
#   multiplier    = 1.0 + factor      -> always in [1.0, 1.0 + LUCK_REWARD_CAP]
# Below the floor (= lowest base LCK, 65, rounded to 70) gives no penalty
# (multiplier 1.0); above the cap the bonus saturates. No negative rewards.
# -----------------------------------------------------------------------------

const LUCK_REWARD_FLOOR := 85.0
const LUCK_REWARD_DIVISOR := 220.0
const LUCK_REWARD_CAP := 0.25

static func get_luck_reward_multiplier(party_lck_values: Array) -> float:
	if party_lck_values.is_empty():
		return 1.0
	var total := 0.0
	for v in party_lck_values:
		total += float(v)
	var avg := total / float(party_lck_values.size())
	var factor: float = clamp((avg - LUCK_REWARD_FLOOR) / LUCK_REWARD_DIVISOR, 0.0, LUCK_REWARD_CAP)
	return 1.0 + factor

## Convenience: scale a base reward by the party's Luck. Never returns below 0.
static func scale_reward(base_reward: int, party_lck_values: Array) -> int:
	return int(round(float(base_reward) * get_luck_reward_multiplier(party_lck_values)))

# -----------------------------------------------------------------------------
# CRIT HELPERS (per Section 2.3)
# CritChance = CRT / 1000 (clamped 0-75%)
# CritDamage = 1.5 + max(0, CRT - 100) * 0.005
# -----------------------------------------------------------------------------

static func get_crit_chance(crt_stat: int) -> float:
	return clamp(crt_stat / 1000.0, 0.0, 0.75)

static func get_crit_damage(crt_stat: int) -> float:
	return 1.5 + max(0.0, crt_stat - 100) * 0.005

# -----------------------------------------------------------------------------
# SAME-ELEMENT RESONANCE (Section 2.4)
# Returns SynergyBonus for the damage formula (Elemental Damage % only)
# 2 same: +15%, 3 same: +30%, 4+ same: +50%
# Dual-aspect/Radiance bonuses are handled separately as stat multipliers, NOT here.
# -----------------------------------------------------------------------------

static func get_same_element_resonance_bonus(team_elements: Array) -> float:
	var counts: Dictionary = {}
	for elem in team_elements:
		counts[elem] = counts.get(elem, 0) + 1
	var max_count = 0
	for count in counts.values():
		if count > max_count:
			max_count = count
	match max_count:
		2: return 0.15
		3: return 0.30
		4, 5, 6, 7: return 0.50
	return 0.0

# -----------------------------------------------------------------------------
# DUAL-ASPECT / RADIANCE STAT MULTIPLIERS (Section 2.4)
# These are "All Stats" bonuses applied when assembling the team, NOT injected
# into SynergyBonus. Returns a Dictionary mapping element -> stat_multiplier.
# 4 Core+Hidden pairs: +25% (1.25). Radiance (Fulmen+Lux): +15% (1.15).
# If both resonance and dual-aspect apply to same hero, they stack additively
# within their own domains (this function only returns the dual-aspect part).
# -----------------------------------------------------------------------------

static func get_dual_aspect_stat_multipliers(team_elements: Array) -> Dictionary:
	var multipliers: Dictionary = {}
	var has_core: Array[ElementData.Element] = []
	var has_hidden: Array[ElementData.Element] = []
	
	for elem in team_elements:
		if ElementData.is_hidden(elem):
			has_hidden.append(elem)
		else:
			has_core.append(elem)
	
	# Core+Hidden pairs (4 pairs, +25% each)
	if has_core.has(ElementData.Element.PYRE) and has_hidden.has(ElementData.Element.UMBRA):
		multipliers[ElementData.Element.PYRE] = multipliers.get(ElementData.Element.PYRE, 1.0) + 0.25
		multipliers[ElementData.Element.UMBRA] = multipliers.get(ElementData.Element.UMBRA, 1.0) + 0.25
	if has_core.has(ElementData.Element.AQUA) and has_hidden.has(ElementData.Element.GLACIES):
		multipliers[ElementData.Element.AQUA] = multipliers.get(ElementData.Element.AQUA, 1.0) + 0.25
		multipliers[ElementData.Element.GLACIES] = multipliers.get(ElementData.Element.GLACIES, 1.0) + 0.25
	if has_core.has(ElementData.Element.TERRA) and has_hidden.has(ElementData.Element.SONA):
		multipliers[ElementData.Element.TERRA] = multipliers.get(ElementData.Element.TERRA, 1.0) + 0.25
		multipliers[ElementData.Element.SONA] = multipliers.get(ElementData.Element.SONA, 1.0) + 0.25
	if has_core.has(ElementData.Element.VENTUS) and has_hidden.has(ElementData.Element.AETHER):
		multipliers[ElementData.Element.VENTUS] = multipliers.get(ElementData.Element.VENTUS, 1.0) + 0.25
		multipliers[ElementData.Element.AETHER] = multipliers.get(ElementData.Element.AETHER, 1.0) + 0.25
	if has_core.has(ElementData.Element.FULMEN) and has_core.has(ElementData.Element.LUX):
		multipliers[ElementData.Element.FULMEN] = multipliers.get(ElementData.Element.FULMEN, 1.0) + 0.15
		multipliers[ElementData.Element.LUX] = multipliers.get(ElementData.Element.LUX, 1.0) + 0.15
	
	return multipliers

# -----------------------------------------------------------------------------
# TOTAL SYNERGY BONUS FOR DAMAGE FORMULA
# Combines same-element resonance (Elemental Damage %) only.
# RoleBonus is undefined in design doc; placeholder = 0.0.
# TODO: Role system undefined, see design doc comment.
# -----------------------------------------------------------------------------

static func get_total_synergy_bonus(team_elements: Array) -> float:
	var resonance = get_same_element_resonance_bonus(team_elements)
	var role_bonus = 0.0  # TODO: Role system undefined, see design doc comment
	return resonance + role_bonus

# Alias for CombatManager compatibility
static func get_team_resonance(team_elements: Array) -> float:
	return get_same_element_resonance_bonus(team_elements)

# -----------------------------------------------------------------------------
# APPLY STAT MULTIPLIERS TO HERO STATS
# Given base stats and dual-aspect multipliers, returns modified stats dict.
# Multipliers are additive: base * (1 + sum_of_applicable_bonuses)
# -----------------------------------------------------------------------------

static func apply_stat_multipliers(base_stats: Dictionary, multipliers: Dictionary) -> Dictionary:
	var modified: Dictionary = {}
	for key in base_stats:
		var mult = multipliers.get(base_stats.get("element", -1), 1.0)
		modified[key] = base_stats[key] * mult
	return modified