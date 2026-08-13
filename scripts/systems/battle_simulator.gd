extends RefCounted
class_name BattleSimulator

# =============================================================================
# PHASE 5 — BALANCE SIMULATION HARNESS
# Design doc §5 (Balance Validation Targets) and §11 (Balance Testing Protocol).
#
# Composes the SHIPPED systems into a headless auto-battle loop so the element
# matrix can be swept at scale:
#   - BattleCalculator  : damage formula, crit helpers, synergy/resonance
#   - ElementMatrix     : 10x10 attack multipliers (called via BattleCalculator)
#   - ReactionSystem    : §3.1 elemental reactions
#   - ElementData       : the locked 640-point base stat table
#   - HeroData          : level scaling (get_total_stats)
#
# No damage/matrix/reaction maths is reimplemented here — every number comes
# out of the production classes above.
#
# WHY NOT CombatManager: CombatManager needs a live SceneTree, blocks on human
# input for player turns (state SELECT_TARGET), and never calls ReactionSystem.
# This harness mirrors its combat RULES (turn order by SPD descending, one
# action per unit per round, 50-action cap => draw, uniform-random single
# target, 0.4x adjacent splash) while running standalone and deterministic.
# =============================================================================

const CRIT_EXPECTED := "expected"   # shipped behaviour: crit baked in as expected value
const CRIT_ROLLED := "rolled"       # variance model: same mean, crit rolled per hit

# -----------------------------------------------------------------------------
# REACTION STATUS MODEL — HARNESS ASSUMPTION, NOT SHIPPED BEHAVIOUR
#
# reaction_system.gd carries an explicit TODO: "status application not yet
# implemented". Nothing in the codebase ever writes the status flags that
# ReactionSystem reads, so reactions can never fire in the real game today.
# To measure the §5 target ("reaction contribution to total damage 15-25%") the
# harness has to supply a status model of its own. It is declared here, in one
# place, so the assumptions are auditable and easy to replace once the real
# status system lands.
#
# Each attack applies its element's signature status for 2 rounds:
#   Aqua    -> target  "wet"            (enables Burn / Freeze)
#   Pyre    -> target  "pyre_aoe_zone"  (enables Void Crush, Pyre is the AoE element)
#   Terra   -> self    "shield"         (enables Magnetize)
#   Umbra   -> allies  "stealth"        (half of Shadow Veil)
#   Ventus  -> allies  "dodge_ready"    (half of Shadow Veil)
#   Aether  -> target  "pulled"         (enables Void Crush)
#   Lux     -> allies  "lux_support"    (enables Echo)
#   Fulmen / Glacies / Sona apply nothing: they are the trigger side.
#
# Umbra and Ventus grant their statuses team-wide rather than to themselves,
# because §3.1 defines Shadow Veil as "Umbra stealth + Ventus dodge both
# present" — a two-hero combo. Self-application would make it unreachable, as
# no single unit could ever hold both flags.
# -----------------------------------------------------------------------------

const STATUS_DURATION := 2

# Skill tags handed to ReactionSystem.check_reaction, by attacker element.
const SKILL_TAGS := {
	ElementData.Element.PYRE: [ReactionSystem.SKILL_TAG_AOE],
	ElementData.Element.SONA: [ReactionSystem.SKILL_TAG_BUFF],
	ElementData.Element.AETHER: [ReactionSystem.SKILL_TAG_PULL],
}
const NO_TAGS: Array = []

# Mirrors CombatManager's adjacent-splash fraction for Burn "spreads to
# adjacent enemies" and Magnetize chain hits.
const SPLASH_FRACTION := 0.4

# --- configuration -----------------------------------------------------------
var level: int = 1
## Per-team levels (team 0 = A / player, team 1 = B / feral). -1 means "use
## `level`". Lets a siege express a REAL level gap (player lvl 40 vs feral lvl 5)
## without abusing the star_mult multipliers, which overflow at large ratios.
## Set via configure({"level_a":..,"level_b":..}) or directly.
var level_a: int = -1
var level_b: int = -1
## Action cap. -1 (default) means "auto": CombatManager.MAX_ROUNDS * unit_count,
## mirroring the live round-based stalemate cap. A positive value pins the cap
## to an exact action count (used by the cap-tuning probes).
var max_actions: int = -1
var crit_mode: String = CRIT_EXPECTED
var reactions_enabled: bool = false
var skill_coefficient: float = 1.0

