extends SceneTree

## =============================================================================
## CANDIDATE REBALANCE MEASUREMENT PASS — measurement only, no live changes
##
## Runs the existing BattleSimulator (same path as _balance_report.gd) against
## both the live ElementData.BASE_STATS and the candidate compressed table,
## 400 battles/pair, full 10×10 1v1 sweep.
##
## Usage:
##   godot --headless --path <project> --script res://tests/test_candidate_rebalance_sweep.gd
## =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")

const BATTLES_PER_PAIR := 400

# --- Candidate stat table (NOT written to ElementData) -----------------------
const CANDIDATE_STATS := {
	0:  { HP = 90, ATK = 94, DEF = 79, SPD = 98,  EVA = 86, CRT = 100, LCK = 93 },  # PYRE
	1:  { HP = 94, ATK = 89, DEF = 82, SPD = 96,  EVA = 88, CRT = 95,  LCK = 96 },  # AQUA
	2:  { HP = 92, ATK = 91, DEF = 86, SPD = 92,  EVA = 85, CRT = 98,  LCK = 96 },  # TERRA
	3:  { HP = 88, ATK = 91, DEF = 78, SPD = 102, EVA = 92, CRT = 96,  LCK = 93 },  # VENTUS
	4:  { HP = 87, ATK = 92, DEF = 79, SPD = 100, EVA = 89, CRT = 102, LCK = 91 },  # FULMEN
	5:  { HP = 91, ATK = 90, DEF = 81, SPD = 96,  EVA = 89, CRT = 96,  LCK = 97 },  # LUX
	6:  { HP = 87, ATK = 92, DEF = 77, SPD = 100, EVA = 92, CRT = 102, LCK = 90 },  # UMBRA
	7:  { HP = 87, ATK = 92, DEF = 81, SPD = 93,  EVA = 92, CRT = 101, LCK = 94 },  # GLACIES
	8:  { HP = 89, ATK = 90, DEF = 79, SPD = 97,  EVA = 90, CRT = 96,  LCK = 99 },  # SONA
	9:  { HP = 89, ATK = 91, DEF = 79, SPD = 101, EVA = 89, CRT = 99,  LCK = 92 },  # AETHER
}

var _coeff_pool: Array = []

func _init() -> void:
	_coeff_pool = _load_coeff_pool()
	print("=== CANDIDATE REBALANCE MEASUREMENT PASS (%d battles/pair) ===" % BATTLES_PER_PAIR)
	print("Live hero coefficient pool: %d entries" % _coeff_pool.size())
	print()

	print("--- Running LIVE table sweep ---")
	var live := _sweep({})
	print("--- Running CANDIDATE table sweep ---")
	var cand := _sweep(CANDIDATE_STATS)

	_report(live, cand)
	quit()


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
	# Sort by candidate win rate descending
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

	print("--- EXTREME MATCHUPS (winner ≥90%) ---")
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
