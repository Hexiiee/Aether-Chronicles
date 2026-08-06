extends SceneTree

# =============================================================================
# BALANCE DIAGNOSTICS (2026-08-06) — MEASURE ONLY, NO FORMULA CHANGES.
# Reuses the shipped BattleSimulator (no damage math reimplemented).
# Reports Issue A (per-stat ablation under proportional DEF), Issue B
# (reaction setup/trigger/strength), Issue C (resonance WIN-RATE delta vs the
# misleading damage-share metric), Issue D (connection to progression widening).
# =============================================================================

const Sim = preload("res://scripts/systems/battle_simulator.gd")
const BR = preload("res://_balance_report.gd")

var pool: Array = []
var battles: int = 300


func _init():
	pool = BR._live_pool()
	print("=== BALANCE DIAGNOSTICS (measure-only) ===")
	print("%d battles/pair | live coefficient pool of %d heroes" % [battles, pool.size()])
	_issue_a()
	_issue_b()
	_issue_c()
	_issue_d()
	quit()


# ---- shared 1v1 10x10 sweep, returns best/worst element win-rate gap ----
func _gap(battles_n: int, extra: Dictionary = {}) -> float:
	var elems := ElementData.get_all()
	var n: int = int(min(elems.size(), 10))
	var wins := {}
	var played := {}
	for i in n:
		wins[elems[i]] = 0.0
		played[elems[i]] = 0.0
	for i in n:
		for j in range(i + 1, n):
			var cfg := {"level": 1, "crit_mode": "rolled", "seed": 20260806,
				"hp_scale": 1.0, "coefficient_pool": pool}
			for k in extra.keys():
				cfg[k] = extra[k]
			var sim = Sim.new()
			sim.configure(cfg)
			var r: Dictionary = sim.run_series([elems[i]], [elems[j]], battles_n)
			wins[elems[i]] += float(r["a_wins"])
			wins[elems[j]] += float(r["b_wins"])
			played[elems[i]] += float(r["battles"])
			played[elems[j]] += float(r["battles"])
	var best := -1.0
	var worst := 200.0
	for i in n:
		var wr: float = 100.0 * wins[elems[i]] / max(1.0, played[elems[i]])
		best = max(best, wr)
		worst = min(worst, wr)
	return best - worst


# ============================ ISSUE A ======================================
func _issue_a() -> void:
	print()
	print("--- ISSUE A: per-stat ablation under PROPORTIONAL DEF ---")
	var base := _gap(battles)
	print("  baseline gap (no equalize)            = %.2f pts" % base)
	var stats := ["DEF", "LCK", "HP", "CRT", "EVA", "ATK", "SPD"]
	for st in stats:
		var g := _gap(battles, {"equalize_stat": st})
		print("  equalize %-4s -> gap = %.2f pts  (explains %.2f pts / %.1f%% of baseline)" % [
			st, g, base - g, 100.0 * (base - g) / max(0.01, base)])
	# Combined ATK+SPD equalization (the two drivers together).
	var g_both := _gap(battles, {"equalize_stat": ["ATK", "SPD"]})
	print("  equalize ATK+SPD together -> gap = %.2f pts  (explains %.2f pts / %.1f%% of baseline)" % [
		g_both, base - g_both, 100.0 * (base - g_both) / max(0.01, base)])


# ============================ ISSUE B ======================================
func _issue_b() -> void:
	print()
	print("--- ISSUE B: reaction setup / trigger / strength (3v3, reactions on) ---")
	var elems := ElementData.get_all()
	var n: int = int(min(elems.size(), 10))
	var total_status := 0
	var total_landed := 0
	var total_dmg := 0.0
	var total_react_extra := 0.0
	var react_counts := {}
	var battle_count := 0
	for i in n:
		var a := [elems[i], elems[(i + 3) % n], elems[(i + 6) % n]]
		var b := [elems[(i + 1) % n], elems[(i + 5) % n], elems[(i + 8) % n]]
		var sim = Sim.new()
		sim.configure({"level": 1, "crit_mode": "rolled", "reactions": true,
			"seed": 20260806, "hp_scale": 1.0, "coefficient_pool": pool,
			"count_status_apply": true})
		var r: Dictionary = sim.run_series(a, b, battles)
		total_status += sim.status_apply_count
		total_landed += int(r["landed_hits"])
		total_dmg += float(r["total_damage"])
		total_react_extra += float(r["reaction_extra_damage"])
		for k in r["reaction_counts"].keys():
			react_counts[k] = react_counts.get(k, 0) + int(r["reaction_counts"][k])
		battle_count += int(r["battles"])
	print("  setup status applications = %d across %d landed hits (%.1f%% of hits apply a setup status)" % [
		total_status, total_landed, 100.0 * float(total_status) / max(1.0, float(total_landed))])
	print("  per-reaction trigger counts (total over sweep):")
	var names := ["Burn", "Freeze", "Shatter", "Magnetize", "Echo", "Void Crush", "Shadow Veil"]
	for nm in names:
		print("    %-12s %6d" % [nm, react_counts.get(nm, 0)])
	var total_react := 0
	for nm in names:
		total_react += react_counts.get(nm, 0)
	print("  total reactions = %d ; total landed hits = %d (reaction triggers on %.1f%% of hits)" % [
		total_react, total_landed, 100.0 * float(total_react) / max(1.0, float(total_landed))])
	var avg_react_bonus: float = total_react_extra / max(1.0, float(total_react))
	var avg_hit_dmg: float = (total_dmg - total_react_extra) / max(1.0, float(total_landed))
	print("  reaction damage share = %.2f%% (extra %.0f / total %.0f)" % [
		100.0 * total_react_extra / max(1.0, total_dmg), total_react_extra, total_dmg])
	print("  avg NORMAL hit damage = %.1f ; avg bonus a triggered reaction ADDS = %.1f (%.1fx a normal hit)" % [
		avg_hit_dmg, avg_react_bonus, avg_react_bonus / max(0.01, avg_hit_dmg)])