## Force a team's SynergyBonus to a fixed value instead of the natural
## resonance BattleCalculator computes. -1.0 means "use the natural value".
## Used to isolate the §5 "synergy win rate bonus" target by running an
## otherwise perfect mirror where only one side gets its resonance.
var synergy_override: Array = [-1.0, -1.0]

# Item 2 (gear budget probe): multiplicative gear bonus per stat.
var gear_stats: Dictionary = {}

# Item 2 (star-rank probe, 2026-08-06): uniform stat/HP multiplier modelling a
# hero's star ascension. The shipped game has no star-rank field yet (the
# §18 note only specifies "scaling multipliers, not new peak stats"); this knob
# lets the balance sweep model star tiers without inventing a shipped system.
# 1.0 = 1-star (base). Mirrors the §18 audit curve (2.8x at 5-star).
var star_mult: float = 1.0
# Per-team overrides (team 0 = A, team 1 = B). -1.0 means "use star_mult".
# Lets the sweep pit a baseline-built team against a maxed-built team directly.
var star_mult_a: float = -1.0
var star_mult_b: float = -1.0
var gear_a: Dictionary = {}
var gear_b: Dictionary = {}

# -----------------------------------------------------------------------------
# ONE-SHOT PROBES (2026-08-06). Opt-in knobs used to compare the three candidate
# one-shot fixes before one was chosen. Defaults reproduce shipped behaviour
# exactly, so an unconfigured simulator measures the live game.
#
#   hp_scale      -- multiply every unit's HP pool (HP rebalance candidate)
#   coeff_ceiling -- clamp the effective skill coefficient (ceiling candidate)
#   def_k         -- override BattleCalculator.DEF_MITIGATION_K (DEF-shape candidate)
#
# -1.0 / 0.0 mean "use the shipped value".
# -----------------------------------------------------------------------------
var hp_scale: float = 1.0
var coeff_ceiling: float = 0.0
var def_k: float = -1.0
## When non-empty, each attack draws its coefficient uniformly from this pool
## instead of using the single `skill_coefficient`. Used to model the real
## authored spread (150 heroes, slot-0 coefficients 0.20-2.20, median 1.40).
var coefficient_pool: Array = []

var rng := RandomNumberGenerator.new()

# -----------------------------------------------------------------------------
# DIAGNOSTIC KNOBS (2026-08-06 balance issues A/B). Test-only, defaults are
# no-op so an unconfigured simulator measures the live game.
#
#   equalize_stat -- when non-empty (a stat-name String, or an Array of stat
#        names), force EVERY element's base value of that stat (or stats) to the
#        cross-element mean before level scaling. Used for the per-stat ablation:
#        equalising the driver stat(s) collapses the element win-rate gap. (HP is
#        equalised on the 640-point budget value, what the §2.1 table carries.)
#   count_status_apply -- when true, increment `status_apply_count` each time a
#        signature status (Wet/Burn/Freeze/...) is actually written to a target,
#        so Issue B can measure how often setup effects land before a reaction
#        is even possible.
# -----------------------------------------------------------------------------
var equalize_stat = ""
var count_status_apply: bool = false
var status_apply_count: int = 0

# Which unit stat feeds resolve_hit()'s evasion roll. "lck" mirrors the LIVE
# game (combat_manager.gd:295 passes target.lck), "eva" mirrors the Phase 5a
# intent (EvasionChance = EVA / 1000). Selected via PHASE5_DODGE_STAT so both
# baselines can be measured from the same harness.
var dodge_stat: String = "lck"

var _stat_cache: Dictionary = {}


var base_stats_override: Dictionary = {}

