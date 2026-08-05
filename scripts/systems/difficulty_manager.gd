extends RefCounted
class_name DifficultyManager

# =============================================================================
# ITEM 2 (design doc Section 24) — DIFFICULTY TIERS
#
# Manual, player-selected tiers layered ON TOP of the two existing base axes
# (both left UNCHANGED):
#   - Phase 4 hazard intensity: 1.0 + 0.15 * hidden_elements_unlocked (0-4).
#   - RegionData danger_tier (1-5): drives reward currency scaling (Item 3).
#
# Normal is always available. Hard unlocks after the first NORMAL clear of a
# dungeon (flag `hard_unlocked_<id>` in the existing player_flags store, so it
# persists and reuses the established progression-flag pattern).
#
# Multipliers feed other systems WITHOUT modifying them:
#   - get_reward_multiplier() -> RewardManager.difficulty_reward_mult (Item 3).
#   - get_enemy_stat_multiplier() -> applied in CombatManager._create_unit
#     (after the nation buff) — a Phase 7 wiring hook, same deferral as §14.9.
#   - get_hazard_multiplier() -> multiplies Phase 4's base hazard intensity.
#
# Nightmare is intentionally DEFERRED (see doc Section 24). The TIERS dict is
# name-keyed so adding it later is one entry + one unlock gate + one flag.
# =============================================================================

const HARD_ENEMY_STAT_MULT := 1.25
const HARD_HAZARD_MULT := 1.25
const HARD_REWARD_MULT := 1.5

## Name-keyed so Nightmare (or others) can be added without refactoring.
static var TIERS: Dictionary = {
	"Normal": {"enemy_stat_mult": 1.0, "hazard_mult": 1.0, "reward_mult": 1.0},
	"Hard": {"enemy_stat_mult": HARD_ENEMY_STAT_MULT, "hazard_mult": HARD_HAZARD_MULT, "reward_mult": HARD_REWARD_MULT}
}


static func _hard_flag(dungeon_id: String) -> String:
	return "hard_unlocked_" + dungeon_id


## `flag_source` is any object exposing get_flag(name, default) / set_flag(name,
## value) (e.g. GameManager.element_discovery). Duck-typed so tests can inject a
## lightweight stand-in. null -> always locked / no-op.
static func is_hard_unlocked(dungeon_id: String, flag_source) -> bool:
	if flag_source == null:
		return false
	return flag_source.get_flag(_hard_flag(dungeon_id), false)


static func unlock_hard(dungeon_id: String, flag_source) -> void:
	if flag_source == null:
		return
	flag_source.set_flag(_hard_flag(dungeon_id), true)


## Tiers the player may currently select for this dungeon.
static func selectable_tiers(dungeon_id: String, flag_source) -> Array[String]:
	var tiers: Array[String] = ["Normal"]
	if is_hard_unlocked(dungeon_id, flag_source):
		tiers.append("Hard")
	return tiers


static func get_enemy_stat_multiplier(tier: String) -> float:
	return float(TIERS.get(tier, TIERS["Normal"]).get("enemy_stat_mult", 1.0))


static func get_hazard_multiplier(tier: String) -> float:
	return float(TIERS.get(tier, TIERS["Normal"]).get("hazard_mult", 1.0))


static func get_reward_multiplier(tier: String) -> float:
	return float(TIERS.get(tier, TIERS["Normal"]).get("reward_mult", 1.0))


## Effective hazard intensity = (Phase 4 base intensity) * tier hazard factor.
## The base intensity is supplied by the caller (which holds the DungeonManager
## instance / run context) so this module stays free of DungeonManager's instance
## methods. For a non-hidden dungeon base = 1.0; hidden dungeons scale 1.0..1.6.
static func get_effective_hazard_intensity(base_intensity: float, tier: String) -> float:
	return base_intensity * get_hazard_multiplier(tier)


## Scale an enemy stat block by the tier's enemy multiplier. Reuses the existing
## RegionData.apply_stat_multiplier (same helper the nation buff uses), so no new
## stat math is introduced. Player stats are never touched.
static func apply_enemy_stat_multiplier(stats: Dictionary, tier: String) -> Dictionary:
	return RegionData.apply_stat_multiplier(stats, get_enemy_stat_multiplier(tier))
