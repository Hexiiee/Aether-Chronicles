extends SceneTree
class_name TestDeadStatRemediation

# =============================================================================
# PHASE 5a — DEAD-STAT REMEDIATION TESTS (Evasion + Luck)
#
# Validates the §5a work without touching the §8.4 damage math, the reaction
# system, or any Phase 1-4 system. Run live (scene mode, autoloads loaded):
#   var S = load("res://tests/test_dead_stat_remediation.gd")
#   S.run_all_tests()
# =============================================================================

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT 5a: DEAD-STAT REMEDIATION TESTS ===")
	print()

	test_evasion_rate()
	print()
	test_evasion_cap()
	print()
	test_dodged_hit_deals_zero()
	print()
	test_turn_order_lck_tiebreak()
	print()
	test_reward_scaling_bounded()
	print()

# -----------------------------------------------------------------------------
# TEST 1: Evasion fires at roughly the expected rate over many trials.
# EVA=250 -> 25% chance. 2000 seeded rolls; expect 22%-28%.
# -----------------------------------------------------------------------------

static func test_evasion_rate() -> void:
	print("--- Test 1: Evasion Rate (EVA=250, expect ~25%) ---")
	var eva := 250
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260804
	var trials := 2000
	var dodged := 0
	for i in trials:
		if BattleCalculator.roll_evasion(eva, rng):
			dodged += 1
	var rate := float(dodged) / float(trials)
	assert_true(rate > 0.22 and rate < 0.28,
		"EVA=250 dodge rate %.1f%% is near 25%% (not 0%% or 100%%)" % [rate * 100.0])
	print("✓ EVA=250 dodge rate = %.1f%% over %d rolls (target ~25%%)" % [rate * 100.0, trials])

# -----------------------------------------------------------------------------
# TEST 2: Evasion chance is capped at 25% even at very high EVA.
# -----------------------------------------------------------------------------

static func test_evasion_cap() -> void:
	print("--- Test 2: Evasion Cap (never exceeds 25%) ---")
	assert_equals(BattleCalculator.get_evasion_chance(0), 0.0, "EVA=0 -> 0%")
	assert_equals(BattleCalculator.get_evasion_chance(100), 0.10, "EVA=100 -> 10%")
	assert_equals(BattleCalculator.get_evasion_chance(250), 0.25, "EVA=250 -> 25%")
	assert_equals(BattleCalculator.get_evasion_chance(500), 0.25, "EVA=500 caps at 25%")
	assert_equals(BattleCalculator.get_evasion_chance(99999), 0.25, "EVA=99999 caps at 25%")
	print("✓ Evasion chance clamped to MAX_EVASION_CHANCE (0.25) at high EVA")

# -----------------------------------------------------------------------------
# TEST 3: A dodged hit deals exactly 0 damage and applies no reaction status.
# Exercises BOTH branches of resolve_hit deterministically via seeded RNG.
# -----------------------------------------------------------------------------

static func test_dodged_hit_deals_zero() -> void:
	print("--- Test 3: Dodged Hit -> 0 Damage, No Reaction Status ---")
	var atk := {"ATK": 120}
	var def := {"DEF": 75}
	var cc := BattleCalculator.get_crit_chance(105)
	var cd := BattleCalculator.get_crit_damage(105)
	var synergy := 0.0
	var chance := BattleCalculator.get_evasion_chance(250)  # 0.25

	var saw_dodge := false
	var saw_hit := false
	for s in range(1, 250):
		var rng = RandomNumberGenerator.new()
		rng.seed = s
		var first := rng.randf()          # first roll this seed will produce
		var rng2 = RandomNumberGenerator.new()
		rng2.seed = s                     # replay identical stream
		var res = BattleCalculator.resolve_hit(atk, def, 1.0,
			ElementData.Element.PYRE, ElementData.Element.TERRA,
			cc, cd, synergy, 250, rng2)
		if first < chance:
			assert_true(res["dodged"], "seed %d: roll < chance must be a dodge" % s)
			assert_equals(res["damage"], 0.0, "seed %d: dodged hit deals exactly 0 damage" % s)
			assert_false(res.has("reaction_mult"), "seed %d: dodged hit applies no reaction status" % s)
			saw_dodge = true
		else:
			assert_false(res["dodged"], "seed %d: roll >= chance must be a normal hit" % s)
			assert_true(res["damage"] > 0.0, "seed %d: normal hit deals > 0 damage" % s)
			saw_hit = true
	assert_true(saw_dodge and saw_hit, "both dodge and hit branches were exercised")
	print("✓ Dodged hits deal 0 damage; non-dodged hits deal > 0; no reaction status on dodge")

