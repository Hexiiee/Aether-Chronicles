extends SceneTree

# =============================================================================
# PHASE 5 SWEEP RUNNER
# Executes the balance sweeps and writes one JSON per scenario. Scenarios whose
# JSON already exists are skipped, so a long run can be resumed.
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const OUT_DIR_BASE := "C:/Users/joshu/AppData/Local/Temp/kilo/phase5"

# Which unit stat the harness feeds resolve_hit()'s evasion roll. "lck"
# mirrors the LIVE game (combat_manager.gd:295 passes target.lck); "eva"
# mirrors the Phase 5a intent (EvasionChance = EVA / 1000). Set via
# PHASE5_DODGE_STAT so both baselines can be measured from one harness.
var dodge_stat: String = "lck"

# Sample sizes. Overridable via env vars so the whole pipeline can be smoke
# tested cheaply before committing to the full-size run.
var BATTLES_PER_MATCHUP := 10000   # §11.3 target
var MIXED_PAIRINGS := 500
var MIXED_BATTLES := 200
var PROBE_BATTLES := 20000
var OUT_DIR := OUT_DIR_BASE

func _init() -> void:
	var scale := OS.get_environment("PHASE5_SCALE")
	if scale != "":
		var f := float(scale)
		BATTLES_PER_MATCHUP = max(1, int(BATTLES_PER_MATCHUP * f))
		MIXED_PAIRINGS = max(1, int(MIXED_PAIRINGS * f))
		MIXED_BATTLES = max(1, int(MIXED_BATTLES * f))
		PROBE_BATTLES = max(1, int(PROBE_BATTLES * f))
	var tag := OS.get_environment("PHASE5_TAG")
	if tag != "":
		OUT_DIR = OUT_DIR_BASE + "_" + tag
	var ds := OS.get_environment("PHASE5_DODGE_STAT")
	if ds == "eva" or ds == "lck":
		dodge_stat = ds
	print("Sample sizes: %d battles/matchup, %d mixed pairings x %d, %d probe battles" % [
		BATTLES_PER_MATCHUP, MIXED_PAIRINGS, MIXED_BATTLES, PROBE_BATTLES])
	print("Dodge stat: %s  (live game uses lck via combat_manager.gd:295; eva is the Phase 5a intent)" % dodge_stat)
	print("Output: %s" % OUT_DIR)

	# PHASE5_FORCE=1 wipes any cached scenario JSONs so the run is fully fresh.
	# The sweep skips scenarios whose JSON already exists, so this is required
	# for trustworthy before/after comparisons.
	if OS.get_environment("PHASE5_FORCE") != "":
		for fname in DirAccess.get_files_at(OUT_DIR):
			if fname.ends_with(".json"):
				DirAccess.remove_absolute(OUT_DIR.path_join(fname))
		print("[force] cleared cached scenario JSONs in %s" % OUT_DIR)

	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	_scenario("protocol", func(): return _run_protocol_checks())
	_scenario("s1_duel_shipped", func(): return _run_matrix_sweep("Duel 1v1 - shipped math", 1, "expected", false, 1.0, 1))
	_scenario("s2_duel_rolled", func(): return _run_matrix_sweep("Duel 1v1 - crit rolled", 1, "rolled", false, 1.0, 1))
	_scenario("s3_team_rolled", func(): return _run_matrix_sweep("Team 4v4 mono - crit rolled", 4, "rolled", false, 1.0, 1))
	_scenario("s4_duel_lvl50", func(): return _run_matrix_sweep("Duel 1v1 - level 50", 1, "rolled", false, 1.0, 50))
	_scenario("s5_duel_sustained", func(): return _run_matrix_sweep("Duel 1v1 - sustained (coef 0.35)", 1, "rolled", false, 0.35, 1))
	_scenario("s6_mixed_noreact", func(): return _run_mixed("Mixed teams - reactions OFF", false))
	_scenario("s7_mixed_react", func(): return _run_mixed("Mixed teams - reactions ON", true))
	_scenario("s8_reaction_probes", func(): return _run_reaction_probes())
	_scenario("s9_synergy", func(): return _run_synergy_isolation())
	# GEAR BUDGET PROBE (Item 2 decision input) — three-way 10x10 duel round-robin
	# measuring the best-vs-worst win-rate gap against the §5 41pt baseline.
	_scenario("s10_max_gear", func(): return _run_max_gear())

	print("ALL SCENARIOS DONE")
	quit()


func _scenario(id: String, fn: Callable) -> void:
	var path := "%s/%s.json" % [OUT_DIR, id]
	if FileAccess.file_exists(path):
		print("[skip] %s (already computed)" % id)
		return
	print("[run ] %s ..." % id)
	var t0 := Time.get_ticks_msec()
	var data: Dictionary = fn.call()
	var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
	data["elapsed_sec"] = elapsed
	data["scenario_id"] = id
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("[done] %s in %.1fs" % [id, elapsed])


