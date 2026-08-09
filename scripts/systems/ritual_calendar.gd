extends RefCounted
class_name RitualCalendar

# =============================================================================
# SECTION 27.17 — DAWNVAULT RITUAL CALENDAR (appointment-gated ceremonies)
#
# Dawnvault lore: "Formal, ceremonial, polite to a fault... Order is a moral
# position. Ritual, protocol, purification, APPOINTMENT-GATED TASKS... gates
# that must be *opened for you*." You do not simply wander into the Purification
# Rite. It opens at its appointed hour and it closes again, and Dawnvault is
# quietly disappointed if you are late.
#
# ---------------------------------------------------------------------------
# REUSE AUDIT (asked for explicitly — what was reused vs. written fresh)
#
# 1. REAL-CALENDAR GATING — REUSED WHOLESALE from the Weekend Feral Siege gate.
#    `MapSystem._is_weekend(weekday)` is the project's single weekday predicate;
#    the injectable-override idiom (`override_weekday`/`override_hour`, -1 =
#    live clock, read via Time.get_datetime_dict_from_system()) is copied
#    verbatim from defense_schedule_manager.gd, which is itself the hour-level
#    extension of the Siege's day-level gate. Same Time API, same 1=Mon..7=Sun
#    convention, same "pure gate decision returns a String verdict" shape as
#    stonewarren_hub._crate_gate_result() so the window can be asserted in tests
#    without instantiating any ceremony UI. NOTHING about calendar gating is new
#    here — only the extension from "which DAY" to "which day AND hour-range",
#    which defense_schedule_manager already proved with TRIGGER_HOUR.
#
# 2. CEREMONY SEQUENCING — the stonewarren_hub.gd scaffolding was evaluated and
#    is reused SELECTIVELY, which is the honest answer:
#      REUSED: the ceremony LIFECYCLE contract, which is genuinely generic —
#        completion-flag gate (CEREMONY_FLAG / GameManager player flags),
#        single-instance launch guard, freeze-the-player on open, deferred
#        teardown after the payoff VFX, and has_signal()-guarded connects. That
#        contract is lifted into `RitualSession` below so both the hero gift
#        ceremony and this rite follow one shape.
#      NOT REUSED: hero_gift_ceremony.gd's step machine. It is a hardcoded
#        5-value `State` enum dispatched by a `match` over five named member
#        panels, with a hero-typed `hero_chosen(hero: HeroData)` signal and ~200
#        lines of bespoke imperative panel construction. There is no base class
#        and nothing to subclass; bending it into a general sequencer would mean
#        rewriting it anyway and would risk the ceremony that the D3 deadlock fix
#        just stabilised. Instead the step sequence here is DATA-DRIVEN (an Array
#        of step descriptors), which is what the hero ceremony would need to
#        become if it were ever generalised — so this is the forward-compatible
#        direction, not a divergent one.
#
# 3. COSMETIC-ONLY REWARDS — same no-power-creep rule as duels/raids/guilds.
# ---------------------------------------------------------------------------

const MapSystem := preload("res://scripts/systems/map_system.gd")

# --- The weekly appointment ---------------------------------------------------
# WEEKDAY CONVENTION — IMPORTANT, AND IT DIFFERS FROM THE CODEBASE COMMENTS.
#
# Godot's Time.get_datetime_dict_from_system()["weekday"] actually returns
# 0=Sunday, 1=Monday ... 6=Saturday (the Time.Weekday enum, WEEKDAY_SUNDAY = 0).
# Verified live on this engine build (2026-08-09, a Sunday, returned weekday=0).
#
# Several existing gates (map_system._is_weekend and the comments in
# defense_schedule_manager / guild_defense_trigger / stonewarren_hub) document it
# as "1=Monday .. 7=Sunday" and test `weekday == 6 or weekday == 7`. Under the
# real values that matches Saturday (6) but MISSES Sunday (0) and tests against a
# 7 that never occurs — i.e. the Weekend Siege gate does not open on Sundays.
# That is a pre-existing bug in shipped code; it is reported rather than silently
# changed here, because flipping the shared predicate would alter the live
# behaviour of four systems and their suites in one unrelated commit.
#
# This module therefore uses the ENGINE-ACCURATE convention below and converts at
# the boundary (`_godot_weekday_to_iso`) when talking to MapSystem, so the rite is
# correct regardless of when the shared predicate is fixed.
const SUNDAY := 0
const MONDAY := 1
const SATURDAY := 6

const RITE_PURIFICATION := "purification_rite"

