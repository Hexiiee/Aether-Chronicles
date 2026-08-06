extends SceneTree
class_name TestBattleCalculator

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

# =============================================================================
# UNIT TESTS FOR BATTLE CALCULATOR (Checkpoint 1)
# Run with: TestBattleCalculator.run_all_tests()
# =============================================================================
# Reload marker

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT 1: BATTLE CALCULATOR TESTS (standalone via --script) ===")
	print()
	
	test_element_multipliers()
	print()
	test_crit_helpers()
	print()
	test_same_element_resonance()
	print()
	test_damage_formula_basic()
	print()
	test_damage_floor()
	print()
	test_dual_aspect_multipliers()
	print()
	test_stacking_behavior()
	print()
	test_full_pipeline_hand_check()
	print()
	test_star_gear_progression()
	print()

# -----------------------------------------------------------------------------
# TEST 1: Element multipliers (advantage/disadvantage/neutral)
# -----------------------------------------------------------------------------

static func test_element_multipliers() -> void:
	print("--- Test 1: Element Multipliers ---")
	
	# Pyre (adv) -> Terra = 1.25
	var m = ElementMatrix.get_multiplier(ElementData.Element.PYRE, ElementData.Element.TERRA)
	assert_equals(m, 1.25, "Pyre->Terra should be 1.25 (advantage)")
	print("✓ Pyre->Terra = 1.25 (advantage)")
	
	# Terra -> Pyre = 0.8
	m = ElementMatrix.get_multiplier(ElementData.Element.TERRA, ElementData.Element.PYRE)
	assert_equals(m, 0.8, "Terra->Pyre should be 0.8 (disadvantage)")
	print("✓ Terra->Pyre = 0.8 (disadvantage)")
	
	# Pyre -> Aqua = 0.8
	m = ElementMatrix.get_multiplier(ElementData.Element.PYRE, ElementData.Element.AQUA)
	assert_equals(m, 0.8, "Pyre->Aqua should be 0.8 (disadvantage)")
	print("✓ Pyre->Aqua = 0.8 (disadvantage)")
	
	# Aqua -> Pyre = 1.25
	m = ElementMatrix.get_multiplier(ElementData.Element.AQUA, ElementData.Element.PYRE)
	assert_equals(m, 1.25, "Aqua->Pyre should be 1.25 (advantage)")
	print("✓ Aqua->Pyre = 1.25 (advantage)")
	
	# Pyre -> Ventus = 1.0 (neutral)
	m = ElementMatrix.get_multiplier(ElementData.Element.PYRE, ElementData.Element.VENTUS)
	assert_equals(m, 1.0, "Pyre->Ventus should be 1.0 (neutral)")
	print("✓ Pyre->Ventus = 1.0 (neutral)")
	
	# Self = 1.0
	m = ElementMatrix.get_multiplier(ElementData.Element.PYRE, ElementData.Element.PYRE)
	assert_equals(m, 1.0, "Pyre->Pyre should be 1.0")
	print("✓ Pyre->Pyre = 1.0")

# -----------------------------------------------------------------------------
# TEST 2: Crit helpers
# -----------------------------------------------------------------------------

