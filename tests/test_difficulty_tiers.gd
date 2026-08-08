extends SceneTree

# ITEM 2 (design doc Section 24) — DIFFICULTY TIERS: live integration test.
# Mirrors test_kill_drop_rewards.gd / test_movement_abilities.gd: static
# run_all_tests() + assert helpers, driven by the _live_count_runner scene.
# DifficultyManager / RewardManager / DungeonManager / RegionData are global
# class_names (registered in the script-class cache).

# Deterministic RNG for exact drop assertions in the reward-flow test.
class ScriptedRNG:
	extends RefCounted
	var _queue: Array = []
	func push(values: Array) -> void:
		_queue.append_array(values)
	func randf() -> float:
		if _queue.is_empty():
			return 0.0
		return _queue.pop_front()


# Lightweight stand-in for the player_flags store (ElementDiscoveryManager),
# so Hard-unlock persistence can be tested without touching the save file.
class ScriptedFlags:
	extends RefCounted
	var _flags: Dictionary = {}
	func get_flag(name: String, default: bool = false) -> bool:
		return _flags.get(name, default)
	func set_flag(name: String, value: bool) -> void:
		_flags[name] = value


static var _passed: int = 0
static var _failed: int = 0

# DifficultyManager is preloaded (not referenced by global class_name) so the
# suite runs under headless without requiring a fresh editor script-class
# cache scan. RewardManager/RegionData/DungeonManager are already cached.
const DifficultyManager = preload("res://scripts/systems/difficulty_manager.gd")


func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


static func _miss_rng() -> ScriptedRNG:
	var r := ScriptedRNG.new()
	r.push([0.99, 0.99])
	return r


static func run_all_tests() -> void:
	print("=== CHECKPOINT 24: DIFFICULTY TIERS ===")
	print()
	_test_default_normal()
	_test_hard_locked()
	_test_unlock()
	_test_multipliers_normal()
	_test_multipliers_hard()
	_test_effective_hazard()
	_test_enemy_stat_scaling()
	_test_reward_flows_to_rewards()
	_test_nightmare_unlocked()
	_test_combat_manager_applies_tier()
	_test_gamemanager_plumbing()


static func _test_default_normal() -> void:
	print("T1 default Easy + Normal always available")
	var flags := ScriptedFlags.new()
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(tiers.size() == 2, "Easy + Normal available by default (got %d)" % tiers.size())
	_assert(tiers.has("Easy"), "Easy available by default")
	_assert(tiers.has("Normal"), "Normal available by default")


static func _test_hard_locked() -> void:
	print("T2 Hard locked initially")
	var flags := ScriptedFlags.new()
	_assert(not DifficultyManager.is_hard_unlocked("emberhold", flags), "Hard not unlocked initially")
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(not tiers.has("Hard"), "Hard not in selectable tiers")


static func _test_unlock() -> void:
	print("T3 Hard unlocks after first Normal clear")
	var flags := ScriptedFlags.new()
	DifficultyManager.unlock_hard("emberhold", flags)
	_assert(DifficultyManager.is_hard_unlocked("emberhold", flags), "Hard unlocked after unlock call")
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(tiers.has("Hard"), "Hard now selectable")
	_assert(tiers.size() == 3, "Easy + Normal + Hard selectable after Hard unlock (got %d)" % tiers.size())
	_assert(not DifficultyManager.is_hard_unlocked("mirrorfen", flags), "other dungeon still locked")


static func _test_multipliers_normal() -> void:
	print("T4 Normal multipliers = 1.0")
	_assert(DifficultyManager.get_enemy_stat_multiplier("Normal") == 1.0, "Normal enemy 1.0")
	_assert(DifficultyManager.get_hazard_multiplier("Normal") == 1.0, "Normal hazard 1.0")
	_assert(DifficultyManager.get_reward_multiplier("Normal") == 1.0, "Normal reward 1.0")


static func _test_multipliers_hard() -> void:
	print("T5 Hard multipliers")
	_assert(abs(DifficultyManager.get_enemy_stat_multiplier("Hard") - 1.25) < 0.0001, "Hard enemy 1.25")
	_assert(abs(DifficultyManager.get_hazard_multiplier("Hard") - 1.25) < 0.0001, "Hard hazard 1.25")
	_assert(abs(DifficultyManager.get_reward_multiplier("Hard") - 1.5) < 0.0001, "Hard reward 1.5")


