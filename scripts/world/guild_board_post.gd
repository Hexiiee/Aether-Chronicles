extends Interactable
class_name GuildBoardPost

# =============================================================================
# GUILD MESSAGE BOARD — WORLD OBJECT (Feature 3, placement pass)
#
# A placed Interactable in the Guild House (or any guild-owned world). Walk up,
# press E, the guild board panel opens. Active only when the player is in a
# guild (condition Callable, same as GuildPortal). The board is scoped to
# members by GuildBoardManager.get_posts(guild_id, is_member) — this object
# only supplies the membership fact it already knows from GuildManager.
#
# Reuses the reusable Interactable pattern — no new branch in guild_house.gd's
# interaction code.
# =============================================================================

const GuildBoardManager = preload("res://scripts/systems/guild_board_manager.gd")
const BoardScene := preload("res://scenes/ui/guild_board_panel.tscn")

var manager: RefCounted = null
var _ui: Control = null


func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Read the Guild Board"
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	_open_ui()


func _open_ui() -> void:
	var gm = get_node_or_null("/root/GuildManager")
	if gm == null or gm.current == null:
		_show_hint("You are not in a guild yet. Found or join one to read the board.")
		return
	if manager == null:
		manager = GuildBoardManager.new()
	if not ResourceLoader.exists(BoardScene.resource_path):
		_show_hint("The board flickers — its panel is not wired up yet.")
		return
	var packed: PackedScene = load(BoardScene.resource_path)
	if packed == null:
		_show_hint("The board flickers — its panel is not wired up yet.")
		return
	_ui = packed.instantiate()
	var host := _find_hud()
	if host != null:
		host.add_child(_ui)
	else:
		get_tree().root.add_child(_ui)
	if _ui.has_method("open"):
		_ui.open(manager, gm.current.guild_id, _local_player_id(), true)


func _local_player_id() -> String:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_local_profile_id"):
		return str(gm.get_local_profile_id())
	var nm = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.local_profile != null and nm.local_profile.id != "":
		return str(nm.local_profile.id)
	return "local_player"


func _find_hud() -> Node:
	var n := get_parent()
	while n != null:
		var hud := n.get_node_or_null("HUD")
		if hud != null:
			return hud
		n = n.get_parent()
	return null


func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