## Build a BattleSimulator with the selected dodge stat so every scenario
## measures the same evasion model. (resolve_hit reads the stat we set here.)
func _new_sim() -> Sim:
	var s := Sim.new()
	s.dodge_stat = dodge_stat
	return s


# -----------------------------------------------------------------------------
# §11.1 / §11.2 / §11.4 — static protocol checks
# -----------------------------------------------------------------------------

func _run_protocol_checks() -> Dictionary:
	var out := {"label": "Balance Testing Protocol (§11)"}

	out["matrix_symmetry"] = ElementMatrix.validate_symmetry()
	out["matrix_two_advantages"] = ElementMatrix.validate_advantages()

	var totals := []
	var all_640 := true
	for e in ElementData.get_all():
		var s := ElementData.get_base_stats(e)
		var total := 0
		for k in s:
			total += int(s[k])
		totals.append({"element": ElementData.get_element_name(e), "total": total})
		if total != 640:
			all_640 = false
	out["stat_totals"] = totals
	out["all_640"] = all_640

	# §11.4 — 4-hero resonance must not exceed +80% total stat boost.
	var worst := 0.0
	var worst_team := ""
	for e in ElementData.get_all():
		for h in ElementData.get_all():
			var team := [e, e, e, h]
			var res: float = BattleCalculator.get_same_element_resonance_bonus(team)
			var duals: Dictionary = BattleCalculator.get_dual_aspect_stat_multipliers(team)
			var best_dual := 0.0
			for k in duals:
				best_dual = max(best_dual, float(duals[k]) - 1.0)
			var total: float = res + best_dual
			if total > worst:
				worst = total
				worst_team = "%s x3 + %s" % [ElementData.get_element_name(e), ElementData.get_element_name(h)]
	# pure 4-of-a-kind
	for e in ElementData.get_all():
		var res: float = BattleCalculator.get_same_element_resonance_bonus([e, e, e, e])
		if res > worst:
			worst = res
			worst_team = "%s x4" % ElementData.get_element_name(e)
	out["max_synergy_stack"] = worst
	out["max_synergy_team"] = worst_team
	out["synergy_under_80"] = worst <= 0.80

	return out


# -----------------------------------------------------------------------------
# FULL MATRIX SWEEP — every ordered element matchup
# -----------------------------------------------------------------------------

func _run_matrix_sweep(label: String, team_size: int, crit_mode: String, reactions: bool, coef: float, level: int) -> Dictionary:
	var sim = _new_sim()
	sim.configure({
		"level": level,
		"crit_mode": crit_mode,
		"reactions": reactions,
		"skill_coefficient": coef,
		"seed": 20260804,
	})

	var elements := ElementData.get_all()
	var matchups := []
	var per_element := {}
	for e in elements:
		per_element[int(e)] = {"wins": 0, "losses": 0, "draws": 0, "battles": 0}

	var total_actions := 0
	var total_rounds := 0
	var total_battles := 0
	var total_attacks := 0
	var hp_bars := 0.0
	var kills := 0

	for a in elements:
		for b in elements:
			var ta := []
			var tb := []
			for i in range(team_size):
				ta.append(a)
				tb.append(b)
			var r: Dictionary = sim.run_series(ta, tb, BATTLES_PER_MATCHUP)

			matchups.append({
				"a": ElementData.get_element_name(a),
				"b": ElementData.get_element_name(b),
				"a_wins": r["a_wins"],
				"b_wins": r["b_wins"],
				"draws": r["draws"],
				"battles": r["battles"],
				"avg_actions": float(r["total_actions"]) / float(r["battles"]),
				"multiplier": ElementMatrix.get_multiplier(a, b),
			})

			per_element[int(a)]["wins"] += r["a_wins"]
			per_element[int(a)]["losses"] += r["b_wins"]
			per_element[int(a)]["draws"] += r["draws"]
			per_element[int(a)]["battles"] += r["battles"]
			per_element[int(b)]["wins"] += r["b_wins"]
			per_element[int(b)]["losses"] += r["a_wins"]
			per_element[int(b)]["draws"] += r["draws"]
			per_element[int(b)]["battles"] += r["battles"]

			total_actions += r["total_actions"]
			total_rounds += r["total_rounds"]
			total_battles += r["battles"]
			total_attacks += r["total_attacks"]
			hp_bars += r["hp_bars_per_hit"]
			kills += r["kills"]

	var elem_rows := []
	for e in elements:
		var d: Dictionary = per_element[int(e)]
		elem_rows.append({
			"element": ElementData.get_element_name(e),
			"wins": d["wins"],
			"losses": d["losses"],
			"draws": d["draws"],
			"battles": d["battles"],
			"win_rate": float(d["wins"]) / float(d["battles"]) * 100.0,
		})

	return {
		"label": label,
		"team_size": team_size,
		"crit_mode": crit_mode,
		"level": level,
		"coefficient": coef,
		"battles_per_matchup": BATTLES_PER_MATCHUP,
		"total_battles": total_battles,
		"avg_actions_per_battle": float(total_actions) / float(total_battles),
		"avg_rounds_per_battle": float(total_rounds) / float(total_battles),
		"avg_hp_bar_per_hit": hp_bars / float(total_attacks),
		"kill_per_attack": float(kills) / float(total_attacks),
		"elements": elem_rows,
		"matchups": matchups,
	}


