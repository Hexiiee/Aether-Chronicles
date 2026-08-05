extends RefCounted
class_name RaidRewards

# These are referenced as bare globals in some modules but are injected via
# preload in others; preload here so this module is self-contained and parses
# even when the global script-class cache hasn't registered them yet.
const RewardManager := preload("res://scripts/systems/reward_manager.gd")
const BattleCalculator := preload("res://scripts/systems/battle_calculator.gd")
const RegionData := preload("res://scripts/systems/region_data.gd")
const RaidBoss := preload("res://scripts/systems/raid_boss.gd")

# =============================================================================
# SECTION 21.1 REWARDS — hero shards + cosmetics + soft currency, NO materials,
# NO power items (competitive-integrity rule, same as §23 everywhere else).
#
# This module COMPOSES the existing Section 23 economy rather than duplicating
# it:
#   - RewardManager.get_shard_name() / COSMETICS / get_cosmetic_for_element()
#     -> reuses the exact shard & cosmetic tables, so raid drops stay in lockstep
#     with dungeon drops (no second shard-cosmetic silo).
#   - BattleCalculator.get_luck_reward_multiplier() -> the existing post-battle
#     Luck hook (additive, out-of-combat; the §8.4 math is never touched).
#   - PlayerWallet.apply_drop() -> REUSED VERBATIM by the caller to bank the drop.
#     PlayerWallet already no-ops on material_count == 0, so emitting 0 materials
#     is fully compatible with the unmodified §23 wallet.
#
# What we deliberately DO NOT do: call RewardManager.roll_kill_drop(). Its pity
# floor FORCES a crafting material on every 10th kill (§23.2), and §21.1 says
# raid loot is shards + cosmetics only. Reusing it verbatim would leak materials
# into raid rewards. So this module mints the drop dict by hand, in the same
# shape PlayerWallet.apply_drop() consumes, with material_count == 0.
# =============================================================================

const RAID_CURRENCY_PER_TIER := 8
const RAID_CURRENCY_BOSS_MULT := 6.0
const SHARD_COUNT_PER_PHASE := 1
const COSMETIC_CHANCE := 0.04


## Roll a raid reward drop. Deterministic given `rng`. Returns a dict shaped
## exactly for PlayerWallet.apply_drop() (currency, shard_element/name/count,
## cosmetic_*, material_* == 0, power_items == 0).
static func roll_raid_drop(
	boss_id: String,
	dungeon_id: String,
	phases_cleared: int,
	party_size: int,
	party_lck: Array,
	rng
) -> Dictionary:
	var phase_elem: int = _last_phase_element(boss_id, phases_cleared)
	var luck_mult: float = BattleCalculator.get_luck_reward_multiplier(party_lck)
	var group_mult: float = RaidBoss.get_group_scaling(party_size)

	var danger_tier: int = RegionData.get_danger_tier(dungeon_id)
	var base_currency: float = float(RAID_CURRENCY_PER_TIER) * float(danger_tier)
	base_currency *= RAID_CURRENCY_BOSS_MULT
	var currency: int = int(round(base_currency * group_mult * luck_mult))

	var result := {
		"currency": currency,
		"material_element": -1,
		"material_name": "",
		"material_count": 0,
		"shard_element": phase_elem,
		"shard_name": RewardManager.get_shard_name(phase_elem),
		"shard_count": SHARD_COUNT_PER_PHASE * max(1, phases_cleared),
		"cosmetic_id": "",
		"cosmetic_name": "",
		"cosmetic_slot": "",
		"power_items": 0,
		"pity_triggered": false,
	}

	if rng != null and rng.randf() < COSMETIC_CHANCE:
		var cos: Dictionary = RewardManager.get_cosmetic_for_element(phase_elem)
		if not cos.is_empty():
			result["cosmetic_id"] = cos.get("id", "")
			result["cosmetic_name"] = cos.get("name", "")
			result["cosmetic_slot"] = cos.get("slot", "")

	return result


## Competitive-integrity guard. Returns true iff the drop contains NO material
## and NO power item, so the no-power-creep rule is assertable in tests.
static func is_competitive_safe(drop: Dictionary) -> bool:
	return int(drop.get("material_count", 0)) == 0 \
		and int(drop.get("power_items", 0)) == 0 \
		and (drop.get("material_element", -1) == -1)


# --- helpers -----------------------------------------------------------------

static func _last_phase_element(boss_id: String, phases_cleared: int) -> int:
	var def: Dictionary = RaidBoss.WARDENS.get(boss_id, {})
	var elems: Array = def.get("phase_elements", [])
	if elems.is_empty():
		return RegionData.NONE_ELEMENT
	var idx := clampi(int(phases_cleared) - 1, 0, elems.size() - 1)
	return int(elems[idx])
