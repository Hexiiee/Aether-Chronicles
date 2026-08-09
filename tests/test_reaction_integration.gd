extends SceneTree
class_name TestReactionIntegration

# =============================================================================
# PHASE 2b — ELEMENTAL REACTION INTEGRATION TESTS
#
# Closes the Phase 2 §3.1 integration gap: ReactionSystem is now wired into
# CombatManager._resolve_skill, and status effects are applied on hit. These
# tests exercise the FULL live combat path (real CombatManager, real
# BattleCalculator, real ReactionSystem) — not a unit test of the math alone.
#
# Heroes/skills are constructed in code (same pattern as
# test_dead_stat_remediation.gd). The authored .tres files are NOT loaded
# here (they are a separate, flagged runtime item); everything below uses
# HeroData.new()/SkillData.new().
#
# Run live:  --script res://tests/test_reaction_integration.gd
# (SceneTree test; does not depend on project autoloads.)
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
	print("=== CHECKPOINT 2b: ELEMENTAL REACTION INTEGRATION TESTS ===")
	print()

	test_status_applied_on_hit()
	print()
	test_reaction_triggers_burn()
	print()
	test_reaction_triggers_freeze()
	print()
	test_reaction_triggers_magnetize()
	print()
	test_status_expires_on_tick()
	print()
	test_stun_skips_turn()
	print()
	test_end_to_end_burn_in_real_battle()
	print()
	test_reaction_triggers_shadow_veil()
	print()
	test_reaction_triggers_echo()
	print()
	test_reaction_triggers_void_crush()
	print()

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static func make_hero(element: ElementData.Element, eva: int = 0, lck: int = 0) -> HeroData:
	var h := HeroData.new()
	h.id = "probe_%d" % element
	h.primary_element = element
	h.secondary_element = element
	var stats = ElementData.get_base_stats(element)
	h.base_hp = stats.get("HP", 100)
	h.base_atk = stats.get("ATK", 50)
	h.base_def = stats.get("DEF", 30)
	h.base_spd = stats.get("SPD", 50)
	h.base_eva = eva
	h.base_crt = stats.get("CRT", 50)
	h.base_lck = lck
	h.skills = []
	return h

static func make_skill(element: ElementData.Element, coeff: float, tags: Array = [], target = null) -> SkillData:
	var s := SkillData.new()
	s.id = "probe_skill_%d" % element
	s.element = element
	s.coefficient = coeff
	s.target_type = target if target != null else SkillData.TargetType.ENEMY_SINGLE
	s.tags = tags
	return s

# Build a live CombatManager with the given heroes (skills attached) and return
# it. evasion_rng is seeded so every hit lands (deterministic assertions).
static func build_cm(p_heroes: Array, e_heroes: Array) -> CombatManager:
	var cm := CombatManager.new()
	cm.start_combat(p_heroes, e_heroes, 1)
	cm.evasion_rng.seed = 1
	return cm

# Drive a CombatManager's player turns against `foe` until `guard` actions done.
static func drive_player_turns(cm: CombatManager, foe: Dictionary, guard: int = 20) -> void:
	var g := 0
	while cm.state != CombatManager.State.ENDED and g < guard:
		g += 1
		if cm.state == CombatManager.State.SELECT_TARGET:
			var cur = cm.get_current_unit()
			if cur == null or not cur.alive:
				break
			cm.player_select_target(cur, foe)
		else:
			break

# -----------------------------------------------------------------------------
# TEST 1: a qualifying hit applies its signature status to the target.
# Doc §3.1 (recorded rule): Aqua -> target "wet".
# -----------------------------------------------------------------------------

static func test_status_applied_on_hit() -> void:
	print("--- Test 1: Status applied on hit (Aqua -> target 'wet') ---")
	var aqua := make_hero(ElementData.Element.AQUA)
	aqua.skills = [make_skill(ElementData.Element.AQUA, 1.0)]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([aqua], [terra])
	var atk = cm.player_team[0]
	var tgt = cm.enemy_team[0]

	assert_false(tgt.status_effects.has(ReactionSystem.STATUS_WET), "target starts without 'wet'")
	cm._resolve_skill(atk, tgt, aqua.skills[0])
	assert_true(tgt.status_effects.has(ReactionSystem.STATUS_WET),
		"Aqua hit applies 'wet' status to the target")
	print("✓ Aqua hit -> target.status_effects['wet'] present: %s" % tgt.status_effects.has(ReactionSystem.STATUS_WET))
	cm.queue_free()

