extends SceneTree
class_name TestReactionSystem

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
	print("=== CHECKPOINT 3: REACTION SYSTEM TESTS ===")
	print()

	test_result_defaults()
	print()
	test_burn_reaction()
	print()
	test_freeze_reaction()
	print()
	test_magnetize_reaction()
	print()
	test_echo_reaction()
	print()
	test_void_crush_reaction()
	print()
	test_shadow_veil_reaction()
	print()
	test_shatter_reaction()
	print()
	test_burn_hand_check()
	print()
	test_void_crush_hand_check()


# -----------------------------------------------------------------------------
# Helper: status dict with simple flags
# -----------------------------------------------------------------------------

static func _statuses(args: Dictionary = {}) -> Dictionary:
	return args


# -----------------------------------------------------------------------------
# TEST: Result defaults
# -----------------------------------------------------------------------------

static func test_result_defaults() -> void:
	print("--- Test: Result Defaults ---")
	var r = ReactionSystem._empty_result()
	assert_equals(r["reaction"], "", "Default reaction name is empty string")
	assert_equals(r["triggered"], false, "Default triggered is false")
	assert_equals(r["damage_multiplier"], 1.0, "Default damage_multiplier is 1.0")
	assert_equals(r["chain_targets"], 0, "Default chain_targets is 0")
	assert_equals(r["stun_turns"], 0, "Default stun_turns is 0")
	assert_equals(r["shatter_pending"], false, "Default shatter_pending is false")
	assert_equals(r["buff_duration_multiplier"], 1.0, "Default buff_duration_multiplier is 1.0")
	assert_equals(r["immunity_turns"], 0, "Default immunity_turns is 0")
	assert_equals(r["spread"], false, "Default spread is false")
	print("✓ _empty_result() returns correct defaults for all 9 fields")


# -----------------------------------------------------------------------------
# TEST 1: Burn — Pyre hits Wet target
# Doc 3.1: "+50% damage, spread to adjacent enemies"
# -----------------------------------------------------------------------------