func configure(cfg: Dictionary) -> void:
	level = cfg.get("level", level)
	max_actions = cfg.get("max_actions", max_actions)
	crit_mode = cfg.get("crit_mode", crit_mode)
	reactions_enabled = cfg.get("reactions", reactions_enabled)
	skill_coefficient = cfg.get("skill_coefficient", skill_coefficient)
	synergy_override = cfg.get("synergy_override", [-1.0, -1.0])
	hp_scale = cfg.get("hp_scale", hp_scale)
	coeff_ceiling = cfg.get("coeff_ceiling", coeff_ceiling)
	def_k = cfg.get("def_k", def_k)
	coefficient_pool = cfg.get("coefficient_pool", coefficient_pool)
	equalize_stat = cfg.get("equalize_stat", "")
	count_status_apply = cfg.get("count_status_apply", false)
	base_stats_override = cfg.get("base_stats_override", {})
	dodge_stat = cfg.get("dodge_stat", dodge_stat)
	status_apply_count = 0
	star_mult = cfg.get("star_mult", star_mult)
	star_mult_a = cfg.get("star_mult_a", -1.0)
	star_mult_b = cfg.get("star_mult_b", -1.0)
	gear_stats = cfg.get("gear_stats", gear_stats)
	gear_a = cfg.get("gear_a", gear_stats)
	gear_b = cfg.get("gear_b", gear_stats)
	level_a = cfg.get("level_a", -1)
	level_b = cfg.get("level_b", -1)
	rng.seed = cfg.get("seed", 20260804)
	_stat_cache.clear()   # clear cache when configuration changes


func _synergy_for(team_idx: int, team: Array) -> float:
	var override: float = synergy_override[team_idx]
	if override >= 0.0:
		return override
	return BattleCalculator.get_total_synergy_bonus(_alive_elements(team))


# -----------------------------------------------------------------------------
# STAT SOURCING — via the real HeroData/ElementData path, cached per element+level
# -----------------------------------------------------------------------------

func _get_stats(element: int, lvl: int) -> Dictionary:
	# Cache key: include a flag for whether override is active so live and
	# candidate sweeps never share a cached entry.
	var cache_prefix: int = 1 if base_stats_override.is_empty() else 2
	var key := cache_prefix * 1000000 + element * 10000 + lvl
	if _stat_cache.has(key):
		return _stat_cache[key]

	var stats: Dictionary
	if not base_stats_override.is_empty() and base_stats_override.has(element):
		# Override path: build stats dict directly from the candidate table,
		# then apply the same level-scaling formula HeroData.get_total_stats()
		# uses (mirrored here exactly so numbers are comparable). We bypass
		# get_total_stats() because it calls get_elemental_stats() which always
		# reads ElementData.BASE_STATS, ignoring any HeroData instance fields.
		var ov: Dictionary = base_stats_override[element]
		stats = {
			"HP": ov.get("HP", 100),
			"ATK": ov.get("ATK", 50),
			"DEF": ov.get("DEF", 30),
			"SPD": ov.get("SPD", 50),
			"EVA": ov.get("EVA", 50),
			"CRT": ov.get("CRT", 50),
			"LCK": ov.get("LCK", 50),
		}
		# Mirror HeroData.get_total_stats() growth curve (same constants)
		var clamped_lvl: int = int(clamp(lvl, 1, 500))
		var growth: float = 1.0
		if clamped_lvl <= 100:
			growth = 1.0 + (clamped_lvl - 1) * 0.015
		elif clamped_lvl <= 300:
			growth = 2.485 + (clamped_lvl - 100) * 0.0075
		else:
			growth = 3.985 + (clamped_lvl - 300) * 0.0035
		for k in stats.keys():
			stats[k] = int(stats[k] * growth)
		# HP budget → HP pool (HP_POOL_SCALE = 5.0 — same constant as HeroData)
		stats["HP"] = int(stats.get("HP", 100) * HeroData.HP_POOL_SCALE)
	else:
		# Live path: use the real HeroData pipeline unchanged.
		var hero := HeroData.new()
		hero.primary_element = element
		stats = hero.get_total_stats(lvl)
	# Diagnostic: force this stat (or stats) to the cross-element mean (on the
	# 640-point base layer for HP) so the per-stat ablation can isolate its
	# contribution. Accepts a single stat name String or an Array of names.
	# Array-safe guard: an empty String AND an empty Array are both "no-op",
	# but `!= ""` throws when equalize_stat is an Array (Godot forbids Array vs
	# String comparison). The `is` check makes both forms valid.
	if (equalize_stat is String and equalize_stat != "") or (equalize_stat is Array and not equalize_stat.is_empty()):
		var stats_to_eq: Array = []
		if equalize_stat is String:
			stats_to_eq.append(equalize_stat)
		else:
			stats_to_eq = equalize_stat
		var elems := ElementData.get_all()
		var n: int = int(min(elems.size(), 10))
		for st_name in stats_to_eq:
			var sum := 0.0
			for i in n:
				var h := HeroData.new()
				h.primary_element = elems[i]
				var st := h.get_total_stats(lvl)
				sum += float(st.get(st_name, 0.0))
			var mean := int(sum / float(n))
			stats[st_name] = mean
	_stat_cache[key] = stats
	return stats


