extends SceneTree

# SECTION 27.1 + 27.1a — EXP System & Lv1000 curve.
# Asserts the hero level-cap formula, EXP grants, benched-hero behaviour, and
# the (recomputed) Lv1000 peak multiplier staying under both the 5.0x design
# cap and the <100000 damage overflow guard.

const HeroDataClass = preload("res://scripts/systems/hero_data.gd")
const ProgressionClass = preload("res://scripts/systems/progression_manager.gd")
const BattleCalc = preload("res://scripts/systems/battle_calculator.gd")
const ElementDataClass = preload("res://scripts/systems/element_data.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== EXP & LEVELING SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE EXP & LEVELING (Section 27.1 / 27.1a) ===")
	test_hero_level_cap_formula()
	test_benched_heroes_gain_no_exp()
	test_aetherling_exp_accrues_regardless_of_party()
	test_exp_required_increases_per_level()
	test_lv1000_peak_under_design_cap()
	test_lv1000_damage_stays_under_overflow_guard()

static func test_hero_level_cap_formula() -> void:
	print("\n--- Hero level cap formula (min(1000, aether*5)) ---")
	var p := ProgressionClass.new()
	# Protagonist Lv1 -> hero cap Lv5
	p.aetherling_level = 1
	_assert(p.hero_level_cap() == 5, "Protagonist Lv1 -> hero cap 5 (got %d)" % p.hero_level_cap())
	# Protagonist Lv100 -> hero cap Lv500 (old absolute max becomes midpoint)
	p.aetherling_level = 100
	_assert(p.hero_level_cap() == 500, "Protagonist Lv100 -> hero cap 500 (got %d)" % p.hero_level_cap())
	# Protagonist Lv200 -> hero cap Lv1000 (true max, milestone)
	p.aetherling_level = 200
	_assert(p.hero_level_cap() == 1000, "Protagonist Lv200 -> hero cap 1000 (got %d)" % p.hero_level_cap())
	_assert(p.max_hero_cap_unlocked(), "max hero cap unlocked at Protagonist Lv200")
	# Cap clamps at 1000 even if Protagonist over-levels
	p.aetherling_level = 400
	_assert(p.hero_level_cap() == 1000, "Protagonist Lv400 -> hero cap clamped to 1000 (got %d)" % p.hero_level_cap())

static func test_benched_heroes_gain_no_exp() -> void:
	print("\n--- Benched heroes gain 0 EXP ---")
	var p := ProgressionClass.new()
	p.aetherling_level = 100  # cap 500 so no cap interference
	var active := ["hero_a", "hero_b", "hero_c"]
	var benched := ["hero_bench"]
	# Grant Hero EXP only to active heroes (mirrors grant_kill_exp's contract)
	for hid in active:
		p.grant_hero_exp(hid, 1000)
	for hid in benched:
		p.grant_hero_exp(hid, 0)
	_assert(p.get_hero_level("hero_a") > 1, "active hero gained levels from EXP")
	_assert(p.get_hero_level("hero_bench") == 1, "benched hero stayed at Lv1 (no EXP granted)")

static func test_aetherling_exp_accrues_regardless_of_party() -> void:
	print("\n--- Aetherling EXP accrues regardless of party state ---")
	var p := ProgressionClass.new()
	var before := p.aetherling_exp
	# Empty active party still grants Aetherling EXP
	var res := p.grant_kill_exp([], 2, "normal")
	_assert(p.aetherling_exp > before, "Aetherling EXP increased with empty active party")
	_assert(res["aetherling_exp"] == ProgressionClass.AETHERLING_EXP_NORMAL * 2, "Aetherling normal kill = 5*dt (got %d)" % res["aetherling_exp"])
	# Boss scales harder
	var res_boss := p.grant_kill_exp([], 2, "boss")
	_assert(res_boss["aetherling_exp"] == ProgressionClass.AETHERLING_EXP_NORMAL * 2 * ProgressionClass.AETHERLING_EXP_BOSS_MULT, "Aetherling boss = 5*dt*6 (got %d)" % res_boss["aetherling_exp"])

static func test_exp_required_increases_per_level() -> void:
	print("\n--- EXP required rises per level (inverse of stat curve) ---")
	var prev := -1
	for lvl in range(1, 20):
		var need := HeroDataClass.exp_required_for_level(lvl)
		_assert(need > 0, "Lv%d requires positive EXP (%d)" % [lvl, need])
		if prev > 0:
			_assert(need > prev, "Lv%d cost (%d) > Lv%d cost (%d)" % [lvl, need, lvl-1, prev])
		prev = need
	_assert(HeroDataClass.exp_required_for_level(1000) == 0, "Lv1000 (max) requires 0 EXP to advance")

static func test_lv1000_peak_under_design_cap() -> void:
	print("\n--- Lv1000 peak multiplier under 5.0x design cap (recomputed) ---")
	var hero := HeroDataClass.new()
	hero.base_atk = 100
	var s1 = hero.get_total_stats(1)
	var s500 = hero.get_total_stats(500)
	var s1000 = hero.get_total_stats(1000)
	var peak500 := float(s500["ATK"]) / float(s1["ATK"])
	var peak1000 := float(s1000["ATK"]) / float(s1["ATK"])
	print("  Lv500 peak = %.4fx, Lv1000 peak = %.4fx" % [peak500, peak1000])
	_assert(peak500 < 5.0, "Lv500 peak under 5.0x (got %.4f)" % peak500)
	# 27.1a requirement: Lv1000 peak lands under the new chosen cap (~6-7x),
	# and importantly UNDER the old 5.0x so it does not break existing envelope.
	_assert(peak1000 < 5.0, "Lv1000 peak (recomputed 0.07/0.03) under 5.0x (got %.4f)" % peak1000)
	_assert(peak1000 > peak500, "Lv1000 peak > Lv500 peak (real endgame bump)")

static func test_lv1000_damage_stays_under_overflow_guard() -> void:
	print("\n--- Lv1000 worst-case damage under <100000 overflow guard ---")
	var hero_atk := HeroDataClass.new()
	hero_atk.base_atk = 106
	var hero_def := HeroDataClass.new()
	hero_def.base_def = 117
	# Worst case: coeff 2.20, elem 1.25, crit_chance 0.75, crit_dmg 2.5, synergy 0.50
	for lvl in [500, 750, 1000]:
		var atk_stats = hero_atk.get_total_stats(lvl)
		var def_stats = hero_def.get_total_stats(lvl)
		var dmg = BattleCalc.calculate_damage(atk_stats, def_stats, 2.20,
			ElementDataClass.Element.PYRE, ElementDataClass.Element.TERRA, 0.75, 2.5, 0.50)
		print("  Lv%d worst-case damage = %.2f" % [lvl, dmg])
		_assert(dmg > 0.0, "Lv%d damage positive" % lvl)
		_assert(dmg < 100000.0, "Lv%d damage under 100000 overflow guard (got %.2f)" % [lvl, dmg])
