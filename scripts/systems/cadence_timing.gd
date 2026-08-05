extends RefCounted
class_name CadenceTiming

# =============================================================================
# SECTION 26 — CADENCE TIMING (combat feel layer over turn-based combat)
#
# A unified timed-press mechanic that does NOT modify the §8.4 damage formula
# (calculate_damage is never called here and is never edited for this). Instead
# the timing outcome scales the SKILL COEFFICIENT fed into BattleCalculator:
#   BaseDamage = ATK * SkillCoefficient  ->  timing_mult applied to coefficient
# is mathematically identical to a pre-formula multiplier, and routes through
# the exact same BattleCalculator.resolve_hit / calculate_damage path as a
# normal hit. This is the same discipline §5a's evasion gate already uses.
#
# Two player-facing actions:
#   - Cadence Strike (player's turn): a timed press as the attack lands grants
#     bonus damage.
#   - Guard Cadence (enemy's turn): a single timed "brace" press reduces incoming
#     damage; a perfect brace fully negates it and procs a small counter-hit that
#     is routed through the SAME damage pipeline (not a separate calculation).
#
# WINDOW SIZE IS DERIVED FROM ElementMatrix.get_multiplier — no new data table:
#   window_seconds = BASE_WINDOW / multiplier, clamped to [MIN_WINDOW, MAX_WINDOW]
# Resistant matchups (multiplier 0.8) -> generous window. Advantageous matchups
# (1.25) -> tight window. The brace window uses the SAME function on the incoming
# attacker->defender matchup, so it mirrors the same element math.
#
# PERFECT BRACE vs STATUS (decided, documented in GAME_DESIGN_SUMMARY §26):
# a perfect brace NEGATES the damage but the reaction STATUS STILL APPLIES.
# Reasoning: keep perfect brace from being strictly dominant, avoid further
# suppressing reactions (already at 2.4% damage share vs the 15-25% target),
# and create a real trade (you win the exchange but you are now Wet).
# =============================================================================

const BASE_WINDOW := 0.20
const MIN_WINDOW := 0.12
const MAX_WINDOW := 0.32

# Outcome grades and their effects (applied to the skill coefficient / damage).
const PERFECT := "perfect"
const GOOD := "good"
const MISS := "miss"

const MULT_PERFECT_STRIKE := 1.25
const MULT_GOOD_STRIKE := 1.10
const MULT_MISS_STRIKE := 1.0

const MULT_PERFECT_BRACE := 0.0    # full negation
const MULT_GOOD_BRACE := 0.60      # 40% damage reduction
const MULT_MISS_BRACE := 1.0

# Perfect band = inner fraction of the total window, centered.
const PERFECT_BAND_FRACTION := 0.30

# Counter-hit on a perfect brace: small fixed coefficient, routed through the
# same _resolve_skill damage pipeline (attacker = the bracing unit).
const PERFECT_BRACE_COUNTER_COEFF := 0.35

# --- determinism hook ------------------------------------------------------
# `_now_provider` returns the current time in seconds (float). In tests it is a
# scripted stub; in the live game it reads the scene timer. Default uses
# Time.get_ticks_msec so the module is usable standalone.
static var _now_provider: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0

static func set_now_provider(p: Callable) -> void:
	_now_provider = p

static func now() -> float:
	return _now_provider.call()


# Window length for a given element matchup (attacker -> defender).
static func window_seconds(attacker: int, defender: int) -> float:
	var mult: float = ElementMatrix.get_multiplier(attacker, defender)
	return clamp(BASE_WINDOW / mult, MIN_WINDOW, MAX_WINDOW)


# Grade a press that happened `elapsed` seconds into a window of `window` length.
# elapsed in [0, window]; a press before 0 or after window is a miss.
static func grade_press(elapsed: float, window: float) -> String:
	if window <= 0.0:
		return MISS
	if elapsed < 0.0 or elapsed > window:
		return MISS
	var band := window * PERFECT_BAND_FRACTION
	var half := band * 0.5
	if abs(elapsed - window * 0.5) <= half:
		return PERFECT
	return GOOD


# Strike multiplier for an attack of element `atk` vs defender `def`.
static func strike_multiplier(atk: int, def: int, elapsed: float) -> float:
	var grade: String = grade_press(elapsed, window_seconds(atk, def))
	match grade:
		PERFECT: return MULT_PERFECT_STRIKE
		GOOD: return MULT_GOOD_STRIKE
		_: return MULT_MISS_STRIKE


# Brace multiplier for an incoming hit of element `atk` vs defender `def`,
# given the player's brace press timing.
static func brace_multiplier(atk: int, def: int, elapsed: float) -> float:
	var grade: String = grade_press(elapsed, window_seconds(atk, def))
	match grade:
		PERFECT: return MULT_PERFECT_BRACE
		GOOD: return MULT_GOOD_BRACE
		_: return MULT_MISS_BRACE


# Did this brace grade fully negate the hit (perfect)?
static func is_perfect_brace(atk: int, def: int, elapsed: float) -> bool:
	return brace_multiplier(atk, def, elapsed) <= 0.0


# Grade string for feedback (UI/sound/hitstop selection).
static func grade_for(atk: int, def: int, elapsed: float) -> String:
	var w := window_seconds(atk, def)
	var g: String = grade_press(elapsed, w)
	if g == PERFECT:
		return PERFECT
	if g == GOOD:
		return GOOD
	return MISS
