extends SceneTree

# SECTION 27.17 — DAWNVAULT RITUAL CALENDAR.
# Verifies the Purification Rite opens ONLY inside its real-world day+hour
# window (appointment-gated, not merely day-gated), that it reuses the Weekend
# Feral Siege calendar-gating pattern (same Time API, same 1=Mon..7=Sun
# convention, same injectable override), that the multi-step sequence is ordered
# and completable, and that rewards are cosmetic-only.

const RitualCalendar = preload("res://scripts/systems/ritual_calendar.gd")
const MapSystem = preload("res://scripts/systems/map_system.gd")
const DefenseScheduleManager = preload("res://scripts/systems/defense_schedule_manager.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT 27.17: DAWNVAULT RITUAL CALENDAR ===")
	print()
	_test_window_only_opens_in_real_time_window()
	_test_appointment_gating_not_just_day_gating()
	_test_reuses_siege_calendar_pattern()
	_test_off_window_explains_itself()
	_test_guided_sequence()
	_test_weekly_once_and_cosmetic_only()

static func _cal(weekday: int, hour: int) -> RitualCalendar:
	var c := RitualCalendar.new()
	c.override_weekday = weekday
	c.override_hour = hour
	c.override_week_index = 100
	return c

# --- 1. THE CORE ASSERTION: only open inside the real-time window ------------
static func _test_window_only_opens_in_real_time_window() -> void:
	print("T1 *** the rite opens ONLY within its real-world day/time window ***")
	# Exhaustive sweep: every weekday x every hour. Exactly the scheduled
	# Sunday 06:00-09:00 slots may be open.
	# Godot weekday space is 0=Sunday .. 6=Saturday (verified live on this build).
	var open_count := 0
	for wd in range(0, 7):
		for h in range(0, 24):
			var c := _cal(wd, h)
			var is_open: bool = c.gate_result() == RitualCalendar.GATE_OPEN
			var should_be_open: bool = (
				wd == RitualCalendar.PURIFICATION_WEEKDAY
				and h >= RitualCalendar.PURIFICATION_OPEN_HOUR
				and h < RitualCalendar.PURIFICATION_CLOSE_HOUR
			)
			_assert(is_open == should_be_open,
				"weekday=%d hour=%02d open=%s (expected %s)" % [wd, h, is_open, should_be_open])
			if is_open:
				open_count += 1
	_assert(open_count == RitualCalendar.PURIFICATION_CLOSE_HOUR - RitualCalendar.PURIFICATION_OPEN_HOUR,
		"exactly %d open hours across the whole week" % (RitualCalendar.PURIFICATION_CLOSE_HOUR - RitualCalendar.PURIFICATION_OPEN_HOUR))
	_assert(open_count == 3, "the Purification Rite is open for 3 hours a week")

# --- 2. Appointment-gated, NOT merely day-gated ------------------------------
static func _test_appointment_gating_not_just_day_gating() -> void:
	print("T2 correct DAY is not sufficient — the hour window is enforced")
	var wd := RitualCalendar.PURIFICATION_WEEKDAY
	# Right day, too early.
	_assert(_cal(wd, 0).gate_result() == RitualCalendar.GATE_TOO_EARLY, "midnight on the right day is too early")
	_assert(_cal(wd, 5).gate_result() == RitualCalendar.GATE_TOO_EARLY, "05:00 is too early")
	# Boundaries: open is inclusive, close is exclusive.
	_assert(_cal(wd, 6).gate_result() == RitualCalendar.GATE_OPEN, "06:00 exactly is OPEN (inclusive)")
	_assert(_cal(wd, 8).gate_result() == RitualCalendar.GATE_OPEN, "08:00 (last full hour) is open")
	_assert(_cal(wd, 9).gate_result() == RitualCalendar.GATE_TOO_LATE, "09:00 exactly is CLOSED (exclusive)")
	_assert(_cal(wd, 23).gate_result() == RitualCalendar.GATE_TOO_LATE, "23:00 is too late")
	# Wrong day, even at the right hour.
	for other in range(1, 7):
		_assert(_cal(other, 7).gate_result() == RitualCalendar.GATE_WRONG_DAY,
			"weekday %d at 07:00 is the wrong day" % other)
	# is_window_open agrees with the verdict.
	_assert(_cal(wd, 7).is_window_open() == true, "is_window_open true inside the slot")
	_assert(_cal(wd, 10).is_window_open() == false, "is_window_open false outside the slot")
	_assert(_cal(1, 7).is_window_open() == false, "is_window_open false on the wrong day")
	# begin() is refused outside the window — the gate actually gates.
	_assert(_cal(wd, 3).begin() == null, "cannot begin the rite too early")
	_assert(_cal(wd, 12).begin() == null, "cannot begin the rite too late")
	_assert(_cal(2, 7).begin() == null, "cannot begin the rite on the wrong day")
	_assert(_cal(wd, 7).begin() != null, "CAN begin the rite inside the window")