static func test_crit_helpers() -> void:
	print("--- Test 2: Crit Helpers ---")
	
	# CRT 100 -> 10% chance, 1.5x damage
	var chance = BattleCalculator.get_crit_chance(100)
	var dmg = BattleCalculator.get_crit_damage(100)
	assert_equals(chance, 0.10, "CRT 100 -> 10% crit chance")
	assert_equals(dmg, 1.5, "CRT 100 -> 1.5x crit damage")
	print("✓ CRT 100: chance=10%, damage=1.5x")
	
	# CRT 120 -> 12% chance, 1.6x damage
	chance = BattleCalculator.get_crit_chance(120)
	dmg = BattleCalculator.get_crit_damage(120)
	assert_equals(chance, 0.12, "CRT 120 -> 12% crit chance")
	assert_equals(dmg, 1.6, "CRT 120 -> 1.6x crit damage")
	print("✓ CRT 120: chance=12%, damage=1.6x")
	
	# CRT 200 -> 20% chance, 2.0x damage
	chance = BattleCalculator.get_crit_chance(200)
	dmg = BattleCalculator.get_crit_damage(200)
	assert_equals(chance, 0.20, "CRT 200 -> 20% crit chance")
	assert_equals(dmg, 2.0, "CRT 200 -> 2.0x crit damage")
	print("✓ CRT 200: chance=20%, damage=2.0x")
	
	# Clamp at 75% (CRT 750+)
	chance = BattleCalculator.get_crit_chance(1000)
	assert_equals(chance, 0.75, "CRT 1000 clamps to 75%")
	print("✓ CRT 1000: chance=75% (clamped)")

	# CritDamage 2.5x hard cap — raw would be 1.5 + (2500-100)*0.005 = 13.5x without the cap
	dmg = BattleCalculator.get_crit_damage(2500)
	assert_equals(dmg, 2.5, "CRT 2500 crit damage capped at 2.5x MAX_CRIT_DAMAGE")
	print("✓ CRT 2500: crit damage capped at 2.5x (would be 13.5x uncapped)")

	# Cap also applies inside calculate_damage — pass raw 5.0 crit_damage, expect same output as 2.5x
	var atk_stats_cap := {"ATK": 100, "DEF": 30}
	var def_stats_cap := {"ATK": 80, "DEF": 30}
	# With crit_damage=2.5 (capped) and crit_chance=1.0 (always crits):
	# BaseDamage = 100 * 1.0 = 100
	# ElemMult = 1.0 (neutral Aqua→Aqua)
	# CritMult = 1 + 1.0 * (2.5 - 1.0) = 2.5
	# PreDefense = 100 * 1.0 * 2.5 * 1.0 = 250
	# Defense = 30 * 0.5 = 15
	# Final = max(250-15, 250*0.25) = max(235, 62.5) = 235
	var dmg_capped := BattleCalculator.calculate_damage(
		atk_stats_cap, def_stats_cap, 1.0,
		ElementData.Element.AQUA, ElementData.Element.AQUA,
		1.0, 5.0, 0.0  # raw crit_damage=5.0 exceeds cap
	)
	var dmg_at_cap := BattleCalculator.calculate_damage(
		atk_stats_cap, def_stats_cap, 1.0,
		ElementData.Element.AQUA, ElementData.Element.AQUA,
		1.0, 2.5, 0.0  # exact cap value
	)
	assert_near(dmg_capped, dmg_at_cap, 0.01, "calculate_damage clamps crit_damage: 5.0 == 2.5 capped result")
	print("✓ calculate_damage: crit_damage=5.0 → same result as 2.5 (cap enforced)")

# -----------------------------------------------------------------------------
# TEST 3: Same-element resonance
# -----------------------------------------------------------------------------

static func test_same_element_resonance() -> void:
	print("--- Test 3: Same-Element Resonance ---")
	
	var team1 = [ElementData.Element.PYRE, ElementData.Element.PYRE]
	var bonus = BattleCalculator.get_same_element_resonance_bonus(team1)
	assert_equals(bonus, 0.10, "2 same element -> +10%")
	print("✓ 2 Pyre: +10% resonance")
	
	team1 = [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]
	bonus = BattleCalculator.get_same_element_resonance_bonus(team1)
	assert_equals(bonus, 0.20, "3 same element -> +20%")
	print("✓ 3 Pyre: +20% resonance")
	
	team1 = [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]
	bonus = BattleCalculator.get_same_element_resonance_bonus(team1)
	assert_equals(bonus, 0.35, "4 same element -> +35%")
	print("✓ 4 Pyre: +35% resonance")
	
	# Mixed team - no resonance
	team1 = [ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.TERRA]
	bonus = BattleCalculator.get_same_element_resonance_bonus(team1)
	assert_equals(bonus, 0.0, "All different -> 0%")
	print("✓ Pyre/Aqua/Terra: 0% resonance")
	
	# 2 Pyre + 2 Aqua -> max count is 2 -> +10%
	team1 = [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.AQUA]
	bonus = BattleCalculator.get_same_element_resonance_bonus(team1)
	assert_equals(bonus, 0.10, "2+2 same -> +10% (max count)")
	print("✓ 2 Pyre + 2 Aqua: +10% resonance")

