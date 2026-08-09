extends Interactable
class_name GuildDefenseTrigger

const MapSystem := preload("res://scripts/systems/map_system.gd")

# =============================================================================
# GUILD DEFENSE TRIGGER (Section 21 — Guild slice follow-up)
#
# A placed Interactable in the Guild House World. When the player walks up to the
# guild's defendable structure and presses E, it launches the Guild Defense event
# (GuildDefense, which subclasses the real-time wave engine in SupplyCrateDefense).
#
# WEEKEND GATING (deferred from the original slice): the defense is a weekly guild
# event, available ANY TIME on Saturday/Sunday, gated OFF the rest of the week.
# Per scope, we do NOT enforce a strict 1-hour sub-day window (the 8-wave budget
# already models the "window"); only the Sat/Sun day gate is enforced. Weekend
# detection reuses MapSystem._is_weekend(). The override uses the human 1..7
# space (1=Mon..7=Sun); the live clock (Godot 0=Sun..6=Sat) is normalized into
# that same 1..7 space below, so both paths agree and Sundays count as weekend.
#
# The weekday source is INJECTABLE (override_weekday) so tests are deterministic
# instead of reading the real clock (mirrors MapSystem.build_pois(now_unix, weekday)).
#
# Reuses the reusable Interactable pattern — no new branch in guild_house.gd's
# interaction code. Active only when the player is in a guild AND it is the
# weekend; off-window it shows a clear "opens on the weekend" message rather than
# silently doing nothing. The launch/camera/HUD wiring lives in guild_house.gd.
# =============================================================================

# Set to 1..7 to force a weekday in tests (1=Mon..7=Sun); -1 = live clock.
var override_weekday: int = -1

# Live Godot weekday is 0=Sun..6=Sat; normalize into the human 1=Mon..7=Sun
# space so an injected override and the real clock evaluate identically and
# Sunday (live 0 -> 7) is correctly recognized as weekend.
static func _to_human_weekday(godot_weekday: int) -> int:
	return 7 if godot_weekday <= 0 else godot_weekday

func _current_weekday() -> int:
	if override_weekday >= 1 and override_weekday <= 7:
		return override_weekday
	var d := Time.get_datetime_dict_from_system()
	return _to_human_weekday(int(d.get("weekday", 1)))


func _is_weekend_now() -> bool:
	return MapSystem._is_weekend(_current_weekday())


func _ready() -> void:
	add_to_group("interactable")
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		var in_guild: bool = gm != null and gm.current != null
		# Visible only when in a guild. Off-weekend still shows the prompt (so the
		# gate is discoverable) but E explains the window instead of launching.
		return in_guild
	interacted.connect(_on_interacted)
	_refresh_prompt()


func _refresh_prompt() -> void:
	var gm = get_node_or_null("/root/GuildManager")
	var in_guild: bool = gm != null and gm.current != null
	if not in_guild:
		prompt_text = "[E] Defend the Guild Structure"
		return
	if _is_weekend_now():
		prompt_text = "[E] Defend the Guild Structure (Weekend Event)"
	else:
		prompt_text = "Guild Defense opens on the weekend (Sat/Sun)"


func _on_interacted(_interactable: Interactable) -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to defend the structure.")
		return
	if not _is_weekend_now():
		_show_hint("Guild Defense is a weekend event — it opens Saturday and Sunday. Check back then!")
		return
	# Hand off to the host world, which owns the camera/HUD and creates the system.
	var world = get_parent()
	while world != null and not world.has_method("_launch_guild_defense"):
		world = world.get_parent()
	if world != null and world.has_method("_launch_guild_defense"):
		world._launch_guild_defense()
	else:
		_show_hint("Guild Defense is not available here.")


func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
