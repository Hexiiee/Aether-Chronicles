extends Node
class_name DefenseScheduleManager

const MapSystem := preload("res://scripts/systems/map_system.gd")
const GuildManager := preload("res://scripts/systems/guild_manager.gd")
const DefenseScheduleNotification := preload("res://scenes/ui/defense_schedule_notification.tscn")

# =============================================================================
# GUILD DEFENSE WEEKEND SCHEDULING — orchestration (Section 21 follow-up)
#
# In-fiction "Friday noon" prompt (the Aether Beacon flares, asking when you'll
# stand your ground this weekend). Drives:
#   - SOLO players: pick a preferred slot (preference only, no resolution).
#   - GUILD members: a VOTE — each member picks a slot; the guild's final time is
#     the PLURALITY (see GuildData.cast_defense_vote / tally_defense_time). Votes
#     travel through GuildData's existing async merge (no live session needed).
#
# Notifications (reminder as the chosen/voted time approaches + when defense
# starts) reuse the ElementDiscoveryNotification spawn pattern: instantiate the
# scene under current_scene. Time source is the same Time utility as the weekend
# gate; the trigger weekday/hour is INJECTABLE for deterministic tests.
#
# Fixed slot set keeps the scheduling UI trivial (v1 scope).
# =============================================================================

const SLOTS := ["sat_morning", "sat_evening", "sun_morning", "sun_evening"]
const SLOT_LABELS := {
	"sat_morning": "Saturday Morning", "sat_evening": "Saturday Evening",
	"sun_morning": "Sunday Morning", "sun_evening": "Sunday Evening",
}

# Friday noon game-time trigger (weekday 5 = Friday, hour 12).
const TRIGGER_WEEKDAY := 5
const TRIGGER_HOUR := 12

# Injectable clock. -1 = live system clock.
var override_weekday: int = -1
var override_hour: int = -1

# Set true once the Friday prompt has fired this week, so it shows once per week.
var _prompted_this_week: bool = false


func _now_weekday() -> int:
	if override_weekday >= 1 and override_weekday <= 7:
		return override_weekday
	# Live Godot weekday is 0=Sun..6=Sat; normalize into 1=Mon..7=Sun so the
	# real clock agrees with an injected override (Friday == 5 in both spaces).
	var d := Time.get_datetime_dict_from_system()
	return 7 if int(d.get("weekday", 1)) <= 0 else int(d.get("weekday", 1))


func _now_hour() -> int:
	if override_hour >= 0 and override_hour <= 23:
		return override_hour
	var d := Time.get_datetime_dict_from_system()
	return int(d.get("hour", 0))


## True when the in-fiction "Friday noon" window is active.
func is_friday_noon() -> bool:
	return _now_weekday() == TRIGGER_WEEKDAY and _now_hour() == TRIGGER_HOUR


## Call from a world's _process (throttled by caller). Fires the beacon prompt
## once per Friday. Returns the slot list offered (so the caller can present the
## choice), or null if not the trigger window or already prompted.
func maybe_trigger_friday_prompt() -> Array:
	if not is_friday_noon():
		return []
	if _prompted_this_week:
		return []
	_prompted_this_week = true
	return SLOTS.duplicate()


## Show the in-fiction beacon prompt + choice. `on_choice(slot)` callback receives
## the chosen slot. Solo players store a preference; guild members cast a vote.
func show_schedule_prompt(on_choice: Callable) -> void:
	var in_guild := _is_in_guild()
	var title := "The Aether Beacon flares."
	var body := "When will you stand your ground this weekend, defender?"
	if in_guild:
		body = "The Aether Beacon flares across the Enclave — cast your vote for the guild's defense hour."
	_spawn_notification(title, body, SLOTS, func(slot):
		if slot != "":
			_commit_choice(slot)
		if on_choice.is_valid():
			on_choice.call(slot)
	)


func _commit_choice(slot: String) -> void:
	var gm = get_node_or_null("/root/GuildManager")
	if gm == null:
		return
	if gm.current != null and gm.has_method("cast_defense_vote"):
		# Guild member: cast a vote that merges async via GuildData.
		var pid: String = ""
		if gm.has_method("get_local_profile_id"):
			pid = gm.get_local_profile_id()
		if pid == "":
			pid = "local"
		gm.cast_defense_vote(pid, slot)
	elif gm.has_method("set_solo_defense_pref"):
		# Solo player: store preference locally for later reminders.
		gm.set_solo_defense_pref(slot)


func _is_in_guild() -> bool:
	var gm = get_node_or_null("/root/GuildManager")
	return gm != null and gm.current != null


## Reminder fired as the chosen/voted time approaches, and again at start.
func fire_reminder(reason: String, slot: String) -> void:
	var label: String = SLOT_LABELS.get(slot, slot)
	var body := "Guild Defense (%s) %s." % [label, reason]
	_spawn_notification("Defense Reminder", body, [], func(_s): pass)


# --- notification spawn (mirrors ElementDiscoveryNotification pattern) ---------

func _spawn_notification(title: String, body: String, slots: Array, on_choice: Callable) -> void:
	var notif = DefenseScheduleNotification.instantiate()
	if notif.has_method("show_schedule"):
		notif.show_schedule(title, body, slots, on_choice)
	var scene := get_tree().current_scene
	if scene != null:
		scene.add_child(notif)
	else:
		add_child(notif)