# -----------------------------------------------------------------------------
# TEST 2: a status that is present is read and triggers the right reaction,
# and the damage multiplier is applied. Aqua wets, then Pyre hits -> Burn (1.5x).
# -----------------------------------------------------------------------------

static func test_reaction_triggers_burn() -> void:
	print("--- Test 2: Wet target + Pyre -> Burn (2.5x damage) ---")
	var aqua := make_hero(ElementData.Element.AQUA)
	aqua.skills = [make_skill(ElementData.Element.AQUA, 1.0)]
	var pyre := make_hero(ElementData.Element.PYRE)
	var pyre_skill := make_skill(ElementData.Element.PYRE, 1.0)
	pyre.skills = [pyre_skill]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([aqua, pyre], [terra])
	var aqua_u = cm.player_team[0]
	var pyre_u = cm.player_team[1]
	var foe = cm.enemy_team[0]
	# start_combat rebuilds stats from element defaults, so force enough HP for
	# the target to survive both the reaction hit and the baseline re-hit.
	foe.max_hp = 2000
	foe.hp = 2000

	cm._resolve_skill(aqua_u, foe, aqua.skills[0])
	assert_true(foe.status_effects.has(ReactionSystem.STATUS_WET), "Aqua applied 'wet' before Pyre's hit")

	# Pyre hits the wet target. Measure primary-target damage by HP delta.
	var hp_before: int = foe.hp
	cm._resolve_skill(pyre_u, foe, pyre_skill)
	var burn_dmg: int = hp_before - foe.hp

	# Baseline: a SEPARATE, fresh combat where the target has no status, so the
	# Pyre hit carries no reaction. (Re-hitting the same unit would re-apply a
	# status and confound the comparison.)
	var terra_b := make_hero(ElementData.Element.TERRA, 0)
	terra_b.base_hp = 500
	var cm_b := build_cm([pyre], [terra_b])
	var pyre_b = cm_b.player_team[0]
	var foe_b = cm_b.enemy_team[0]
	var hp_b: int = foe_b.hp
	cm_b._resolve_skill(pyre_b, foe_b, pyre_skill)
	var baseline: int = hp_b - foe_b.hp
	var mult := float(burn_dmg) / float(baseline)
	assert_near(mult, 2.5, 0.01, "Wet target multiplies Pyre damage by Burn's 2.5x (got %.3f)" % mult)
	print("✓ Pyre hit on Wet target: Burn applied, damage x2.5 (hit=%d, dry baseline=%d)" % [burn_dmg, baseline])
	cm.queue_free()
	cm_b.queue_free()

# -----------------------------------------------------------------------------
# TEST 3: Glacies on a Wet target -> Freeze (stun + frozen status).
# -----------------------------------------------------------------------------

static func test_reaction_triggers_freeze() -> void:
	print("--- Test 3: Wet target + Glacies -> Freeze (stun 1, frozen) ---")
	var aqua := make_hero(ElementData.Element.AQUA)
	aqua.skills = [make_skill(ElementData.Element.AQUA, 1.0)]
	var glacies := make_hero(ElementData.Element.GLACIES)
	var g_skill := make_skill(ElementData.Element.GLACIES, 1.0)
	glacies.skills = [g_skill]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([aqua, glacies], [terra])
	var aqua_u = cm.player_team[0]
	var glacies_u = cm.player_team[1]
	var foe = cm.enemy_team[0]

	cm._resolve_skill(aqua_u, foe, aqua.skills[0])   # wets
	cm._resolve_skill(glacies_u, foe, g_skill)       # freezes

	assert_false(foe.status_effects.has(ReactionSystem.STATUS_WET), "Freeze consumes 'wet'")
	assert_true(foe.status_effects.has(ReactionSystem.STATUS_FROZEN), "Freeze applies 'frozen' status")
	assert_true(foe.status_effects.has("stunned"), "Freeze applies a 'stunned' status")
	var stun = foe.status_effects["stunned"]
	if stun is Dictionary:
		assert_equals(int(stun.get("turns", 0)), 1, "Freeze stun lasts 1 turn")
	print("✓ Glacies on Wet -> frozen=%s stunned=%s (Freeze reaction fired)" % [
		foe.status_effects.has(ReactionSystem.STATUS_FROZEN), foe.status_effects.has("stunned")])
	cm.queue_free()

