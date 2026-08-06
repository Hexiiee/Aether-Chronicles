extends SceneTree

# =============================================================================
# EQUALIZE ATK + SPD TOGETHER — win-rate gap measurement (2026-08-06)
#
# Reuses the shipped BattleSimulator. `equalize_stat` accepts an Array of stat
# names; each is forced to its cross-element mean (on the 640-point base layer
# for HP) before level scaling. We measure the 10x10 1v1 best-worst gap for:
#   - ATK only
#   - SPD only
#   - ATK + SPD together   (the requested combination)
# plus the no-equalize baseline for reference.
#
# Usage:  --script res://_equalize_atk_spd.gd
#         EQ_BATTLES=400   (per pair; default 400)
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const BR = preload("res://_balance_report.gd")

var battles: int = 400
var pool: Array = []


func _init():
	var envb := OS.get_environment("EQ_BATTLES")
	if envb != "":
		battles = int(envb)
	pool = BR._live_pool()
	print("=== EQUALIZE ATK + SPD — 1v1 win-rate gap ===")
	print("%d battles/pair | live coefficient pool (%d heroes) | SPD = turn-order priority only" % [battles, pool.size()])
	print()
	print("%-14s %10s" % ["EQUALIZE", "GAP pts"])
	print("-".repeat(26))
	for combo in [[], ["ATK"], ["SPD"], ["ATK", "SPD"], ["DEF", "ATK", "SPD"]]:
		var label := "baseline" if combo.is_empty() else str(combo)
		var gap := _gap_1v1(combo)
		print("%-14s %9.2f" % [label, gap])
	quit()


func _gap_1v1(stats: Array) -> float:
	var elems := ElementData.get_all()
	var wins := {}
	var played := {}
	for e in elems:
		wins[e] = 0.0
		played[e] = 0.0
	for i in elems.size():
		for j in range(i + 1, elems.size()):
			var sim = Sim.new()
			sim.configure({"level": 1, "crit_mode": "rolled", "seed": 20260806,
				"hp_scale": 1.0, "equalize_stat": stats, "coefficient_pool": pool})
			var r: Dictionary = sim.run_series([elems[i]], [elems[j]], battles)
			wins[elems[i]] += float(r["a_wins"])
			wins[elems[j]] += float(r["b_wins"])
			played[elems[i]] += float(r["battles"])
			played[elems[j]] += float(r["battles"])
	var best := -1.0
	var worst := 200.0
	for e in elems:
		var wr: float = 100.0 * wins[e] / max(1.0, played[e])
		best = max(best, wr)
		worst = min(worst, wr)
	return best - worst
