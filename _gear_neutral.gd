extends SceneTree

# Confirm Item 2 neutral cap. Mirrors the production shape: 4 gear slots, each
# slot contributes (cap/4) spread EVENLY across all 7 stats (diversification is
# enforced so single-axis stacking is impossible). Reports gap at several caps.

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const GEAR_KEYS := ["HP", "ATK", "DEF", "SPD", "EVA", "CRT", "LCK"]

var BPM := 3000
var CAPS: Array = [0.03, 0.04, 0.05, 0.06]

func _init() -> void:
	var sc := OS.get_environment("PHASE5_SCALE")
	if sc != "":
		BPM = max(1, int(3000 * float(sc)))
	print("Neutral-cap confirm: battles/matchup=%d (even spread, 4 slots)" % BPM)
	var base: float = _gap(0.0)
	print("BASELINE (no gear)            gap=%6.2f" % base)
	for c in CAPS:
		var cap: float = float(c)
		var per_slot: float = cap / 4.0
		var gap: float = _gap(per_slot)
		print("%6.0f%% total (%.2f/slot even) -> gap=%6.2f  (delta vs baseline %+.2f)" % [cap * 100, per_slot * 100, gap, gap - base])
	print("CONFIRM DONE")
	quit()


func _gap(per_slot_pct: float) -> float:
	var sim := Sim.new()
	sim.dodge_stat = "lck"
	sim.configure({"level": 1, "crit_mode": "rolled", "reactions": false, "skill_coefficient": 1.0, "seed": 20260804})
	var m := {}
	for k in GEAR_KEYS:
		m[k] = per_slot_pct   # even spread = diversification enforced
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
	for i in elements.size():
		var wr: float = float(wins[i]) / float(battles[i]) * 100.0
		best = max(best, wr)
		worst = min(worst, wr)
	return best - worst