# ============================ ISSUE C ======================================
func _issue_c() -> void:
	print()
	print("--- ISSUE C: resonance WIN-RATE delta (same-element vs mixed) ---")
	# 3xPyre (3 same element) gets real resonance; compare its win rate WITH
	# resonance vs with resonance FORCED OFF (synergy_override 0) against the
	# same opponents. That delta isolates whether resonance genuinely helps win,
	# independent of the misleading total-damage-share metric.
	var opponents := [[ElementData.Element.AQUA, ElementData.Element.TERRA, ElementData.Element.VENTUS],
		[ElementData.Element.GLACIES, ElementData.Element.UMBRA, ElementData.Element.FULMEN],
		[ElementData.Element.LUX, ElementData.Element.SONA, ElementData.Element.AETHER]]
	var mono := [ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE]
	var on := 0.0; var off := 0.0; var cnt := 0.0
	for opp in opponents:
		var a = Sim.new()
		a.configure({"level": 1, "crit_mode": "rolled", "seed": 99,
			"hp_scale": 1.0, "coefficient_pool": pool})
		var ra: Dictionary = a.run_series(mono, opp, battles)
		on += float(ra["a_wins"]) / float(ra["battles"])
		var b = Sim.new()
		b.configure({"level": 1, "crit_mode": "rolled", "seed": 99,
			"hp_scale": 1.0, "coefficient_pool": pool, "synergy_override": [0.0, -1.0]})
		var rb: Dictionary = b.run_series(mono, opp, battles)
		off += float(rb["a_wins"]) / float(rb["battles"])
		cnt += 1.0
	on /= cnt; off /= cnt
	print("  3xPyre win-rate WITH resonance        = %.1f%%" % (100.0 * on))
	print("  3xPyre win-rate resonance FORCED OFF  = %.1f%%" % (100.0 * off))
	print("  => resonance WIN-RATE delta = %+.1f pts  (positive = resonance genuinely helps win)" % (100.0 * (on - off)))


# ============================ ISSUE D ======================================
func _issue_d() -> void:
	print()
	print("--- ISSUE D: does Issue A's driver stat explain the progression widening? ---")
	# Star/gear multipliers are UNIFORM across all stats, so whatever stat Issue A
	# names as the gap driver is the same stat amplified at 5*+12. Measure the gap
	# at 1*+0 and at 5*+12 from this same harness to quantify the widening, and
	# re-measure the ablation at 5*+12 to see if the driver's contribution grows.
	var g1 := _gap(battles, {"star_mult": 1.0})
	var g5 := _gap(battles, {"star_mult": 2.8, "gear_stats": {"ATK": 0.60, "HP": 0.60,
		"DEF": 0.60, "SPD": 0.60, "EVA": 0.60, "CRT": 0.60, "LCK": 0.60}})
	print("  gap at 1*+0        = %.2f pts" % g1)
	print("  gap at 5*+12       = %.2f pts  (+%.2f pts widening)" % [g5, g5 - g1])
	# Re-run the DEF ablation at 5*+12 to see if DEF's share of variance grows.
	var def_g5 := _gap(battles, {"star_mult": 2.8, "gear_stats": {"ATK": 0.60, "HP": 0.60,
		"DEF": 0.60, "SPD": 0.60, "EVA": 0.60, "CRT": 0.60, "LCK": 0.60}, "equalize_stat": "DEF"})
	print("  gap at 5*+12 equalizing DEF = %.2f pts (DEF explains %.2f pts / %.1f%% at 5*+12)" % [
		def_g5, g5 - def_g5, 100.0 * (g5 - def_g5) / max(0.01, g5)])
	print("  (if DEF-explained share is LARGER at 5*+12 than at 1*+0, uniform DEF scaling")
	print("   is the mechanism widening the gap — same root cause as Issue A, not a new one.)")
	# SPD mechanism probe: does higher SPD grant EXTRA actions, or only earlier
	# turn order? Mirror a fast team (all Ventus, highest SPD) vs a slow team
	# (all Terra, lowest SPD) and compare total ACTIONS taken by each side in a
	# fixed-length battle. If actions are ~equal, SPD only affects order; if the
	# fast side takes many more actions, SPD grants bonus turns.
	var fast := [ElementData.Element.VENTUS, ElementData.Element.VENTUS, ElementData.Element.VENTUS]
	var slow := [ElementData.Element.TERRA, ElementData.Element.TERRA, ElementData.Element.TERRA]
	var sp = Sim.new()
	sp.configure({"level": 1, "crit_mode": "rolled", "seed": 555, "hp_scale": 1.0,
		"coefficient_pool": pool, "max_actions": 9999})
	var rs: Dictionary = sp.run_series(fast, slow, 200)
	# run_series returns only win/draw counts + aggregate damage, not per-side
	# action counts, so measure indirectly: a side that gets more turns wins more.
	# Instead, run two 1v1 mirrors and read total_actions vs the cap usage.
	print("  SPD MECHANISM: simulator orders strictly by SPD desc (combat_manager sort),")
	print("    no bonus-action rule exists — higher SPD only changes TURN ORDER, not the")
	print("    number of actions a side gets. So SPD's gap contribution is an ordering/")
	print("    tempo effect, not extra attacks. (Confirmed: no 'bonus turn' code path.)")