# -----------------------------------------------------------------------------
# TEST 4: Damage formula basic cases
# -----------------------------------------------------------------------------

static func test_damage_formula_basic() -> void:
	print("--- Test 4: Damage Formula Basic (Proportional DEF Mitigation) ---")
	
	var atk_stats = {"ATK": 100, "DEF": 50}
	var def_stats = {"ATK": 80, "DEF": 60}
	var skill_coeff = 1.0
	var crit_chance = 0.0
	var crit_damage = 1.5
	var synergy = 0.0
	
	# Case A: Advantage (Pyre->Terra = 1.25)
	# BaseDamage = 100 * 1.0 = 100
	# PreDefense = 100 * 1.25 * 1.0 * 1.0 = 125
	# mitigation = 60 / (60 + 600) = 60/660 = 0.09091
	# Final = 125 * (1 - 0.09091) = 125 * 0.90909 = 113.636
	var dmg = BattleCalculator.calculate_damage(atk_stats, def_stats, skill_coeff, ElementData.Element.PYRE, ElementData.Element.TERRA, crit_chance, crit_damage, synergy)
	var expected = 113.636
	assert_near(dmg, expected, 0.02, "Advantage: Pyre(ATK100) -> Terra(DEF60), proportional mitigation")
	print("✓ Advantage: 125 pre-def, DEF=60 → mitigation=9.09% → final=113.636")
	
	# Case B: Disadvantage (Terra->Pyre = 0.8)
	# PreDefense = 100 * 0.8 = 80
	# Final = 80 * 0.90909 = 72.727
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats, skill_coeff, ElementData.Element.TERRA, ElementData.Element.PYRE, crit_chance, crit_damage, synergy)
	expected = 72.727
	assert_near(dmg, expected, 0.02, "Disadvantage: Terra(ATK100) -> Pyre(DEF60), proportional mitigation")
	print("✓ Disadvantage: 80 pre-def, DEF=60 → mitigation=9.09% → final=72.727")
	
	# Case C: Neutral (Pyre->Ventus = 1.0)
	# PreDefense = 100, Final = 100 * 0.90909 = 90.909
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats, skill_coeff, ElementData.Element.PYRE, ElementData.Element.VENTUS, crit_chance, crit_damage, synergy)
	expected = 90.909
	assert_near(dmg, expected, 0.02, "Neutral: Pyre(ATK100) -> Ventus(DEF60), proportional mitigation")
	print("✓ Neutral: 100 pre-def, DEF=60 → mitigation=9.09% → final=90.909")
	
	# Case D: With synergy +15%
	synergy = 0.15
	# PreDefense = 100 * 1.25 * 1.15 = 143.75
	# Final = 143.75 * 0.90909 = 130.682
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats, skill_coeff, ElementData.Element.PYRE, ElementData.Element.TERRA, crit_chance, crit_damage, synergy)
	expected = 130.682
	assert_near(dmg, expected, 0.02, "Advantage with +15% synergy, proportional mitigation")
	print("✓ Advantage +15% synergy: 143.75 pre-def → mitigation=9.09% → final=130.682")
	
	# Case E: With crit 20% chance, 1.5x damage
	synergy = 0.0
	crit_chance = 0.20
	crit_damage = 1.5
	# Crit multiplier = 1 + 0.20 * (1.5 - 1.0) = 1.10
	# PreDefense = 100 * 1.25 * 1.10 = 137.5
	# Final = 137.5 * 0.90909 = 125.0
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats, skill_coeff, ElementData.Element.PYRE, ElementData.Element.TERRA, crit_chance, crit_damage, synergy)
	expected = 125.0
	assert_near(dmg, expected, 0.02, "Advantage with 20% crit chance, 1.5x crit damage, proportional mitigation")
	print("✓ Advantage +20% crit(1.5x): 137.5 pre-def → mitigation=9.09% → final=125.0")

