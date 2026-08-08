extends Interactable
class_name GuildPortal

# =============================================================================
# GUILD PORTAL (Section 21 — Guild slice, v1)
#
# A placed Interactable in the Stonewarren hub. Loads the Guild House World
# scene ONLY when the player is in a guild (GuildManager.current != null).
# If the player has no guild, it shows a hint instead of warping. Reuses the
# reusable Interactable pattern — no new branch in the hub's interaction code.
# =============================================================================

const GUILD_HOUSE_SCENE := "res://scenes/world/guild_house.tscn"

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Enter the Guild House"
	# Only active when actually in a guild.
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)

func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GameManager")
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to unlock the Guild House.")
		return
	if ResourceLoader.exists(GUILD_HOUSE_SCENE):
		# Persist game state before leaving the hub.
		if gm != null and gm.wallet != null:
			gm.wallet.save_progress()
		get_tree().change_scene_to_file(GUILD_HOUSE_SCENE)
	else:
		_show_hint("Guild House is not built yet.")

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
