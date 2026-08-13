extends Node
class_name CombatManager

# Preload (not a class_name global) so the resolver is available even before
# the global script-class cache has registered the freshly-added script.
const SkillLoadoutManager := preload("res://scripts/systems/skill_loadout_manager.gd")
const CadenceTiming := preload("res://scripts/systems/cadence_timing.gd")
const RewardManager := preload("res://scripts/systems/reward_manager.gd")
const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")

signal turn_started(unit: Dictionary)
signal turn_ended(unit: Dictionary)
signal combat_ended(result: String)
signal damage_dealt(target: Dictionary, amount: int, element: ElementData.Element)
signal evasion_occurred(target: Node2D, element: ElementData.Element)
signal hero_summoned(hero: Dictionary, slot: int, team: String)
# Emitted the instant an attacker commences a strike, BEFORE damage resolves,
# so the 2.5D layer can play the lunge toward the target. Additive (read-only
# for existing callers/tests).
signal attack_started(attacker: Dictionary, target: Dictionary)

enum Team { PLAYER, ENEMY }
enum State { IDLE, SELECT_TARGET, EXECUTING, ENDED }

var state: State = State.IDLE
var turn_order: Array[Dictionary] = []
var current_turn_index: int = 0
var player_team: Array[Dictionary] = []
var enemy_team: Array[Dictionary] = []
var turn_count: int = 0

# --- Gear hook (Section 27.3) -------------------------------------------------
# Set by the owner (e.g. GameManager wires this to
# ProgressionManager.get_equipped_gear). Signature: (hero_id: String) -> String
# (returns a GearItem tier like "SSS+", or "" when nothing is equipped). Lets
# _create_unit merge equipped gear stats/passives into combat without a hard
# dependency on ProgressionManager at parse time.
var get_gear_callback: Callable = Callable()

# =============================================================================
# STALEMATE CAP (§8.4a) — expressed in ROUNDS, not raw actions.
#
# `turn_count` counts individual ACTIONS, so a flat action cap tightens as the
# battle gets bigger: the old flat 50 was 25 rounds in a 1v1 but only 6.25
# rounds in a 4v4. That was invisible while one-shots ended every fight in ~2
# actions; once HP_POOL_SCALE gave units real HP pools it started force-drawing
# large battles (measured 77% draws in a 4v4 Aqua mirror).
#
# Measured round counts are team-size invariant (1v1 -> 4v4 all land in 3.4-16.7
# rounds depending on skill coefficient; the slowest mirror is 8.7). MAX_ROUNDS
# = 25 keeps the exact 1v1 behaviour the flat 50 gave (50 actions / 2 units =
# 25 rounds) and leaves ~1.5x headroom over the slowest measured battle at
# every team size. Draw rate at this cap is 0.0% across the whole sweep.
# =============================================================================
const MAX_ROUNDS: int = 25

## Effective ACTION cap for this battle. Recomputed per battle in start_combat
## as MAX_ROUNDS * combatant_count. Assign after start_combat to override.
var max_turns: int = MAX_ROUNDS * 2

# §5a — Evasion RNG. Injected per battle so tests can seed it deterministically.
# Defaults to a fresh random stream for real play.
var evasion_rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Section 26 — Cadence Timing (combat-feel layer). OFF by default so all
# existing suites see byte-identical behaviour. When enabled, the player's
# attack/brace timing scales the skill coefficient fed into §8.4 (the formula
# itself is never touched).
var cadence_enabled: bool = false
# Returns the elapsed seconds of the current press for the ACTIVE cadence window,
# or -1.0 for "no press this window". In tests a scripted stub drives this; in
# the live game it reads the input-timing provider.
var cadence_input: Callable = func() -> float: return -1.0
# Emitted on each cadence resolution so the UI can play cheap feedback (radial
# flash, grade sound, hit-stop). grade is CadenceTiming.PERFECT/GOOD/MISS.
signal cadence_feedback(unit: Dictionary, grade: String, kind: String, element: int)

var player_units: Array[Node2D] = []
var enemy_units: Array[Node2D] = []

# Phase 4 — the region this battle is fought in. Empty = ask WorldManager for
# the player's current region. Section 3.2: a nation buffs its native element
# by +10% all stats inside its borders, for every combatant of that element.
var combat_region_id: String = ""

# Item 2 (design doc Section 24) — DIFFICULTY TIER. Player-selected tier that
# scales ENEMY stats via DifficultyManager. "Normal" = no scaling (1.0x).
# Set from start_combat; defaults to "Normal" so any caller that does not pass
# a tier sees unchanged behaviour.
var difficulty_tier: String = "Normal"

# §14.6 Burrow Ambush — when the Aetherling erupts beneath a detected feral, the
# eruption hand-off sets this so the player's whole team acts FIRST (a guaranteed
# opening turn). Set before start_combat; default false keeps normal SPD ordering.
var player_first_strike: bool = false

