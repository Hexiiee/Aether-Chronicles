extends Interactable
class_name GuildResourceZonePortal

# =============================================================================
# GUILD RESOURCE ZONE PORTAL (Phase 2 — Resource Zone)
#
# A placed Interactable in the Guild House World. Loads the Guild Resource Zone
# scene (a separate explorable map for gathering building materials — Stone by
# chopping rock nodes, Ore by delving with the dig gauge). Active only when the
# player is in a guild; the zone's resource stockpile is per-guild (GuildData),
# so the same scene serves every guild as its own instanced gathering ground.
# Mirrors the GuildDistrictPortal pattern (reusable Interactable, no new branch
# in the house's interaction code).
# =============================================================================

const RESOURCE_ZONE_SCENE := "res://scenes/world/guild_resource_zone.tscn"

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Enter the Resource Zone"
	# Only active when actually in a guild.
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)

func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GameManager")
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("You are not in a guild yet. Found or join one to gather here.")
		return
	if ResourceLoader.exists(RESOURCE_ZONE_SCENE):
		# Persist game state before leaving the house.
		if gm != null and gm.wallet != null:
			gm.wallet.save_progress()
		get_tree().change_scene_to_file(RESOURCE_ZONE_SCENE)
	else:
		_show_hint("The Resource Zone is not built yet.")

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
