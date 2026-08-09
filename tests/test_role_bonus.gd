extends SceneTree
class_name TestRoleBonus

# =============================================================================
# B3 — ROLE BONUS MODEL (Section 2.4 "Role Bonus" component of SynergyBonus)
#
# Proves the role-diversity synergy computes correctly, and that
# get_total_synergy_bonus stays at the resonance-only value when no roles are
# supplied (inert until role data exists, preserving current balance).
#
# Run: --script res://tests/test_role_bonus.gd
# (SceneTree test; pure static math, no autoloads, no tree access.)
# =============================================================================

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== ROLE BONUS TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT B3: ROLE BONUS MODEL TESTS ===")
	print()
	test_empty_roles_zero()
	print()
	test_role_diversity_bonus()
	print()
	test_role_bonus_from_elements()
	print()
	test_total_synergy_inert_without_roles()
	print()

# -----------------------------------------------------------------------------
# TEST 1: no role data -> 0.0 (preserves current balance).
# -----------------------------------------------------------------------------

static func test_empty_roles_zero() -> void:
	print("--- Test 1: no role data -> 0.0 ---")
	assert_approx(BattleCalculator.get_role_bonus([]), 0.0, "empty team_roles -> 0.0")
	assert_approx(BattleCalculator.get_role_bonus_from_elements([]), 0.0, "empty team_elements -> 0.0")
	print("✓ No role data yields 0.0 (current balance unchanged)")

# -----------------------------------------------------------------------------
# TEST 2: role-diversity synergy. 1 distinct role -> 0%; each added distinct
# role adds ROLE_BONUS_STEP (+5%), capped at ROLE_BONUS_MAX (+15% / 4 roles).
# -----------------------------------------------------------------------------

static func test_role_diversity_bonus() -> void:
	print("--- Test 2: role diversity synergy ---")
	var A = BattleCalculator.CombatRole.ROLE_ATTACK
	var D = BattleCalculator.CombatRole.ROLE_DEFENSE
	var S = BattleCalculator.CombatRole.ROLE_SUPPORT
	var U = BattleCalculator.CombatRole.ROLE_UTILITY
	assert_approx(BattleCalculator.get_role_bonus([A, A]), 0.0, "1 distinct role -> 0.0")
	assert_approx(BattleCalculator.get_role_bonus([A, D]), 0.05, "2 distinct roles -> +5%")
	assert_approx(BattleCalculator.get_role_bonus([A, D, S]), 0.10, "3 distinct roles -> +10%")
	assert_approx(BattleCalculator.get_role_bonus([A, D, S, U]), 0.15, "4 distinct roles -> +15% (cap)")
	# Extra heroes of already-seen roles do not increase the bonus.
	assert_approx(BattleCalculator.get_role_bonus([A, A, D, D, S, S, U, U]), 0.15, "duplicates do not exceed cap")
	print("✓ Role diversity: +5% per extra role, capped at +15%")

# -----------------------------------------------------------------------------
# TEST 3: element-derived role bonus matches an equivalent explicit role array.
# -----------------------------------------------------------------------------

static func test_role_bonus_from_elements() -> void:
	print("--- Test 3: get_role_bonus_from_elements (element-derived roles) ---")
	# Pyre(Attack), Terra(Defense), Aqua(Support), Ventus(Utility) -> 4 roles -> +15%
	var four := [
		ElementData.Element.PYRE,
		ElementData.Element.TERRA,
		ElementData.Element.AQUA,
		ElementData.Element.VENTUS,
	]
	assert_approx(BattleCalculator.get_role_bonus_from_elements(four), 0.15, "4 distinct element-roles -> +15%")
	# Three Pyre (all Attack) -> 1 role -> 0.0
	var mono := [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]
	assert_approx(BattleCalculator.get_role_bonus_from_elements(mono), 0.0, "single element-role -> 0.0")
	print("✓ Element-derived roles match explicit role arrays")

# -----------------------------------------------------------------------------
# TEST 4: get_total_synergy_bonus is resonance-only when no roles are supplied
# (the historical contract), so existing balance/tests are untouched.
# -----------------------------------------------------------------------------

static func test_total_synergy_inert_without_roles() -> void:
	print("--- Test 4: get_total_synergy_bonus inert without roles ---")
	var team := [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.AQUA]
	var resonance := BattleCalculator.get_same_element_resonance_bonus(team)
	# Element-only call (old contract) -> equals resonance, role bonus 0.0.
	assert_approx(BattleCalculator.get_total_synergy_bonus(team), resonance, "no role arg -> resonance only")
	# Explicit empty role array -> also resonance only.
	assert_approx(BattleCalculator.get_total_synergy_bonus(team, []), resonance, "empty roles -> resonance only")
	# With roles supplied, the bonus activates on top of resonance.
	var with_roles := BattleCalculator.get_total_synergy_bonus(team, [
		BattleCalculator.CombatRole.ROLE_ATTACK,
		BattleCalculator.CombatRole.ROLE_ATTACK,
		BattleCalculator.CombatRole.ROLE_SUPPORT,
	])
	assert_approx(with_roles, resonance + 0.05, "with roles -> resonance + role bonus")
	print("✓ get_total_synergy_bonus: inert by default, activates when roles supplied")

# -----------------------------------------------------------------------------
# Assertion helper
# -----------------------------------------------------------------------------

static func assert_approx(actual: float, expected: float, message: String) -> void:
	if abs(actual - expected) > 0.0001:
		_failed += 1
		push_error("ASSERT APPROX FAILED: " + message + " (got " + str(actual) + ", expected ~" + str(expected) + ")")
	else:
		_passed += 1
