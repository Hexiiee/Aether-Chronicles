extends Node

## Style-A test (static funcs + static counters) — runs via _live_count_runner.tscn
##
## PERMANENT REGRESSION TEST — §5a Evasion is wired into LIVE combat.
##
## Drives the real CombatManager damage pipeline (_resolve_skill, the function
## that owns the BattleCalculator.resolve_hit call), NOT BattleCalculator in
## isolation. Unit tests on BattleCalculator passed for months while EVA was
## dead in real battle, so this suite asserts on live combat outcomes only.
##
## Guards three separate historical defects:
##   1. resolve_hit's evasion arg was fed `target.lck` instead of `target.eva`
##      (fixed in commit 0d3724e) -> Test C proves LCK cannot cause dodges.
##   2. resolve_hit's {"dodged": true} result was never checked, so a dodge fell
##      through the max(1, ...) floor and landed as a 1-damage hit that still
##      applied status and never emitted evasion_occurred -> Tests D/E.
##   3. Test F pins the real source of a unit's EVA: the locked ElementData
##      640-point table (NOT HeroData.base_eva, which get_total_stats ignores).
##
## NOTE ON METHOD: EVA is varied by writing the live unit dictionary's "eva"
## field, which is precisely the value combat_manager.gd reads when it calls
## resolve_hit. Varying it via element instead would also change elemental
## effectiveness, crit and status, confounding the dodge-rate measurement.

static var _passed: int = 0
static var _failed: int = 0

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func assert_equals(a, b, msg: String = "") -> void:
	assert_true(a == b, "%s (got %s, expected %s)" % [msg, str(a), str(b)])

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

## Terra vs Terra: a NON-reacting, neutral-effectiveness pair, so reaction and
## element multipliers never confound the damage assertions.
static func make_hero(element: int) -> HeroData:
	var h := HeroData.new()
	h.id = "eva_probe_%d" % element
	h.display_name = "EvaProbe"
	h.primary_element = element
	h.secondary_element = HeroData.NONE_ELEMENT
	h.skills = []
	return h

static func make_skill() -> SkillData:
	var s := SkillData.new()
	s.id = "eva_probe_skill"
	s.element = ElementData.Element.TERRA
	s.coefficient = 1.0
	s.target_type = SkillData.TargetType.ENEMY_SINGLE
	s.tags = []
	return s

## Build a live CombatManager, force the defender's live combat stats, then
## sample `trials` real attacks through _resolve_skill.
## Returns {"dodges", "hits", "signals", "min_hit_damage"}.
static func sample_live_combat(defender_eva: int, defender_lck: int, trials: int, seed_val: int) -> Dictionary:
	var attacker_hero := make_hero(ElementData.Element.TERRA)
	var defender_hero := make_hero(ElementData.Element.TERRA)
	var skill := make_skill()
	attacker_hero.skills = [skill]
	defender_hero.skills = [skill]

	var cm := CombatManager.new()
	# Cadence off: timing multipliers would otherwise perturb damage per hit.
	cm.cadence_enabled = false
	cm.start_combat([attacker_hero], [defender_hero], 1)
	cm.evasion_rng.seed = seed_val

	var attacker: Dictionary = cm.player_team[0]
	var defender: Dictionary = cm.enemy_team[0]

	# Force the exact live stats under test. `eva` is the field passed to
	# BattleCalculator.resolve_hit; `crt` is zeroed to remove crit variance;
	# HP is raised so the defender survives the whole sampling loop.
	defender["eva"] = defender_eva
	defender["lck"] = defender_lck
	defender["max_hp"] = 100000
	attacker["crt"] = 0

	var counts := {"dodges": 0, "hits": 0, "signals": 0, "min_hit_damage": 1 << 30}
	cm.evasion_occurred.connect(func(_t, _e): counts["signals"] += 1)

	for _i in range(trials):
		# Reset per-trial state so every sample is an independent clean hit.
		defender["hp"] = defender["max_hp"]
		defender["alive"] = true
		defender["status_effects"].clear()
		attacker["status_effects"].clear()
		var before: int = defender["hp"]
		cm._resolve_skill(attacker, defender, skill)
		var dealt: int = before - int(defender["hp"])
		if dealt == 0:
			counts["dodges"] += 1
		else:
			counts["hits"] += 1
			counts["min_hit_damage"] = mini(counts["min_hit_damage"], dealt)

	cm.free()
	return counts

# -----------------------------------------------------------------------------

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE COMBAT EVASION (§5a) TEST ===")
	test_zero_eva_never_dodges()
	test_high_eva_dodges_at_expected_rate()
	test_lck_does_not_cause_dodges()
	test_dodge_emits_signal_and_zero_damage()
	test_eva_changes_outcome_same_seed()
	test_unit_eva_comes_from_element_table()
	print("=== DONE: passed=%d failed=%d ===" % [_passed, _failed])

# A. EVA 0 -> literally zero dodges in live combat.
static func test_zero_eva_never_dodges() -> void:
	print("--- Test A: EVA=0 never dodges in live combat ---")
	var r := sample_live_combat(0, 0, 2000, 12345)
	assert_equals(r["dodges"], 0, "EVA=0 produced no dodges over 2000 live attacks")
	assert_equals(r["hits"], 2000, "EVA=0 landed all 2000 attacks")

