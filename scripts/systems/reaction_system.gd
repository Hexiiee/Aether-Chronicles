extends Resource
class_name ReactionSystem

# =============================================================================
# Elemental Reaction System (Section 3.1)
# Turn-based: reactions trigger when qualifying conditions are met on the same
# turn a status was applied or the immediately following turn. Status effects
# use {"turns": N} where N >= 1 means active (applied with N=2, decremented at
# end of each turn). Simple boolean flags use true.
#
# This class is a STATELESS reaction RESOLVER: it only reads the target's
# status_effects (and the incoming skill's element/tags) and returns what
# reaction, if any, applies. It does NOT apply or tick statuses itself.
#
# Status APPLICATION is performed by the live combat system:
# CombatManager._apply_status() writes each element's signature status onto
# combatants when skills resolve, and CombatManager._tick_statuses() decrements
# {"turns": N} statuses each turn. (The headless BattleSimulator re-implements
# its own status model because it cannot run the live CombatManager SceneTree —
# see battle_simulator.gd's REACTION STATUS MODEL block — so its reaction
# numbers describe a harness assumption, not the shipped path.)
# =============================================================================

# --- Status effect names ---
# Aqua's water-coating (doc calls this "Wet" in Burn, "Soaked" in Freeze —
# confirmed doc inconsistency; treated as the same status throughout).
const STATUS_WET = "wet"
const STATUS_SHIELD = "shield"
const STATUS_PULL = "pulled"
const STATUS_PYRE_AOE = "pyre_aoe_zone"
const STATUS_STEALTH = "stealth"
const STATUS_DODGE = "dodge_ready"
const STATUS_LUX_SUPPORT = "lux_support"
const STATUS_FROZEN = "frozen"

# --- Skill tags ---
const SKILL_TAG_AOE = "aoe"
const SKILL_TAG_BUFF = "buff"
const SKILL_TAG_PULL = "pull"

# --- Result dictionary keys ---
const RES_REACTION = "reaction"
const RES_TRIGGERED = "triggered"
const RES_DAMAGE_MULT = "damage_multiplier"
const RES_CHAIN = "chain_targets"
const RES_STUN = "stun_turns"
const RES_SHATTER = "shatter_pending"
const RES_BUFF_DUR_MULT = "buff_duration_multiplier"
const RES_IMMUNITY = "immunity_turns"
const RES_SPREAD = "spread"
# Phase 2b — amount (int) dealt to adjacent/chain targets by Burn/Magnetize
# splash, computed by CombatManager from final damage and passed through.
const RES_SPREAD_AMOUNT = "spread_amount"


static func check_reaction(
	attacker_element: ElementData.Element,
	target_status_effects: Dictionary,
	incoming_skill_tags: Array
) -> Dictionary:
	var result := _empty_result()

	# 1. Shatter (passive, highest priority)
	#    Any attack on a Frozen target shatters it for +100% damage.
	if _has_status(target_status_effects, STATUS_FROZEN):
		result[RES_REACTION] = "Shatter"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 3.5
		return result

	# 2. Shadow Veil (passive defensive)
	#    Umbra stealth + Ventus dodge → +50% EVA boost & 30% Damage Reduction for 2 turns.
	if _has_status(target_status_effects, STATUS_STEALTH) and _has_status(target_status_effects, STATUS_DODGE):
		result[RES_REACTION] = "Shadow Veil"
		result[RES_TRIGGERED] = true
		result[RES_IMMUNITY] = 2
		result["evasion_boost"] = 0.50
		result["damage_reduction"] = 0.30
		result[RES_DAMAGE_MULT] = 2.0
		return result

	# 3. Burn
	#    Pyre hits Wet target → +50% damage, spreads to adjacent enemies.
	if attacker_element == ElementData.Element.PYRE and _has_status(target_status_effects, STATUS_WET):
		result[RES_REACTION] = "Burn"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 2.5
		result[RES_SPREAD] = true
		return result

	# 4. Freeze
	#    Glacies hits Wet (Soaked) target → Stun 1 turn, shatter on next hit.
	if attacker_element == ElementData.Element.GLACIES and _has_status(target_status_effects, STATUS_WET):
		result[RES_REACTION] = "Freeze"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 2.0
		result[RES_STUN] = 1
		result[RES_SHATTER] = true
		return result

	# 5. Magnetize
	#    Fulmen hits Terra shield → Chain to 3 additional enemies.
	if attacker_element == ElementData.Element.FULMEN and _has_status(target_status_effects, STATUS_SHIELD):
		result[RES_REACTION] = "Magnetize"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 3.0
		result[RES_CHAIN] = 3
		return result

	# 6. Echo
	#    Sona buff echoes on Lux support → Double buff duration.
	if attacker_element == ElementData.Element.SONA and incoming_skill_tags.has(SKILL_TAG_BUFF) and _has_status(target_status_effects, STATUS_LUX_SUPPORT):
		result[RES_REACTION] = "Echo"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 2.0
		result[RES_BUFF_DUR_MULT] = 2.0
		return result

	# 7. Void Crush
	#    Aether pull + Pyre AoE → Enemies pulled into Pyre zone take 200% damage.
	#    Triggers when Pyre AoE hits a pulled target, or Aether pull hits a target
	#    already in a Pyre AoE zone.
	if (attacker_element == ElementData.Element.PYRE and incoming_skill_tags.has(SKILL_TAG_AOE) and _has_status(target_status_effects, STATUS_PULL)) or \
	   (attacker_element == ElementData.Element.AETHER and incoming_skill_tags.has(SKILL_TAG_PULL) and _has_status(target_status_effects, STATUS_PYRE_AOE)):
		result[RES_REACTION] = "Void Crush"
		result[RES_TRIGGERED] = true
		result[RES_DAMAGE_MULT] = 3.0
		return result

	return result


static func _empty_result() -> Dictionary:
	return {
		RES_REACTION: "",
		RES_TRIGGERED: false,
		RES_DAMAGE_MULT: 1.0,
		RES_CHAIN: 0,
		RES_STUN: 0,
		RES_SHATTER: false,
		RES_BUFF_DUR_MULT: 1.0,
		RES_IMMUNITY: 0,
		RES_SPREAD: false,
	}


static func _has_status(statuses: Dictionary, name: String) -> bool:
	if not statuses.has(name):
		return false
	var val = statuses[name]
	if val is Dictionary:
		return val.get("turns", 0) >= 1
	return val == true
