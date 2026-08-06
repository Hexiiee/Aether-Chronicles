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
	print("--- Test 1: Basic neutral, no crit, no synergy (Proportional DEF) ---")
	# ATK=100, coeff=1.0, PYRE vs PYRE (elem=1.0), CRT=50 -> critChance=0.05, critDmg=1.5
	# base=100, crit term=(1 + 0.05*(1.5-1.0))=1.025, pre=102.5
	# mitigation = 20/(20+600) = 20/620 = 0.03226
	# final = 102.5 * (1 - 0.03226) = 102.5 * 0.96774 = 99.194
	var d = _calc(100, 20, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 50, 0.0)
	assert_approx(d, 99.194, "basic neutral proportional DEF = 99.194")
	print("PASS")


static func test_advantage_crit_synergy() -> void:
	print("--- Test 2: Element advantage + crit + 3-hero resonance (Proportional DEF) ---")
	# ATK=100, coeff=1.0, PYRE vs TERRA (elem=1.25), CRT=120 -> chance=0.12, dmg=1.6
	# synergy=0.20 (3 same element, new rate). base=100, crit term=(1+0.12*(1.6-1.0))=1.072
	# pre=100*1.25*1.072*1.20 = 160.8
	# mitigation = 30/(30+600) = 30/630 = 0.04762
	# final = 160.8 * 0.95238 = 153.143
	var d = _calc(100, 30, 1.0, ElementData.Element.PYRE, ElementData.Element.TERRA, 120, 0.20)
	assert_approx(d, 153.143, "advantage+crit+synergy proportional DEF = 153.143")
	print("PASS")


static func test_soft_floor_high_def() -> void:
	print("--- Test 3: 25%-of-raw soft floor (extreme DEF=2400 with proportional formula) ---")
	# ATK=100, coeff=1.0, PYRE vs PYRE (1.0), CRT=50 -> critChance=0.05, critDmg=1.5
	# pre=102.5
	# DEF=2400: mitigation=2400/3000=0.80 -> post=102.5*0.20=20.5 -> floor=102.5*0.25=25.625
	# final = max(20.5, 25.625, 1.0) = 25.625 (floor activates)
	var d = _calc(100, 2400, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 50, 0.0)
	assert_approx(d, 25.625, "damage floors at 25% of raw (25.625) with extreme DEF=2400")
	print("PASS")


static func test_crit_chance_clamp() -> void:
	print("--- Test 4: Crit chance clamped to 75% + CritDamage 2.5x cap ---")
	# CRT=2000: chance clamped to 0.75; critDmg raw=11.0 but capped at 2.5
	# ATK=100, coeff=1.0, PYRE vs PYRE, DEF=0, synergy=0
	# crit term=(1+0.75*(2.5-1.0))=1+0.75*1.5=2.125, pre=212.5
	# mitigation=0/(0+600)=0.0 -> final=212.5
	var d = _calc(100, 0, 1.0, ElementData.Element.PYRE, ElementData.Element.PYRE, 2000, 0.0)
	assert_approx(d, 212.5, "crit chance clamped 0.75, critDmg capped 2.5 -> damage 212.5")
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
	print("--- Test 6: SynergyBonus from same-element team resonance (updated rates) ---")
	# New resonance rates: 2 same=+10%, 3 same=+20%, 4 same=+35%
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.10, "2 same -> +10%")
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.20, "3 same -> +20%")
	assert_approx(BattleCalculator.get_same_element_resonance_bonus([ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]), 0.35, "4 same -> +35%")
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