const DifficultyManager := preload("res://scripts/systems/difficulty_manager.gd")

func start_combat(player_heroes: Array, enemy_heroes: Array, level: int = 1, region_id: String = "", difficulty: String = "Normal", enemy_level: int = -1, boss_indices: Array = []) -> void:
	combat_region_id = region_id
	difficulty_tier = difficulty if DifficultyManager.TIERS.has(difficulty) else "Normal"
	# enemy_level defaults to the shared `level` for backward compatibility with
	# existing callers; the live single-player path passes the squad-scaled level.
	var resolved_enemy_level: int = level if enemy_level < 0 else enemy_level
	player_team.clear()
	enemy_team.clear()
	player_units.clear()
	enemy_units.clear()
	turn_count = 0

	for i in range(player_heroes.size()):
		var hero_data = player_heroes[i]
		var unit = _create_unit(hero_data, Team.PLAYER, i, level)
		player_team.append(unit)
		if unit.node != null:
			player_units.append(unit.node)
		hero_summoned.emit(unit.hero_data, i, "player")

	for i in range(enemy_heroes.size()):
		var hero_data = enemy_heroes[i]
		var unit = _create_unit(hero_data, Team.ENEMY, i, resolved_enemy_level)
		# A designated boss (e.g. the final feral of a siege) is flagged so the
		# reward pass treats it as a boss kill (starlight, doubled mats, and the
		# §17.4 complete-hero-card drop).
		unit["is_boss"] = boss_indices.has(i)
		enemy_team.append(unit)
		if unit.node != null:
			enemy_units.append(unit.node)

	_generate_turn_order()
	# Round-based stalemate cap (see MAX_ROUNDS): scale the action budget with
	# the number of combatants so a 4v4 gets the same number of ROUNDS as a 1v1.
	max_turns = MAX_ROUNDS * max(2, player_team.size() + enemy_team.size())
	state = State.IDLE
	_advance_turn()

# -----------------------------------------------------------------------------
# PHASE 4 — REGIONAL (NATION) BUFFS
# -----------------------------------------------------------------------------

## Region this battle resolves in: the explicit override, else the player's
## current region from WorldManager, else none.
func get_active_region_id() -> String:
	if not combat_region_id.is_empty():
		return combat_region_id
	if not is_inside_tree():
		return ""
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("world_manager") != null:
		return gm.world_manager.current_region_id
	return ""

## Stat multiplier this element receives here: 1.10 inside its own nation, else 1.0.
func get_region_multiplier(element: int) -> float:
	return RegionData.get_stat_multiplier(get_active_region_id(), element)

func get_region_buff_summary() -> Dictionary:
	var region_id := get_active_region_id()
	if region_id.is_empty():
		return {}
	return {
		"region_id": region_id,
		"display_name": RegionData.get_display_name(region_id),
		"buff_element": RegionData.get_buff_element(region_id),
		"multiplier": RegionData.get_stat_multiplier(region_id, RegionData.get_buff_element(region_id))
	}