func _make_unit(element: int, team_idx: int) -> Dictionary:
	# Per-team level: a siege (and any per-side level comparison) can set
	# level_a / level_b so team A and team B fight at their real, different
	# levels. -1 falls back to the shared `level`.
	var lvl := level
	if team_idx == 0 and level_a >= 1:
		lvl = level_a
	elif team_idx == 1 and level_b >= 1:
		lvl = level_b
	var s := _get_stats(element, lvl)
	# Item 2 star-rank probe: uniform multiplier on every stat + HP.
	var sm: float = star_mult
	if team_idx == 0 and star_mult_a >= 0.0:
		sm = star_mult_a
	elif team_idx == 1 and star_mult_b >= 0.0:
		sm = star_mult_b
	if sm != 1.0:
		for k in s.keys():
			s[k] = int(float(s[k]) * sm)
	# Item 2 gear budget probe: apply multiplicative gear bonus per stat.
	var gd: Dictionary = gear_stats
	if team_idx == 0 and not gear_a.is_empty():
		gd = gear_a
	elif team_idx == 1 and not gear_b.is_empty():
		gd = gear_b
	for k in gd.keys():
		var g := float(gd.get(k, 0.0))
		if g != 0.0 and s.has(k):
			s[k] = int(float(s[k]) * (1.0 + g))
	var crt := int(s.get("CRT", 50))
	var hp := float(s.get("HP", 100)) * hp_scale
	return {
		"element": element,
		"team": team_idx,
		"max_hp": hp,
		"hp": hp,
		"atk": float(s.get("ATK", 50)),
		"def": float(s.get("DEF", 30)),
		"spd": float(s.get("SPD", 50)),
		"eva": float(s.get("EVA", 50)),
		"lck": float(s.get("LCK", 50)),
		"crit_chance": BattleCalculator.get_crit_chance(crt),
		"crit_damage": BattleCalculator.get_crit_damage(crt),
		"alive": true,
		"init": 0.0,
		"statuses": {},
	}


# -----------------------------------------------------------------------------
# SERIES RUNNER
# team_a_elements / team_b_elements are arrays of ElementData.Element.
# Returns aggregate statistics over `battles` repetitions.
# -----------------------------------------------------------------------------

