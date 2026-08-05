extends SceneTree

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
	print("=== CHECKPOINT 2: DAMAGE FORMULA TESTS ===")
	print()

	test_basic_neutral()
	print()

	test_advantage_crit_synergy()
	print()

	test_soft_floor_high_def()
	print()

	test_crit_chance_clamp()
	print()

	test_crit_damage_minus_one()
	print()

	test_team_resonance()


# -----------------------------------------------------------------------------
# Drive BattleCalculator.calculate_damage with explicit inputs so the formula
# is locked to known outputs. Crit chance/damage come from the real helpers
# (BattleCalculator.get_crit_chance / get_crit_damage) to also lock those.
# -----------------------------------------------------------------------------

static func _calc(atk: int, def: int, coeff: float, atk_elem: int, def_elem: int, crt: int, synergy: float) -> float:
	var attacker_stats = {"ATK": atk, "DEF": def}
	var defender_stats = {"ATK": atk, "DEF": def}
	var crit_chance = BattleCalculator.get_crit_chance(crt)
	var crit_damage = BattleCalculator.get_crit_damage(crt)
	return BattleCalculator.calculate_damage(
		attacker_stats, defender_stats, coeff, atk_elem, def_elem, crit_chance, crit_damage, synergy
	)


static func test_basic_neutral() -> void:
	print("--- Test 1: Basic neutral, no crit, no synergy ---")
	# ATK=100, coeff=1.0, PYRE vs PYRE (elem=1.0), CRT=50 -> critChance=0.05, critDmg=1.5
	# base=100, crit term=(1 + 0.05*0.5)=1.025, pre=102.5, def=20*0.5=10
	# post=92.5, floor=25.625 -> max = 92.5
	var d = _calc(100, 20, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 50, 0.0)
	assert_approx(d, 92.5, "basic neutral damage = 92.5")
	print("PASS")


static func test_advantage_crit_synergy() -> void:
	print("--- Test 2: Element advantage + crit + 3-hero resonance ---")
	# ATK=100, coeff=1.0, PYRE vs TERRA (elem=1.25), CRT=120 -> chance=0.12, dmg=1.6
	# synergy=0.30 (3 same element). base=100, crit term=(1+0.12*0.6)=1.072
	# pre=100*1.25*1.072*1.30 = 174.2, def=30*0.5=15, post=159.2, floor=43.55 -> 159.2
	var d = _calc(100, 30, 1.0, ElementData.Element.PYRE, ElementData.Element.TERRA, 120, 0.30)
	assert_approx(d, 159.2, "advantage+crit+synergy damage = 159.2 (uses real 1.25 matrix lookup)")
	print("PASS")


static func test_soft_floor_high_def() -> void:
	print("--- Test 3: 25%-of-raw soft floor (very high DEF) ---")
	# ATK=100, coeff=1.0, PYRE vs PYRE (1.0), CRT=50, DEF=1000 -> def=500
	# pre=102.5, post=-397.5, floor=102.5*0.25=25.625 -> max = 25.625 (NOT 0/negative)
	var d = _calc(100, 1000, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 50, 0.0)
	assert_approx(d, 25.625, "damage floors at 25% of raw (25.625), never <= 0")
	print("PASS")


static func test_crit_chance_clamp() -> void:
	print("--- Test 4: Crit chance clamped to 75% ---")
	# CRT=2000 -> clamp(2.0, 0, 0.75)=0.75; critDmg=1.5+(2000-100)*0.005=11.0
	# ATK=100, coeff=1.0, PYRE vs PYRE, DEF=0, synergy=0
	# crit term=(1+0.75*10)=8.5, pre=850.0, post=850.0
	# If unclamped (chance=2.0) pre would be 2100.0, so this locks the clamp.
	var d = _calc(100, 0, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 2000, 0.0)
	assert_approx(d, 850.0, "crit chance clamped to 0.75 -> damage 850.0, not 2100.0")
	print("PASS")


static func test_crit_damage_minus_one() -> void:
	print("--- Test 5: Crit term uses (CritDamage - 1.0), not raw CritDamage ---")
	# CRT=100 -> chance=0.10, critDmg=1.5. ATK=100, coeff=1.0, PYRE vs PYRE, DEF=0
	# crit term=(1 + 0.10*0.5)=1.05, pre=105.0
	# If the -1.0 were omitted (term=1+0.10*1.5=1.15) pre would be 115.0.
	var d = _calc(100, 0, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 100, 0.0)
	assert_approx(d, 105.0, "crit term uses (critDmg-1.0) -> damage 105.0, not 115.0")
	print("PASS")


static func test_team_resonance() -> void:
	print("--- Test 6: SynergyBonus from same-element team resonance ---")
	# Locks point 4: synergy is computed from team composition, not hardcoded 0.0.
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.15, "2 same -> +15%")
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.30, "3 same -> +30%")
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.50, "4 same -> +50%")
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.TERRA]), 0.0, "no same-element pair -> 0%")
	print("PASS")


# -----------------------------------------------------------------------------
# Assertion helpers (SceneTree suite style; floats use a tolerance)
# -----------------------------------------------------------------------------

static func assert_approx(actual: float, expected: float, message: String, tol := 0.001) -> void:
	if abs(actual - expected) > tol:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1

static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1

static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1

static func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1