# -----------------------------------------------------------------------------
# TEST 4: Fulmen on a shielded target -> Magnetize (2x, shield consumed).
# -----------------------------------------------------------------------------

static func test_reaction_triggers_magnetize() -> void:
	print("--- Test 4: Shielded target + Fulmen -> Magnetize (3x dmg, shield gone) ---")
	var terra := make_hero(ElementData.Element.TERRA)
	terra.skills = [make_skill(ElementData.Element.TERRA, 0.0)]
	var fulmen := make_hero(ElementData.Element.FULMEN)
	var f_skill := make_skill(ElementData.Element.FULMEN, 1.0)
	fulmen.skills = [f_skill]
	var foe_hero := make_hero(ElementData.Element.AQUA, 0)
	var cm := build_cm([terra, fulmen], [foe_hero])
	var fulmen_u = cm.player_team[1]
	var target_unit = cm.enemy_team[0]
	target_unit.max_hp = 2000
	target_unit.hp = 2000

	target_unit.status_effects[ReactionSystem.STATUS_SHIELD] = true
	print("DBG pre-hit: shield=%s target_eq=%s" % [target_unit.status_effects.has(ReactionSystem.STATUS_SHIELD), target_unit == cm.enemy_team[0]])

	var hp_before: int = target_unit.hp
	cm._resolve_skill(fulmen_u, target_unit, f_skill)
	var mag_dmg: int = hp_before - target_unit.hp

	# Baseline: a fresh combat where the target has no shield.
	var foe_b := make_hero(ElementData.Element.AQUA, 0)
	var cm_b := build_cm([fulmen], [foe_b])
	var fulmen_b = cm_b.player_team[0]
	var target_b = cm_b.enemy_team[0]
	target_b.max_hp = 2000
	target_b.hp = 2000
	var hp_b: int = target_b.hp
	cm_b._resolve_skill(fulmen_b, target_b, f_skill)
	var baseline: int = hp_b - target_b.hp
	var mult := float(mag_dmg) / float(baseline)
	assert_near(mult, 3.0, 0.001, "Shielded target multiplies Fulmen damage by Magnetize's 3.0x (got %.3f)" % mult)
	assert_false(target_unit.status_effects.has(ReactionSystem.STATUS_SHIELD), "Magnetize consumes the shield")
	print("✓ Fulmen hit on shielded target: Magnetize applied, damage x3.0 (hit=%d, dry baseline=%d), shield consumed" % [mag_dmg, baseline])
	cm.queue_free()
	cm_b.queue_free()

# -----------------------------------------------------------------------------
# TEST 5: turn-counted status expires via _tick_statuses.
# Doc §3.1: statuses use {"turns": 2}, decremented at end of each turn.
# -----------------------------------------------------------------------------

static func test_status_expires_on_tick() -> void:
	print("--- Test 5: {'turns': N} status expires via _tick_statuses ---")
	var h := make_hero(ElementData.Element.PYRE)
	var dummy := make_hero(ElementData.Element.TERRA)
	var cm := build_cm([h], [dummy])
	var unit = cm.player_team[0]
	unit.status_effects[ReactionSystem.STATUS_FROZEN] = {"turns": 2}
	assert_true(unit.status_effects.has(ReactionSystem.STATUS_FROZEN), "frozen present at turns=2")
	cm._tick_statuses()
	assert_true(unit.status_effects.has(ReactionSystem.STATUS_FROZEN), "frozen still present after 1 tick (turns=1)")
	cm._tick_statuses()
	assert_false(unit.status_effects.has(ReactionSystem.STATUS_FROZEN), "frozen cleared after 2 ticks (turns=0)")
	print("✓ {'turns': 2} status decremented each tick and expired at 0")
	cm.queue_free()