static func _test_effective_hazard() -> void:
	print("T6 effective hazard intensity = base * haz mult")
	# emberhold is non-hidden -> Phase 4 hazard tier 0 -> base intensity 1.0.
	var base: float = 1.0
	_assert(abs(DifficultyManager.get_effective_hazard_intensity(base, "Normal") - base) < 0.0001, "Normal keeps base intensity")
	_assert(abs(DifficultyManager.get_effective_hazard_intensity(base, "Hard") - base * 1.25) < 0.0001, "Hard = base * 1.25")


static func _test_enemy_stat_scaling() -> void:
	print("T7 Hard scales enemy stats by 1.25 (player untouched)")
	var stats: Dictionary = {"HP": 100, "ATK": 40, "DEF": 80}
	var normal_stats: Dictionary = DifficultyManager.apply_enemy_stat_multiplier(stats, "Normal")
	_assert(normal_stats["HP"] == 100 and normal_stats["ATK"] == 40, "Normal leaves stats unchanged")
	var hard_stats: Dictionary = DifficultyManager.apply_enemy_stat_multiplier(stats, "Hard")
	_assert(hard_stats["HP"] == 125, "Hard HP 100*1.25=125, got %d" % hard_stats["HP"])
	_assert(hard_stats["ATK"] == 50, "Hard ATK 40*1.25=50, got %d" % hard_stats["ATK"])
	_assert(hard_stats["DEF"] == 100, "Hard DEF 80*1.25=100, got %d" % hard_stats["DEF"])


static func _test_reward_flows_to_rewards() -> void:
	print("T8 Hard reward mult flows into RewardManager")
	var normal_drop: Dictionary = RewardManager.roll_kill_drop("emberhold", false, DifficultyManager.get_reward_multiplier("Normal"), [], _miss_rng(), {})
	var hard_drop: Dictionary = RewardManager.roll_kill_drop("emberhold", false, DifficultyManager.get_reward_multiplier("Hard"), [], _miss_rng(), {})
	_assert(normal_drop.currency == 8, "Normal tier1 currency 8, got %d" % normal_drop.currency)
	_assert(hard_drop.currency == 12, "Hard tier1 currency 12 (8*1.5), got %d" % hard_drop.currency)


static func _test_nightmare_unlocked() -> void:
	print("T9 Nightmare present and gated behind Hard clear")
	_assert(DifficultyManager.TIERS.has("Nightmare"), "Nightmare present in TIERS")
	_assert(DifficultyManager.TIERS.has("Philippines"), "Philippines (flavour) present in TIERS")
	_assert(DifficultyManager.TIERS.size() == 5, "Easy/Normal/Hard/Nightmare/Philippines (got %d)" % DifficultyManager.TIERS.size())
	var flags := ScriptedFlags.new()
	_assert(not DifficultyManager.is_nightmare_unlocked("emberhold", flags), "Nightmare locked before Hard clear")
	DifficultyManager.unlock_hard("emberhold", flags)
	_assert(not DifficultyManager.is_nightmare_unlocked("emberhold", flags), "Nightmare still locked after only Hard clear")
	DifficultyManager.unlock_nightmare("emberhold", flags)
	var tiers := DifficultyManager.selectable_tiers("emberhold", flags)
	_assert(tiers.has("Nightmare"), "Nightmare selectable after Nightmare unlock")
	_assert(tiers.has("Philippines"), "Philippines selectable after Nightmare unlock")


static func _make_tier_probe() -> Resource:
	var h := HeroData.new()
	h.id = "tier_probe"
	h.display_name = "TierProbe"
	h.primary_element = ElementData.Element.TERRA
	h.secondary_element = HeroData.NONE_ELEMENT
	h.skills = []
	return h