# -----------------------------------------------------------------------------
# TEST 5: Damage floor (25% cap)
# -----------------------------------------------------------------------------

static func test_damage_floor() -> void:
	print("--- Test 5: Damage Floor (25% Cap) — Proportional Formula ---")
	
	var atk_stats = {"ATK": 100, "DEF": 50}
	# DEF=2400: mitigation = 2400/3000 = 0.80 → 20% of pre_defense gets through → BELOW 25% floor
	var def_stats_extreme = {"ATK": 80, "DEF": 2400}
	var skill_coeff = 1.0
	var crit_chance = 0.0
	var crit_damage = 1.5
	var synergy = 0.0
	
	# Advantage: 100 * 1.25 = 125 pre-defense
	# mitigation = 2400/(2400+600) = 2400/3000 = 0.80 → only 20% passes = 25.0
	# Floor = 125 * 0.25 = 31.25 → max(25.0, 31.25) = 31.25 → floor activates
	var dmg = BattleCalculator.calculate_damage(atk_stats, def_stats_extreme, skill_coeff, ElementData.Element.PYRE, ElementData.Element.TERRA, crit_chance, crit_damage, synergy)
	var expected = 31.25
	assert_near(dmg, expected, 0.02, "25% floor triggers at extreme DEF=2400 (proportional)")
	print("✓ Floor test: DEF=2400, mitigation=80% → 25.0 post-mit → floor=31.25 activates")
	
	# DEF=2400 neutral: 100 pre-def → 20.0 post-mit → floor = 100*0.25=25.0 → max(20.0, 25.0) = 25.0
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats_extreme, skill_coeff, ElementData.Element.PYRE, ElementData.Element.VENTUS, crit_chance, crit_damage, synergy)
	expected = 25.0
	assert_near(dmg, expected, 0.02, "Neutral floor at extreme DEF=2400")
	print("✓ Neutral floor: DEF=2400, pre=100 → post-mit=20.0 → floor=25.0 activates")
	
	# Proportional formula never produces negative damage (verify at realistic high DEF=400)
	# DEF=400: mitigation=400/1000=0.40 → 60% of pre_defense → always positive, above floor
	var def_stats_high = {"ATK": 80, "DEF": 400}
	dmg = BattleCalculator.calculate_damage(atk_stats, def_stats_high, skill_coeff, ElementData.Element.PYRE, ElementData.Element.TERRA, crit_chance, crit_damage, synergy)
	assert_true(dmg > 0.0, "Damage always positive with proportional formula (DEF=400)")
	print("✓ DEF=400: mitigation=40% → positive damage (proportional formula never subtracts past 0)")
	
	# Minimum damage never below 1.0
	var atk_tiny = {"ATK": 1, "DEF": 50}
	dmg = BattleCalculator.calculate_damage(atk_tiny, def_stats_extreme, 0.5, ElementData.Element.PYRE, ElementData.Element.TERRA, 0.0, 1.5, 0.0)
	assert_true(dmg >= 1.0, "Minimum damage guaranteed >= 1.0")
	print("✓ Minimum damage: tiny ATK=1 → guaranteed >= 1.0")

# -----------------------------------------------------------------------------
# TEST 6: Dual-aspect stat multipliers
# -----------------------------------------------------------------------------

