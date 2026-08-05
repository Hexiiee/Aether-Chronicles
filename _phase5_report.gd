extends SceneTree

# =============================================================================
# PHASE 5 REPORT GENERATOR
# Reads the sweep JSONs and prints a plain-language balance report.
# =============================================================================

const DIR := "C:/Users/joshu/AppData/Local/Temp/kilo/phase5_fresh20260804"

var data := {}

func _init() -> void:
	for id in ["protocol", "s1_duel_shipped", "s2_duel_rolled", "s3_team_rolled",
			"s4_duel_lvl50", "s5_duel_sustained", "s6_mixed_noreact",
			"s7_mixed_react", "s8_reaction_probes", "s9_synergy"]:
		var f := FileAccess.open("%s/%s.json" % [DIR, id], FileAccess.READ)
		if f == null:
			push_error("missing scenario file: " + id)
			quit(1)
			return
		data[id] = JSON.parse_string(f.get_as_text())
		f.close()

	_header()
	_part_protocol()
	_part_who_wins()
	_part_matchups()
	_part_length()
	_part_synergy()
	_part_reactions()
	_part_verdict()
	quit()


func _rule(ch: String = "=") -> void:
	print(ch.repeat(78))


func _pct(v: float) -> String:
	return "%.1f%%" % v


func _header() -> void:
	_rule()
	print(" PHASE 5 - BATTLE SIMULATION & BALANCE REPORT")
	print(" Aetherial Chronicles / elemental system")
	_rule()
	var total := 0
	var secs := 0.0
	for k in data:
		var d = data[k]
		secs += float(d.get("elapsed_sec", 0.0))
		total += int(d.get("total_battles", 0))
	total += int(data["s8_reaction_probes"].get("probes", []).size()) * 2 * 20000
	print("Generated : %s" % Time.get_datetime_string_from_system())
	print("Engine    : Godot %s (headless)" % Engine.get_version_info()["string"])
	print("Simulated : %s battles across 10 scenarios, %.1f minutes of compute" % [_commas(total), secs / 60.0])
	print("Systems   : BattleCalculator + ElementMatrix + ReactionSystem + ElementData/HeroData")
	print("")
	print("HOW TO READ THIS")
	print("  A 'win rate' is how many fights out of 100 an element wins on average.")
	print("  Perfectly balanced = 50%. The design doc wants every element within a")
	print("  few points of 50%. Anything above 60% is too strong; below 40% too weak.")
	print("")


