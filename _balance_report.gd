extends SceneTree

# =============================================================================
# BALANCE REPORT HARNESS (rebuilt 2026-08-06)
#
# Composes the shipped BattleSimulator — no damage/matrix/reaction maths is
# reimplemented here. Replaces the deleted `_phase5_sweep.gd`,
# `_phase5_report.gd` and `_balance_report.gd` harnesses cited by
# GAME_DESIGN_SUMMARY.
#
# Reports the one-shot fix (§8.4a HP_POOL_SCALE) as a before/after. "BEFORE"
# is reproduced by dividing the shipped HP pool back out (hp_scale = 1/5),
# so both columns come from the same live code path.
#
# Usage:  --script res://_balance_report.gd
#         BALANCE_BATTLES=400   (per pair; default 400)
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")

var battles: int = 400
var pool: Array = []
var pre_fix: float = 1.0 / HeroData.HP_POOL_SCALE


func _init():
	var envb := OS.get_environment("BALANCE_BATTLES")
	if envb != "":
		battles = int(envb)
	pool = _live_pool()
	print("=== BALANCE REPORT — one-shot fix before/after ===")
	print("shipped HP_POOL_SCALE = %.1f | %d battles/pair | live coefficient pool of %d heroes" % [
		HeroData.HP_POOL_SCALE, battles, pool.size()])
	print()
	_headline()
	print()
	_coeff_sweep()
	print()
	_per_element()
	print()
	_reaction_reachability()
	print()
	_reaction_damage_share()
	quit()


## §5 target: reactions should contribute 15-25% of total damage. Measured in
## 3v3 with reactions enabled, before vs after the one-shot fix.
func _reaction_damage_share() -> void:
	print("--- §5 reaction damage share (3v3, reactions on) ---")
	var elems := ElementData.get_all()
	print("   %-10s %14s" % ["", "SHARE OF DMG"])
	for row in [["BEFORE", pre_fix], ["AFTER", 1.0]]:
		var extra := 0.0
		var total := 0.0
		for i in elems.size():
			var a := [elems[i], elems[(i + 3) % 10], elems[(i + 6) % 10]]
			var b := [elems[(i + 1) % 10], elems[(i + 5) % 10], elems[(i + 8) % 10]]
			var sim = Sim.new()
			sim.configure({"level": 1, "crit_mode": "rolled", "reactions": true,
				"seed": 20260806, "hp_scale": row[1], "coefficient_pool": pool})
			var r: Dictionary = sim.run_series(a, b, battles)
			extra += float(r["reaction_extra_damage"])
			total += float(r["total_damage"])
		print("   %-10s %13.2f%%" % [row[0], 100.0 * extra / max(1.0, total)])


static func _live_pool() -> Array:
	var out: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.ends_with(".tres"):
			var h = load("res://data/heroes/" + f)
			if h is HeroData and not h.skills.is_empty() and h.skills[0] != null:
				out.append(h.skills[0].coefficient)
		f = dir.get_next()
	return out


func _headline() -> void:
	print("--- headline metrics (full 10x10 1v1 sweep, real coefficient pool) ---")
	print("%-22s %9s %10s %9s %10s %10s %9s" % [
		"", "1SHOT%", "BARS/HIT", "ACTS1v1", "ACTS3v3", "DRAW3v3%", "GAP pts"])
	print("-".repeat(84))
	for row in [["BEFORE (one-shot bug)", pre_fix], ["AFTER  (HP_POOL_SCALE)", 1.0]]:
		var one := _sweep_1v1(row[1])
		var three := _sweep_3v3(row[1])
		print("%-22s %8.1f%% %10.3f %9.1f %10.1f %9.1f%% %9.2f" % [
			row[0], one["oneshot_pct"], one["bars"], one["actions"],
			three["actions"], three["draw_pct"], one["gap"]])


func _coeff_sweep() -> void:
	print("--- one-shot rate by skill coefficient (authored range 0.20-2.20) ---")
	print("%-10s %14s %13s %14s %13s" % [
		"COEFF", "BEFORE 1SHOT", "BEFORE ACTS", "AFTER 1SHOT", "AFTER ACTS"])
	print("-".repeat(68))
	for c in [0.20, 0.35, 1.00, 1.40, 1.80, 2.20]:
		var b := _sweep_1v1(pre_fix, c)
		var a := _sweep_1v1(1.0, c)
		print("%-10.2f %13.1f%% %13.1f %13.1f%% %13.1f" % [
			c, b["oneshot_pct"], b["actions"], a["oneshot_pct"], a["actions"]])