func run_series(team_a_elements: Array, team_b_elements: Array, battles: int) -> Dictionary:
	var teams: Array = [[], []]
	for e in team_a_elements:
		teams[0].append(_make_unit(e, 0))
	for e in team_b_elements:
		teams[1].append(_make_unit(e, 1))

	var order: Array = []
	for u in teams[0]:
		order.append(u)
	for u in teams[1]:
		order.append(u)

	# Round-based cap, mirroring CombatManager.start_combat.
	var cap: int = max_actions
	if cap < 0:
		cap = CombatManager.MAX_ROUNDS * max(2, order.size())

	var agg := {
		"battles": battles,
		"a_wins": 0,
		"b_wins": 0,
		"draws": 0,
		"total_actions": 0,
		"total_rounds": 0,
		"total_attacks": 0,
		"landed_hits": 0,
		"one_shot_hits": 0,   # landed hits that alone met/exceeded target max HP
		"total_damage": 0.0,
		"reaction_extra_damage": 0.0,
		"damage_prevented": 0.0,
		"hp_bars_per_hit": 0.0,   # sum of (damage / target max HP); >1.0 means one-shot
		"kills": 0,
		"reaction_counts": {},
	}

	for i in range(battles):
		_run_one(teams, order, agg, cap)

	return agg


func _run_one(teams: Array, order: Array, agg: Dictionary, cap: int) -> void:
	# --- reset --------------------------------------------------------------
	for u in order:
		u.hp = u.max_hp
		u.alive = true
		u.init = rng.randf()
		if not u.statuses.is_empty():
			u.statuses.clear()

	# Turn order: SPD descending, ties broken by a per-battle random initiative
	# roll. CombatManager sorts on SPD alone, which makes every equal-SPD tie
	# resolve in favour of whichever team was appended first; randomising the
	# tie-break is what makes mirror matches a fair coin-flip.
	order.sort_custom(func(a, b):
		if a.spd == b.spd:
			return a.init > b.init
		return a.spd > b.spd)

	var alive := [teams[0].size(), teams[1].size()]
	var synergy := [
		_synergy_for(0, teams[0]),
		_synergy_for(1, teams[1]),
	]

	var actions := 0
	var rounds := 0
	var idx := 0
	var n := order.size()
	var winner := -1

	while true:
		if alive[0] <= 0:
			winner = 1
			break
		if alive[1] <= 0:
			winner = 0
			break
		if actions >= cap:
			winner = -1
			break

		# advance to the next living unit, ticking statuses on each wrap
		var guard := 0
		while not order[idx].alive and guard <= n * 2:
			idx += 1
			if idx >= n:
				idx = 0
				rounds += 1
				if reactions_enabled:
					_tick_statuses(order)
			guard += 1

		var unit: Dictionary = order[idx]
		idx += 1
		if idx >= n:
			idx = 0
			rounds += 1
			if reactions_enabled:
				_tick_statuses(order)

		actions += 1

		# Freeze stun: the unit loses its action but the turn still passes.
		if reactions_enabled and _status_active(unit.statuses, "stunned"):
			unit.statuses.erase("stunned")
			continue

		var foe_team: int = 1 - int(unit.team)
		var foes: Array = teams[foe_team]
		var target := _pick_target(foes, alive[foe_team])
		if target.is_empty():
			continue

		var killed := _attack(unit, target, foes, teams[int(unit.team)], synergy[int(unit.team)], agg)
		if killed > 0:
			alive[foe_team] -= killed
			if alive[foe_team] > 0:
				synergy[foe_team] = _synergy_for(foe_team, foes)

	agg.total_actions += actions
	agg.total_rounds += rounds
	if winner == 0:
		agg.a_wins += 1
	elif winner == 1:
		agg.b_wins += 1
	else:
		agg.draws += 1


func _alive_elements(team: Array) -> Array:
	var out: Array = []
	for u in team:
		if u.alive:
			out.append(u.element)
	return out


## def_k probe. BattleCalculator's mitigation is DEF/(DEF+600) with K fixed at
## 600. Feeding it DEF' = 600*DEF/K reproduces DEF/(DEF+K) exactly, so an
## alternative K can be measured without touching the shipped constant.
func _probe_def(def_stat: float) -> float:
	if def_k <= 0.0:
		return def_stat
	return 600.0 * def_stat / def_k


func _pick_target(foes: Array, alive_count: int) -> Dictionary:
	if alive_count <= 0:
		return {}
	var pick := rng.randi_range(0, alive_count - 1)
	var seen := 0
	for u in foes:
		if u.alive:
			if seen == pick:
				return u
			seen += 1
	return {}


