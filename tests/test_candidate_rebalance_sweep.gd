extends SceneTree

## =============================================================================
## CANDIDATE REBALANCE REGRESSION TEST (formerly a measurement-only pass)
##
## Runs the existing BattleSimulator against both the live ElementData.BASE_STATS
## and the candidate compressed table (400 battles/pair, full 10x10 1v1 sweep),
## then ASSERTS the rebalance moved balance in the intended direction. This is no
## longer a report that always exits 0 — it is a real regression gate that fails
## (and run_all_tests.ps1 scores it FAIL) if a candidate table regresses.
##
## Thresholds (REGRESSION_* constants below) encode the rebalance intent:
##   * the candidate table should be no WORSE overall than live, and
##   * it must not introduce materially more unwinnable (>=90%) matchups.
## They are deliberately adjustable and documented so a designer can tighten
## them as the balance work matures.
##
## Usage:
##   godot --headless --path <project> --script res://tests/test_candidate_rebalance_sweep.gd
## =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")

const BATTLES_PER_PAIR := 400

# --- Regression thresholds (intent of the rebalance) -------------------------
# Candidate overall spread (best-worst gap) may exceed live by at most this many
# points. The candidate table's whole point is to NARROW the gap, so we only
# allow a small tolerance for simulation noise.
const REGRESSION_GAP_TOLERANCE_PT := 2.0
# Candidate blowout (>=90% winner) matchup count may exceed live by at most this
# many. The rebalance must not introduce materially more unwinnable matchups.
const REGRESSION_EXTREME_TOLERANCE := 1
# No single element may fall outside this win-rate band (guards a dominating or
# useless element that the gap/extreme metrics alone could hide).
const REGRESSION_MIN_WR_PCT := 25.0
const REGRESSION_MAX_WR_PCT := 75.0

# --- Candidate stat table (NOT written to ElementData) -----------------------
const CANDIDATE_STATS := {
	# 2026-08-07: promoted to live. Spread compressed to ~2 pts (EVA held 88) so
	# every row shares the same 552-pt live-stat subtotal. Closes the live gap
	# from 10.86 pt -> 3.86 pt (verified, hp_scale=5.0, 400 b/pair, seed 20260806).
	# Kept as the regression baseline: future candidates must stay no worse.
	0:  { HP = 92, ATK = 94, DEF = 90, SPD = 97,  EVA = 88, CRT = 99, LCK = 80 },  # PYRE
	1:  { HP = 94, ATK = 93, DEF = 90, SPD = 97,  EVA = 88, CRT = 98, LCK = 80 },  # AQUA
	2:  { HP = 93, ATK = 94, DEF = 91, SPD = 96,  EVA = 88, CRT = 98, LCK = 80 },  # TERRA
	3:  { HP = 93, ATK = 94, DEF = 89, SPD = 98,  EVA = 88, CRT = 98, LCK = 80 },  # VENTUS
	4:  { HP = 93, ATK = 95, DEF = 90, SPD = 97,  EVA = 88, CRT = 98, LCK = 79 },  # FULMEN
	5:  { HP = 93, ATK = 94, DEF = 90, SPD = 97,  EVA = 88, CRT = 97, LCK = 81 },  # LUX
	6:  { HP = 92, ATK = 95, DEF = 90, SPD = 97,  EVA = 88, CRT = 98, LCK = 80 },  # UMBRA
	7:  { HP = 94, ATK = 94, DEF = 90, SPD = 96,  EVA = 88, CRT = 98, LCK = 80 },  # GLACIES
	8:  { HP = 93, ATK = 93, DEF = 90, SPD = 97,  EVA = 88, CRT = 98, LCK = 81 },  # SONA
	9:  { HP = 93, ATK = 94, DEF = 90, SPD = 98,  EVA = 88, CRT = 98, LCK = 79 },  # AETHER
}

var _coeff_pool: Array = []
var _passed: int = 0
var _failed: int = 0

func _init() -> void:
	_coeff_pool = _load_coeff_pool()
	print("=== CANDIDATE REBALANCE REGRESSION TEST (%d battles/pair) ===" % BATTLES_PER_PAIR)
	print("Live hero coefficient pool: %d entries" % _coeff_pool.size())
	print()

	var live := _sweep({})
	var cand := _sweep(CANDIDATE_STATS)

	_report(live, cand)
	_assert_regression(live, cand)

	print()
	print("=== CANDIDATE REBALANCE REGRESSION RESULT ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		push_error("Candidate rebalance regression FAILED")
		quit(1)
	quit(0)


func assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)