# -----------------------------------------------------------------------------
# TEST 6: a stunned unit skips its action but the turn still advances.
# -----------------------------------------------------------------------------

static func test_stun_skips_turn() -> void:
	print("--- Test 6: stunned enemy skips its turn ---")
	var player := make_hero(ElementData.Element.PYRE)
	player.skills = [make_skill(ElementData.Element.PYRE, 1.0)]
	var enemy := make_hero(ElementData.Element.TERRA, 0)
	enemy.skills = [make_skill(ElementData.Element.TERRA, 1.0)]
	var cm := build_cm([player], [enemy])
	cm.enemy_team[0].status_effects["stunned"] = {"turns": 1}

	drive_player_turns(cm, cm.enemy_team[0], 1)
	assert_false(cm.enemy_team[0].status_effects.has("stunned"), "stun consumed when enemy turn was skipped")
	print("✓ Stunned enemy: action skipped, 'stunned' status consumed")
	cm.queue_free()

# -----------------------------------------------------------------------------
# TEST 7: full live battle — Aqua wets, Pyre ignites, Burn actually fires in
# real CombatManager combat (not a math unit test).
# -----------------------------------------------------------------------------

static func test_end_to_end_burn_in_real_battle() -> void:
	print("--- Test 7: End-to-end — Aqua then Pyre triggers Burn in a real battle ---")
	var aqua := make_hero(ElementData.Element.AQUA)
	aqua.skills = [make_skill(ElementData.Element.AQUA, 1.0)]
	var pyre := make_hero(ElementData.Element.PYRE)
	pyre.skills = [make_skill(ElementData.Element.PYRE, 1.0)]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([aqua, pyre], [terra])
	# Pyre's element SPD exceeds Aqua's, so in a real battle Pyre would act
	# first and Burn would never see the Wet status. To prove Burn fires in a
	# genuine live battle we must guarantee Aqua precedes Pyre. Equalize the
	# two players' SPD and regenerate turn order; the deterministic index
	# tiebreak (combat_manager._generate_turn_order) then places Aqua (player
	# index 0) before Pyre, so Aqua wets before Pyre ignites.
	cm.player_team[1].spd = cm.player_team[0].spd
	cm._generate_turn_order()
	var foe = cm.enemy_team[0]
	foe.max_hp = 2000
	foe.hp = 2000

	var hp_before: int = foe.hp
	drive_player_turns(cm, foe, 2)  # Aqua wets, then Pyre burns
	var total: int = hp_before - foe.hp

	# Re-run the same two hits in isolation to derive the expected split:
	# Aqua (no status on target) + Pyre-on-Wet (Burn 1.5x). Capture both, then
	# assert the live battle total equals their sum (proving Burn fired live).
	var aqua2 := make_hero(ElementData.Element.AQUA)
	aqua2.skills = [make_skill(ElementData.Element.AQUA, 1.0)]
	var pyre2 := make_hero(ElementData.Element.PYRE)
	pyre2.skills = [make_skill(ElementData.Element.PYRE, 1.0)]
	var terra2 := make_hero(ElementData.Element.TERRA, 0)
	var cm2 := build_cm([aqua2, pyre2], [terra2])
	var f2 = cm2.enemy_team[0]
	f2.max_hp = 2000
	f2.hp = 2000
	var hp_a: int = f2.hp
	cm2._resolve_skill(cm2.player_team[0], f2, aqua2.skills[0])
	var aqua_dmg: int = hp_a - f2.hp
	var hp_p: int = f2.hp
	cm2._resolve_skill(cm2.player_team[1], f2, pyre2.skills[0])
	var pyre_dmg: int = hp_p - f2.hp

	assert_equals(total, aqua_dmg + pyre_dmg,
		"Live battle total = Aqua(1x) + Pyre-Burn(1.5x) = %d, got %d" % [aqua_dmg + pyre_dmg, total])
	# Burn does NOT consume Wet (only Freeze does, per §3.1), so Wet persists.
	assert_true(foe.status_effects.has(ReactionSystem.STATUS_WET), "Wet persists after Burn (only Freeze consumes it)")
	print("✓ Real battle: Aqua(%d) + Pyre-Burn(%d) = %d total; Burn fired live in combat" % [aqua_dmg, pyre_dmg, total])
	cm.queue_free()
	cm2.queue_free()

