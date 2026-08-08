extends Interactable
class_name GuildDefenseTrigger

# =============================================================================
# GUILD DEFENSE TRIGGER (Section 21 — Guild slice follow-up)
#
# A placed Interactable in the Guild House World. When the player walks up to the
# guild's defendable structure and presses E, it launches the Guild Defense event
# (GuildDefense, which subclasses the real-time wave engine in SupplyCrateDefense).
#
# Reuses the reusable Interactable pattern — no new branch in guild_house.gd's
# interaction code. Active only when the player is in a guild (same gate as the
# portal). The actual launch/camera/HUD wiring lives in guild_house.gd so the
# defense system is created as a child of the live world (autoloads reachable).
# =============================================================================

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Defend the Guild Structure"
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to defend the structure.")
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
