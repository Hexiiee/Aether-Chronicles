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
# Nightmare (and others) are added as name-keyed entries — one dict entry +
# one unlock gate + one flag, no refactor. "Philippines" is a flavour/easter-egg
# tier mirroring Nightmare's stats (see doc discussion 2026-08-07); it is NOT a
# zone allocator — zones are driven by RegionData.danger_tier, tiers are a
# per-zone risk/reward dial layered on top.
# =============================================================================

const HARD_ENEMY_STAT_MULT := 1.25
const HARD_HAZARD_MULT := 1.25
const HARD_REWARD_MULT := 1.5

## All multiplier values are named constants (no magic numbers) for retuning.
const EASY_ENEMY_STAT_MULT := 0.8
const EASY_HAZARD_MULT := 0.8
const EASY_REWARD_MULT := 0.8
const NIGHTMARE_ENEMY_STAT_MULT := 1.5
const NIGHTMARE_HAZARD_MULT := 1.5
const NIGHTMARE_REWARD_MULT := 2.0
const PHILIPPINES_ENEMY_STAT_MULT := 1.5
const PHILIPPINES_HAZARD_MULT := 1.5
const PHILIPPINES_REWARD_MULT := 2.0

## Name-keyed so new tiers can be added without refactoring. Keys are matched
## case-insensitively by get_* helpers below.
static var TIERS: Dictionary = {
	"Easy": {"enemy_stat_mult": EASY_ENEMY_STAT_MULT, "hazard_mult": EASY_HAZARD_MULT, "reward_mult": EASY_REWARD_MULT},
	"Normal": {"enemy_stat_mult": 1.0, "hazard_mult": 1.0, "reward_mult": 1.0},
	"Hard": {"enemy_stat_mult": HARD_ENEMY_STAT_MULT, "hazard_mult": HARD_HAZARD_MULT, "reward_mult": HARD_REWARD_MULT},
	"Nightmare": {"enemy_stat_mult": NIGHTMARE_ENEMY_STAT_MULT, "hazard_mult": NIGHTMARE_HAZARD_MULT, "reward_mult": NIGHTMARE_REWARD_MULT},
	# Flavour tier — same math as Nightmare, distinct label for the Typhoon event.
	"Philippines": {"enemy_stat_mult": PHILIPPINES_ENEMY_STAT_MULT, "hazard_mult": PHILIPPINES_HAZARD_MULT, "reward_mult": PHILIPPINES_REWARD_MULT}
}

## Tiers a brand-new player may pick (Easy/Normal always; Hard/Nightmare gated).
const DEFAULT_UNLOCKED_TIERS: Array[String] = ["Easy", "Normal"]


## Case-insensitive tier lookup (player/UI may pass "normal", "NIGHTMARE", ...).
static func _tier_entry(tier: String) -> Dictionary:
	if tier == "" or tier == null:
		return TIERS["Normal"]
	var key: String = String(tier).to_lower()
	for k in TIERS.keys():
		if k.to_lower() == key:
			return TIERS[k]
	return TIERS["Normal"]


static func _hard_flag(dungeon_id: String) -> String:
	return "hard_unlocked_" + dungeon_id


static func _nightmare_flag(dungeon_id: String) -> String:
	return "nightmare_unlocked_" + dungeon_id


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


## Nightmare unlocks after the first HARD clear of a dungeon (reuses the same
## progression-flag pattern as Hard).
static func is_nightmare_unlocked(dungeon_id: String, flag_source) -> bool:
	if flag_source == null:
		return false
	return flag_source.get_flag(_nightmare_flag(dungeon_id), false)


static func unlock_nightmare(dungeon_id: String, flag_source) -> void:
	if flag_source == null:
		return
	flag_source.set_flag(_nightmare_flag(dungeon_id), true)


## Tiers the player may currently select for this dungeon. Easy/Normal always;
## Hard after first Normal clear; Nightmare after first Hard clear. "Philippines"
## is a flavour alias of Nightmare (same gate).
static func selectable_tiers(dungeon_id: String, flag_source) -> Array[String]:
	var tiers: Array[String] = DEFAULT_UNLOCKED_TIERS.duplicate()
	if is_hard_unlocked(dungeon_id, flag_source):
		tiers.append("Hard")
	if is_nightmare_unlocked(dungeon_id, flag_source):
		tiers.append("Nightmare")
		tiers.append("Philippines")
	return tiers


static func get_enemy_stat_multiplier(tier: String) -> float:
	return float(_tier_entry(tier).get("enemy_stat_mult", 1.0))


static func get_hazard_multiplier(tier: String) -> float:
	return float(_tier_entry(tier).get("hazard_mult", 1.0))


static func get_reward_multiplier(tier: String) -> float:
	return float(_tier_entry(tier).get("reward_mult", 1.0))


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