# --- 3. Reuses the Weekend Feral Siege gating pattern ------------------------
static func _test_reuses_siege_calendar_pattern() -> void:
	print("T3 reuses the proven real-calendar gating pattern (Siege/§26)")
	# The engine's real weekday space is 0=Sunday..6=Saturday (Time.WEEKDAY_SUNDAY
	# == 0), verified live. The rite is scheduled with those true values.
	_assert(Time.WEEKDAY_SUNDAY == 0, "engine: Sunday is 0")
	_assert(Time.WEEKDAY_SATURDAY == 6, "engine: Saturday is 6")
	_assert(RitualCalendar.PURIFICATION_WEEKDAY == Time.WEEKDAY_SUNDAY, "rite scheduled on real Sunday")
	# It converts at the boundary to the 1=Mon..7=Sun space MapSystem's signature
	# documents, so it interoperates with the shared predicate correctly.
	_assert(RitualCalendar._godot_weekday_to_iso(0) == 7, "Sunday 0 -> ISO 7")
	_assert(RitualCalendar._godot_weekday_to_iso(6) == 6, "Saturday 6 -> ISO 6")
	_assert(RitualCalendar._godot_weekday_to_iso(1) == 1, "Monday 1 -> ISO 1")
	_assert(MapSystem._is_weekend(RitualCalendar._godot_weekday_to_iso(RitualCalendar.PURIFICATION_WEEKDAY)),
		"the rite's day is a weekend day once converted to the shared predicate's space")
	_assert(MapSystem._is_weekend(6) == true, "MapSystem: 6 = Saturday is weekend")
	# Same injectable-override idiom as DefenseScheduleManager (-1 = live clock).
	var dsm := DefenseScheduleManager.new()
	_assert(dsm.override_weekday == -1, "DefenseScheduleManager defaults to the live clock")
	_assert(dsm.override_hour == -1, "DefenseScheduleManager hour defaults to live")
	var c := RitualCalendar.new()
	_assert(c.override_weekday == -1, "RitualCalendar uses the same -1 live-clock default")
	_assert(c.override_hour == -1, "RitualCalendar hour uses the same -1 default")
	dsm.free()
	# With no override, the live clock is read and yields a sane in-range value.
	var live_wd := c._now_weekday()
	var live_h := c._now_hour()
	_assert(live_wd >= 0 and live_wd <= 6, "live weekday in 0..6 (Time.get_datetime_dict_from_system)")
	_assert(live_h >= 0 and live_h <= 23, "live hour in 0..23")
	# Overrides take effect; out-of-range overrides fall back to the live clock.
	c.override_weekday = 4
	_assert(c._now_weekday() == 4, "in-range override applied")
	c.override_weekday = 99
	_assert(c._now_weekday() == live_wd, "out-of-range override ignored, falls back to live clock")
	# Weekly bucketing uses the shared unix/604800 week index idiom.
	var c2 := RitualCalendar.new()
	_assert(c2.current_week_index() == int(Time.get_unix_time_from_system()) / 604800,
		"week index uses the shared unix/604800 idiom")

# --- 4. Off-window never silently no-ops -------------------------------------
static func _test_off_window_explains_itself() -> void:
	print("T4 an off-window gate explains itself (never a silent no-op)")
	var wd := RitualCalendar.PURIFICATION_WEEKDAY
	var c := _cal(wd, 7)
	for verdict in [RitualCalendar.GATE_WRONG_DAY, RitualCalendar.GATE_TOO_EARLY,
			RitualCalendar.GATE_TOO_LATE, RitualCalendar.GATE_ALREADY_DONE, RitualCalendar.GATE_OPEN]:
		var msg := c.gate_message(verdict)
		_assert(msg != "", "verdict '%s' has a non-empty message" % verdict)
		_assert(msg.length() > 20, "verdict '%s' message is explanatory, not a stub" % verdict)
	# The off-window messages tell the player WHEN to come back.
	var early := c.gate_message(RitualCalendar.GATE_TOO_EARLY).to_lower()
	_assert(early.find("sunday") >= 0, "too-early message names the day to return")
	var late := c.gate_message(RitualCalendar.GATE_TOO_LATE).to_lower()
	_assert(late.find("sunday") >= 0, "too-late message names the day to return")
	var wrong := c.gate_message(RitualCalendar.GATE_WRONG_DAY).to_lower()
	_assert(wrong.find("sunday") >= 0, "wrong-day message names the day")
	# The schedule is discoverable at any time, from outside the window.
	var sched := _cal(3, 15).schedule_text()
	_assert(sched.find("Sunday") >= 0, "schedule text names the day")
	_assert(sched.find("06:00") >= 0, "schedule text names the opening hour")