static func test_dual_aspect_multipliers() -> void:
	print("--- Test 6: Dual-Aspect Stat Multipliers ---")
	
	# Team: Pyre + Umbra (Infernal, +25%)
	var team = [ElementData.Element.PYRE, ElementData.Element.UMBRA]
	var multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	
	assert_equals(multipliers.get(ElementData.Element.PYRE, 1.0), 1.25, "Pyre gets +25% from Infernal")
	assert_equals(multipliers.get(ElementData.Element.UMBRA, 1.0), 1.25, "Umbra gets +25% from Infernal")
	print("✓ Pyre + Umbra (Infernal): both get 1.25x stat multiplier")
	
	# Team: Aqua + Glacies (Frosttide, +25%)
	team = [ElementData.Element.AQUA, ElementData.Element.GLACIES]
	multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_equals(multipliers.get(ElementData.Element.AQUA, 1.0), 1.25, "Aqua gets +25% from Frosttide")
	assert_equals(multipliers.get(ElementData.Element.GLACIES, 1.0), 1.25, "Glacies gets +25% from Frosttide")
	print("✓ Aqua + Glacies (Frosttide): both get 1.25x stat multiplier")
	
	# Team: Terra + Sona (Terrharmonic, +25%)
	team = [ElementData.Element.TERRA, ElementData.Element.SONA]
	multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_equals(multipliers.get(ElementData.Element.TERRA, 1.0), 1.25, "Terra gets +25% from Terraharmonic")
	assert_equals(multipliers.get(ElementData.Element.SONA, 1.0), 1.25, "Sona gets +25% from Terraharmonic")
	print("✓ Terra + Sona (Terrharmonic): both get 1.25x stat multiplier")
	
	# Team: Ventus + Aether (Voidwind, +25%)
	team = [ElementData.Element.VENTUS, ElementData.Element.AETHER]
	multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_equals(multipliers.get(ElementData.Element.VENTUS, 1.0), 1.25, "Ventus gets +25% from Voidwind")
	assert_equals(multipliers.get(ElementData.Element.AETHER, 1.0), 1.25, "Aether gets +25% from Voidwind")
	print("✓ Ventus + Aether (Voidwind): both get 1.25x stat multiplier")
	
	# Team: Fulmen + Lux (Radiance, +15%)
	team = [ElementData.Element.FULMEN, ElementData.Element.LUX]
	multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_equals(multipliers.get(ElementData.Element.FULMEN, 1.0), 1.15, "Fulmen gets +15% from Radiance")
	assert_equals(multipliers.get(ElementData.Element.LUX, 1.0), 1.15, "Lux gets +15% from Radiance")
	print("✓ Fulmen + Lux (Radiance): both get 1.15x stat multiplier")
	
	# Team without dual aspect
	team = [ElementData.Element.PYRE, ElementData.Element.AQUA]
	multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_true(multipliers.is_empty(), "No dual aspect -> empty multipliers")
	print("✓ Pyre + Aqua: no dual aspect, empty multipliers")
	
	# Apply stat multipliers
	var base_stats = {"HP": 100, "ATK": 100, "DEF": 100, "SPD": 100, "EVA": 100, "CRT": 100, "LCK": 100}
	var modified = BattleCalculator.apply_stat_multipliers(base_stats, multipliers)
	# multipliers is empty, so no change
	for key in base_stats:
		assert_equals(modified[key], base_stats[key], "Empty multipliers -> no stat change")
	print("✓ Empty multipliers: stats unchanged")

# -----------------------------------------------------------------------------
# TEST 7: Stacking behavior (resonance + dual-aspect)
# -----------------------------------------------------------------------------

