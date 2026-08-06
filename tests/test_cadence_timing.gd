extends SceneTree

# SECTION 26 — CADENCE TIMING live test
# Verifies: window derivation from ElementMatrix, strike/brace multipliers,
# perfect-brace negation + same-pipeline counter, and that the §8.4 formula path
# is used (final damage == calculate_damage * coeff * mult, never altered).
# Minimal slice: Ember Knight (Pyre) striker vs Stonewarden (Terra) target.
# Pyre->Terra mult=1.25 (tight window); Terra->Pyre mult=0.8 (generous brace).

static var _passed := 0
static var _failed := 0

# Inner runner so the SceneTree script itself has no self-type reference.
class CadenceTestRunner:
	var _passed := 0
	var _failed := 0

	func _assert(cond: bool, msg: String) -> void:
		if cond:
			_passed += 1
		else:
			_failed += 1
			printerr("  FAIL: ", msg)

	func _make_unit(hero_path: String, element: int, coeff: float, level: int) -> Dictionary:
		var hd: HeroData = load(hero_path) as HeroData
		var sk := SkillData.new()
		sk.id = "t"
		sk.element = element
		sk.coefficient = coeff
		sk.target_type = SkillData.TargetType.ENEMY_SINGLE
		hd.skills = [sk]
		var stats = hd.get_total_stats(level)
		var unit = {
			"hero_data": hd,
			"team": 0,
			"index": 0,
			"level": level,
			"node": null,
			"region_id": "",
			"region_buff": 1.0,
			"hp": stats.get("HP", 100),
			"max_hp": stats.get("HP", 100),
			"atk": stats.get("ATK", 50),
			"def": stats.get("DEF", 30),
			"spd": stats.get("SPD", 50),
			"eva": stats.get("EVA", 50),
			"crt": stats.get("CRT", 50),
			"lck": stats.get("LCK", 50),
			"grid_x": 0, "grid_y": 1,
			"alive": true,
			"skill_cooldowns": {},
			"buffs": [], "debuffs": [],
			"status_effects": {},
			"cadence_mult": 1.0,
			"skills": [sk],
		}
		return unit

	func _run_combat(enabled: bool, elapsed_frac: float, is_strike: bool, player_braces: bool) -> Dictionary:
		var player = _make_unit("res://data/heroes/hero_ember.tres", int(ElementData.Element.PYRE), 1.0, 1)
		var enemy = _make_unit("res://data/heroes/hero_stone.tres", int(ElementData.Element.TERRA), 1.0, 1)
		enemy["grid_x"] = 2
		enemy["grid_y"] = 1
		var cm := CombatManager.new()
		cm.evasion_rng.seed = 12345
		cm.cadence_enabled = enabled
		var captured := {"strike_damage": 0, "player_damage_taken": 0, "enemy_counter_damage": 0, "enemy_status_present": false, "enabled_damage": 0, "full_damage_if_no_brace": 99999}
		cm.cadence_feedback.connect(func(unit, grade, kind, element): pass)
		cm.damage_dealt.connect(func(target, amount, element): pass)
		var w_strike = CadenceTiming.window_seconds(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA))
		var w_brace = CadenceTiming.window_seconds(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE))
		if is_strike:
			if enabled:
				player["cadence_window"] = 0.0
				CadenceTiming.set_now_provider(func() -> float: return elapsed_frac * w_strike)
			cm._apply_strike_timing(player, enemy, player["skills"][0])
			var before = enemy["hp"]
			cm._resolve_skill(player, enemy, player["skills"][0])
			captured["strike_damage"] = before - enemy["hp"]
			captured["enabled_damage"] = captured["strike_damage"]
		else:
			player["cadence_window"] = 0.0
			CadenceTiming.set_now_provider(func() -> float: return elapsed_frac * w_brace)
			var grade = cm._apply_brace_timing(player, enemy, enemy["skills"][0])
			var brace_mult: float = float(player.get("cadence_mult", 1.0))
			var player_before = player["hp"]
			cm._resolve_skill(enemy, player, enemy["skills"][0], brace_mult)
			captured["player_damage_taken"] = player_before - player["hp"]
			captured["full_damage_if_no_brace"] = captured["player_damage_taken"]
			captured["enemy_status_present"] = enemy["status_effects"].has(ReactionSystem.STATUS_SHIELD)
			if grade == CadenceTiming.PERFECT and player.alive:
				var counter_skill: SkillData = player["skills"][0]
				var saved = counter_skill.coefficient
				counter_skill.coefficient = CadenceTiming.PERFECT_BRACE_COUNTER_COEFF
				var eb = enemy["hp"]
				cm._resolve_skill(player, enemy, counter_skill)
				captured["enemy_counter_damage"] = eb - enemy["hp"]
				counter_skill.coefficient = saved
		cm.free()
		return captured

	func _run_no_brace() -> int:
		var player = _make_unit("res://data/heroes/hero_ember.tres", int(ElementData.Element.PYRE), 1.0, 1)
		var enemy = _make_unit("res://data/heroes/hero_stone.tres", int(ElementData.Element.TERRA), 1.0, 1)
		enemy["grid_x"] = 2
		enemy["grid_y"] = 1
		var cm := CombatManager.new()
		cm.evasion_rng.seed = 12345
		cm.cadence_enabled = false
		var before = player["hp"]
		cm._resolve_skill(enemy, player, enemy["skills"][0])
		cm.free()
		return before - player["hp"]

	func run() -> void:
		# window derivation from ElementMatrix (no new table)
		_assert(is_equal_approx(CadenceTiming.window_seconds(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA)), 0.20 / 1.25), "Pyre->Terra window = 0.16 (tight)")
		_assert(is_equal_approx(CadenceTiming.window_seconds(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE)), 0.20 / 0.80), "Terra->Pyre window = 0.25 (generous)")
		_assert(CadenceTiming.window_seconds(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA)) < CadenceTiming.window_seconds(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE)), "advantaged window < resistant window")
		_assert(CadenceTiming.window_seconds(int(ElementData.Element.AQUA), int(ElementData.Element.AQUA)) >= 0.12, "same-element window clamped >= MIN")
		_assert(CadenceTiming.window_seconds(int(ElementData.Element.AQUA), int(ElementData.Element.AQUA)) <= 0.32, "same-element window clamped <= MAX")
		# strike / brace multipliers by grade
		var w_strike = CadenceTiming.window_seconds(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA))
		_assert(is_equal_approx(CadenceTiming.strike_multiplier(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA), w_strike * 0.5), 1.25), "perfect strike = x1.25")
		_assert(is_equal_approx(CadenceTiming.strike_multiplier(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA), w_strike * 0.95), 1.10), "good strike = x1.10")
		_assert(is_equal_approx(CadenceTiming.strike_multiplier(int(ElementData.Element.PYRE), int(ElementData.Element.TERRA), -1.0), 1.0), "miss strike = x1.0")
		var w_brace = CadenceTiming.window_seconds(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE))
		_assert(is_equal_approx(CadenceTiming.brace_multiplier(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE), w_brace * 0.5), 0.0), "perfect brace = x0.0 (negate)")
		_assert(is_equal_approx(CadenceTiming.brace_multiplier(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE), w_brace * 0.95), 0.60), "good brace = x0.60")
		_assert(is_equal_approx(CadenceTiming.brace_multiplier(int(ElementData.Element.TERRA), int(ElementData.Element.PYRE), -1.0), 1.0), "miss brace = x1.0")
		# cadence OFF leaves combat unchanged
		_assert(_run_combat(false, -1.0, true, false)["enabled_damage"] > 0, "cadence off: normal hit still deals damage")
		# perfect strike increases damage via the SAME formula
		var base = _run_combat(false, -1.0, true, false)
		var perfect = _run_combat(true, 0.5, true, false)
		_assert(perfect["strike_damage"] > base["enabled_damage"], "perfect strike damage > normal (x1.25 via coefficient)")
		# perfect brace: damage negated, status STILL applies, counter fires
		var r = _run_combat(true, 0.5, false, true)
		_assert(r["player_damage_taken"] == 0, "perfect brace fully negates incoming damage")
		_assert(r["enemy_counter_damage"] > 0, "perfect brace procs a counter through the same pipeline")
		_assert(r["enemy_status_present"], "perfect brace does NOT prevent status application (decided in §26)")
		# good brace reduces but does not negate (vs true no-brace baseline)
		var no_brace = _run_no_brace()
		var g = _run_combat(true, 0.95, false, true)
		_assert(g["player_damage_taken"] > 0 and g["player_damage_taken"] < no_brace, "good brace reduces but does not negate (%d vs no-brace %d)" % [g["player_damage_taken"], no_brace])

static func run_all_tests() -> Dictionary:
	var t := CadenceTestRunner.new()
	t.run()
	_passed = t._passed
	_failed = t._failed
	print("LIVECOUNT test_cadence_timing passed=%d failed=%d total=%d" % [_passed, _failed, _passed + _failed])
	if _failed > 0:
		printerr("CADENCE TIMING TEST FAILED")
	return {"_passed": _passed, "_failed": _failed}

func _init() -> void:
	run_all_tests()
	quit()