# -----------------------------------------------------------------------------
# MIXED-TEAM SWEEP — reactions need cross-element teams to fire at all
# -----------------------------------------------------------------------------

func _random_teams(seed_val: int) -> Array:
	# Deterministic set of random 4-distinct-element team pairings, identical
	# between the reactions-off and reactions-on runs so they are comparable.
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	var elements := ElementData.get_all()
	var pairings := []
	for i in range(MIXED_PAIRINGS):
		var a := elements.duplicate()
		var b := elements.duplicate()
		_shuffle(a, r)
		_shuffle(b, r)
		pairings.append([a.slice(0, 4), b.slice(0, 4)])
	return pairings


func _shuffle(arr: Array, r: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _run_mixed(label: String, reactions: bool) -> Dictionary:
	var sim = _new_sim()
	sim.configure({
		"level": 1,
		"crit_mode": "rolled",
		"reactions": reactions,
		"skill_coefficient": 1.0,
		"seed": 20260804,
	})
	var pairings := _random_teams(20260804)
	var a_wins := 0
	var b_wins := 0
	var draws := 0
	var total_battles := 0
	var total_actions := 0
	for pair in pairings:
		var ta: Array = pair[0]
		var tb: Array = pair[1]
		var r: Dictionary = sim.run_series(ta, tb, MIXED_BATTLES)
		a_wins += r["a_wins"]
		b_wins += r["b_wins"]
		draws += r["draws"]
		total_battles += r["battles"]
		total_actions += r["total_actions"]
	return {
		"label": label,
		"pairings": MIXED_PAIRINGS,
		"battles_per_pairing": MIXED_BATTLES,
		"total_battles": total_battles,
		"a_wins": a_wins,
		"b_wins": b_wins,
		"draws": draws,
		"avg_actions_per_battle": float(total_actions) / float(total_battles),
		"a_win_rate": float(a_wins) / float(total_battles) * 100.0,
		"b_win_rate": float(b_wins) / float(total_battles) * 100.0,
	}


# -----------------------------------------------------------------------------
# §5 — REACTION CONTRIBUTION PROBE
# For each ordered element pair, run the duel twice: reactions OFF and reactions
# ON (mirrored, so both elements get a fair shake). Extra damage attributable to
# reactions = (on_damage - off_damage). Share = extra / on_damage.
# -----------------------------------------------------------------------------

func _run_reaction_probes() -> Dictionary:
	var off := _new_sim()
	off.configure({"level": 1, "crit_mode": "rolled", "reactions": false, "seed": 20260804})
	var on := _new_sim()
	on.configure({"level": 1, "crit_mode": "rolled", "reactions": true, "seed": 20260804})
	var elements := ElementData.get_all()
	var probes := []
	var total_on := 0.0
	var total_extra := 0.0
	for a in elements:
		for b in elements:
			var r_off: Dictionary = off.run_series([a], [b], PROBE_BATTLES)
			var r_on: Dictionary = on.run_series([a], [b], PROBE_BATTLES)
			var extra: float = r_on["total_damage"] - r_off["total_damage"]
			var share: float = extra / max(1.0, r_on["total_damage"]) * 100.0
			probes.append({
				"a": ElementData.get_element_name(a),
				"b": ElementData.get_element_name(b),
				"on_damage": int(r_on["total_damage"]),
				"off_damage": int(r_off["total_damage"]),
				"reaction_extra": int(extra),
				"reaction_share_pct": share,
			})
			total_on += r_on["total_damage"]
			total_extra += extra
	return {
		"label": "Reaction contribution probes (all ordered element pairs)",
		"probes": probes,
		"overall_reaction_share_pct": total_extra / max(1.0, total_on) * 100.0,
	}


# -----------------------------------------------------------------------------
# §5 — SYNERGY WIN RATE BONUS, isolated
# Perfect mirror match; team A gets its natural 4-of-a-kind resonance, team B
# is forced to zero synergy. Any win rate above 50% is purely the resonance.
# -----------------------------------------------------------------------------

func _run_synergy_isolation() -> Dictionary:
	var rows := []
	var sum_rate := 0.0
	for e in ElementData.get_all():
		var sim = _new_sim()
		sim.configure({
			"level": 1,
			"crit_mode": "rolled",
			"reactions": false,
			"seed": 20260804,
			"synergy_override": [-1.0, 0.0],
		})
		var r: Dictionary = sim.run_series([e, e, e, e], [e, e, e, e], BATTLES_PER_MATCHUP)
		var rate := float(r["a_wins"]) / float(r["battles"]) * 100.0
		sum_rate += rate
		rows.append({
			"element": ElementData.get_element_name(e),
			"resonance_win_rate": rate,
			"avg_actions": float(r["total_actions"]) / float(r["battles"]),
		})
	return {
		"label": "Synergy isolation (4x resonance vs same team with synergy off)",
		"rows": rows,
		"avg_resonance_win_rate": sum_rate / 10.0,
		"resonance_bonus_pct": sum_rate / 10.0 - 50.0,
	}


# -----------------------------------------------------------------------------
# GEAR BUDGET PROBE — Item 2 decision input
#
# Three-way 1v1 round-robin across all 10 elements, measuring the best-vs-worst
# win-rate gap (the §5 target is <5pt, current shipped baseline ~41pt). Gear is
# modelled as a multiplicative stat bonus (same shape as the dual-aspect bonus
# already in BattleCalculator.apply_stat_multipliers): effective_stat =
# base * (1 + gear[stat]). This keeps the 640-pt table untouched — gear scales
# the assembled unit, it does not rewrite the validated budget.
#
#   baseline      : no gear (gap should reproduce the ~41pt shipped figure)
#   max_gear      : every stat +36.7% on BOTH sides (full SSS+ 4-slot set)
#   single_axis   : +18.4% on ATK only on BOTH sides (worst-case mono-stacking)
#
# If all three gaps are ~equal, gear is balance-neutral at the chosen ceiling
# and the §5 gap is not reopened by the second stat budget. If max_gear widens
# the gap, the proposed +40% cap is too high and must be lowered.
# -----------------------------------------------------------------------------

const GEAR_STAT_KEYS := ["HP", "ATK", "DEF", "SPD", "EVA", "CRT", "LCK"]

func _make_gear_map(pct: float, only_stat: String) -> Dictionary:
	var m := {}
	for k in GEAR_STAT_KEYS:
		m[k] = 0.0
	if only_stat != "":
		m[only_stat] = pct
	else:
		for k in GEAR_STAT_KEYS:
			m[k] = pct
	return m


func _run_gear_round_robin(label: String, gear_pct: float, only_stat: String) -> Dictionary:
	var sim = _new_sim()
	sim.configure({"level": 1, "crit_mode": "rolled", "reactions": false, "skill_coefficient": 1.0, "seed": 20260804})
	sim.gear_stats = _make_gear_map(gear_pct, only_stat)
	var elements := ElementData.get_all()
	var rows: Array = []
	for e in elements:
		var row0: Dictionary = {"element": ElementData.get_element_name(e), "wins": 0, "battles": 0}
		rows.append(row0)
	for ai in range(elements.size()):
		for bi in range(elements.size()):
			if ai == bi:
				continue
			var r: Dictionary = sim.run_series([elements[ai]], [elements[bi]], BATTLES_PER_MATCHUP)
			var rw: Dictionary = rows[ai]
			rw["wins"] = int(rw["wins"]) + int(r["a_wins"])
			rw["battles"] = int(rw["battles"]) + int(r["battles"])
	var best := -1.0
	var worst := 101.0
	var best_name := ""
	var worst_name := ""
	for row in rows:
		var rr: Dictionary = row
		var wr: float = float(rr["wins"]) / float(rr["battles"]) * 100.0
		rr["win_rate"] = wr
		if wr > best:
			best = wr
			best_name = str(rr["element"])
		if wr < worst:
			worst = wr
			worst_name = str(rr["element"])
	return {"label": label, "gear_pct": gear_pct, "only_stat": only_stat, "rows": rows, "best_element": best_name, "best_win_rate": best, "worst_element": worst_name, "worst_win_rate": worst, "win_rate_gap": best - worst}


func _run_max_gear() -> Dictionary:
	return {
		"label": "Gear budget probe (10x10 1v1 round-robin, best-vs-worst gap)",
		"battles_per_matchup": BATTLES_PER_MATCHUP,
		"baseline": _run_gear_round_robin("Baseline (no gear)", 0.0, ""),
		"max_gear": _run_gear_round_robin("Max gear (all stat +36.7%, both sides)", 0.367, ""),
		"single_axis": _run_gear_round_robin("Worst-case single axis (ATK +18.4%, both sides)", 0.184, "ATK"),
	}