func _create_unit(hero_data: Resource, team: Team, index: int, level: int) -> Dictionary:
	var stats = hero_data.get_total_stats(level)
	# The buff belongs to the land, not the team: any combatant of the nation's
	# native element is buffed inside those borders, player or feral.
	var region_multiplier := get_region_multiplier(hero_data.primary_element)
	if not is_equal_approx(region_multiplier, RegionData.NEUTRAL_MULTIPLIER):
		stats = RegionData.apply_stat_multiplier(stats, region_multiplier)
	# Item 2 — DIFFICULTY TIER. Only the ENEMY team scales: the tier multiplier
	# is layered ON TOP of the nation buff (same helper RegionData uses) but
	# must never touch player stats. Normal is a 1.0x no-op, so this is a no-op
	# for every existing caller that omits the difficulty argument.
	var difficulty_multiplier: float = 1.0
	if team == Team.ENEMY:
		difficulty_multiplier = DifficultyManager.get_enemy_stat_multiplier(difficulty_tier)
		if not is_equal_approx(difficulty_multiplier, 1.0):
			stats = DifficultyManager.apply_enemy_stat_multiplier(stats, difficulty_tier)

	# --- Section 27.3 GEAR: merge equipped gear stats + passives into combat.
	# Gear is a SINGLE slot per hero (see GearPassiveData.TIER_STAT_SEED note).
	# Stats are additive flat bonuses; passives are percentage / special effects
	# resolved by _apply_gear_passive() below. Player heroes only — ferals have
	# no gear layer.
	var gear_tier := ""
	var gear_passive: Dictionary = {}
	if team == Team.PLAYER:
		# Prefer an explicitly-wired callback; fall back to the GameManager
		# autoload so any combat host (CombatUI, arena, sims) reads gear without
		# each one wiring the callback manually.
		var resolver: Callable = get_gear_callback
		if not resolver.is_valid():
			var gm = get_node_or_null("/root/GameManager")
			if gm != null and gm.get("progression") != null and gm.progression.has_method("get_equipped_gear"):
				resolver = gm.progression.get_equipped_gear
		if resolver.is_valid():
			gear_tier = resolver.call(hero_data.id)
		if not gear_tier.is_empty():
			var seed: Dictionary = GearPassiveDataClass.stat_seed(gear_tier)
			stats["ATK"] = int(stats.get("ATK", 0)) + int(seed.get("atk", 0))
			stats["DEF"] = int(stats.get("DEF", 0)) + int(seed.get("def", 0))
			stats["HP"] = int(stats.get("HP", 0)) + int(seed.get("hp", 0))
			gear_passive = GearPassiveDataClass.get_passive(GearPassiveDataClass.passive_id_for(gear_tier))

	var unit = {
		"hero_data": hero_data,
		"team": team,
		"index": index,
		"level": level,
		"node": null,
		"region_id": get_active_region_id(),
		"region_buff": region_multiplier,
		"difficulty_tier": difficulty_tier,
		"difficulty_mult": difficulty_multiplier,
		"hp": stats.get("HP", 100),
		"max_hp": stats.get("HP", 100),
		"atk": stats.get("ATK", 50),
		"def": stats.get("DEF", 30),
		"spd": stats.get("SPD", 50),
		"eva": stats.get("EVA", 50),
		"crt": stats.get("CRT", 50),
		"lck": stats.get("LCK", 50),
		"grid_x": 0,
		"grid_y": 0,
		"alive": true,
		"skill_cooldowns": {},
		"buffs": [],
		"debuffs": [],
		# Phase 2b — elemental status effects read by ReactionSystem.
		# Keys are ReactionSystem.STATUS_* constants; values are `true`
		# (boolean flags) or {"turns": N} (turn-counted, N>=1 = active).
		"status_effects": {},
		# Section 26 — Cadence Timing scratch multiplier. 1.0 = no timing
		# effect. Set transiently per hit by _resolve_skill (strike) or the
		# enemy brace path, multiplied into the skill coefficient BEFORE the
		# §8.4 formula runs. Reset after each resolution.
		"cadence_mult": 1.0,
		# Phase — resolved skill loadout (non-mutating of the shared HeroData
		# resource). Assigned by SkillLoadoutManager at unit creation so every
		# combat entry path (menu, team builder, sim) has skills without UI hacks.
		# duplicate() so that any per-combat mutation (cooldowns, swaps) never
		# bleeds back into the cached .tres HeroData the loadout came from.
		"skills": SkillLoadoutManager.get_skills_for(hero_data).duplicate(),
		# Section 27.3 — equipped gear (single slot). Carried on the unit so the
		# passive resolver and combat math can read it; "" = no gear.
		"gear_tier": gear_tier,
		# Resolved gear passive fields (all applied at creation by
		# _apply_gear_passive). Defaults are no-op so absent gear is transparent.
		"gear_damage_reduction": 0.0,
		"gear_crit_damage_mult": 1.0,
		"gear_skill_coeff_mult": 1.0,
		"gear_reaction_amp": 1.0,
		"shield": 0,
	}
	# Apply percentage / special gear passives on top of the flat stat merge.
	if not gear_passive.is_empty():
		_apply_gear_passive(unit, gear_passive)
	if team == Team.PLAYER:
		unit.grid_x = 0
		unit.grid_y = 1 + index
	else:
		unit.grid_x = 2
		unit.grid_y = 1 + index
	return unit


## Apply a gear passive (SkillData-style dict from GearPassiveData) to a
## combat unit at creation. This is THE passive resolver for gear; it reuses
## the same tag/coefficient shape GearPassiveData mirrors from SkillData so a
## future hero-skill passive system can share it. Percentage stats are applied
## to the unit's live stats; special effects are stored on gear_* / shield
## fields that _resolve_skill consults.
func _apply_gear_passive(unit: Dictionary, passive: Dictionary) -> void:
	var coeff: float = float(passive.get("coefficient", 0.0))
	var mag2: float = float(passive.get("magnitude2", 0.0))
	for tag in passive.get("tags", []):
		match tag:
			"atk":
				unit.atk = int(round(unit.atk * (1.0 + coeff)))
			"def":
				unit.def = int(round(unit.def * (1.0 + coeff)))
			"hp":
				unit.max_hp = int(round(unit.max_hp * (1.0 + coeff)))
				unit.hp = unit.max_hp
			"spd":
				unit.spd = int(round(unit.spd * (1.0 + coeff)))
			"damage_reduction":
				unit.gear_damage_reduction = coeff
			"crit_damage":
				unit.gear_crit_damage_mult = 1.0 + coeff
			"skill_coefficient":
				unit.gear_skill_coeff_mult = 1.0 + coeff
			"shield":
				unit.shield = int(round(unit.max_hp * coeff))
			"all_stats":
				unit.atk = int(round(unit.atk * (1.0 + coeff)))
				unit.def = int(round(unit.def * (1.0 + coeff)))
				unit.max_hp = int(round(unit.max_hp * (1.0 + coeff)))
				unit.hp = unit.max_hp
				unit.spd = int(round(unit.spd * (1.0 + coeff)))
			"reaction_amp":
				unit.gear_reaction_amp = 1.0 + mag2