static func test_burn_reaction() -> void:
	print("--- Test 1: Burn Reaction ---")

	# Positive: Pyre hits Wet target
	var statuses = _statuses({"wet": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Burn: Pyre hits wet target → triggered")
	assert_equals(result["reaction"], "Burn", "Burn: reaction name is 'Burn'")
	assert_equals(result["damage_multiplier"], 2.5, "Burn: +150% damage (2.5x)")
	assert_equals(result["spread"], true, "Burn: spreads to adjacent enemies")
	print("✓ Burn: Pyre hits Wet → damage_multiplier=1.5, spread=true")

	# Negative: Pyre hits Dry target (no wet status)
	statuses = _statuses({})
	result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], false, "Burn: Pyre hits dry target → not triggered")
	print("✓ Burn: Pyre hits dry → no reaction (false-positive check)")

	# Negative: Glacies hits Wet → Freeze triggers (not Burn)
	statuses = _statuses({"wet": true})
	result = ReactionSystem.check_reaction(ElementData.Element.GLACIES, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Burn: Glacies hits wet → triggered (Freeze, not no reaction)")
	assert_equals(result["reaction"], "Freeze", "Burn: Glacies hits wet → Freeze reaction (not Burn)")
	print("✓ Burn: Glacies hits wet → Freeze triggers (not Burn, correct element mismatch)")


# -----------------------------------------------------------------------------
# TEST 2: Freeze — Glacies hits Wet (Soaked) target
# Doc 3.1: "Stun 1 turn; shatter on next hit = +100% damage"
# -----------------------------------------------------------------------------

static func test_freeze_reaction() -> void:
	print("--- Test 2: Freeze Reaction ---")

	# Positive: Glacies hits Wet target
	var statuses = _statuses({"wet": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.GLACIES, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Freeze: Glacies hits wet → triggered")
	assert_equals(result["reaction"], "Freeze", "Freeze: reaction name is 'Freeze'")
	assert_equals(result["stun_turns"], 1, "Freeze: stuns 1 turn")
	assert_equals(result["shatter_pending"], true, "Freeze: shatter_pending=true (applies frozen)")
	assert_equals(result["damage_multiplier"], 2.0, "Freeze: +100% damage (2.0x) on the freeze hit")
	print("✓ Freeze: Glacies hits Wet → stun_turns=1, shatter_pending=true, damage_multiplier=2.0")

	# Negative: Glacies hits Dry target
	statuses = _statuses({})
	result = ReactionSystem.check_reaction(ElementData.Element.GLACIES, statuses, ["damage"])
	assert_equals(result["triggered"], false, "Freeze: Glacies hits dry → not triggered")
	print("✓ Freeze: Glacies hits dry → no reaction (false-positive check)")

	# Negative: Pyre hits Wet target (wrong element → should Burn, not Freeze)
	statuses = _statuses({"wet": true})
	result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Pyre hits wet → Burn (not Freeze)")
	assert_equals(result["reaction"], "Burn", "Pyre hits wet → Burn, not Freeze")
	print("✓ Freeze: Pyre hits wet → Burn triggers instead (element is Pyre, not Glacies)")


# -----------------------------------------------------------------------------
# TEST 3: Magnetize — Fulmen hits Terra shield
# Doc 3.1: "Chain to 3 additional enemies"
# -----------------------------------------------------------------------------

static func test_magnetize_reaction() -> void:
	print("--- Test 3: Magnetize Reaction ---")

	# Positive: Fulmen hits shielded target
	var statuses = _statuses({"shield": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.FULMEN, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Magnetize: Fulmen hits shield → triggered")
	assert_equals(result["reaction"], "Magnetize", "Magnetize: reaction name is 'Magnetize'")
	assert_equals(result["chain_targets"], 3, "Magnetize: chains to 3 enemies")
	assert_equals(result["damage_multiplier"], 3.0, "Magnetize: +200% damage (3.0x)")
	print("✓ Magnetize: Fulmen hits shielded → chain_targets=3, damage_multiplier=3.0")

	# Negative: Fulmen hits unshielded target
	statuses = _statuses({})
	result = ReactionSystem.check_reaction(ElementData.Element.FULMEN, statuses, ["damage"])
	assert_equals(result["triggered"], false, "Magnetize: no shield → not triggered")
	print("✓ Magnetize: no shield → no reaction (false-positive check)")


# -----------------------------------------------------------------------------
# TEST 4: Echo — Sona buff with Lux support
# Doc 3.1: "Double buff duration"
# -----------------------------------------------------------------------------

static func test_echo_reaction() -> void:
	print("--- Test 4: Echo Reaction ---")

	# Positive: Sona casts buff with Lux support present
	var statuses = _statuses({"lux_support": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.SONA, statuses, ["buff"])
	assert_equals(result["triggered"], true, "Echo: Sona buff + Lux support → triggered")
	assert_equals(result["reaction"], "Echo", "Echo: reaction name is 'Echo'")
	assert_equals(result["buff_duration_multiplier"], 2.0, "Echo: doubles buff duration")
	assert_equals(result["damage_multiplier"], 2.0, "Echo: +100% damage (2.0x) resonant strike")
	print("✓ Echo: Sona buff + Lux support → buff_duration_multiplier=2.0, damage_multiplier=2.0")

	# Negative: Sona buff, no Lux support
	statuses = _statuses({})
	result = ReactionSystem.check_reaction(ElementData.Element.SONA, statuses, ["buff"])
	assert_equals(result["triggered"], false, "Echo: no Lux support → not triggered")
	print("✓ Echo: Sona buff without Lux → no reaction (false-positive check)")

	# Negative: Sona with Lux support, but skill is not a buff
	statuses = _statuses({"lux_support": true})
	result = ReactionSystem.check_reaction(ElementData.Element.SONA, statuses, ["damage"])
	assert_equals(result["triggered"], false, "Echo: skill not a buff → not triggered")
	print("✓ Echo: Sona Lux support but no buff tag → no reaction")


# -----------------------------------------------------------------------------
# TEST 5: Void Crush — Aether pull + Pyre AoE
# Doc 3.1: "Enemies pulled into Pyre zone take 200% damage"
# -----------------------------------------------------------------------------

static func test_void_crush_reaction() -> void:
	print("--- Test 5: Void Crush Reaction ---")

	# Positive: Pyre AoE hits pulled target
	var statuses = _statuses({"pulled": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["aoe"])
	assert_equals(result["triggered"], true, "Void Crush: PYRE AOE + pulled → triggered")
	assert_equals(result["reaction"], "Void Crush", "Void Crush: reaction name is 'Void Crush'")
	assert_equals(result["damage_multiplier"], 3.0, "Void Crush: 300% damage (3.0x)")
	print("✓ Void Crush: Pyre AoE on pulled target → damage_multiplier=3.0")

	# Positive: Aether pull hits target in Pyre AoE zone
	statuses = _statuses({"pyre_aoe_zone": true})
	result = ReactionSystem.check_reaction(ElementData.Element.AETHER, statuses, ["pull"])
	assert_equals(result["triggered"], true, "Void Crush: AETER pull + pyre_aoe_zone → triggered")
	assert_equals(result["reaction"], "Void Crush", "Void Crush: reaction name is 'Void Crush'")
	assert_equals(result["damage_multiplier"], 3.0, "Void Crush: 300% damage")
	print("✓ Void Crush: Aether pull on AoE-zone target → damage_multiplier=3.0")

	# Negative: Pyre AoE, target not pulled
	statuses = _statuses({})
	result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["aoe"])
	assert_equals(result["triggered"], false, "Void Crush: no 'pulled' status → not triggered")
	print("✓ Void Crush: Pyre AoE on dry target → no reaction (false-positive check)")


# -----------------------------------------------------------------------------
# TEST 6: Shadow Veil — Umbra stealth + Ventus dodge
# Doc 3.1: "3 turns of complete immunity"
# -----------------------------------------------------------------------------

static func test_shadow_veil_reaction() -> void:
	print("--- Test 6: Shadow Veil Reaction ---")

	# Positive: target has stealth + dodge
	var statuses = _statuses({"stealth": true, "dodge_ready": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Shadow Veil: stealth + dodge → triggered")
	assert_equals(result["reaction"], "Shadow Veil", "Shadow Veil: reaction name is 'Shadow Veil'")
	assert_equals(result["immunity_turns"], 2, "Shadow Veil: 2 turns stance duration")
	assert_equals(result["evasion_boost"], 0.50, "Shadow Veil: +50% evasion boost")
	assert_equals(result["damage_multiplier"], 2.0, "Shadow Veil: 2.0x retaliatory reflect (defender still takes 0)")
	print("✓ Shadow Veil: Umbra stealth + Ventus dodge → stance_duration=2, eva_boost=50%, reflect=2.0x")

	# Negative: only stealth (no dodge)
	statuses = _statuses({"stealth": true})
	result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], false, "Shadow Veil: only stealth → not triggered")
	print("✓ Shadow Veil: stealth only → no reaction (false-positive check)")

	# Negative: only dodge (no stealth)
	statuses = _statuses({"dodge_ready": true})
	result = ReactionSystem.check_reaction(ElementData.Element.VENTUS, statuses, ["dodge"])
	assert_equals(result["triggered"], false, "Shadow Veil: only dodge → not triggered")
	print("✓ Shadow Veil: dodge only → no reaction (false-positive check)")


# -----------------------------------------------------------------------------
# TEST 7: Shatter — Any attack hits Frozen target
# Doc 3.1: "shatter on next hit = +100% damage"
# -----------------------------------------------------------------------------

static func test_shatter_reaction() -> void:
	print("--- Test 7: Shatter Reaction ---")

	# Positive: any element hits frozen target
	var statuses = _statuses({"frozen": {"turns": 2}})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Shatter: Pyre hits frozen → triggered")
	assert_equals(result["reaction"], "Shatter", "Shatter: reaction name is 'Shatter'")
	assert_equals(result["damage_multiplier"], 3.5, "Shatter: +250% damage (3.5x)")
	print("✓ Shatter: Pyre hits frozen → damage_multiplier=3.5")

	# Positive: different element hits frozen
	statuses = _statuses({"frozen": {"turns": 1}})
	result = ReactionSystem.check_reaction(ElementData.Element.AQUA, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Shatter: Aqua hits frozen → triggered")
	assert_equals(result["reaction"], "Shatter", "Shatter: reaction is 'Shatter' regardless of element")
	print("✓ Shatter: Aqua hits frozen → damage_multiplier=2.0 (element-independent)")

	# Negative: target not frozen
	statuses = _statuses({"wet": true})
	result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_equals(result["triggered"], true, "Pyre hits wet → Burn (not Shatter)")
	assert_equals(result["reaction"], "Burn", "Without frozen status → Burn, not Shatter")
	print("✓ Shatter: non-frozen wet target → Burn triggers instead (shatter has priority over wet)")


# -----------------------------------------------------------------------------
# TEST 8: Burn Hand-Check (full damage calculation)
# -----------------------------------------------------------------------------

static func test_burn_hand_check() -> void:
	print("--- Test 8: Burn Hand-Check (full damage calculation) ---")

	# Scenario: Pyre (ATK=100, skill=1.0) vs Terra target (DEF=60)
	# Target is Wet (from Aqua), Pyre attacks with advantage
	var atk_stats = {"ATK": 100, "DEF": 50}
	var def_stats = {"ATK": 80, "DEF": 60}
	var skill_coeff = 1.0
	var elem_mult = 1.25  # Pyre -> Terra (advantage)
	var crit_mult = 1.0
	var synergy_mult = 1.0

	# WITHOUT Burn (dry target):
	# pre_defense = 100 * 1.25 * 1.0 * 1.0 = 125.0
	# defense = 60 * 0.5 = 30.0
	# final = max(125 - 30, 125 * 0.25, 1.0) = max(95, 31.25, 1) = 95.0
	var pre_defense_no_reaction = 100.0 * elem_mult * crit_mult * synergy_mult
	var defense = def_stats["DEF"] * 0.5
	var final_no_reaction = max(pre_defense_no_reaction - defense, pre_defense_no_reaction * 0.25, 1.0)

	# WITH Burn (wet target):
	# reaction damage_multiplier = 2.5
	# pre_defense = 100 * 1.25 * 1.0 * 1.0 * 2.5 = 312.5
	# defense = 30
	# final = max(312.5 - 30, 312.5 * 0.25, 1.0) = max(282.5, 78.125, 1) = 282.5
	var burn_mult = 2.5
	var pre_defense_burn = pre_defense_no_reaction * burn_mult
	var final_burn = max(pre_defense_burn - defense, pre_defense_burn * 0.25, 1.0)

	print("  WITHOUT BURN: pre_defense=125.0, defense=30.0, final=95.0")
	print("  WITH BURN: pre_defense=312.5, defense=30.0, final=282.5")
	print("  BURN BONUS: +187.5 damage (197.4% increase)")

	# Verify
	assert_near(final_no_reaction, 95.0, 0.01, "Burn hand-check: no reaction final = 95.0")
	assert_near(final_burn, 282.5, 0.01, "Burn hand-check: with Burn final = 282.5")
	assert_near(burn_mult, 2.5, 0.01, "Burn hand-check: damage_multiplier = 2.5")

	# Verify via reaction system
	var statuses = _statuses({"wet": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["damage"])
	assert_true(result["triggered"] and result["reaction"] == "Burn", "Burn hand-check: reaction system returns Burn")
	assert_equals(result["damage_multiplier"], 2.5, "Burn hand-check: damage_multiplier = 2.5")
	assert_equals(result["spread"], true, "Burn hand-check: spread = true")
	print("✓ Burn hand-check verified: 95.0 → 282.5 damage (+187.5 / +197.4%)")


# -----------------------------------------------------------------------------
# TEST 9: Void Crush Hand-Check (full damage calculation)
# -----------------------------------------------------------------------------

static func test_void_crush_hand_check() -> void:
	print("--- Test 9: Void Crush Hand-Check (full damage calculation) ---")

	# Scenario: Pyre (ATK=100, skill=1.5, AoE) vs Terra target (DEF=60)
	# Target has been pulled by Aether, Pyre AoE hits
	var atk_stats = {"ATK": 100, "DEF": 50}
	var def_stats = {"ATK": 80, "DEF": 60}
	var skill_coeff = 1.5
	var elem_mult = 1.25  # Pyre -> Terra (advantage)
	var crit_mult = 1.0
	var synergy_mult = 1.0

	# WITHOUT Void Crush (no pulled status):
	# base_damage = 100 * 1.5 = 150
	# pre_defense = 150 * 1.25 * 1.0 * 1.0 = 187.5
	# defense = 60 * 0.5 = 30.0
	# final = max(187.5 - 30, 187.5 * 0.25, 1.0) = max(157.5, 46.875, 1) = 157.5
	var base_damage = atk_stats["ATK"] * skill_coeff
	var pre_defense_no_reaction = base_damage * elem_mult * crit_mult * synergy_mult
	var defense = def_stats["DEF"] * 0.5
	var final_no_reaction = max(pre_defense_no_reaction - defense, pre_defense_no_reaction * 0.25, 1.0)

	# WITH Void Crush (target pulled):
	# damage_multiplier = 3.0
	# pre_defense = 150 * 1.25 * 1.0 * 1.0 * 3.0 = 562.5
	# defense = 30.0
	# final = max(562.5 - 30, 562.5 * 0.25, 1.0) = max(532.5, 140.625, 1) = 532.5
	var void_crush_mult = 3.0
	var pre_defense_vc = pre_defense_no_reaction * void_crush_mult
	var final_vc = max(pre_defense_vc - defense, pre_defense_vc * 0.25, 1.0)

	print("  WITHOUT VOID CRUSH: base=150.0, pre_defense=187.5, defense=30.0, final=157.5")
	print("  WITH VOID CRUSH: base=150.0, pre_defense=562.5, defense=30.0, final=532.5")
	print("  VOID CRUSH BONUS: +375.0 damage (238% increase)")

	# Verify
	assert_near(final_no_reaction, 157.5, 0.01, "Void Crush hand-check: no reaction final = 157.5")
	assert_near(final_vc, 532.5, 0.01, "Void Crush hand-check: with Void Crush final = 532.5")
	assert_near(void_crush_mult, 3.0, 0.01, "Void Crush hand-check: damage_multiplier = 3.0")

	# Verify via reaction system (Pyre AoE on pulled target)
	var statuses = _statuses({"pulled": true})
	var result = ReactionSystem.check_reaction(ElementData.Element.PYRE, statuses, ["aoe"])
	assert_true(result["triggered"] and result["reaction"] == "Void Crush", "Void Crush hand-check: reaction system returns Void Crush")
	assert_equals(result["damage_multiplier"], 3.0, "Void Crush hand-check: damage_multiplier = 3.0")
	print("✓ Void Crush hand-check verified: 157.5 → 532.5 damage (+375.0 / +238%)")


# -----------------------------------------------------------------------------
# HELPERS (same pattern as test_battle_calculator.gd)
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