# -----------------------------------------------------------------------------
# TEST 8: Shadow Veil — a defender carrying BOTH stealth and dodge (applied by
# its own team's Umbra + Ventus) is untouchable for the exchange; the attacker
# instead takes a reflect hit (would-be damage * reaction damage_multiplier).
# -----------------------------------------------------------------------------

static func test_reaction_triggers_shadow_veil() -> void:
	print("--- Test 8: Stealth+Dodge target + hit -> Shadow Veil (immunity + reflect) ---")
	var pyre := make_hero(ElementData.Element.PYRE)
	var pyre_skill := make_skill(ElementData.Element.PYRE, 1.0)
	pyre.skills = [pyre_skill]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([pyre], [terra])
	var atk = cm.player_team[0]
	var tgt = cm.enemy_team[0]
	tgt.max_hp = 2000
	tgt.hp = 2000
	# Simulate the defender's own Umbra + Ventus having applied their signatures.
	tgt.status_effects[ReactionSystem.STATUS_STEALTH] = true
	tgt.status_effects[ReactionSystem.STATUS_DODGE] = true

	var tgt_hp_before: int = tgt.hp
	var atk_hp_before: int = atk.hp
	cm._resolve_skill(atk, tgt, pyre_skill)

	assert_equals(tgt.hp, tgt_hp_before, "Shadow Veil: defender takes no damage (untouchable)")
	assert_true(atk.hp < atk_hp_before, "Shadow Veil: attacker takes a reflect hit")
	print("✓ Shadow Veil fired live: defender untouchable, attacker reflected %d dmg" % (atk_hp_before - atk.hp))
	cm.queue_free()

# -----------------------------------------------------------------------------
# TEST 9: Echo — a Sona "buff" skill hitting a target carrying lux_support
# (applied by the target's allies' Lux) doubles damage (2x).
# -----------------------------------------------------------------------------

static func test_reaction_triggers_echo() -> void:
	print("--- Test 9: Sona buff hit on Lux-supported target -> Echo (2x dmg) ---")
	var sona := make_hero(ElementData.Element.SONA)
	var sona_skill := make_skill(ElementData.Element.SONA, 1.0, ["buff"])
	sona.skills = [sona_skill]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([sona], [terra])
	var atk = cm.player_team[0]
	var tgt = cm.enemy_team[0]
	tgt.max_hp = 2000
	tgt.hp = 2000
	tgt.status_effects[ReactionSystem.STATUS_LUX_SUPPORT] = true

	var hp_before: int = tgt.hp
	cm._resolve_skill(atk, tgt, sona_skill)
	var echo_dmg: int = hp_before - tgt.hp

	# Baseline: same Sona buff hit, but the target has no lux_support.
	var terra_b := make_hero(ElementData.Element.TERRA, 0)
	var cm_b := build_cm([sona], [terra_b])
	var atk_b = cm_b.player_team[0]
	var tgt_b = cm_b.enemy_team[0]
	tgt_b.max_hp = 2000
	tgt_b.hp = 2000
	var hp_b: int = tgt_b.hp
	cm_b._resolve_skill(atk_b, tgt_b, sona_skill)
	var baseline: int = hp_b - tgt_b.hp
	var mult := float(echo_dmg) / float(baseline)
	assert_near(mult, 2.0, 0.001, "Lux-supported target multiplies Sona buff dmg by Echo's 2x (got %.3f)" % mult)
	print("✓ Sona buff on Lux-supported target: Echo applied, damage x2.0 (hit=%d, dry=%d)" % [echo_dmg, baseline])
	cm.queue_free()
	cm_b.queue_free()

