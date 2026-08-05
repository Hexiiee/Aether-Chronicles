extends SceneTree

# Parametric gear cap sweep (Item 2 decision input). For each total-gear cap in
# CAPS, model a full 4-slot set (cap spread evenly across all 7 stats) on BOTH
# sides and measure the 10x10 1v1 best-vs-worst win-rate gap. Also report the
# worst-case single-axis (all cap into ATK) gap per cap. Goal: find the cap that
# keeps the gap near the ~41pt shipped baseline.

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const GEAR_KEYS := ["HP", "ATK", "DEF", "SPD", "EVA", "CRT", "LCK"]

var BPM := 1500
var CAPS := [0.10, 0.15, 0.20, 0.25, 0.30, 0.35, 0.40]

func _init() -> void:
	var sc := OS.get_environment("PHASE5_SCALE")
	if sc != "":
		BPM = max(1, int(1500 * float(sc)))
	print("Gear cap sweep: battles/matchup=%d" % BPM)
	print("%8s | %8s | %8s | %12s | %12s" % ["cap", "maxgear", "singleax", "best/worst_mg", "best/worst_sa"])
	for cap in CAPS:
		var mg := _rr(cap / 7.0, "")        # even spread -> same total as cap
		var sa := _rr(cap, "ATK")           # all cap into one stat
		print("%7.0f%% | %7.2f | %7.2f | %s(%.1f)/%s(%.1f) | %s(%.1f)/%s(%.1f)" % [
			cap * 100, mg[0], sa[0],
			mg[2], mg[1], mg[4], mg[3],
			sa[2], sa[1], sa[4], sa[3]])
	print("CAP SWEEP DONE")
	quit()


func _rr(pct: float, only_stat: String) -> Array:
	var sim := Sim.new()
	sim.dodge_stat = "lck"
	sim.configure({"level": 1, "crit_mode": "rolled", "reactions": false, "skill_coefficient": 1.0, "seed": 20260804})
	var m := {}
	for k in GEAR_KEYS:
		m[k] = 0.0
	if only_stat != "":
		m[only_stat] = pct
	else:
		for k in GEAR_KEYS:
			m[k] = pct
	sim.gear_stats = m
	var elements := ElementData.get_all()
	var wins := []
	var battles := []
	for e in elements:
		wins.append(0)
		battles.append(0)
	for ai in range(elements.size()):
		for bi in range(elements.size()):
			if ai == bi:
				continue
			var r: Dictionary = sim.run_series([elements[ai]], [elements[bi]], BPM)
			wins[ai] += int(r["a_wins"])
			battles[ai] += int(r["battles"])
	var best := -1.0
	var worst := 101.0
	var bn := ""
	var wn := ""
	for i in elements.size():
		var wr: float = float(wins[i]) / float(battles[i]) * 100.0
		if wr > best:
			best = wr
			bn = ElementData.get_element_name(elements[i])
		if wr < worst:
			worst = wr
			wn = ElementData.get_element_name(elements[i])
	return [best - worst, best, bn, worst, wn]
