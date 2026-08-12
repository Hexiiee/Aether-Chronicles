extends Interactable
class_name GuildZoneReturnPortal

# =============================================================================
# GUILD RESOURCE ZONE RETURN PORTAL (Phase 2)
#
# In-world way out of the Resource Zone back to the Guild House World (the
# HUD back button does the same). Mirrors the reusable Interactable pattern.
# =============================================================================

const GUILD_HOUSE_SCENE := "res://scenes/world/guild_house.tscn"

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Return to the Guild House"

func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		gm.wallet.save_progress()
	if ResourceLoader.exists(GUILD_HOUSE_SCENE):
		get_tree().change_scene_to_file(GUILD_HOUSE_SCENE)