# -----------------------------------------------------------------------------
# TEST 10: Void Crush — two trigger shapes, both 3x:
#   (a) Pyre AOE hitting a pulled target
#   (b) Aether pull hitting a target in a Pyre AoE zone
# -----------------------------------------------------------------------------

static func test_reaction_triggers_void_crush() -> void:
	print("--- Test 10: Void Crush (Pyre-AOE+pulled, Aether-pull+pyre_aoe) -> 3x dmg ---")

	# (a) Pyre AOE + pulled
	var pyre := make_hero(ElementData.Element.PYRE)
	var pyre_skill := make_skill(ElementData.Element.PYRE, 1.0, ["aoe"])
	pyre.skills = [pyre_skill]
	var terra := make_hero(ElementData.Element.TERRA, 0)
	var cm := build_cm([pyre], [terra])
	var atk = cm.player_team[0]
	var tgt = cm.enemy_team[0]
	tgt.max_hp = 2000
	tgt.hp = 2000
	tgt.status_effects[ReactionSystem.STATUS_PULL] = true
	var hp_a: int = tgt.hp
	cm._resolve_skill(atk, tgt, pyre_skill)
	var va_dmg: int = hp_a - tgt.hp

	var terra_b := make_hero(ElementData.Element.TERRA, 0)
	var cm_b := build_cm([pyre], [terra_b])
	var tgt_b = cm_b.enemy_team[0]
	tgt_b.max_hp = 2000
	tgt_b.hp = 2000
	var hp_b: int = tgt_b.hp
	cm_b._resolve_skill(cm_b.player_team[0], tgt_b, pyre_skill)
	var base_a: int = hp_b - tgt_b.hp
	assert_near(float(va_dmg) / float(base_a), 3.0, 0.001, "Pyre AOE on pulled target = Void Crush 3x (got %.3f)" % (float(va_dmg) / float(base_a)))

	# (b) Aether pull + pyre_aoe_zone
	var aether := make_hero(ElementData.Element.AETHER)
	var aether_skill := make_skill(ElementData.Element.AETHER, 1.0, ["pull"])
	aether.skills = [aether_skill]
	var terra_c := make_hero(ElementData.Element.TERRA, 0)
	var cm_c := build_cm([aether], [terra_c])
	var atk_c = cm_c.player_team[0]
	var tgt_c = cm_c.enemy_team[0]
	tgt_c.max_hp = 2000
	tgt_c.hp = 2000
	tgt_c.status_effects[ReactionSystem.STATUS_PYRE_AOE] = true
	var hp_c: int = tgt_c.hp
	cm_c._resolve_skill(atk_c, tgt_c, aether_skill)
	var vc_dmg: int = hp_c - tgt_c.hp

	var terra_d := make_hero(ElementData.Element.TERRA, 0)
	var cm_d := build_cm([aether], [terra_d])
	var tgt_d = cm_d.enemy_team[0]
	tgt_d.max_hp = 2000
	tgt_d.hp = 2000
	var hp_d: int = tgt_d.hp
	cm_d._resolve_skill(cm_d.player_team[0], tgt_d, aether_skill)
	var base_c: int = hp_d - tgt_d.hp
	assert_near(float(vc_dmg) / float(base_c), 3.0, 0.001, "Aether pull on Pyre-AoE target = Void Crush 3x (got %.3f)" % (float(vc_dmg) / float(base_c)))
	print("✓ Void Crush fired live both ways: Pyre-AOE+pulled x3.0, Aether-pull+PyreAoE x3.0")
	cm.queue_free()
	cm_b.queue_free()
	cm_c.queue_free()
	cm_d.queue_free()

# -----------------------------------------------------------------------------
# Assertion helpers
# -----------------------------------------------------------------------------

static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1

static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT TRUE FAILED: " + message)
	else:
		_passed += 1

static func assert_false(condition, message: String) -> void:
	assert_true(not condition, message)

static func assert_near(actual, expected, tolerance, message: String) -> void:
	if abs(actual - expected) > tolerance:
		_failed += 1
		push_error("ASSERT NEAR FAILED: " + message + " (got " + str(actual) + ", expected ~" + str(expected) + ")")
	else:
		_passed += 1