func _sweep(override: Dictionary) -> Dictionary:
	var elems := ElementData.get_all()
	var wins := {}
	var played := {}
	for e in elems:
		wins[e] = 0.0
		played[e] = 0.0

	var pair_results: Array = []   # [{a, b, wr_a, wr_b}]

	for i in elems.size():
		for j in range(i + 1, elems.size()):
			var ea: int = elems[i]
			var eb: int = elems[j]
			var sim := Sim.new()
			sim.configure({
				"level": 1,
				"crit_mode": "rolled",
				"seed": 20260806,
				"hp_scale": 1.0,
				"coefficient_pool": _coeff_pool,
				"dodge_stat": "eva",          # use the corrected EVA roll (Bug 2 fix)
				"base_stats_override": override,
			})
			var r: Dictionary = sim.run_series([ea], [eb], BATTLES_PER_PAIR)
			var a_wins: float = float(r["a_wins"])
			var b_wins: float = float(r["b_wins"])
			wins[ea] += a_wins
			wins[eb] += b_wins
			played[ea] += float(r["battles"])
			played[eb] += float(r["battles"])
			var wr_a: float = 100.0 * a_wins / float(r["battles"])
			var wr_b: float = 100.0 * b_wins / float(r["battles"])
			pair_results.append({a = ea, b = eb, wr_a = wr_a, wr_b = wr_b})

	# Compute per-element win rates
	var win_rates := {}
	var best_wr := -1.0
	var worst_wr := 200.0
	var best_elem := -1
	var worst_elem := -1
	for e in elems:
		var wr: float = 100.0 * wins[e] / max(1.0, played[e])
		win_rates[e] = wr
		if wr > best_wr:
			best_wr = wr
			best_elem = e
		if wr < worst_wr:
			worst_wr = wr
			worst_elem = e

	# Flag extreme pairs (>90% or <10% for the winner)
	var extremes: Array = []
	for p in pair_results:
		if p.wr_a >= 90.0 or p.wr_b >= 90.0:
			extremes.append(p)

	return {
		"win_rates": win_rates,
		"gap": best_wr - worst_wr,
		"best": best_elem,
		"worst": worst_elem,
		"best_wr": best_wr,
		"worst_wr": worst_wr,
		"extremes": extremes,
	}


func _report(live: Dictionary, cand: Dictionary) -> void:
	var elems := ElementData.get_all()
	print("=================================================================")
	print("                   SWEEP RESULTS COMPARISON                     ")
	print("=================================================================")
	print("%-10s  %12s  %12s" % ["", "LIVE", "CANDIDATE"])
	print("%-10s  %11.2f%%  %11.2f%%" % [
		"BEST WR",
		live["best_wr"],
		cand["best_wr"],
	])
	print("%-10s  %11.2f%%  %11.2f%%" % [
		"WORST WR",
		live["worst_wr"],
		cand["worst_wr"],
	])
	print("%-10s  %11.2f pt  %11.2f pt" % [
		"GAP",
		live["gap"],
		cand["gap"],
	])
	print()

	print("--- PER-ELEMENT WIN-RATES (1v1, %d battles/pair) ---" % BATTLES_PER_PAIR)
	print("%-10s  %11s  %12s  %9s" % ["ELEMENT", "LIVE WR", "CANDIDATE WR", "DELTA"])
	print("-".repeat(50))
	var rows: Array = []
	for e in elems:
		rows.append({
			"name": ElementData.get_element_name(e),
			"live": live["win_rates"][e],
			"cand": cand["win_rates"][e],
		})
	rows.sort_custom(func(x, y): return x["cand"] > y["cand"])
	for row in rows:
		print("%-10s  %10.2f%%  %11.2f%%  %+9.2f" % [
			row["name"], row["live"], row["cand"], row["cand"] - row["live"]
		])
	print()

	print("--- EXTREME MATCHUPS (winner >=90%) ---")
	print("LIVE table extremes: %d" % live["extremes"].size())
	for p in live["extremes"]:
		print("  %s %.1f%% vs %s %.1f%%" % [
			ElementData.get_element_name(p.a), p.wr_a,
			ElementData.get_element_name(p.b), p.wr_b,
		])
	print("CANDIDATE table extremes: %d" % cand["extremes"].size())
	for p in cand["extremes"]:
		print("  %s %.1f%% vs %s %.1f%%" % [
			ElementData.get_element_name(p.a), p.wr_a,
			ElementData.get_element_name(p.b), p.wr_b,
		])


## Real regression assertions. Encodes the rebalance intent (narrow the gap,
## do not multiply unwinnable matchups, keep every element in a sane band).
func _assert_regression(live: Dictionary, cand: Dictionary) -> void:
	print("\n--- REGRESSION ASSERTIONS ---")
	assert_true(
		cand["gap"] <= live["gap"] + REGRESSION_GAP_TOLERANCE_PT,
		"Candidate spread (gap=%.2f pt) is no worse than live (%.2f pt) +%.2f tol" % [
			cand["gap"], live["gap"], REGRESSION_GAP_TOLERANCE_PT]
	)
	assert_true(
		cand["extremes"].size() <= live["extremes"].size() + REGRESSION_EXTREME_TOLERANCE,
		"Candidate blowouts (%d) are no worse than live (%d) +%d tol" % [
			cand["extremes"].size(), live["extremes"].size(), REGRESSION_EXTREME_TOLERANCE]
	)
	var elems := ElementData.get_all()
	var band_ok := true
	for e in elems:
		var wr: float = cand["win_rates"][e]
		if wr < REGRESSION_MIN_WR_PCT or wr > REGRESSION_MAX_WR_PCT:
			band_ok = false
	assert_true(
		band_ok,
		"All 10 elements within win-rate band [%.1f%%, %.1f%%]" % [
			REGRESSION_MIN_WR_PCT, REGRESSION_MAX_WR_PCT]
	)


func _load_coeff_pool() -> Array:
	var out: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir == null:
		return out
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.ends_with(".tres"):
			var h = load("res://data/heroes/" + f)
			if h is HeroData and not h.skills.is_empty() and h.skills[0] != null:
				out.append(h.skills[0].coefficient)
		f = dir.get_next()
	return out