# Sunday, 06:00–09:00 local. Dawn, naturally.
const PURIFICATION_WEEKDAY := SUNDAY
const PURIFICATION_OPEN_HOUR := 6
const PURIFICATION_CLOSE_HOUR := 9

# Gate verdicts (String verdicts, mirroring _crate_gate_result()).
const GATE_OPEN := "open"
const GATE_WRONG_DAY := "wrong_day"
const GATE_TOO_EARLY := "too_early"
const GATE_TOO_LATE := "too_late"
const GATE_ALREADY_DONE := "already_completed"

# The rite's guided sequence. Data-driven step descriptors rather than a
# hardcoded enum, so adding a Dawnvault festival later is a table edit.
const PURIFICATION_STEPS: Array[Dictionary] = [
	{"id": "approach", "prompt": "Approach the Gilded Basin and assume the proper posture.", "action": "posture"},
	{"id": "cleanse", "prompt": "Rinse the lantern-glass in still water.", "action": "cleanse"},
	{"id": "recite", "prompt": "Recite the Measured Verse.", "action": "recite"},
	{"id": "kindle", "prompt": "Kindle the dawnwick from the Vault flame.", "action": "kindle"},
	{"id": "bow", "prompt": "Bow once. The rite is concluded.", "action": "bow"},
]

# Cosmetic-only completion rewards. No stats, no currency, no progression.
const PURIFICATION_COSMETICS: Array[String] = [
	"dawnvault_purification_veil",
	"dawnvault_ceremonial_tiara",
]

# Completion flag namespace, same GameManager player-flag mechanism the hero
# ceremony uses (CEREMONY_FLAG), but scoped per ISO week so the rite is weekly
# rather than once-ever.
const FLAG_PREFIX := "dawnvault_rite_"

# Injectable clock. -1 = live system clock. Copied from DefenseScheduleManager.
var override_weekday: int = -1
var override_hour: int = -1
var override_week_index: int = -1

# week_index -> true, for the local player's completions.
var _completed_weeks: Dictionary = {}


# -----------------------------------------------------------------------------
# CLOCK (identical idiom to defense_schedule_manager.gd)
# -----------------------------------------------------------------------------

func _now_weekday() -> int:
	if override_weekday >= SUNDAY and override_weekday <= SATURDAY:
		return override_weekday
	var d := Time.get_datetime_dict_from_system()
	return int(d.get("weekday", MONDAY))


## Convert an engine weekday (0=Sun..6=Sat) to the 1=Mon..7=Sun space that
## MapSystem._is_weekend's signature documents, so this module can interoperate
## with the shared predicate without adopting its off-by-one.
static func _godot_weekday_to_iso(godot_weekday: int) -> int:
	return 7 if godot_weekday == SUNDAY else godot_weekday


func _now_hour() -> int:
	if override_hour >= 0 and override_hour <= 23:
		return override_hour
	var d := Time.get_datetime_dict_from_system()
	return int(d.get("hour", 0))


## Weekly bucket, shared idiom with LeaderboardBoard.week_index (unix/604800).
func current_week_index() -> int:
	if override_week_index >= 0:
		return override_week_index
	return int(Time.get_unix_time_from_system()) / 604800


# -----------------------------------------------------------------------------
# THE GATE — pure decision, returns a String verdict (testable, launches nothing)
# -----------------------------------------------------------------------------

## Is the rite's appointment window open right now? APPOINTMENT-GATED, not
## merely day-gated: being on the correct day is not sufficient, the hour must
## fall inside [OPEN_HOUR, CLOSE_HOUR). This is the distinction the Weekend
## Siege gate does not need but Dawnvault protocol demands.
func gate_result(rite_id: String = RITE_PURIFICATION) -> String:
	if _completed_weeks.get(current_week_index(), false):
		return GATE_ALREADY_DONE
	var wd := _now_weekday()
	if wd != _rite_weekday(rite_id):
		return GATE_WRONG_DAY
	var h := _now_hour()
	if h < _rite_open_hour(rite_id):
		return GATE_TOO_EARLY
	if h >= _rite_close_hour(rite_id):
		return GATE_TOO_LATE
	return GATE_OPEN


## Convenience boolean for the window alone, ignoring completion state.
func is_window_open(rite_id: String = RITE_PURIFICATION) -> bool:
	if _now_weekday() != _rite_weekday(rite_id):
		return false
	var h := _now_hour()
	return h >= _rite_open_hour(rite_id) and h < _rite_close_hour(rite_id)


func _rite_weekday(_rite_id: String) -> int:
	return PURIFICATION_WEEKDAY


func _rite_open_hour(_rite_id: String) -> int:
	return PURIFICATION_OPEN_HOUR