# B. EVA -> dodges at the documented rate (EVA/1000, capped at 25%).
static func test_high_eva_dodges_at_expected_rate() -> void:
	print("--- Test B: EVA drives the live dodge rate ---")
	var r100 := sample_live_combat(100, 0, 4000, 999)
	var rate100: float = float(r100["dodges"]) / 4000.0
	print("    EVA=100 live dodge rate: %.4f (expect ~0.10)" % rate100)
	assert_true(abs(rate100 - 0.10) < 0.02, "EVA=100 dodge rate ~10%% in live combat")

	var r250 := sample_live_combat(250, 0, 4000, 999)
	var rate250: float = float(r250["dodges"]) / 4000.0
	print("    EVA=250 live dodge rate: %.4f (expect ~0.25 cap)" % rate250)
	assert_true(abs(rate250 - 0.25) < 0.02, "EVA=250 dodge rate ~25%% (cap) in live combat")

	var r500 := sample_live_combat(500, 0, 4000, 999)
	var rate500: float = float(r500["dodges"]) / 4000.0
	print("    EVA=500 live dodge rate: %.4f (expect ~0.25, capped)" % rate500)
	assert_true(abs(rate500 - 0.25) < 0.02, "EVA=500 stays at the 25%% cap in live combat")

	assert_true(r250["dodges"] > r100["dodges"], "higher EVA dodges strictly more often")

# C. REGRESSION for the lck-vs-eva parameter bug: LCK must never cause a dodge.
static func test_lck_does_not_cause_dodges() -> void:
	print("--- Test C: LCK does NOT feed the evasion roll (param regression) ---")
	var r := sample_live_combat(0, 9999, 3000, 4242)
	assert_equals(r["dodges"], 0, "EVA=0 + LCK=9999 still produced ZERO dodges")
	assert_equals(r["signals"], 0, "no evasion_occurred emitted from LCK alone")

# D. A dodge is a TRUE miss: exactly 0 damage AND the signal fires.
static func test_dodge_emits_signal_and_zero_damage() -> void:
	print("--- Test D: a dodge is a true 0-damage miss, surfaced by signal ---")
	var r := sample_live_combat(250, 0, 4000, 7)
	assert_true(r["dodges"] > 0, "sampled at least one real dodge (got %d)" % r["dodges"])
	assert_equals(r["signals"], r["dodges"], "evasion_occurred fired exactly once per dodge")
	# The historical bug: a dodge fell through max(1, ...) and dealt 1 damage,
	# so it registered as a hit. A real miss must subtract exactly 0 HP.
	assert_true(r["min_hit_damage"] > 1, "no 1-damage 'phantom dodge' hits (min real hit = %d)" % r["min_hit_damage"])

# E. Same RNG seed, EVA alone changes hit/miss outcomes. End-to-end proof.
static func test_eva_changes_outcome_same_seed() -> void:
	print("--- Test E: same seed, EVA alone changes hit/miss outcomes ---")
	var low := sample_live_combat(0, 0, 1500, 20260807)
	var high := sample_live_combat(250, 0, 1500, 20260807)
	print("    EVA=0   -> hits=%d dodges=%d" % [low["hits"], low["dodges"]])
	print("    EVA=250 -> hits=%d dodges=%d" % [high["hits"], high["dodges"]])
	assert_true(low["dodges"] != high["dodges"], "EVA alone changed the outcome under an identical seed")
	assert_true(high["hits"] < low["hits"], "higher EVA reduced the number of landed hits")

# F. Pin where a real unit's EVA comes from: the locked ElementData table, via
#    get_total_stats -> _create_unit. HeroData.base_eva is NOT consulted.
#    This is what makes EVA meaningful for real heroes in a real battle.
static func test_unit_eva_comes_from_element_table() -> void:
	print("--- Test F: real units inherit EVA from the locked element table ---")
	var terra := make_hero(ElementData.Element.TERRA)     # table EVA = 60
	var ventus := make_hero(ElementData.Element.VENTUS)   # table EVA = 110
	var skill := make_skill()
	terra.skills = [skill]
	ventus.skills = [skill]

	# base_eva is deliberately set to an absurd value to prove it is ignored.
	terra.base_eva = 9999
	ventus.base_eva = 9999

	var cm := CombatManager.new()
	cm.cadence_enabled = false
	cm.start_combat([terra], [ventus], 1)

	var t_unit: Dictionary = cm.player_team[0]
	var v_unit: Dictionary = cm.enemy_team[0]
	print("    Terra unit eva=%d, Ventus unit eva=%d" % [int(t_unit["eva"]), int(v_unit["eva"])])

	assert_equals(int(t_unit["eva"]), 60, "Terra unit EVA = 60 (from ElementData table)")
	assert_equals(int(v_unit["eva"]), 110, "Ventus unit EVA = 110 (from ElementData table)")
	assert_true(int(v_unit["eva"]) > int(t_unit["eva"]), "evasive element really is harder to hit")
	assert_true(int(t_unit["eva"]) != 9999, "HeroData.base_eva is ignored by get_total_stats (dead field)")
	cm.free()