# -----------------------------------------------------------------------------
# ATTACK RESOLUTION — returns number of foes killed
# -----------------------------------------------------------------------------

func _attack(attacker: Dictionary, target: Dictionary, foes: Array, allies: Array, synergy: float, agg: Dictionary) -> int:
	var killed := 0
	agg.total_attacks += 1

	# 1) EVASION GATE — mirrors combat_manager.gd::_resolve_skill. resolve_hit
	#    rolls the dodge (using the defender's evasion stat) BEFORE the §8.4
	#    damage formula. A dodged hit deals 0 and applies no status / reaction,
	#    so the rest of this function is skipped. `dodge_stat` selects which unit
	#    stat feeds the roll: "lck" mirrors the live game (combat_manager.gd:295
	#    passes target.lck), "eva" mirrors the Phase 5a intent.
	var crit_chance: float = attacker.crit_chance
	if crit_mode == CRIT_ROLLED:
		crit_chance = 1.0 if rng.randf() < attacker.crit_chance else 0.0
	# Effective coefficient, honouring the opt-in ceiling probe.
	var coeff: float = skill_coefficient
	if not coefficient_pool.is_empty():
		coeff = float(coefficient_pool[rng.randi_range(0, coefficient_pool.size() - 1)])
	if coeff_ceiling > 0.0:
		coeff = min(coeff, coeff_ceiling)
	# resolve_hit runs the dodge gate AND the shipped §8.4 formula. Its damage
	# is used verbatim: this harness must measure the live game, so no damage
	# maths is recomputed here. (Before 2026-08-06 this block re-derived damage
	# with a flat `pre - DEF*0.5` term, which silently kept measuring the
	# pre-proportional formula after battle_calculator.gd moved to
	# DEF/(DEF+K) mitigation — every balance number taken from this harness
	# between those dates described a formula the game no longer shipped.)
	var hit = BattleCalculator.resolve_hit(
		{"ATK": attacker.atk},
		{"DEF": _probe_def(target.def)},
		coeff,
		attacker.element,
		target.element,
		crit_chance,
		attacker.crit_damage,
		synergy,
		int(target[dodge_stat]),
		rng
	)
	if hit["dodged"]:
		return 0
	var base: float = hit["damage"]

	# 2) Reaction check (status-based), after the dodge gate.
	var reaction := {}
	if reactions_enabled:
		var tags: Array = SKILL_TAGS.get(attacker.element, NO_TAGS)
		reaction = ReactionSystem.check_reaction(attacker.element, target.statuses, tags)
		if reaction[ReactionSystem.RES_TRIGGERED]:
			var name: String = reaction[ReactionSystem.RES_REACTION]
			agg.reaction_counts[name] = agg.reaction_counts.get(name, 0) + 1

	# 3) Shadow Veil: the defender is untouchable for the exchange, but the
	#    veil RETALIATES — the attacker takes a reflect hit (its own would-be
	#    damage * the reaction's damage_multiplier). Defender still takes 0.
	if reactions_enabled and reaction.get(ReactionSystem.RES_IMMUNITY, 0) > 0:
		var sv_mult: float = reaction.get(ReactionSystem.RES_DAMAGE_MULT, 1.0)
		var reflect: float = base * sv_mult
		agg.damage_prevented += base
		agg.reaction_extra_damage += reflect
		agg.total_damage += reflect
		_damage(attacker, reflect)
		return 0

	var mult: float = reaction.get(ReactionSystem.RES_DAMAGE_MULT, 1.0) if reactions_enabled else 1.0
	var final: float = base * mult

	agg.total_damage += final
	agg.reaction_extra_damage += final - base
	agg.hp_bars_per_hit += final / target.max_hp
	agg.landed_hits += 1
	if final >= target.max_hp:
		agg.one_shot_hits += 1

	if _damage(target, final):
		killed += 1
		agg.kills += 1

	if reactions_enabled and reaction.get(ReactionSystem.RES_TRIGGERED, false):
		killed += _apply_reaction_side_effects(reaction, attacker, target, foes, final, agg)

	if reactions_enabled:
		_apply_statuses(attacker, target, allies)

	return killed


