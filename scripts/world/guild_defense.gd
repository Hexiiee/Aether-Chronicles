extends SupplyCrateDefense
class_name GuildDefense

# =============================================================================
# GUILD DEFENSE EVENT (Section 21 — Guild slice, follow-up to Supply Crate Defense)
#
# Reuses the EXACT real-time wave engine from SupplyCrateDefense (script/systems/
# supply_crate_defense.gd): same wave scheduler, same BattleCalculator /
# RewardManager reuse, same RaidBoss.get_group_scaling() difficulty curve. The
# only differences are VENUE + FLAVOR:
#   - the defendable structure is the Guild House (a "guild structure" at the lane
#     end) instead of a personal Supply Crate;
#   - region defaults to the guild-owned world;
#   - labels (crate -> structure) without changing any engine math.
#
# Difficulty scaling (scope point #2): v1 is solo-in-a-guild-owned-world, so it
# scales by the guild's opted-in roster count (GuildManager.current.member_count()).
# There is no live-presence concept yet — that is the time-gated follow-up.
#
# This is a single-player-testable slice (scope #4): one player defends the
# guild structure, scaled by roster size, no real multiplayer session. Time-gating
# (Sat/Sun window) is deliberately NOT built here (scope #5).
# =============================================================================

# Re-point the lane end at the guild structure instead of the crate origin.
const GUILD_STRUCTURE_POS := Vector3(0, 0, 0)

# Region for the guild-owned world (overrides base "stonewarren" default when 0).
const GUILD_REGION := "guild_house"

func _ready() -> void:
	# Mirror the base constructor's no-op; real config happens in configure().
	# Override the lane endpoint so enemies march on the guild structure.
	_lane_end = GUILD_STRUCTURE_POS
	_lane_start = Vector3(0, 0, 18)


# -----------------------------------------------------------------------------
# CONFIG — reuse base configure() then re-apply guild-world specifics.
# -----------------------------------------------------------------------------

func configure(opted_in_members: int, difficulty_tier: String, region_id: String,
		defender_team: Array, defender_elements: Array, wallet, rng: RandomNumberGenerator) -> void:
	# Fall back to the guild-owned world region when caller passes nothing.
	var r := region_id if region_id != "" else GUILD_REGION
	super.configure(opted_in_members, difficulty_tier, r, defender_team, defender_elements, wallet, rng)
	# Re-assert lane endpoints after super (super resets them in _reset_state).
	_lane_end = GUILD_STRUCTURE_POS
	_lane_start = Vector3(0, 0, 18)


# --- accessors / labels -------------------------------------------------------

func get_structure_world_pos() -> Vector3:
	return _lane_end


func get_structure_hp() -> float:
	return crate_hp


func get_structure_max_hp() -> float:
	return crate_max_hp


# Override the base "crate" wording so HUD/log reuse reads as a guild structure.
func get_defense_target_label() -> String:
	return "Guild Structure"