# --- 5. The guided multi-step sequence ---------------------------------------
static func _test_guided_sequence() -> void:
	print("T5 the rite is a short, ordered, multi-step guided sequence")
	var c := _cal(RitualCalendar.PURIFICATION_WEEKDAY, 7)
	var s = c.begin()
	_assert(s != null, "session opened inside the window")
	_assert(s.step_count() == RitualCalendar.PURIFICATION_STEPS.size(), "session has all the steps")
	_assert(s.step_count() >= 3 and s.step_count() <= 8, "sequence is SHORT (3-8 steps)")
	_assert(s.index == 0, "starts at the first step")
	_assert(s.current_prompt() != "", "first step has a guiding prompt")
	_assert(not s.is_complete(), "not complete at the start")
	_assert(abs(s.progress() - 0.0) < 0.0001, "progress starts at 0")
	# Steps are STRICTLY ORDERED — a wrong action does not advance.
	_assert(s.advance("bow") == false, "out-of-order action rejected")
	_assert(s.index == 0, "rejected action did not advance the sequence")
	_assert(s.advance("nonsense") == false, "unknown action rejected")
	_assert(s.index == 0, "unknown action did not advance either")
	# Walk it correctly.
	for i in range(RitualCalendar.PURIFICATION_STEPS.size()):
		var expected: String = str(RitualCalendar.PURIFICATION_STEPS[i]["action"])
		_assert(s.current_step()["id"] == RitualCalendar.PURIFICATION_STEPS[i]["id"],
			"at step %d ('%s')" % [i, RitualCalendar.PURIFICATION_STEPS[i]["id"]])
		_assert(s.advance(expected) == true, "step %d advances on the correct action" % i)
	_assert(s.is_complete(), "sequence complete after all steps")
	_assert(abs(s.progress() - 1.0) < 0.0001, "progress is 1.0")
	_assert(s.advance("posture") == false, "cannot advance past the end")
	_assert(s.current_step().is_empty(), "no current step once complete")
	# Abandoning is allowed and forfeits completion (nothing traps the player).
	var c2 := _cal(RitualCalendar.PURIFICATION_WEEKDAY, 7)
	var s2 = c2.begin()
	s2.advance("posture")
	s2.abandon()
	_assert(s2.abandoned == true, "session can be abandoned")
	_assert(not s2.is_complete(), "abandoned session is not complete")
	_assert(s2.advance("cleanse") == false, "abandoned session cannot advance")
	_assert(c2.complete(s2)["ok"] == false, "abandoned session earns nothing")
	_assert(c2.complete(null)["ok"] == false, "null session handled gracefully")

# --- 6. Once weekly, cosmetic-only -------------------------------------------
static func _test_weekly_once_and_cosmetic_only() -> void:
	print("T6 the rite is weekly-once and rewards cosmetics only")
	var c := _cal(RitualCalendar.PURIFICATION_WEEKDAY, 7)
	var s = c.begin()
	for step in RitualCalendar.PURIFICATION_STEPS:
		s.advance(str(step["action"]))
	var reward := c.complete(s)
	_assert(reward["ok"] == true, "completed rite pays out")
	# Cosmetic-only.
	var cosmetics: Array = reward["cosmetics"]
	_assert(cosmetics.size() > 0, "awards at least one cosmetic")
	for cid in cosmetics:
		_assert(str(cid) != "", "cosmetic id is non-empty")
	_assert(int(reward["coins"]) == 0, "awards ZERO coins")
	_assert(int(reward["forge_dust"]) == 0, "awards ZERO forge dust")
	_assert(not reward.has("materials"), "no material rewards")
	_assert(not reward.has("shards"), "no shard rewards")
	_assert(not reward.has("stats"), "no stat rewards")
	_assert(not reward.has("exp"), "no experience rewards")
	# Weekly-once: the window is still open, but the rite is done for this week.
	_assert(c.completed_this_week() == true, "marked complete for this week")
	_assert(c.gate_result() == RitualCalendar.GATE_ALREADY_DONE, "gate reports already completed")
	_assert(c.begin() == null, "cannot repeat the rite in the same week")
	# Next week it reopens.
	c.override_week_index = 101
	_assert(c.completed_this_week() == false, "new week resets completion")
	_assert(c.gate_result() == RitualCalendar.GATE_OPEN, "rite reopens next week")
	_assert(c.begin() != null, "can perform the rite again next week")
	# Completion flags are namespaced per week (GameManager player-flag pattern).
	var f100 := c.completion_flag(100)
	var f101 := c.completion_flag(101)
	_assert(f100 != f101, "weekly completion flags are distinct")
	_assert(f100.begins_with(RitualCalendar.FLAG_PREFIX), "flag uses the Dawnvault namespace")