# =============================================================================
# PHASE 4 — REGIONAL (NATION) BUFFS
# =============================================================================
func _generate_turn_order() -> void:
	turn_order.clear()
	for unit in player_team:
		if unit.alive:
			turn_order.append(unit)
	for unit in enemy_team:
		if unit.alive:
			turn_order.append(unit)
	# §14.6 Burrow Ambush first-strike: the player's whole team opens the fight
	# before any feral acts. Otherwise the normal SPD/LCK ordering below stands.
	if player_first_strike:
		var players: Array = []
		var enemies: Array = []
		for u in turn_order:
			if u.team == Team.PLAYER:
				players.append(u)
			else:
				enemies.append(u)
		turn_order.clear()
		turn_order.append_array(players)
		turn_order.append_array(enemies)
		current_turn_index = 0
		return
	# Turn order: SPD desc, then LCK desc, then a deterministic insertion-order
	# tiebreak (player team first, then enemy team). The index tiebreak makes
	# equal-SPD/equal-LCK units resolve in a stable, reproducible order instead
	# of relying on Array.sort_custom's unstable quicksort. (Fixes Phase 2b
	# Test 7 flakiness: Aqua must reliably precede Pyre so Wet->Burn fires live.)
	var indexed := []
	for i in turn_order.size():
		indexed.append({"u": turn_order[i], "i": i})
	indexed.sort_custom(func(a, b):
		if a.u.spd != b.u.spd:
			return a.u.spd > b.u.spd
		if a.u.lck != b.u.lck:
			return a.u.lck > b.u.lck
		return a.i < b.i)
	turn_order.clear()
	for it in indexed:
		turn_order.append(it.u)
	current_turn_index = 0

func _advance_turn() -> void:
	if state == State.ENDED:
		return

	var player_alive = false
	var enemy_alive = false
	for unit in player_team:
		if unit.alive: player_alive = true
	for unit in enemy_team:
		if unit.alive: enemy_alive = true

	if not player_alive:
		_end_combat("defeat")
		return
	if not enemy_alive:
		_end_combat("victory")
		return
	if turn_count >= max_turns:
		_end_combat("draw")
		return

	var attempts = 0
	while attempts < turn_order.size():
		var unit = turn_order[current_turn_index]
		if unit.alive:
			turn_count += 1
			turn_started.emit(unit)
			if unit.team == Team.PLAYER:
				state = State.SELECT_TARGET
			else:
				state = State.EXECUTING
				_execute_enemy_turn(unit)
				state = State.IDLE
				current_turn_index = (current_turn_index + 1) % turn_order.size()
				_advance_turn()
			return
		current_turn_index = (current_turn_index + 1) % turn_order.size()
		attempts += 1

	_end_combat("draw")

func _execute_enemy_turn(unit: Dictionary) -> void:
	var targets = player_team.filter(func(u): return u.alive)
	if targets.is_empty():
		turn_ended.emit(unit)
		return

	# Phase 2b — a stunned unit loses its action but the turn still passes.
	if _consume_stun(unit):
		turn_ended.emit(unit)
		return

	var target = targets.pick_random()
	var skill = unit.skills[0] if unit.skills.size() > 0 else null
	if skill:
		# Section 26 — Guard Cadence (brace). Open the brace window for the
		# targeted player unit and compute the player's brace timing. The brace
		# multiplier is applied to the INCOMING hit (see _resolve_skill's
		# incoming_mult), not to the bracing unit's own strike field. A perfect
		# brace fully negates the incoming hit and procs a counter (below); the
		# reaction STATUS still applies (decided in §26 — perfect brace does
		# NOT prevent status application).
		var brace_mult: float = 1.0
		var brace_grade: String = CadenceTiming.MISS
		if cadence_enabled and target != null:
			target["cadence_window"] = CadenceTiming.now()
			brace_grade = _apply_brace_timing(target, unit, skill)
			brace_mult = float(target.get("cadence_mult", 1.0))
		attack_started.emit(unit, target)
		_resolve_skill(unit, target, skill, brace_mult)
		if target != null:
			target.erase("cadence_window")
		# Perfect brace: the hit was negated (incoming_mult 0.0) — proc a small
		# counter routed through the SAME damage pipeline (not a separate calc).
		if cadence_enabled and brace_grade == CadenceTiming.PERFECT and target != null and target.alive:
			if target.skills.size() > 0:
				var counter_skill: SkillData = target.skills[0]
				var saved_coeff: float = counter_skill.coefficient
				counter_skill.coefficient = CadenceTiming.PERFECT_BRACE_COUNTER_COEFF
				target["cadence_mult"] = 1.0
				_resolve_skill(target, unit, counter_skill)
				counter_skill.coefficient = saved_coeff

	turn_ended.emit(unit)

