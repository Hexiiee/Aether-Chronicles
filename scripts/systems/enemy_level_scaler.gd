extends RefCounted
class_name EnemyLevelScaler

# =============================================================================
# ENEMY LEVEL SCALING (design discussion 2026-08-07)
#
# Single source of truth for how enemy level is derived from the player's
# deployed squad. The Protagonist deals no damage, so the meaningful power
# signal is the AVERAGE LEVEL OF THE ACTIVE CARD HEROES (the 3 in the party).
#
# Enemies track that average, CLAMPED to the region's danger_tier band
# (RegionData.get_enemy_level_band). This means:
#   - Replacing a Lv1000 card with a Lv1 card lowers the whole squad's average,
#     so enemies get easier (a real, correct consequence — not a silent no-op).
#   - A maxed player in a low (tier 1) zone still fights ~Lv100 enemies at most,
#     preserving easy low-zone farming. Only tier-5 zones track all the way to
#     1000, keeping the endgame challenging.
#
# This composes MULTIPLICATIVELY with:
#   - RegionData danger_tier (which zone -> which band), and
#   - DifficultyManager tier (enemy stat x0.8..x2.0 on top, never level).
# It does NOT modify any combat formula, the 640-point budget, or the 10x10
# matrix. Because DEF scales with ATK, damage stays linear in the growth
# multiplier, so the Lv1000 peak (4.929x) and the <100000 overflow guard hold.
# =============================================================================

const MIN_ENEMY_LEVEL := 1

## Average level of the active card heroes. `heroes` is an array of HeroData;
## `levels` is a parallel array of their current levels. Returns 1 when empty
## (no squad -> trivial encounter, matches the old hardcoded start_combat(...,1)).
static func average_active_level(levels: Array) -> int:
	if levels.is_empty():
		return MIN_ENEMY_LEVEL
	var total := 0
	var count := 0
	for lv in levels:
		if lv is int or lv is float:
			total += int(lv)
			count += 1
	if count == 0:
		return MIN_ENEMY_LEVEL
	return int(round(float(total) / float(count)))


## Resolve the enemy level for a combat in `region_id` given the squad's levels.
## average is clamped to the region band; if the band is unreachable (avg below
## band min, which cannot happen since band min is 1) we still respect the floor.
static func compute_enemy_level(levels: Array, region_id: String) -> int:
	var avg := average_active_level(levels)
	var band: Array = RegionData.get_enemy_level_band(region_id)
	var mn: int = int(band[0]) if band.size() > 0 else MIN_ENEMY_LEVEL
	var mx: int = int(band[1]) if band.size() > 1 else 100
	return clampi(avg, mn, mx)
