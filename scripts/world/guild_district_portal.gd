extends Interactable
class_name GuildDistrictPortal

# =============================================================================
# GUILD DISTRICT PORTAL (Section 9 — Cross-Guild Visibility, first playable slice)
#
# A placed Interactable in the Guild House. Loads the Guild District World scene
# ONLY when the player is in a guild (GuildManager.current != null) — the
# District's read-only neighbour plot is meaningless without an own guild to
# contrast it against. Mirrors the existing GuildPortal pattern (guild_portal.gd):
# reusable Interactable, no new branch in the house's interaction code.
# =============================================================================

const GUILD_DISTRICT_WORLD := "res://scenes/world/guild_district_world.tscn"

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Visit the Guild District"
	# Only active when actually in a guild.
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)

func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GameManager")
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to unlock the Guild District.")
		return
	if ResourceLoader.exists(GUILD_DISTRICT_WORLD):
		# Persist game state before leaving the house.
		if gm != null and gm.wallet != null:
			gm.wallet.save_progress()
		get_tree().change_scene_to_file(GUILD_DISTRICT_WORLD)
	else:
		_show_hint("Guild District is not built yet.")

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