func player_select_target(attacker: Dictionary, target: Dictionary, skill_index: int = 0) -> void:
	if state != State.SELECT_TARGET:
		return
	if not attacker.alive or not target.alive:
		return

	# Phase 2b — a stunned unit loses its action but the turn still passes.
	if _consume_stun(attacker):
		turn_ended.emit(attacker)
		state = State.IDLE
		current_turn_index = (current_turn_index + 1) % turn_order.size()
		_advance_turn()
		return

	var skill = attacker.skills[skill_index] if skill_index < attacker.skills.size() else null
	if not skill and attacker.skills.size() > 0:
		skill = attacker.skills[0]

	if skill:
		# Section 26 — open the strike window, then apply the player's timing
		# (reads cadence_input via _cadence_elapsed) into attacker.cadence_mult.
		if cadence_enabled:
			attacker["cadence_window"] = CadenceTiming.now()
		_apply_strike_timing(attacker, target, skill)
		attack_started.emit(attacker, target)
		_resolve_skill(attacker, target, skill)
		attacker["cadence_mult"] = 1.0
		attacker.erase("cadence_window")

	turn_ended.emit(attacker)
	state = State.IDLE
	current_turn_index = (current_turn_index + 1) % turn_order.size()
	_advance_turn()

# Phase 2b — returns true (and decrements) if the unit is stunned, so the
# caller skips its action. Stun is a {"turns": N} status like any other.
func _consume_stun(unit: Dictionary) -> bool:
	if _has_status(unit.status_effects, "stunned"):
		var v = unit.status_effects["stunned"]
		if v is Dictionary:
			v["turns"] = int(v.get("turns", 0)) - 1
			if int(v["turns"]) <= 0:
				unit.status_effects.erase("stunned")
		else:
			unit.status_effects.erase("stunned")
		return true
	return false

func _has_status(statuses: Dictionary, name: String) -> bool:
	if not statuses.has(name):
		return false
	var val = statuses[name]
	if val is Dictionary:
		return int(val.get("turns", 0)) >= 1
	return val == true


# -----------------------------------------------------------------------------
# SECTION 26 — CADENCE TIMING HELPERS
# -----------------------------------------------------------------------------

# Seconds elapsed since this unit's cadence window opened (-1.0 if none).
func _cadence_elapsed(unit: Dictionary) -> float:
	if not cadence_enabled:
		return -1.0
	if not unit.has("cadence_window"):
		return -1.0
	var opened: float = unit["cadence_window"]
	if opened < 0.0:
		return -1.0
	return CadenceTiming.now() - opened


# Apply the player's strike timing to `attacker.cadence_mult` and emit feedback.
# Caller is responsible for having opened the window (set cadence_window).
func _apply_strike_timing(attacker: Dictionary, target: Dictionary, skill: SkillData) -> void:
	attacker["cadence_mult"] = 1.0
	if not cadence_enabled:
		return
	var elapsed: float = _cadence_elapsed(attacker)
	var grade: String = CadenceTiming.grade_for(int(skill.element), int(target.hero_data.primary_element), elapsed)
	attacker["cadence_mult"] = CadenceTiming.strike_multiplier(int(skill.element), int(target.hero_data.primary_element), elapsed)
	cadence_feedback.emit(attacker, grade, "strike", int(skill.element))


# Apply the player's brace timing for an incoming enemy hit. Stores the brace
# multiplier on the (player) target's cadence_mult; returns the grade so the
# caller can detect a perfect brace.
func _apply_brace_timing(target: Dictionary, attacker: Dictionary, skill: SkillData) -> String:
	target["cadence_mult"] = 1.0
	if not cadence_enabled:
		return CadenceTiming.MISS
	var elapsed: float = _cadence_elapsed(target)
	var grade: String = CadenceTiming.grade_for(int(skill.element), int(target.hero_data.primary_element), elapsed)
	target["cadence_mult"] = CadenceTiming.brace_multiplier(int(skill.element), int(target.hero_data.primary_element), elapsed)
	cadence_feedback.emit(target, grade, "brace", int(skill.element))
	return grade