func _damage(unit: Dictionary, amount: float) -> bool:
	unit.hp -= max(1.0, amount)
	if unit.hp <= 0.0:
		unit.hp = 0.0
		unit.alive = false
		return true
	return false


func _apply_reaction_side_effects(reaction: Dictionary, attacker: Dictionary, target: Dictionary, foes: Array, final: float, agg: Dictionary) -> int:
	var killed := 0
	var name: String = reaction[ReactionSystem.RES_REACTION]

	match name:
		"Shatter":
			target.statuses.erase("frozen")
		"Freeze":
			target.statuses.erase(ReactionSystem.STATUS_WET)
			target.statuses[ReactionSystem.STATUS_FROZEN] = {"turns": STATUS_DURATION}
			target.statuses["stunned"] = {"turns": reaction[ReactionSystem.RES_STUN]}
		"Burn":
			# "spreads to adjacent enemies" — splash at CombatManager's 0.4x
			var splash := final * SPLASH_FRACTION
			for u in foes:
				if u.alive and u != target:
					agg.total_damage += splash
					agg.reaction_extra_damage += splash
					if _damage(u, splash):
						killed += 1
					break
		"Magnetize":
			target.statuses.erase(ReactionSystem.STATUS_SHIELD)
			var chained := 0
			var limit: int = reaction[ReactionSystem.RES_CHAIN]
			for u in foes:
				if chained >= limit:
					break
				if u.alive and u != target:
					var chain_dmg := final * SPLASH_FRACTION
					agg.total_damage += chain_dmg
					agg.reaction_extra_damage += chain_dmg
					if _damage(u, chain_dmg):
						killed += 1
					chained += 1
		"Void Crush":
			target.statuses.erase(ReactionSystem.STATUS_PULL)
		"Echo":
			# Doubles buff duration. The harness has no buff system, so this is
			# counted as a trigger but contributes no damage.
			pass

	return killed


func _apply_statuses(attacker: Dictionary, target: Dictionary, allies: Array) -> void:
	match attacker.element:
		ElementData.Element.AQUA:
			target.statuses[ReactionSystem.STATUS_WET] = {"turns": STATUS_DURATION}
		ElementData.Element.PYRE:
			target.statuses[ReactionSystem.STATUS_PYRE_AOE] = {"turns": STATUS_DURATION}
		ElementData.Element.TERRA:
			attacker.statuses[ReactionSystem.STATUS_SHIELD] = {"turns": STATUS_DURATION}
		ElementData.Element.UMBRA:
			for a in allies:
				if a.alive:
					a.statuses[ReactionSystem.STATUS_STEALTH] = {"turns": STATUS_DURATION}
		ElementData.Element.VENTUS:
			for a in allies:
				if a.alive:
					a.statuses[ReactionSystem.STATUS_DODGE] = {"turns": STATUS_DURATION}
		ElementData.Element.AETHER:
			target.statuses[ReactionSystem.STATUS_PULL] = {"turns": STATUS_DURATION}
		ElementData.Element.LUX:
			for a in allies:
				if a.alive:
					a.statuses[ReactionSystem.STATUS_LUX_SUPPORT] = {"turns": STATUS_DURATION}
	if count_status_apply:
		status_apply_count += 1


func _tick_statuses(order: Array) -> void:
	for u in order:
		if u.statuses.is_empty():
			continue
		var expired: Array = []
		for k in u.statuses:
			var v = u.statuses[k]
			if v is Dictionary:
				v["turns"] = int(v.get("turns", 0)) - 1
				if int(v["turns"]) <= 0:
					expired.append(k)
		for k in expired:
			u.statuses.erase(k)


func _status_active(statuses: Dictionary, name: String) -> bool:
	if not statuses.has(name):
		return false
	var v = statuses[name]
	if v is Dictionary:
		return int(v.get("turns", 0)) >= 1
	return v == true
