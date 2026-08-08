extends Interactable
class_name GuildBuildTrigger

# =============================================================================
# GUILD BUILD TRIGGER (Section 21 — Guild slice, freeform builder)
#
# A placed Interactable in the Guild House World. Walking up and pressing E opens
# the free-form build mode (GuildBuilder) so the player can place buildings on
# open ground. Reuses the reusable Interactable pattern — no new branch in
# guild_house.gd's interaction code. Active only when the player is in a guild.
# =============================================================================

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Open Build Mode"
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to build here.")
		return
	var world = get_parent()
	while world != null and not world.has_method("_launch_guild_build"):
		world = world.get_parent()
	if world != null and world.has_method("_launch_guild_build"):
		world._launch_guild_build()
	else:
		_show_hint("Build Mode is not available here.")


func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