func _resolve_skill(attacker: Dictionary, target: Dictionary, skill: SkillData, incoming_mult: float = 1.0) -> void:
	var crit_chance = BattleCalculator.get_crit_chance(attacker.crt)
	var crit_damage = BattleCalculator.get_crit_damage(attacker.crt) * float(attacker.get("gear_crit_damage_mult", 1.0))
	var team_elements: Array[ElementData.Element] = []
	for u in player_team:
		if u.alive: team_elements.append(u.hero_data.primary_element)
	var synergy = BattleCalculator.get_team_resonance(team_elements)

	# Section 26 — Cadence Timing (strike). The timing multiplier scales the
	# Section 26 — Cadence Timing. The timing multiplier scales the skill
	# coefficient fed into §8.4: BaseDamage = ATK * (coeff * cadence_mult * incoming_mult).
	# `cadence_mult` is the STRIKE multiplier (on the attacker, set by
	# _apply_strike_timing); `incoming_mult` is the BRACE multiplier (on the
	# defender, applied to the incoming hit). The §8.4 formula is never modified.
	var coeff: float = skill.coefficient * float(attacker.get("cadence_mult", 1.0)) * incoming_mult * float(attacker.get("gear_skill_coeff_mult", 1.0))

	# §5a — Evasion gate, rolled BEFORE the §8.4 damage formula. On a dodge the
	# hit deals exactly 0 and applies no reaction status; it is surfaced via the
	# evasion_occurred signal so it is never a silent zero.
	var result = BattleCalculator.resolve_hit(
		{"ATK": attacker.atk}, {"DEF": target.def},
		coeff,
		skill.element, target.hero_data.primary_element,
		crit_chance, crit_damage, synergy,
		target.eva,
		evasion_rng
	)

	# §5a — a DODGE is a true miss and must short-circuit here. Without this
	# gate the dodge result is discarded: `damage` 0.0 falls through to the
	# max(1, ...) floor below and lands as a 1-damage hit that still applies
	# status and still triggers reactions, which is why EVA had no observable
	# effect on hit/miss in live combat. Emitting evasion_occurred keeps the
	# miss visible (never a silent zero). `turn_ended` is intentionally NOT
	# emitted here — both callers (player_select_target / _execute_enemy_turn)
	# emit it after _resolve_skill returns.
	if result.get("dodged", false):
		evasion_occurred.emit(target.node, skill.element)
		return

	var final_damage = result["damage"]
	# Section 26 — perfect brace: incoming_mult 0.0 means full negation. This is
	# applied AFTER the §8.4 formula and short-circuits its `max(1, ...)` floor,
	# so a perfectly-braced hit deals exactly 0 (the §8.4 floor is a defense
	# floor, not a "brace can't fully negate" rule). Status still applies below.
	if is_zero_approx(incoming_mult):
		final_damage = 0
	else:
		final_damage = max(1, int(final_damage))
	# Phase 2b — apply this hit's signature status BEFORE the reaction check
	# so a target already carrying a status (e.g. Wet from a prior Aqua hit)
	# reacts on the current hit, per §3.1 ("same turn or immediately
	# following turn"). A dodged hit returns above and applies nothing.
	_apply_status(attacker, target)

	var reaction := ReactionSystem.check_reaction(
		skill.element, target.status_effects, skill.tags)

	# Shadow Veil: defender is untouchable for the exchange, but the veil
	# RETALIATES — the attacker takes a reflect hit (its own would-be damage *
	# the reaction's damage_multiplier). Defender still takes 0.
	if reaction[ReactionSystem.RES_IMMUNITY] > 0:
		var sv_mult: float = reaction.get(ReactionSystem.RES_DAMAGE_MULT, 1.0)
		var reflect: int = int(final_damage * sv_mult)
		attacker.hp -= reflect
		if attacker.hp <= 0:
			attacker.hp = 0
			attacker.alive = false
		evasion_occurred.emit(target.node, skill.element)
		turn_ended.emit(attacker)
		return

	var damage_mult: float = reaction[ReactionSystem.RES_DAMAGE_MULT] * float(target.get("gear_reaction_amp", 1.0))
	final_damage = int(final_damage * damage_mult)
	# Section 27.3 — gear damage-reduction passive (e.g. Superior Ward -6%,
	# Mythic Aegis -8%). Applied to the incoming hit after reactions, before
	# HP is subtracted. A shield (Mythic Aegis) absorbs first, then the
	# remaining damage is reduced by the fraction.
	var dr: float = float(target.get("gear_damage_reduction", 0.0))
	if target.get("shield", 0) > 0:
		var absorbed: int = min(int(target.shield), final_damage)
		target.shield -= absorbed
		final_damage -= absorbed
	final_damage = int(final_damage * (1.0 - dr))
	if final_damage < 0:
		final_damage = 0

	target.hp -= final_damage
	if target.hp <= 0:
		target.hp = 0
		target.alive = false

	damage_dealt.emit(target, final_damage, skill.element)

	# Apply the reaction's non-damage side-effects (spread / chain / stun /
	# status clearing). Done after HP so splash/chain read the post-hit board.
	reaction[ReactionSystem.RES_SPREAD_AMOUNT] = max(1, int(final_damage * 0.4))
	_apply_reaction_side_effects(reaction, attacker, target)

	if target.team == Team.ENEMY:
		for enemy in enemy_team:
			if enemy.alive and enemy != target:
				var dist = abs(enemy.grid_x - target.grid_x) + abs(enemy.grid_y - target.grid_y)
				if dist <= 1 and skill.target_type == SkillData.TargetType.ENEMY_AOE:
					var splash = max(1, int(final_damage * 0.4))
					enemy.hp -= splash
					if enemy.hp <= 0:
						enemy.hp = 0
						enemy.alive = false
					damage_dealt.emit(enemy, splash, skill.element)