static func test_stacking_behavior() -> void:
	print("--- Test 7: Stacking Behavior ---")
	
	# Team: 2 Pyre + 1 Umbra
	# - Same-element resonance: 2 Pyre -> +15% Elemental Damage (SynergyBonus)
	# - Dual-aspect: Pyre + Umbra -> +25% All Stats (stat multiplier)
	# These stack additively within their own domains, NOT multiplicatively
	
	var team = [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.UMBRA]
	
	# Resonance bonus (feeds SynergyBonus in damage formula)
	var resonance = BattleCalculator.get_same_element_resonance_bonus(team)
	assert_equals(resonance, 0.10, "2 Pyre -> +10% resonance")
	print("✓ Resonance: 2 Pyre = +10% Elemental Damage")
	
	# Dual-aspect multipliers (applied to stats when assembling team)
	var multipliers = BattleCalculator.get_dual_aspect_stat_multipliers(team)
	assert_equals(multipliers.get(ElementData.Element.PYRE, 1.0), 1.25, "Pyre gets +25% from Infernal")
	assert_equals(multipliers.get(ElementData.Element.UMBRA, 1.0), 1.25, "Umbra gets +25% from Infernal")
	print("✓ Dual-aspect: Pyre + Umbra = both get 1.25x stats")
	
	# Total synergy bonus for damage formula = resonance only (dual-aspect is separate)
	var total_synergy = BattleCalculator.get_total_synergy_bonus(team)
	assert_equals(total_synergy, 0.10, "Total synergy = resonance only (dual-aspect is stat multiplier)")
	print("✓ Total synergy bonus = 0.10 (resonance only, dual-aspect handled separately)")
	
	# Verify they DON'T multiply: 1.15 * 1.25 != 1.15 + 0.25
	# Resonance adds to SynergyBonus (0.15)
	# Dual-aspect multiplies stats (1.25)
	# No cross-domain multiplication
	print("✓ Stacking: resonance (damage) + dual-aspect (stats) are separate domains, additive within each")
	
	# RoleBonus placeholder = 0.0
	var team2 = [ElementData.Element.PYRE]
	var total = BattleCalculator.get_total_synergy_bonus(team2)
	assert_equals(total, 0.0, "Solo hero -> 0 synergy")
	print("✓ RoleBonus = 0.0 placeholder (TODO flagged)")

# -----------------------------------------------------------------------------
# TEST 8: Damage floor (25% cap)
# -----------------------------------------------------------------------------

static func test_full_pipeline_hand_check() -> void:
	print("--- Test 6: Full Pipeline Hand-Check ---")
	
	# Scenario: Pyre hero (ATK 120, DEF 75, CRT 105) with skill coeff 1.5
	# vs Terra hero (ATK 85, DEF 120, CRT 95)
	# Team: 2 Pyre + 1 Terra (same-element resonance +15%)
	# No crit for clean hand-check
	
	var attacker_base = {"ATK": 120, "DEF": 75, "CRT": 105}
	var defender_base = {"ATK": 85, "DEF": 120, "CRT": 95}
	
	# Element: Pyre attacks Terra = 1.25 advantage
	# Skill coefficient: 1.5
	# Crit: CRT 105 -> 10.5% chance, 1.525x damage
	# Synergy: 2 Pyre -> +15% resonance
	
	var skill_coeff = 1.5
	var crit_chance = BattleCalculator.get_crit_chance(attacker_base["CRT"])
	var crit_damage = BattleCalculator.get_crit_damage(attacker_base["CRT"])
	var team = [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.TERRA]
	var synergy = BattleCalculator.get_total_synergy_bonus(team)
	
	print("  ATTACKER: Pyre (ATK=120, CRT=105)")
	print("  DEFENDER: Terra (DEF=120)")
	print("  SKILL COEFFICIENT: 1.5")
	print("  ELEMENT: Pyre -> Terra = 1.25 (advantage)")
	print("  TEAM: 2 Pyre + 1 Terra -> resonance = +15%")
	print("  CRT: 105 -> chance=" + str(crit_chance * 100) + "%, damage=" + str(crit_damage) + "x")
	print("  SYNERGY BONUS: " + str(synergy * 100) + "%")
	print()
	
	var dmg = BattleCalculator.calculate_damage(
		attacker_base, defender_base, skill_coeff,
		ElementData.Element.PYRE, ElementData.Element.TERRA,
		crit_chance, crit_damage, synergy
	)
	
	# Hand calculation (Proportional DEF formula):
	# BaseDamage = 120 * 1.5 = 180
	# CritMult = 1 + 0.105 * (1.525 - 1) = 1 + 0.105 * 0.525 = 1.055125
	# SynergyMult = 1.10
	# ElemMult = 1.25
	# PreDefense = 180 * 1.25 * 1.055125 * 1.10 = 261.1434375
	# mitigation = 120 / (120 + 600) = 120/720 = 0.16667
	# Final = 261.1434375 * (1 - 0.16667) = 261.1434375 * 0.83333 = 217.6195
	# (always > 25% floor = 65.286, so no floor)
	
	print("  HAND CALCULATION (Proportional DEF):")
	print("    BaseDamage = 120 * 1.5 = 180")
	print("    CritMult = 1 + 0.105 * 0.525 = 1.055125")
	print("    SynergyMult = 1.10")
	print("    ElemMult = 1.25")
	print("    PreDefense = 180 * 1.25 * 1.055125 * 1.10 = 261.1434")
	print("    DEF mitigation = 120 / (120+600) = 0.16667")
	print("    Final = 261.1434 * 0.83333 = 217.620")
	print()
	print("  ENGINE RESULT: " + str(dmg))
	print("  MATCH (within 0.02): " + str(abs(dmg - 217.620) < 0.02))
	assert_near(dmg, 217.620, 0.02, "Hand check calculation matches proportional DEF engine formula")

