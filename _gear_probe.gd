extends SceneTree

# Fast, self-contained gear budget probe (Item 2 decision input).
# 10x10 1v1 round-robin, reports the best-vs-worst win-rate gap for three
# gear configurations. Sample size via PHASE5_SCALE (default 1.0 = 2000
# battles/matchup, ~1 min total). Prints gaps; does not write JSON.

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const GEAR_KEYS := ["HP", "ATK", "DEF", "SPD", "EVA", "CRT", "LCK"]

var BPM := 2000

func _init() -> void:
	var sc := OS.get_environment("PHASE5_SCALE")
	if sc != "":
		BPM = max(1, int(2000 * float(sc)))
	print("Gear probe: battles/matchup=%d" % BPM)
	var baseline := _rr("Baseline (no gear)", 0.0, "")
	var max_gear := _rr("Max gear (all stat +36.7%)", 0.367, "")
	var single := _rr("Worst-case single axis (ATK +18.4%)", 0.184, "ATK")
	print("BASELINE  gap=%6.2f  best=%s(%.1f) worst=%s(%.1f)" % [baseline[0], baseline[2], baseline[1], baseline[4], baseline[3]])
	print("MAX_GEAR  gap=%6.2f  best=%s(%.1f) worst=%s(%.1f)" % [max_gear[0], max_gear[2], max_gear[1], max_gear[4], max_gear[3]])
	print("SINGLE_AX gap=%6.2f  best=%s(%.1f) worst=%s(%.1f)" % [single[0], single[2], single[1], single[4], single[3]])
	print("GEAR PROBE DONE")
	quit()


func _rr(label: String, pct: float, only_stat: String) -> Array:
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