# -----------------------------------------------------------------------------
# PHASE 2b — ELEMENTAL STATUS APPLICATION (GAME_DESIGN_SUMMARY §3.1)
# Each element's hit applies its signature status. Mapping recorded in §3.1:
#   Aqua    -> target  wet            (enables Burn / Freeze)
#   Pyre    -> target  pyre_aoe_zone  (enables Void Crush)
#   Terra   -> self    shield         (enables Magnetize)
#   Aether  -> target  pulled         (enables Void Crush)
#   Glacies -> target  frozen         (reaction result; see _apply_reaction_side_effects)
#   Umbra   -> allies  stealth        (Shadow Veil needs BOTH stealth + dodge,
#   Ventus  -> allies  dodge_ready      so self-application would be unreachable)
#   Lux     -> allies  lux_support      (enables Echo when a Sona "buff" hit lands)
#   Fulmen / Sona apply no status — they are the trigger side.
# Self-targeting elements (Terra, Umbra, Ventus) write to their own team so the
# flag is readable by allies' reaction checks.
# -----------------------------------------------------------------------------

func _apply_status(attacker: Dictionary, target: Dictionary) -> void:
	match attacker.hero_data.primary_element:
		ElementData.Element.AQUA:
			target.status_effects[ReactionSystem.STATUS_WET] = true
		ElementData.Element.PYRE:
			target.status_effects[ReactionSystem.STATUS_PYRE_AOE] = true
		ElementData.Element.TERRA:
			attacker.status_effects[ReactionSystem.STATUS_SHIELD] = true
		ElementData.Element.AETHER:
			target.status_effects[ReactionSystem.STATUS_PULL] = true
		ElementData.Element.UMBRA:
			for a in _allies_of(attacker):
				if a.alive:
					a.status_effects[ReactionSystem.STATUS_STEALTH] = true
		ElementData.Element.VENTUS:
			for a in _allies_of(attacker):
				if a.alive:
					a.status_effects[ReactionSystem.STATUS_DODGE] = true
		ElementData.Element.LUX:
			# Lux writes its support flag to allies so a Sona "buff" hit on those
			# allies can trigger Echo (§3.1). Without this, Echo can never fire.
			for a in _allies_of(attacker):
				if a.alive:
					a.status_effects[ReactionSystem.STATUS_LUX_SUPPORT] = true

func _allies_of(unit: Dictionary) -> Array[Dictionary]:
	if unit.team == Team.PLAYER:
		return player_team
	return enemy_team

# -----------------------------------------------------------------------------
# PHASE 2b — REACTION SIDE-EFFECTS
# Non-damage consequences of a triggered reaction. Damage multiplier is already
# folded into final_damage in _resolve_skill; this handles status mutation,
# stun, and adjacent/chain splashes.
# -----------------------------------------------------------------------------

func _apply_reaction_side_effects(reaction: Dictionary, attacker: Dictionary, target: Dictionary) -> void:
	var name: String = reaction[ReactionSystem.RES_REACTION]
	var splash: int = reaction.get(ReactionSystem.RES_SPREAD_AMOUNT, 0)
	match name:
		"Shatter":
			target.status_effects.erase(ReactionSystem.STATUS_FROZEN)
		"Freeze":
			# Consumes Wet, applies Frozen; shatters on the next hit (+100%).
			target.status_effects.erase(ReactionSystem.STATUS_WET)
			target.status_effects[ReactionSystem.STATUS_FROZEN] = {"turns": 2}
			target.status_effects["stunned"] = {"turns": reaction[ReactionSystem.RES_STUN]}
		"Burn":
			# "spreads to adjacent enemies" at the existing 0.4 splash fraction.
			_spread_to_adjacent(target, splash, ElementData.Element.PYRE)
		"Magnetize":
			target.status_effects.erase(ReactionSystem.STATUS_SHIELD)
			var chained := 0
			var limit: int = reaction[ReactionSystem.RES_CHAIN]
			for enemy in enemy_team:
				if chained >= limit:
					break
				if enemy.alive and enemy != target:
					enemy.hp -= splash
					if enemy.hp <= 0:
						enemy.hp = 0
						enemy.alive = false
					damage_dealt.emit(enemy, splash, ElementData.Element.FULMEN)
					chained += 1
		"Void Crush":
			target.status_effects.erase(ReactionSystem.STATUS_PULL)
		"Echo":
			# Doubles buff duration; no buff system exists yet, so counted as a
			# trigger only (mirrors the harness). Hook point for Phase 2b+.
			pass