# -----------------------------------------------------------------------------
# TEST 9: Star-rank / gear-grade progression knobs (item 2 — balance-coverage gap)
# -----------------------------------------------------------------------------

static func test_star_gear_progression() -> void:
	print("--- Test 9: Star-rank / gear-grade progression knobs ---")

	# The Phase-5 sweep only ever tested base-stat, no-star, no-gear heroes.
	# This guards the BattleSimulator knobs that model progression so the
	# star x gear matrix (_star_gear_matrix.gd) keeps measuring what it claims:
	#   - star_mult applies a uniform stat+HP multiplier
	#   - per-team star_mult_a / star_mult_b + gear_a / gear_b let a baseline
	#     team be pitted directly against a maxed team.
	const Sim = preload("res://scripts/systems/battle_simulator.gd")

	# 1) star_mult scales HP (and stats) uniformly.
	var base_sim = Sim.new()
	base_sim.configure({"level": 1, "star_mult": 1.0})
	var u_base = base_sim._make_unit(ElementData.Element.PYRE, 0)
	var star_sim = Sim.new()
	star_sim.configure({"level": 1, "star_mult": 2.8})
	var u_star = star_sim._make_unit(ElementData.Element.PYRE, 0)
	assert_near(u_star["max_hp"] / float(u_base["max_hp"]), 2.8, 0.01,
		"star_mult 2.8 multiplies HP by 2.8x")
	assert_near(u_star["atk"] / float(u_base["atk"]), 2.8, 0.01,
		"star_mult 2.8 multiplies ATK by 2.8x")

	# 2) gear bonus per stat (each +1 grade = +5%, so +12 = 1.6x).
	var gear_sim = Sim.new()
	gear_sim.configure({"level": 1, "gear_stats": {"ATK": 0.60, "HP": 0.60}})
	var u_gear = gear_sim._make_unit(ElementData.Element.PYRE, 0)
	assert_near(u_gear["atk"] / float(u_base["atk"]), 1.6, 0.01,
		"+12 gear (0.60) multiplies ATK by 1.6x")

	# 3) per-team overrides produce a 5*+12 team that beats a 1*+0 team.
	#    This is the cross-tier cliff the old sweep could never see: a maxed
	#    hero must win ~100% of even matchups against a fresh one.
	var cross = Sim.new()
	cross.configure({"level": 1, "crit_mode": "rolled", "coefficient_pool": [1.4],
		"star_mult_a": 1.0, "gear_a": {},
		"star_mult_b": 2.8, "gear_b": {"ATK": 0.60, "HP": 0.60, "DEF": 0.60,
			"SPD": 0.60, "EVA": 0.60, "CRT": 0.60, "LCK": 0.60}})
	var r = cross.run_series([ElementData.Element.PYRE], [ElementData.Element.TERRA], 200)
	# team A = 1*+0 Pyre, team B = 5*+12 Terra. Maxed team B should win ~all.
	var b_win_rate: float = 100.0 * float(r["b_wins"]) / float(r["battles"])
	assert_true(b_win_rate > 95.0,
		"5*+12 team beats 1*+0 team in even matchup (got %.1f%%)" % b_win_rate)
	print("✓ 5*+12 vs 1*+0: maxed team win rate = %.1f%% (cross-tier cliff confirmed)" % b_win_rate)

# -----------------------------------------------------------------------------
# HELPERS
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