## T10 — INTEGRATION: the difficulty tier is wired into CombatManager._create_unit.
## Build the SAME enemy on Normal and on Hard and assert the Hard enemy unit
## actually comes out with higher stats, while the player is untouched.
static func _test_combat_manager_applies_tier() -> void:
	print("T10 CombatManager._create_unit scales enemy stats by tier")
	const CombatManager = preload("res://scripts/systems/combat_manager.gd")

	var player_hero: Resource = _make_tier_probe()
	var enemy_hero: Resource = _make_tier_probe()

	# --- Normal run ---
	var cm_n := CombatManager.new()
	cm_n.cadence_enabled = false
	cm_n.start_combat([player_hero], [enemy_hero], 1, "", "Normal")
	var normal_player: Dictionary = cm_n.player_team[0]
	var normal_enemy: Dictionary = cm_n.enemy_team[0]

	# --- Hard run (same heroes, same level, same region) ---
	var cm_h := CombatManager.new()
	cm_h.cadence_enabled = false
	cm_h.start_combat([player_hero], [enemy_hero], 1, "", "Hard")
	var hard_player: Dictionary = cm_h.player_team[0]
	var hard_enemy: Dictionary = cm_h.enemy_team[0]

	# Enemy stats must scale up on Hard.
	_assert(hard_enemy["difficulty_tier"] == "Hard", "Hard enemy records its tier")
	_assert(hard_enemy["difficulty_mult"] > 1.0, "Hard enemy carries a >1.0 difficulty mult")
	_assert(hard_enemy["atk"] > normal_enemy["atk"], "Hard enemy ATK higher than Normal (got %d vs %d)" % [hard_enemy["atk"], normal_enemy["atk"]])
	_assert(hard_enemy["max_hp"] > normal_enemy["max_hp"], "Hard enemy HP higher than Normal (got %d vs %d)" % [hard_enemy["max_hp"], normal_enemy["max_hp"]])
	_assert(hard_enemy["def"] > normal_enemy["def"], "Hard enemy DEF higher than Normal (got %d vs %d)" % [hard_enemy["def"], normal_enemy["def"]])

	# Player stats must be identical regardless of tier (tier only scales enemies).
	_assert(hard_player["atk"] == normal_player["atk"], "player ATK unchanged by tier")
	_assert(hard_player["max_hp"] == normal_player["max_hp"], "player HP unchanged by tier")
	_assert(hard_player["difficulty_mult"] == 1.0, "player difficulty_mult stays 1.0")

	cm_n.free()
	cm_h.free()


## T11 — INTEGRATION: the difficulty plumbing on the live GameManager autoload.
## Covers (a) set_selected_difficulty clamps to unlocked tiers and records the
## last-played tier, and (b) _on_dungeon_cleared unlocks Hard on any clear and
## Nightmare/Philippines after a Hard clear (Section 24.3). Runs against the real
## autoload so the flag store is the production one.
static func _test_gamemanager_plumbing() -> void:
	print("T11 GameManager wires difficulty unlock + selected tier")
	var gm = Engine.get_main_loop().root.get_node_or_null("GameManager")
	_assert(gm != null, "GameManager autoload present")
	if gm == null:
		return

	var dungeon := "test_wiring_dungeon"
	# Start clean: force both gates locked so the assertions are order-independent
	# and don't depend on a prior run's persisted flags.
	gm.set_player_flag(DifficultyManager._hard_flag(dungeon), false)
	gm.set_player_flag(DifficultyManager._nightmare_flag(dungeon), false)
	_assert(not DifficultyManager.is_hard_unlocked(dungeon, gm), "Hard starts locked")

	# An unearned tier is rejected and falls back to Normal.
	gm.set_selected_difficulty("Hard", dungeon)
	_assert(gm.get_selected_difficulty() == "Normal", "unearned Hard clamped to Normal")

	# A Normal clear unlocks Hard (Nightmare stays locked).
	gm.set_selected_difficulty("Normal", dungeon)
	_assert(gm.get_selected_difficulty() == "Normal", "Normal accepted")
	_assert(gm.last_played_difficulty == "Normal", "last-played records Normal")
	gm._on_dungeon_cleared(dungeon)
	_assert(DifficultyManager.is_hard_unlocked(dungeon, gm), "Hard unlocked after a clear")
	_assert(not DifficultyManager.is_nightmare_unlocked(dungeon, gm), "Nightmare NOT unlocked after Normal clear")

	# Hard is now selectable.
	gm.set_selected_difficulty("Hard", dungeon)
	_assert(gm.get_selected_difficulty() == "Hard", "earned Hard accepted")

	# A Hard clear unlocks Nightmare + Philippines.
	gm._on_dungeon_cleared(dungeon)
	_assert(DifficultyManager.is_nightmare_unlocked(dungeon, gm), "Nightmare unlocked after Hard clear")