# Adjacent (distance <= 1 on the combat grid) enemies of `target` take `splash`.
func _spread_to_adjacent(target: Dictionary, splash: int, element: ElementData.Element) -> void:
	if target.team != Team.ENEMY:
		return
	for enemy in enemy_team:
		if enemy.alive and enemy != target:
			var dist = abs(enemy.grid_x - target.grid_x) + abs(enemy.grid_y - target.grid_y)
			if dist <= 1:
				enemy.hp -= splash
				if enemy.hp <= 0:
					enemy.hp = 0
					enemy.alive = false
				damage_dealt.emit(enemy, splash, element)
				break

# -----------------------------------------------------------------------------
# PHASE 2b — END-OF-TURN STATUS TICK
# Decrements {"turns": N} statuses; removes them at <= 0. Boolean flags (true)
# persist until explicitly erased by a reaction. Called once per completed turn.
# -----------------------------------------------------------------------------

func _tick_statuses() -> void:
	for unit in get_all_units():
		if unit.status_effects.is_empty():
			continue
		var expired: Array = []
		for key in unit.status_effects.keys():
			var val = unit.status_effects[key]
			if val is Dictionary:
				val["turns"] = int(val.get("turns", 0)) - 1
				if int(val["turns"]) <= 0:
					expired.append(key)
		for key in expired:
			unit.status_effects.erase(key)

func _end_combat(result: String) -> void:
	state = State.ENDED
	# Rewards are granted HERE, not in any UI listener, so every combat host
	# (CombatUI, combat_arena_25d, headless sims, future screens) pays out
	# consistently. combat_ended is still emitted for purely cosmetic UI
	# (victory screens, logs) — reward payout no longer depends on a screen
	# listening. Mirrors the former combat_ui.gd _grant_victory_rewards path.
	_grant_rewards(result)
	combat_ended.emit(result)


## Grant kill rewards + EXP to the persisted wallet/progression on victory.
## Moved out of combat_ui.gd so the payout is centralised in the domain layer.
## No-op on defeat/draw (matches prior behaviour). Safe if autoloads are absent
## (headless unit tests) — bails quietly without awarding.
func _grant_rewards(result: String) -> void:
	if result != "victory":
		return
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.get("wallet") == null:
		return
	var wallet = gm.wallet
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pity := {"counter": 0}
	for enemy in enemy_team:
		var region_id := get_active_region_id()
		var danger_tier: int = RegionData.get_danger_tier(region_id) if region_id != "" else 1
		var active_ids: Array = []
		if gm.team.size() > 0:
			for h in gm.team:
				if h is HeroData:
					active_ids.append(h.id)
		var is_boss: bool = bool(enemy.get("is_boss", false))
		# §17.4 — resolve the region's boss hero-card prize (deterministic per
		# region) so a boss kill can drop a complete hero card, bypassing fusion.
		var boss_drop: Dictionary = RewardManager.get_boss_drop(region_id if region_id != "" else "emberhold")
		var drop = RewardManager.roll_kill_drop(
			region_id if region_id != "" else "emberhold",
			is_boss, 1.0, [enemy.get("lck", 50)], rng, pity,
			boss_drop.get("hero_id", ""), int(boss_drop.get("element", -1)))
		wallet.apply_drop(drop)
		# Grant the boss-dropped complete hero card (bypasses fusion). On a dupe
		# the prize converts to shards ("no dead loot", doc §23 policy).
		if gm.progression != null and not drop.get("hero_card_id", "").is_empty():
			var granted: Dictionary = gm.progression.grant_boss_hero_card(
				drop["hero_card_id"], int(drop.get("hero_card_element", -1)))
			if not granted.get("newly_owned", false):
				var elem: int = int(drop.get("hero_card_element", -1))
				if elem >= 0:
					wallet.apply_drop({"shard_element": elem, "shard_count": gm.progression.fusion_cost()})
		if gm.progression != null:
			var kill_type := "normal"
			if is_boss:
				kill_type = "boss"
			gm.progression.grant_kill_exp(active_ids, danger_tier, kill_type)
	wallet.save_progress()
	if gm.element_discovery != null:
		gm.element_discovery.save_progress()
	if gm.progression != null:
		gm.progression.save_progress()

func get_current_unit() -> Dictionary:
	if turn_order.is_empty():
		return {}
	return turn_order[current_turn_index]

func get_all_units() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	all.append_array(player_team)
	all.append_array(enemy_team)
	return all
