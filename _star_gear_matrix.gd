extends SceneTree

# =============================================================================
# STAR x GEAR PROGRESSION MATRIX (2026-08-06)
#
# The shipped game does NOT model star rank or gear grades anywhere — the
# Phase-5 sweep (_balance_report.gd) only ever tests base-stat, level-1,
# no-star, no-gear heroes. This harness closes that gap by modelling progression
# through the BattleSimulator's test-only knobs:
#   - star_mult : uniform stat/HP multiplier per star tier
#                 (1★=1.0, 5★=2.8 — the §18 audit ascension curve)
#   - gear_stats: per-stat multiplicative bonus; each +1 grade = +5% per stat,
#                 so +12 = x1.6. (No shipped gear system exists yet; this is the
#                 explicitly-documented probe model — swap the numbers if a real
#                 ladder lands.)
#
# Reports: win-rate gap across the 10-element 1v1 sweep for every star x gear
# cell, the gap delta between base (1★+0) and maxed (5★+12), and the raw POWER
# spread (stat+HP multiplier ratio) the progression applies.
#
# Usage:  --script res://_star_gear_matrix.gd
#         MATRIX_BATTLES=150   (per pair; default 150)
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const BR = preload("res://_balance_report.gd")

var battles: int = 150
var pool: Array = []


func _init():
	var envb := OS.get_environment("MATRIX_BATTLES")
	if envb != "":
		battles = int(envb)
	pool = BR._live_pool()
	print("=== STAR x GEAR PROGRESSION MATRIX ===")
	print("stars 1..5 (1.0 -> 2.8x), gear +0/+6/+12 (+5%%/grade => +12 = 1.6x)")
	print("%d battles/pair | live coefficient pool of %d heroes" % [battles, pool.size()])
	print()

	var stars := {1: 1.0, 2: 1.4, 3: 1.8, 4: 2.3, 5: 2.8}
	var gears := {0: 0.0, 6: 0.30, 12: 0.60}

	# --- power spread (deterministic, no battles) ---
	_power_spread(stars, gears)

	# --- win-rate gap matrix ---
	print("--- win-rate gap (best-worst element, 10x10 1v1) by star x gear ---")
	print("%-7s %9s %9s %9s   %9s" % ["STAR", "+0 GAP", "+6 GAP", "+12 GAP", "DELTA"])
	print("-".repeat(54))
	var gaps := {}
	for s in [1, 2, 3, 4, 5]:
		gaps[s] = {}
		var row := []
		for g in [0, 6, 12]:
			var gap := _gap_1v1(stars[s], gears[g])
			gaps[s][g] = gap
			row.append(gap)
		print("%-7d %8.2f%% %8.2f%% %8.2f%%   %8.2f%%" % [
			s, row[0], row[1], row[2], row[2] - row[0]])
	print()
	print("BASELINE (1*+0) gap = %.2f%%   MAXED (5*+12) gap = %.2f%%   delta = %+.2f pts" % [
		gaps[1][0], gaps[5][12], gaps[5][12] - gaps[1][0]])

	# --- extreme vs extreme: is a 5*+12 team unbeatable by a 1*+0 team? ---
	_extreme_matchup(stars, gears)

	quit()


func _gap_1v1(star_m: float, gear_m: float) -> float:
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
				"hp_scale": 1.0, "coefficient_pool": pool,
				"star_mult": star_m, "gear_stats": _gear_dict(gear_m)})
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


func _gear_dict(gear_m: float) -> Dictionary:
	if gear_m == 0.0:
		return {}
	return {"HP": gear_m, "ATK": gear_m, "DEF": gear_m, "SPD": gear_m,
		"EVA": gear_m, "CRT": gear_m, "LCK": gear_m}


func _power_spread(stars: Dictionary, gears: Dictionary) -> void:
	print("--- power spread (total stat+HP multiplier vs 1*+0 baseline) ---")
	print("%-7s %10s %10s %10s" % ["STAR", "+0", "+6", "+12"])
	print("-".repeat(40))
	for s in [1, 2, 3, 4, 5]:
		var sm: float = stars[s]
		var row := []
		for g in [0, 6, 12]:
			# multiplier applied to EVERY stat and HP = star_mult * (1 + gear_m)
			row.append(sm * (1.0 + gears[g]))
		print("%-7d %9.2fx %9.2fx %9.2fx" % [s, row[0], row[1], row[2]])
	var base: float = 1.0 * (1.0 + float(gears[0]))
	var maxed: float = float(stars[5]) * (1.0 + float(gears[12]))
	print("RAW POWER RATIO maxed(5*+12) / base(1*+0) = %.2fx" % (maxed / base))
	# concrete absolute numbers via HeroData (one representative element)
	var pyre := HeroData.new()
	pyre.primary_element = ElementData.Element.PYRE
	var sb := pyre.get_total_stats(1)
	var base_atk: float = sb["ATK"] * base
	var base_hp: float = sb["HP"] * base
	var max_atk: float = sb["ATK"] * maxed
	var max_hp: float = sb["HP"] * maxed
	print("  e.g. Pyre: ATK %d -> %d, HP %d -> %d (at 5*+12)" % [
		int(base_atk), int(max_atk), int(base_hp), int(max_hp)])
	print()


func _extreme_matchup(stars: Dictionary, gears: Dictionary) -> void:
	print("--- extreme cross-tier: can a 1*+0 hero EVER beat a 5*+12 hero? ---")
	# Pits each element (built 1*+0) vs the next element (built 5*+12) in 1v1,
	# using BattleSimulator's per-team star/gear overrides. Reports the BASELINE
	# side's win rate. If ~0%, maxed progression makes the weaker-built side
	# literally unwinnable — the core risk raised in item 2.
	var base_m := 1.0
	var max_m := float(stars[5]) * (1.0 + float(gears[12]))
	var elems := ElementData.get_all()
	var base_wins := 0.0
	var base_played := 0.0
	var worst := 200.0
	var best := -1.0
	for e in elems:
		var next: int = elems[(elems.find(e) + 1) % 10]
		var sim = Sim.new()
		sim.configure({"level": 1, "crit_mode": "rolled", "seed": 777,
			"hp_scale": 1.0, "coefficient_pool": pool,
			"star_mult_a": base_m, "gear_a": _gear_dict(gears[0]),
			"star_mult_b": max_m, "gear_b": _gear_dict(gears[12])})
		var r: Dictionary = sim.run_series([e], [next], 300)
		var wr: float = 100.0 * float(r["a_wins"]) / float(r["battles"])
		base_wins += float(r["a_wins"])
		base_played += float(r["battles"])
		best = max(best, wr)
		worst = min(worst, wr)
	print("  baseline(1*+0) WR vs a 5*+12 opponent: best %.1f%% / worst %.1f%%" % [best, worst])
	print("  baseline overall WR across the 10 pairings = %.1f%%" % (100.0 * base_wins / max(1.0, base_played)))
	print("  => a 5*+12 hero beats a 1*+0 hero in ~%.0f%% of even-matchup fights" % (100.0 - worst))
	print("  raw per-stat+HP multiplier of 5*+12 vs 1*+0 = %.2fx" % (max_m / base_m))
