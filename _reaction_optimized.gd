extends SceneTree

# =============================================================================
# REACTION MEASUREMENT ON PURPOSE-BUILT (build-around) TEAMS (2026-08-06)
#
# Reuses the shipped BattleSimulator — no damage maths reimplemented. For each
# of the 7 reactions we run the SAME bespoke 2v2 probe teams that force that
# reaction to fire (from _balance_report.gd::_reaction_reachability), with
# reactions enabled, and report:
#   - reaction damage share      = reaction_extra_damage / total_damage
#   - avg bonus per trigger      = reaction_extra_damage / total_react_triggers
#   - avg normal hit             = (total_damage - reaction_extra_damage) / landed
#   - bonus ratio                = avg bonus / avg normal hit   (target: > 1.0x)
# Then aggregates all 7 as the "optimized build-around" economy, and finally
# re-runs the arbitrary 3v3 sweep for contrast.
#
# Usage:  --script res://_reaction_optimized.gd
#         RX_BATTLES=1500   (per probe; default 1500)
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const BR = preload("res://_balance_report.gd")

var battles: int = 1500
var pool: Array = []


func _init():
	var envb := OS.get_environment("RX_BATTLES")
	if envb != "":
		battles = int(envb)
	pool = BR._live_pool()
	print("=== REACTION SHARE / BONUS RATIO — PURPOSE-BUILT TEAMS ===")
	print("%d battles/probe | live coefficient pool (%d heroes)" % [battles, pool.size()])
	print()
	_measure_probes()
	_measure_arbitrary()
	quit()


func _measure_probes() -> void:
	var E := ElementData.Element
	var probes := {
		"Burn": [[E.AQUA, E.PYRE], [E.TERRA, E.TERRA]],
		"Freeze": [[E.AQUA, E.GLACIES], [E.TERRA, E.TERRA]],
		"Shatter": [[E.AQUA, E.GLACIES], [E.TERRA, E.TERRA]],
		"Magnetize": [[E.FULMEN, E.FULMEN], [E.TERRA, E.TERRA]],
		"Echo": [[E.SONA, E.LUX], [E.LUX, E.LUX]],
		"Void Crush": [[E.AETHER, E.PYRE], [E.TERRA, E.TERRA]],
		"Shadow Veil": [[E.TERRA, E.TERRA], [E.UMBRA, E.VENTUS]],
	}
	print("%-12s %10s %12s %12s %10s" % ["REACTION", "SHARE%", "AVG BONUS", "AVG HIT", "BONUS/HIT"])
	print("-".repeat(60))
	var agg_extra := 0.0
	var agg_dmg := 0.0
	var agg_react := 0
	var agg_landed := 0
	for name in probes:
		var sim = Sim.new()
		sim.configure({"level": 1, "crit_mode": "rolled", "reactions": true,
			"seed": 20260806, "hp_scale": 1.0, "coefficient_pool": pool})
		var r: Dictionary = sim.run_series(probes[name][0], probes[name][1], battles)
		var extra: float = float(r["reaction_extra_damage"])
		var total: float = float(r["total_damage"])
		var react: int = int(r["reaction_counts"].get(name, 0))
		var landed: int = int(r["landed_hits"])
		var avg_bonus: float = extra / max(1.0, float(react))
		var avg_hit: float = (total - extra) / max(1.0, float(landed))
		var ratio: float = avg_bonus / max(0.01, avg_hit)
		print("%-12s %9.2f%% %12.1f %12.1f %9.2fx" % [name, 100.0 * extra / max(1.0, total), avg_bonus, avg_hit, ratio])
		agg_extra += extra
		agg_dmg += total
		agg_react += react
		agg_landed += landed
	print("-".repeat(60))
	var agg_share: float = 100.0 * agg_extra / max(1.0, agg_dmg)
	var agg_avg_bonus: float = agg_extra / max(1.0, float(agg_react))
	var agg_avg_hit: float = (agg_dmg - agg_extra) / max(1.0, float(agg_landed))
	var agg_ratio: float = agg_avg_bonus / max(0.01, agg_avg_hit)
	print("%-12s %9.2f%% %12.1f %12.1f %9.2fx   <- OPTIMIZED (build-around) aggregate" % [
		"ALL 7", agg_share, agg_avg_bonus, agg_avg_hit, agg_ratio])


func _measure_arbitrary() -> void:
	print()
	print("--- contrast: ARBITRARY 3v3 mixed sweep (spaced-by-3 teams) ---")
	var elems := ElementData.get_all()
	var n: int = int(min(elems.size(), 10))
	var extra := 0.0
	var total := 0.0
	var react := 0
	var landed := 0
	for i in n:
		var a := [elems[i], elems[(i + 3) % n], elems[(i + 6) % n]]
		var b := [elems[(i + 1) % n], elems[(i + 5) % n], elems[(i + 8) % n]]
		var sim = Sim.new()
		sim.configure({"level": 1, "crit_mode": "rolled", "reactions": true,
			"seed": 20260806, "hp_scale": 1.0, "coefficient_pool": pool})
		var r: Dictionary = sim.run_series(a, b, battles)
		extra += float(r["reaction_extra_damage"])
		total += float(r["total_damage"])
		for k in r["reaction_counts"].keys():
			react += int(r["reaction_counts"][k])
		landed += int(r["landed_hits"])
	var share: float = 100.0 * extra / max(1.0, total)
	var avg_bonus: float = extra / max(1.0, float(react))
	var avg_hit: float = (total - extra) / max(1.0, float(landed))
	var ratio: float = avg_bonus / max(0.01, avg_hit)
	print("  ARBITRARY   %9.2f%% %12.1f %12.1f %9.2fx" % [share, avg_bonus, avg_hit, ratio])