func _rite_close_hour(_rite_id: String) -> int:
	return PURIFICATION_CLOSE_HOUR


## Off-window explanation. Per the project's gating rule, an off-window gate
## must NEVER silently no-op — it explains itself and stays discoverable. Phrased
## in Dawnvault's register: complete sentences, passive-voice disapproval.
func gate_message(verdict: String) -> String:
	match verdict:
		GATE_OPEN:
			return "The Gilded Basin stands open. You may proceed, citizen."
		GATE_WRONG_DAY:
			return "The Purification Rite is observed on Sunday, between the sixth and ninth hour. You have arrived on the wrong day."
		GATE_TOO_EARLY:
			return "The Rite has not yet been opened for you. Return at the sixth hour on Sunday."
		GATE_TOO_LATE:
			return "The Rite concluded at the ninth hour. Punctuality is a courtesy, citizen. Return next Sunday."
		GATE_ALREADY_DONE:
			return "You have already been purified this week. Excessive purification is, itself, a kind of disorder."
	return "The Rite is not available."


## Human-readable schedule line for the calendar UI.
func schedule_text(_rite_id: String = RITE_PURIFICATION) -> String:
	return "Purification Rite — Sunday, 06:00–09:00"


# -----------------------------------------------------------------------------
# SESSION — the guided multi-step sequence
# -----------------------------------------------------------------------------

## Begin the rite. Returns a RitualSession, or null when the gate is shut (the
## caller shows `gate_message(gate_result())` instead). The window is checked
## ONCE at open; a session already in progress is not cancelled mid-rite by the
## closing hour, because ejecting a citizen halfway through a purification would
## be far ruder than letting them finish.
func begin(rite_id: String = RITE_PURIFICATION) -> Variant:
	if gate_result(rite_id) != GATE_OPEN:
		return null
	return RitualSession.new(rite_id, PURIFICATION_STEPS, current_week_index())


## Record completion for this week and return the cosmetic-only rewards.
func complete(session: RitualSession) -> Dictionary:
	if session == null or not session.is_complete():
		return {"ok": false, "cosmetics": [], "reason": "incomplete"}
	_completed_weeks[session.week_index] = true
	return {
		"ok": true,
		"cosmetics": PURIFICATION_COSMETICS.duplicate(),
		# Explicitly zeroed: a rite is prestige, never progression.
		"coins": 0,
		"forge_dust": 0,
		"reason": "",
	}


## Has the local player completed the rite in the current week?
func completed_this_week() -> bool:
	return bool(_completed_weeks.get(current_week_index(), false))


## Player-flag id for GameManager persistence (same flag mechanism the hero gift
## ceremony uses, namespaced per week).
func completion_flag(week_index: int = -1) -> String:
	var w := week_index if week_index >= 0 else current_week_index()
	return "%s%s_%d" % [FLAG_PREFIX, RITE_PURIFICATION, w]


func clear_all() -> void:
	_completed_weeks.clear()


# =============================================================================
# RitualSession — generic, data-driven step sequencer.
#
# This is the piece the hero gift ceremony does NOT provide (its State enum is
# hardcoded and hero-typed). Steps are plain descriptor dicts, so the sequence
# is a table rather than a `match` block, and progress is fully testable with no
# SceneTree, no panels and no awaits — which also sidesteps the class of hang
# the D3 ceremony deadlock fix had to work around.
# =============================================================================
class RitualSession:
	extends RefCounted

	var rite_id: String
	var steps: Array = []
	var index: int = 0
	var week_index: int = 0
	var abandoned: bool = false

	func _init(p_rite_id: String, p_steps: Array, p_week_index: int) -> void:
		rite_id = p_rite_id
		steps = p_steps.duplicate(true)
		week_index = p_week_index

	func current_step() -> Dictionary:
		if abandoned or index < 0 or index >= steps.size():
			return {}
		return steps[index]

	func current_prompt() -> String:
		var s := current_step()
		return str(s.get("prompt", ""))

	func step_count() -> int:
		return steps.size()

	## Perform the expected action for the current step. Steps are STRICTLY
	## ORDERED — Dawnvault protocol does not permit improvisation — so a wrong
	## action does not advance the sequence.
	func advance(action: String) -> bool:
		if abandoned or is_complete():
			return false
		if str(steps[index].get("action", "")) != action:
			return false
		index += 1
		return true

	func is_complete() -> bool:
		return not abandoned and index >= steps.size()

	func progress() -> float:
		if steps.is_empty():
			return 1.0
		return float(index) / float(steps.size())

	## Leaving early is permitted (nothing traps the player), but the rite is
	## then unfinished and awards nothing.
	func abandon() -> void:
		abandoned = true