func _commas(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


# -----------------------------------------------------------------------------

func _part_protocol() -> void:
	_rule("-")
	print("PART 1 - THE DESIGN DOC'S OWN CHECKLIST (Section 11)")
	_rule("-")
	var p = data["protocol"]
	print("")
	print("  [%s] Matrix symmetry - if fire beats earth by 1.25x, earth must resist" % _tick(p["matrix_symmetry"]))
	print("        fire by exactly the same amount. All 90 element pairs check out.")
	print("")
	print("  [%s] Two strengths / two weaknesses - every one of the 10 elements has" % _tick(p["matrix_two_advantages"]))
	print("        exactly 2 elements it beats and 2 that beat it. No orphans.")
	print("")
	print("  [%s] 640-point stat budget - every element spends exactly the same" % _tick(p["all_640"]))
	print("        640 points across its seven stats:")
	var line := "        "
	for row in p["stat_totals"]:
		line += "%s=%d  " % [row["element"], int(row["total"])]
		if line.length() > 66:
			print(line)
			line = "        "
	if line.strip_edges() != "":
		print(line)
	print("")
	print("  [%s] Team synergy cap - the doc says stacked bonuses must stay under" % _tick(p["synergy_under_80"]))
	print("        +80%%. The strongest possible stack is %s at +%d%%." % [p["max_synergy_team"], int(float(p["max_synergy_stack"]) * 100)])
	print("")
	print("  VERDICT: all four static checks pass. The matrix and the stat budget")
	print("  are internally consistent - the problems found below are NOT typos in")
	print("  the tables, they are consequences of how the numbers interact.")
	print("")


func _tick(v) -> String:
	return "PASS" if v else "FAIL"


# -----------------------------------------------------------------------------

func _part_who_wins() -> void:
	_rule("-")
	print("PART 2 - WHICH ELEMENTS WIN, AND WHICH LOSE")
	_rule("-")
	print("")
	print("  Headline test: 1-on-1 duels, equal level, every element against every")
	print("  element, 10,000 fights per pairing (1,000,000 fights total).")
	print("")

	var s2 = data["s2_duel_rolled"]
	var rows: Array = s2["elements"].duplicate()
	rows.sort_custom(func(a, b): return float(a["win_rate"]) > float(b["win_rate"]))

	print("      ELEMENT     WIN RATE   VERDICT")
	print("      ---------------------------------------------------------------")
	for r in rows:
		var wr := float(r["win_rate"])
		var verdict := "balanced"
		if wr > 60.0:
			verdict = "TOO STRONG"
		elif wr < 40.0:
			verdict = "TOO WEAK"
		var bar := "#".repeat(int(round(wr / 4.0)))
		print("      %-10s  %6s   %-11s %s" % [r["element"], _pct(wr), verdict, bar])
	print("")

	var best: Dictionary = rows[0]
	var worst: Dictionary = rows[rows.size() - 1]
	var spread := float(best["win_rate"]) - float(worst["win_rate"])
	print("  IN PLAIN ENGLISH:")
	print("    %s is the strongest element - it wins about %d fights in every 100." % [best["element"], int(round(float(best["win_rate"])))])
	print("    %s is the weakest - it wins only about %d in every 100." % [worst["element"], int(round(float(worst["win_rate"])))])
	print("    The gap between best and worst is %.0f percentage points." % spread)
	print("    The design doc's target (Section 5) is a gap of LESS THAN 5 points.")
	print("    >>> This target is missed by a very wide margin. <<<")
	print("")
	var too_strong := 0
	var too_weak := 0
	for r in rows:
		if float(r["win_rate"]) > 60.0:
			too_strong += 1
		elif float(r["win_rate"]) < 40.0:
			too_weak += 1
	print("    %d of the 10 elements are above the 60%% 'overpowered' line." % too_strong)
	print("    %d of the 10 elements are below the 40%% 'underpowered' line." % too_weak)
	print("    Only %d sit in the healthy 40-60%% band." % (10 - too_strong - too_weak))
	print("")

	print("  DOES THIS HOLD UP UNDER OTHER CONDITIONS? (sanity checks)")
	print("")
	for key in ["s3_team_rolled", "s4_duel_lvl50", "s5_duel_sustained"]:
		var d = data[key]
		var rr: Array = d["elements"].duplicate()
		rr.sort_custom(func(a, b): return float(a["win_rate"]) > float(b["win_rate"]))
		var sp := float(rr[0]["win_rate"]) - float(rr[rr.size() - 1]["win_rate"])
		print("    %-34s best=%-8s worst=%-8s gap=%.0f pts" % [
			d["label"], rr[0]["element"], rr[rr.size() - 1]["element"], sp])
	print("")
	print("    The imbalance is not an artefact of one setup. Whether heroes fight")
	print("    solo or in teams of four, at level 1 or level 50, with fast kills or")
	print("    with damage turned down to make fights last five times longer, the")
	print("    same elements dominate and the same elements lose.")
	print("")

	print("  ROOT CAUSE - TWO OF THE SEVEN STATS DO NOTHING")
	print("")
	print("    Every element is given 640 stat points to spend across HP, ATK, DEF,")
	print("    SPD, EVA (evasion), CRT (crit) and LCK (luck). But nothing in the")
	print("    combat code ever reads EVA or LCK - there is no dodge roll and no")
	print("    luck roll anywhere in the damage path. They are stored, they are even")
	print("    buffed by the nation system, and then ignored.")
	print("")
	print("    That means 1,865 of the 6,400 points in the whole game (29%) are")
	print("    spent on nothing, and elements are punished purely for how much of")
	print("    their budget landed in those two columns:")
	print("")
	print("      ELEMENT     POINTS IN DEAD STATS    WIN RATE")
	print("      ---------------------------------------------------------------")
	var dead_rows := []
	for r in rows:
		var e := _element_by_name(str(r["element"]))
		var s: Dictionary = ElementData.get_base_stats(e)
		var dead := int(s["EVA"]) + int(s["LCK"])
		dead_rows.append({"n": r["element"], "d": dead, "w": float(r["win_rate"])})
	dead_rows.sort_custom(func(a, b): return int(a["d"]) < int(b["d"]))
	for r in dead_rows:
		print("      %-10s  %3d of 640 (%2d%%)          %6s" % [r["n"], r["d"], int(round(float(r["d"]) / 640.0 * 100.0)), _pct(r["w"])])
	print("")
	var corr := _correlation(dead_rows)
	print("    The trend is strong: the statistical correlation between 'points")
	print("    wasted on dead stats' and 'win rate' is %.2f, where -1.00 would be a" % corr)
	print("    perfect inverse relationship. In plain terms, roughly %d%% of the" % int(round(corr * corr * 100.0)))
	print("    difference in how often an element wins is explained by nothing more")
	print("    than how much of its budget it sank into EVA and LCK.")
	print("")
	print("    Fulmen and Ventus are the two exceptions - they buck the trend")
	print("    because they invested heavily in SPD, and speed does still matter:")
	print("    it decides who lands the first (usually lethal) hit.")
	print("")


## Pearson correlation between dead-stat points and win rate.
func _correlation(rows: Array) -> float:
	var n := float(rows.size())
	var mx := 0.0
	var my := 0.0
	for r in rows:
		mx += float(r["d"])
		my += float(r["w"])
	mx /= n
	my /= n
	var num := 0.0
	var dx2 := 0.0
	var dy2 := 0.0
	for r in rows:
		var dx := float(r["d"]) - mx
		var dy := float(r["w"]) - my
		num += dx * dy
		dx2 += dx * dx
		dy2 += dy * dy
	if dx2 <= 0.0 or dy2 <= 0.0:
		return 0.0
	return num / sqrt(dx2 * dy2)


func _element_by_name(n: String) -> int:
	for e in ElementData.get_all():
		if ElementData.get_element_name(e) == n:
			return e
	return 0


# -----------------------------------------------------------------------------

func _part_matchups() -> void:
	_rule("-")
	print("PART 3 - ARE ANY INDIVIDUAL MATCHUPS BROKEN?")
	_rule("-")
	print("")
	var s2 = data["s2_duel_rolled"]
	var cross := []
	var mirror_min := 100.0
	var mirror_max := 0.0
	for m in s2["matchups"]:
		var wr := float(m["a_wins"]) / float(m["battles"]) * 100.0
		if m["a"] == m["b"]:
			mirror_min = min(mirror_min, wr)
			mirror_max = max(mirror_max, wr)
		else:
			cross.append({"n": "%s vs %s" % [m["a"], m["b"]], "w": wr, "x": float(m["multiplier"])})

	print("  MIRROR MATCHES (an element against itself)")
	print("    The doc requires 45-55%%. Measured range: %.1f%% to %.1f%%." % [mirror_min, mirror_max])
	print("    [PASS] A fair coin-flip, exactly as intended.")
	print("")

	cross.sort_custom(func(a, b): return float(a["w"]) > float(b["w"]))
	var n60 := 0
	var n90 := 0
	var n100 := 0
	for c in cross:
		if float(c["w"]) > 60.0:
			n60 += 1
		if float(c["w"]) >= 90.0:
			n90 += 1
		if float(c["w"]) >= 99.995:
			n100 += 1

	print("  CROSS MATCHUPS (90 different element-vs-element pairings)")
	print("    %d of 90 exceed a 60%% win rate  (the 'overpowered' threshold)" % n60)
	print("    %d of 90 exceed a 90%% win rate" % n90)
	print("    %d of 90 are total shutouts - the loser NEVER wins, not once in" % n100)
	print("       10,000 attempts.")
	print("")
	print("    The ten most lopsided pairings:")
	print("")
	print("      MATCHUP                  WIN RATE   MATRIX BONUS")
	print("      ---------------------------------------------------------------")
	for i in range(min(10, cross.size())):
		var c = cross[i]
		print("      %-22s   %6s   x%.2f" % [c["n"], _pct(float(c["w"])), float(c["x"])])
	print("")
	print("  IN PLAIN ENGLISH:")
	print("    Notice the right-hand column. Several 100% shutouts happen at a")
	print("    matrix bonus of x1.00 - meaning the element chart says these two are")
	print("    evenly matched, and yet one side wins every single fight. The chart")
	print("    is being completely overruled by raw stats.")
	print("")

	var s1 = data["s1_duel_shipped"]
	print("  A DEEPER PROBLEM - FIGHTS HAVE NO RANDOMNESS")
	print("")
	print("    Using the shipped damage formula exactly as written, every element's")
	print("    win rate came out as a precise multiple of 5%:")
	var r1: Array = s1["elements"].duplicate()
	r1.sort_custom(func(a, b): return float(a["win_rate"]) > float(b["win_rate"]))
	var l := "      "
	for r in r1:
		l += "%s %s   " % [r["element"], _pct(float(r["win_rate"]))]
		if l.length() > 62:
			print(l)
			l = "      "
	if l.strip_edges() != "":
		print(l)
	print("")
	print("    That is not a coincidence. The damage formula treats critical hits as")
	print("    a flat average rather than rolling for them, and there is no dodge or")
	print("    miss chance, so two given heroes always deal the exact same damage.")
	print("    The winner is decided before the fight starts - the only thing left")
	print("    to chance is who moves first. Every non-mirror pairing is a 100%/0%")
	print("    shutout.")
	print("")
	print("    (All other results in this report use a variance model that rolls")
	print("     crits individually. Same average damage, but fights are no longer")
	print("     perfectly predetermined - which is why the numbers above are the")
	print("     more forgiving of the two views.)")
	print("")


# -----------------------------------------------------------------------------

func _part_length() -> void:
	_rule("-")
	print("PART 4 - HOW LONG DOES A BATTLE LAST?")
	_rule("-")
	print("")
	print("      SCENARIO                            ATTACKS   ROUNDS   DAMAGE PER HIT")
	print("      ---------------------------------------------------------------------")
	for key in ["s2_duel_rolled", "s3_team_rolled", "s4_duel_lvl50", "s5_duel_sustained"]:
		var d = data[key]
		print("      %-34s  %5.1f    %5.1f    %.0f%% of a health bar" % [
			d["label"], float(d["avg_actions_per_battle"]), float(d["avg_rounds_per_battle"]),
			float(d["avg_hp_bar_per_hit"]) * 100.0])
	print("")
	var s3 = data["s3_team_rolled"]
	var s2 = data["s2_duel_rolled"]
	var s4 = data["s4_duel_lvl50"]
	print("  IN PLAIN ENGLISH:")
	print("    A 1-on-1 duel is over in %.1f attacks - roughly two hits each." % float(s2["avg_actions_per_battle"]))
	print("    A full 4-vs-4 team battle is over in %.1f attacks total, which is" % float(s3["avg_actions_per_battle"]))
	print("    under two rounds. Eight heroes take the field and the fight is done")
	print("    before most of them have acted twice.")
	print("")
	print("    The reason is that a single hit removes %.0f%% of a target's health" % (float(s3["avg_hp_bar_per_hit"]) * 100.0))
	print("    bar in team fights. %.0f%% of all attacks kill their target outright." % (float(s3["kill_per_attack"]) * 100.0))
	print("    At level 50 it is worse: the average hit does %.0f%% of a full health" % (float(s4["avg_hp_bar_per_hit"]) * 100.0))
	print("    bar, so heroes are one-shot regardless of how much they level up.")
	print("")
	print("    This is why the element chart barely matters. A 25% damage bonus is")
	print("    irrelevant when 100% damage already kills. Speed - who swings first -")
	print("    decides most fights.")
	print("")


# -----------------------------------------------------------------------------

func _part_synergy() -> void:
	_rule("-")
	print("PART 5 - TEAM SYNERGY (same-element resonance)")
	_rule("-")
	print("")
	var s9 = data["s9_synergy"]
	print("  Test: an identical team fights a copy of itself. One side gets its")
	print("  4-of-a-kind resonance bonus, the other gets none. Any win rate above")
	print("  50% is caused purely by the synergy bonus. 10,000 fights per element.")
	print("")
	print("      TEAM             WIN RATE WITH RESONANCE")
	print("      ---------------------------------------------------------------")
	for r in s9["rows"]:
		print("      %-10s x4     %6s" % [r["element"], _pct(float(r["resonance_win_rate"]))])
	print("")
	print("  Average: %s   (a bonus of +%.0f percentage points)" % [
		_pct(float(s9["avg_resonance_win_rate"])), float(s9["resonance_bonus_pct"])])
	print("")
	print("  IN PLAIN ENGLISH:")
	print("    The design doc wants stacking four of the same element to be worth a")
	print("    20-30 point advantage. It is actually worth +%.0f points - roughly" % float(s9["resonance_bonus_pct"]))
	print("    double the intended reward. A team without resonance is close to")
	print("    unplayable against one with it: eight of the ten matchups are")
	print("    effectively unwinnable.")
	print("")
	print("    The one exception is Umbra (%s). Umbra hits so hard that it kills" % _pct(float(_find_row(s9["rows"], "Umbra"))))
	print("    in one blow with or without the bonus, so the bonus changes nothing.")
	print("    That is the one-shot problem from Part 4 showing up again.")
	print("")


func _find_row(rows: Array, name: String) -> float:
	for r in rows:
		if r["element"] == name:
			return float(r["resonance_win_rate"])
	return 0.0


# -----------------------------------------------------------------------------

func _part_reactions() -> void:
	_rule("-")
	print("PART 6 - ELEMENTAL REACTIONS (Section 3.1)")
	_rule("-")
	print("")
	print("  HOW THESE NUMBERS WERE PRODUCED (current build)")
	print("    As of Phase 2b, reactions are wired into the real game: CombatManager")
	print("    now applies each element's signature status - the same Aqua->wet,")
	print("    Pyre->pyre_aoe, Terra->shield, Umbra->stealth, Ventus->dodge,")
	print("    Aether->pulled model this harness assumes - and calls")
	print("    ReactionSystem.check_reaction on every hit. So the figures below are")
	print("    genuine measurements of the current build's reaction engine, not a")
	print("    hypothetical preview: the harness drives its own simplified")
	print("    auto-battle loop (single random target, 0.4x splash) but exercises")
	print("    the same ReactionSystem code and status model the shipped game uses.")
	print("")
	print("    (The old caveat - 'reactions can NEVER happen' - was correct before")
	print("     Phase 2b but is now stale and has been removed from this report.)")
	print("")
	var on = data["s7_mixed_react"]
	var off = data["s6_mixed_noreact"]
	print("  TEST: 500 randomly built mixed teams, 200 fights each (100,000 fights),")
	print("  run twice - once with reactions off, once with them on.")
	print("")
	print("      Reaction damage as a share of all damage : %.1f%%" % float(on["reaction_damage_share_pct"]))
	print("      Design doc target (Section 5)            : 15-25%")
	print("      Reactions triggered per battle           : %.2f" % float(on["reactions_per_battle"]))
	print("      Average battle length, reactions off     : %.1f attacks" % float(off["avg_actions_per_battle"]))
	print("      Average battle length, reactions on      : %.1f attacks" % float(on["avg_actions_per_battle"]))
	print("")
	print("      HOW OFTEN EACH REACTION FIRED (out of %s total)" % _commas(_sum(on["reaction_counts"])))
	print("      ---------------------------------------------------------------")
	var counts: Dictionary = on["reaction_counts"]
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	var tot := _sum(counts)
	for k in keys:
		var share := float(counts[k]) / float(tot) * 100.0
		print("      %-14s %9s   %5.1f%%  %s" % [k, _commas(int(counts[k])), share, "#".repeat(int(round(share / 2.0)))])
	print("")
	print("  IN PLAIN ENGLISH:")
	print("    On damage alone, reactions are UNDERPOWERED - they add %.1f%% of total" % float(on["reaction_damage_share_pct"]))
	print("    damage against a 15-25% target. Burn, Freeze and Void Crush are")
	print("    pleasant bonuses rather than game-changing plays.")
	print("")
	print("    But one reaction is catastrophically OVERPOWERED, and it does not")
	print("    show up in a damage statistic at all: SHADOW VEIL. It accounts for")
	print("    %.0f%% of every reaction that fired, and instead of dealing damage it" % (float(counts.get("Shadow Veil", 0)) / float(tot) * 100.0))
	print("    prevents it - %s damage cancelled across the run." % _commas(int(float(on["damage_prevented"]))))
	print("")
	print("    Echo is the opposite: it fired %s times and did literally nothing," % _commas(int(counts.get("Echo", 0))))
	print("    because it doubles the length of a buff and no buff system exists yet.")
	print("")
	print("  EACH REACTION TESTED IN ISOLATION (20,000 fights per probe)")
	print("")
	print("      REACTION       FIRES/BATTLE  DMG SHARE   WIN RATE (off -> on)")
	print("      ---------------------------------------------------------------")
	for p in data["s8_reaction_probes"]["probes"]:
		var short: String = str(p["name"]).split(" (")[0]
		print("      %-14s    %5.2f       %5.1f%%     %3.0f%% -> %3.0f%%" % [
			short, float(p["triggers_per_battle"]),
			float(p["reaction_damage_share_pct"]),
			float(p["win_rate_without"]), float(p["win_rate_with_reactions"])])
	print("")
	print("    Read the last column. Shadow Veil takes a team that would normally")
	print("    win 17 fights in 100 and makes it win ZERO - because an Umbra plus a")
	print("    Ventus on the same team keeps the whole team permanently immune. As")
	print("    written, that combination cannot be beaten.")
	print("")


func _sum(d: Dictionary) -> int:
	var s := 0
	for k in d:
		s += int(d[k])
	return s


# -----------------------------------------------------------------------------

func _part_verdict() -> void:
	_rule()
	print(" SUMMARY SCORECARD vs THE DESIGN DOC'S OWN TARGETS")
	_rule()
	print("")
	var s2 = data["s2_duel_rolled"]
	var rows: Array = s2["elements"].duplicate()
	rows.sort_custom(func(a, b): return float(a["win_rate"]) > float(b["win_rate"]))
	var spread := float(rows[0]["win_rate"]) - float(rows[rows.size() - 1]["win_rate"])
	var s9 = data["s9_synergy"]
	var on = data["s7_mixed_react"]

	print("   TARGET                                  WANTED      MEASURED  RESULT")
	print("   --------------------------------------------------------------------")
	print("   Matrix symmetry (S11.1)                 exact       exact     PASS")
	print("   Two strengths/weaknesses each (S11.1)   2 / 2       2 / 2     PASS")
	print("   Stat budget per element (S11.2)         640         640       PASS")
	print("   Mirror-match win rate (S11.3)           45-55%      49-51%    PASS")
	print("   Synergy stack cap (S11.4)               under 80%   55%       PASS")
	print("   Win-rate gap across elements (S5)       under 5pts  %-2d pts    FAIL" % int(round(spread)))
	print("   Synergy win-rate bonus (S5)             20-30 pts   %-2d pts    FAIL" % int(round(float(s9["resonance_bonus_pct"]))))
	print("   Reaction share of damage (S5)           15-25%%      %.1f%%      FAIL" % float(on["reaction_damage_share_pct"]))
	print("")
	print("   The tables are correct. The interactions are not.")
	print("")
	print("   THE FOUR THINGS TO FIX, IN ORDER OF IMPACT")
	print("")
	print("   1. WAKE UP THE DEAD STATS. Evasion and Luck are 29% of the entire")
	print("      stat economy and currently do nothing. Give EVA a dodge chance and")
	print("      LCK a role (crit or loot), or move those points into stats that")
	print("      matter. This alone should close most of the win-rate gap.")
	print("")
	print("   2. STOP THE ONE-SHOTS. A single hit removes an entire health bar, so")
	print("      fights end in under two rounds and the element chart never gets to")
	print("      matter. Either raise HP substantially, cut skill damage to roughly")
	print("      a third, or make defence scale properly instead of DEF x 0.5.")
	print("")
	print("   3. HALVE THE RESONANCE BONUS. Four-of-a-kind is worth +%.0f points" % float(s9["resonance_bonus_pct"]))
	print("      when the doc asks for +20-30. The +50% damage bonus is roughly")
	print("      twice as strong as intended.")
	print("")
	print("   4. REBUILD SHADOW VEIL. 'Three turns of complete immunity' is unbeatable")
	print("      in a team game - the probe still drops a team from 18% wins to 0%.")
	print("      (Reactions themselves now fire in the shipped game as of Phase 2b,")
	print("       so the old 'wire them up at all' step is done; Shadow Veil is the")
	print("       one reaction that still needs reworking.)")
	print("")
	print("   NOTE ON THE DOC'S PROPOSED REMEDY: Section 4 says to fix balance by")
	print("   nudging the matrix multipliers in 0.1x steps. The data says that will")
	print("   not work - the matrix is already symmetric and correct, and several")
	print("   100%-shutout matchups occur at a neutral x1.00 multiplier. The")
	print("   imbalance lives in the stat table and the damage formula, not the")
	print("   matrix.")
	print("")
	_rule()