# -----------------------------------------------------------------------------
# TEST 4: On an SPD tie, turn order follows LCK, not build/append order.
# Player team is appended first, so the OLD code would favour the player on a
# tie. Here the enemy has HIGHER LCK, so it must act first.
# -----------------------------------------------------------------------------

static func test_turn_order_lck_tiebreak() -> void:
	print("--- Test 4: SPD Tie Resolved by LCK (not build order) ---")
	var cm = CombatManager.new()

	var h_player = HeroData.new()
	h_player.primary_element = ElementData.Element.LUX
	var h_enemy = HeroData.new()
	h_enemy.primary_element = ElementData.Element.UMBRA

	var u_player = cm._create_unit(h_player, CombatManager.Team.PLAYER, 0, 1)
	var u_enemy = cm._create_unit(h_enemy, CombatManager.Team.ENEMY, 0, 1)

	# Force identical SPD, different LCK. Player built/added first (lower LCK).
	u_player.spd = 100
	u_player.lck = 50
	u_enemy.spd = 100
	u_enemy.lck = 200

	cm.player_team.clear()
	cm.player_team.append(u_player)
	cm.enemy_team.clear()
	cm.enemy_team.append(u_enemy)
	cm._generate_turn_order()

	assert_equals(cm.turn_order[0].lck, 200,
		"higher-LCK unit (enemy, built second) acts first on an SPD tie")
	assert_equals(cm.turn_order[0].team, CombatManager.Team.ENEMY,
		"turn order follows LCK, not append/build order")
	print("✓ SPD tie -> higher LCK (enemy, appended second) wins the tie, not the first-built unit")

# -----------------------------------------------------------------------------
# TEST 5: Luck reward scaling is sane and bounded.
# No negative rewards, saturates at +25%, no runaway at very high LCK.
# -----------------------------------------------------------------------------

static func test_reward_scaling_bounded() -> void:
	print("--- Test 5: Luck Reward Scaling Bounded ---")
	# Below floor -> multiplier 1.0 (no penalty / no negative reward)
	var low := BattleCalculator.get_luck_reward_multiplier([0, 0, 0, 0])
	assert_equals(low, 1.0, "avg LCK 0 -> 1.0x (no negative reward)")
	# At the floor (85) -> 1.0x
	var floor_mul := BattleCalculator.get_luck_reward_multiplier([85, 85, 85, 85])
	assert_equals(floor_mul, 1.0, "avg LCK 85 (floor) -> 1.0x")
	# Mid (120) -> (120-85)/220 = 0.159 -> 1.159x (below saturation; proves
	# the default spread does NOT auto-collect the max bonus)
	var mid := BattleCalculator.get_luck_reward_multiplier([120, 120, 120, 120])
	assert_near(mid, 1.159, 0.001, "avg LCK 120 -> ~1.159x (not yet saturated)")
	# Saturation (140) -> 1.25x; requires deliberate LCK investment
	var sat := BattleCalculator.get_luck_reward_multiplier([140, 140, 140, 140])
	assert_equals(sat, 1.25, "avg LCK 140 (saturation) -> 1.25x")
	# Very high -> still capped at 1.25x (no runaway)
	var high := BattleCalculator.get_luck_reward_multiplier([9999, 9999, 9999, 9999])
	assert_equals(high, 1.25, "avg LCK 9999 -> capped 1.25x")
	# scale_reward monotonic & never negative for a positive base
	assert_equals(BattleCalculator.scale_reward(100, [0, 0]), 100, "base 100, low LCK -> 100")
	assert_equals(BattleCalculator.scale_reward(100, [140, 140]), 125, "base 100, saturated LCK -> 125")
	assert_true(BattleCalculator.scale_reward(50, [9999, 9999]) >= 0, "scaled reward never negative")
	# Sanity: never below the base reward and never above base * 1.25
	var s_lo := BattleCalculator.scale_reward(200, [10, 10])
	var s_hi := BattleCalculator.scale_reward(200, [9999, 9999])
	assert_true(s_lo >= 200, "reward never drops below base")
	assert_equals(s_hi, 250, "reward saturates at base * 1.25")
	print("✓ Luck reward multiplier in [1.0, 1.25]; bounded, never negative")

# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as the other Phase suites)
# -----------------------------------------------------------------------------

static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1

static func assert_near(actual, expected, tolerance, message: String) -> void:
	if abs(actual - expected) > tolerance:
		_failed += 1
		push_error("ASSERT NEAR FAILED: " + message + " (got " + str(actual) + ", expected ~" + str(expected) + ")")
	else:
		_passed += 1

static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT TRUE FAILED: " + message)
	else:
		_passed += 1

static func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FALSE FAILED: " + message)
	else:
		_passed += 1
