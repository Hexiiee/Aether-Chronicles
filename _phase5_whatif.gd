extends SceneTree

# TEMP WHATIF HARNESS - not production code.
# Replicates the s2 1v1 mono-duel loop using the REAL BattleCalculator
# helpers, with hypothetical overrides (matrix scale / soft-floor / DEF
# boost / ATK compression) read from env vars. Validates against the live
# 55-pt / 14-shutout baseline, then predicts gap under interventions.

# override env vars (set before launch):
#   WF_BATTLES   sample size per matchup (default 1000)
#   WF_PRESET    comma list of preset names to run (default: baseline)

func _init() -> void:
	var stats := {}
	for e in ElementData.get_all():
		stats[ElementData.get_element_name(e)] = ElementData.BASE_STATS[e]
	var MAT := {}
	for a in ElementData.get_all():
		var na := ElementData.get_element_name(a)
		MAT[na] = {}
		for b in ElementData.get_all():
			MAT[na][ElementData.get_element_name(b)] = ElementMatrix.get_multiplier(a, b)
	MAT["Lux"]["Glacies"] = 0.8  # restore symmetry to match confirmed sweep
	var names := ElementData.NAMES.values()

	var mean_atk := 0.0; var mean_def := 0.0
	for n in names:
		mean_atk += stats[n]["ATK"]; mean_def += stats[n]["DEF"]
	mean_atk /= names.size(); mean_def /= names.size()

	var battles := int(OS.get_environment("WF_BATTLES"))
	if battles <= 0: battles = 1000

	# presets: name -> [mat_scale, floor, def_boost, atk_compress]
	var presets := {
		"baseline": [1.0, 0.25, 1.0, 1.0],
		"A_narrow_matrix": [0.6, 0.25, 1.0, 1.0],
		"C_compress_atk": [1.0, 0.25, 1.0, 0.5],
		"D_boost_def": [1.0, 0.25, 1.5, 1.0],
		"E_combo": [0.6, 0.10, 1.5, 1.0],
	}
	var want := OS.get_environment("WF_PRESET")
	var run := []
	if want != "":
		for p in want.split(","):
			if presets.has(p): run.append(p)
	else:
		run = presets.keys()

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260804
	print("DEBUG Pyre vs Terra -> ", battle("Pyre","Terra",stats,MAT,mean_atk,mean_def,1.0,0.25,1.0,1.0,rng))
	print("DEBUG Lux vs Terra  -> ", battle("Lux","Terra",stats,MAT,mean_atk,mean_def,1.0,0.25,1.0,1.0,rng))

	for p in run:
		var cfg: Array = presets[p]
		var mat_scale: float = cfg[0]; var floor: float = cfg[1]
		var def_boost: float = cfg[2]; var atk_compress: float = cfg[3]
		var wr := {}
		var shutouts := 0
		for a in names:
			var sum := 0.0
			for b in names:
				var aw := 0
				for i in battles:
					if battle(a, b, stats, MAT, mean_atk, mean_def, mat_scale, floor, def_boost, atk_compress, rng):
						aw += 1
				sum += float(aw) / float(battles)
				if a != b:
					var bw := 0
					for i in battles:
						if battle(b, a, stats, MAT, mean_atk, mean_def, mat_scale, floor, def_boost, atk_compress, rng):
							bw += 1
					if aw == battles and bw == 0:
						shutouts += 1
			wr[a] = sum / float(names.size())
			if a == "Pyre":
				print("DEBUG Pyre sum=", sum, " wr=", wr[a])
		var mx := -1e9; var mn := 1e9
		for n in names:
			mx = max(mx, wr[n]); mn = min(mn, wr[n])
		print("  WRDUMP ", wr)
		print("  %-18s gap=%5.1f pts  shutouts=%2d  (best=%.1f%% worst=%.1f%%)" % [
			p, (mx-mn)*100.0, shutouts, mx*100.0, mn*100.0])
	quit()

func battle(a: String, b: String, stats: Dictionary, MAT: Dictionary, mean_atk: float,
		mean_def: float, mat_scale: float, floor: float, def_boost: float,
		atk_compress: float, rng: RandomNumberGenerator) -> bool:
	var hp_a := float(stats[a]["HP"]); var hp_b := float(stats[b]["HP"])
	var atk_a := mean_atk + (float(stats[a]["ATK"])-mean_atk)*atk_compress
	var atk_b := mean_atk + (float(stats[b]["ATK"])-mean_atk)*atk_compress
	var def_a := float(stats[a]["DEF"])*def_boost
	var def_b := float(stats[b]["DEF"])*def_boost
	var cc_a := BattleCalculator.get_crit_chance(stats[a]["CRT"])
	var cc_b := BattleCalculator.get_crit_chance(stats[b]["CRT"])
	var cd_a := BattleCalculator.get_crit_damage(stats[a]["CRT"])
	var cd_b := BattleCalculator.get_crit_damage(stats[b]["CRT"])
	var mult_ab: float = 1.0 + (float(MAT[a][b])-1.0)*mat_scale
	var mult_ba: float = 1.0 + (float(MAT[b][a])-1.0)*mat_scale
	# turn order: SPD desc, random init tiebreak (mirrors harness)
	var a_first: bool = float(stats[a]["SPD"]) > float(stats[b]["SPD"])
	if float(stats[a]["SPD"]) == float(stats[b]["SPD"]):
		a_first = rng.randf() < 0.5
	var acts := 0
	while acts < 100:
		if a_first:
			if hp_b <= 0: break
			hp_b -= hit(atk_a, def_b, mult_ab, cc_a, cd_a, floor, rng)
			acts += 1
			if hp_b <= 0: return true
			if hp_a <= 0: break
			hp_a -= hit(atk_b, def_a, mult_ba, cc_b, cd_b, floor, rng)
			acts += 1
			if hp_a <= 0: return false
		else:
			if hp_a <= 0: break
			hp_a -= hit(atk_b, def_a, mult_ba, cc_b, cd_b, floor, rng)
			acts += 1
			if hp_a <= 0: return false
			if hp_b <= 0: break
			hp_b -= hit(atk_a, def_b, mult_ab, cc_a, cd_a, floor, rng)
			acts += 1
			if hp_b <= 0: return true
	return hp_a > hp_b  # survives with more HP wins ties

func hit(atk: float, dfn: float, mult: float, cc: float, cd: float, floor: float, rng: RandomNumberGenerator) -> float:
	var base := atk * mult
	if rng.randf() < cc:
		base *= cd
	return max(base - dfn*0.5, base*floor, 1.0)