func _cfg(hs: float, coeff: float = -1.0) -> Dictionary:
	var c := {"level": 1, "crit_mode": "rolled", "seed": 20260806, "hp_scale": hs}
	if coeff > 0.0:
		c["skill_coefficient"] = coeff
	else:
		c["coefficient_pool"] = pool
	return c


func _sweep_1v1(hs: float, coeff: float = -1.0) -> Dictionary:
	var elems := ElementData.get_all()
	var wins := {}
	var played := {}
	for e in elems:
		wins[e] = 0.0
		played[e] = 0.0
	var oneshot := 0.0
	var landed := 0.0
	var bars := 0.0
	var acts := 0.0
	var batt := 0.0
	for i in elems.size():
		for j in range(i + 1, elems.size()):
			var sim = Sim.new()
			sim.configure(_cfg(hs, coeff))
			var r: Dictionary = sim.run_series([elems[i]], [elems[j]], battles)
			wins[elems[i]] += float(r["a_wins"])
			wins[elems[j]] += float(r["b_wins"])
			played[elems[i]] += float(r["battles"])
			played[elems[j]] += float(r["battles"])
			oneshot += float(r["one_shot_hits"])
			landed += float(r["landed_hits"])
			bars += float(r["hp_bars_per_hit"])
			acts += float(r["total_actions"])
			batt += float(r["battles"])
	var best := -1.0
	var worst := 200.0
	for e in elems:
		var wr: float = 100.0 * wins[e] / max(1.0, played[e])
		best = max(best, wr)
		worst = min(worst, wr)
	return {
		"gap": best - worst,
		"oneshot_pct": 100.0 * oneshot / max(1.0, landed),
		"bars": bars / max(1.0, landed),
		"actions": acts / max(1.0, batt),
		"wins": wins, "played": played,
	}


func _sweep_3v3(hs: float) -> Dictionary:
	var elems := ElementData.get_all()
	var acts := 0.0
	var draws := 0.0
	var batt := 0.0
	for i in elems.size():
		var a := [elems[i], elems[(i + 3) % 10], elems[(i + 6) % 10]]
		var b := [elems[(i + 1) % 10], elems[(i + 5) % 10], elems[(i + 8) % 10]]
		var sim = Sim.new()
		sim.configure(_cfg(hs))
		var r: Dictionary = sim.run_series(a, b, battles)
		acts += float(r["total_actions"])
		draws += float(r["draws"])
		batt += float(r["battles"])
	return {"actions": acts / max(1.0, batt), "draw_pct": 100.0 * draws / max(1.0, batt)}


func _per_element() -> void:
	var b := _sweep_1v1(pre_fix)
	var a := _sweep_1v1(1.0)
	print("--- per-element 1v1 win rate ---")
	print("   %-9s %10s %10s %9s" % ["ELEMENT", "BEFORE", "AFTER", "DELTA"])
	var rows: Array = []
	for e in ElementData.get_all():
		var bv: float = 100.0 * float(b["wins"][e]) / max(1.0, float(b["played"][e]))
		var av: float = 100.0 * float(a["wins"][e]) / max(1.0, float(a["played"][e]))
		rows.append({"n": ElementData.get_element_name(e), "b": bv, "a": av})
	rows.sort_custom(func(x, y): return x.a > y.a)
	for row in rows:
		print("   %-9s %9.2f%% %9.2f%% %+8.2f" % [row.n, row.b, row.a, row.a - row.b])
	print("   %-9s %9.2f  %9.2f  %+8.2f   <- best-worst gap" % [
		"GAP", b["gap"], a["gap"], a["gap"] - b["gap"]])


## Reactions need a target to SURVIVE the setup hit. Under the one-shot bug the
## chained reactions (notably Shatter: freeze, then hit the frozen target) were
## unreachable because the setup hit killed outright.
func _reaction_reachability() -> void:
	print("--- §3.1 reaction reachability (1,500 battles each) ---")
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
	print("   %-12s %10s %10s" % ["REACTION", "BEFORE", "AFTER"])
	for name in probes:
		var counts := []
		for hs in [pre_fix, 1.0]:
			var sim = Sim.new()
			sim.configure({"level": 1, "crit_mode": "rolled", "reactions": true,
				"seed": 31337, "hp_scale": hs})
			var teams: Array = probes[name]
			var r: Dictionary = sim.run_series(teams[0], teams[1], 1500)
			counts.append(int(r["reaction_counts"].get(name, 0)))
		print("   %-12s %10d %10d" % [name, counts[0], counts[1]])
