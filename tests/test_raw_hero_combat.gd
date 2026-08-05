extends SceneTree
class_name TestRawHeroCombat

# =============================================================================
# LIVE PROOF — RAW .tres HEROES DEAL REAL DAMAGE (no manual skill injection)
#
# This is the Step-1 / "prove live" gate from the consolidation plan. It loads
# REAL hero .tres resources straight from disk (every one ships with
# `skills = []` — the production gap), starts a real CombatManager, and asserts
# that `damage_dealt` fires with a non-zero amount. No test code sets
# `hero.skills` manually; skills are resolved autonomously by
# SkillLoadoutManager at unit creation (non-mutating of the shared .tres).
#
# Run live:  LIVE_TARGET=test_raw_hero_combat  (via res://_live_count_runner.tscn)
# =============================================================================

static var _passed: int = 0
static var _failed: int = 0
static var _hits: int = 0
static var _total: int = 0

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
	_hits = 0
	_total = 0
	print("=== RAW .tres HERO COMBAT — LIVE DAMAGE PROOF ===")
	print()
	test_raw_heroes_deal_damage()
	print()

static func _load(name: String) -> HeroData:
	return load("res://data/heroes/%s.tres" % name) as HeroData

static func _on_damage(_target, amount: int, _element) -> void:
	_hits += 1
	_total += amount

static func test_raw_heroes_deal_damage() -> void:
	print("--- Loading RAW .tres heroes (skills intentionally empty on disk) ---")
	var players := [_load("hero_ignis"), _load("hero_marina"), _load("hero_stone")]
	var enemies := [_load("hero_volt"), _load("hero_frost"), _load("hero_coral")]

	# Precondition: these are the unmodified production resources — skills == [].
	for h in players + enemies:
		assert_true(h.skills.is_empty(),
			"raw .tres hero '%s' ships with skills == [] (no manual injection)" % h.id)

	var cm := CombatManager.new()
	# Add to the live tree so the damage_dealt signal reaches our handler,
	# exactly like production (combat_arena.tscn parents the CombatManager).
	Engine.get_main_loop().root.add_child(cm)
	cm.damage_dealt.connect(_on_damage)

	# Start a real battle from the raw resources — no skill assignment here.
	cm.start_combat(players, enemies, 1)
	cm.evasion_rng.seed = 1  # deterministic: hits land (5% dodge floor)

	# Every combat unit must carry a resolved skill (auto-assigned).
	for u in cm.get_all_units():
		assert_true(u["skills"].size() > 0,
			"unit %s has resolved skill(s) via SkillLoadoutManager" % u["hero_data"].id)

	# Drive the player's turns; enemies act automatically inside _advance_turn.
	var guard := 300
	while cm.state != CombatManager.State.ENDED and guard > 0:
		guard -= 1
		if cm.state == CombatManager.State.SELECT_TARGET:
			var cur = cm.get_current_unit()
			if cur == null or not cur.alive:
				break
			var foes = cm.enemy_team.filter(func(e): return e.alive)
			if foes.is_empty():
				break
			cm.player_select_target(cur, foes[0])
		else:
			break

	assert_true(_hits > 0, "damage_dealt signal fired at least once (hits=%d)" % _hits)
	assert_true(_total > 0, "total damage_dealt > 0 (total=%d)" % _total)

	# Non-mutating: the shared cached .tres HeroData was NOT contaminated.
	for h in players + enemies:
		assert_true(h.skills.is_empty(),
			"raw hero '%s' not mutated by combat (skills still [])" % h.id)

	print("✓ Raw .tres heroes dealt %d total damage across %d hits; no manual injection." % [_total, _hits])
	cm.queue_free()

# -----------------------------------------------------------------------------
# Assertion helpers (mirrors test_reaction_integration.gd)
# -----------------------------------------------------------------------------

static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT TRUE FAILED: " + message)
	else:
		_passed += 1

static func assert_false(condition, message: String) -> void:
	assert_true(not condition, message)
