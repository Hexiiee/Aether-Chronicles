extends Interactable
class_name LocationMessagePoster

# =============================================================================
# LOCATION MESSAGE POSTER (Feature 2 / 2a, world object)
#
# A placed Interactable. Walk up, press E, the preset-phrase poster opens. It is
# the in-world surface for LocationMessageManager — there is NO free-text field
# anywhere in the resulting UI, so no moderation infra is needed.
#
# For WHISPERS (2a, Mirrorfen "secret-keeping, gossip chains") this object is
# the CALLER that resolves the allowed audience from GuildManager and
# BondManager. LocationMessageManager.dl_whisper() takes the resolved id list;
# the resolution logic deliberately lives here, not inside the message system.
# =============================================================================

const LocationMessageManager = preload("res://scripts/systems/location_message_manager.gd")
const PosterScene := preload("res://scenes/ui/location_message_poster.tscn")

@export var poster_label: String = "Message Post"

var manager: RefCounted = null
var _ui: Control = null


func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Leave a Message"
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	_open_ui()


func _open_ui() -> void:
	if manager == null:
		manager = LocationMessageManager.new()
	if not ResourceLoader.exists(PosterScene.resource_path):
		_show_hint("The message post flickers — its panel is not wired up yet.")
		return
	var packed: PackedScene = load(PosterScene.resource_path)
	if packed == null:
		_show_hint("The message post flickers — its panel is not wired up yet.")
		return
	_ui = packed.instantiate()
	_ui.manager = manager
	_ui.region_id = _current_region()
	_ui.author_id = _local_player_id()
	# Wire the whisper-audience resolver to read GuildManager + BondManager HERE
	# (the caller resolves; the message system stays dependency-free).
	_ui.whisper_audience_resolver = _resolve_whisper_audience
	var host := _find_hud()
	if host != null:
		host.add_child(_ui)
	else:
		get_tree().root.add_child(_ui)
	if _ui.has_method("open"):
		_ui.open(manager, _ui.region_id, _ui.author_id)


# -----------------------------------------------------------------------------
# CALLER-SIDE audience resolution (the deliberate placement: not in the message
# system). Combines the player's guild member ids with their active bond-partner
# id. Either half may be empty. Returns an Array[String] of allowed viewer ids.
#
# This is a PURE helper so it is unit-testable without a live tree: the live
# poster calls it with the autoloads it finds under /root. The resolution logic
# deliberately lives HERE (the caller), never inside LocationMessageManager.
# -----------------------------------------------------------------------------
static func resolve_whisper_audience(guild_manager: Variant, bond_manager: Variant, self_id: String) -> Array:
	var out: Array = []
	if guild_manager != null and guild_manager.get("current") != null:
		for mid in guild_manager.current.members.keys():
			var ms: String = str(mid)
			if ms != self_id and not out.has(ms):
				out.append(ms)
	if bond_manager != null and bond_manager.has_method("get_current_bond_dict"):
		var bonds: Dictionary = bond_manager.get_current_bond_dict()
		for bid in bonds.keys():
			var bdict: Dictionary = bonds[bid]
			for m in bdict.get("members", []):
				var ms: String = str(m)
				if ms != self_id and not out.has(ms):
					out.append(ms)
	return out


func _resolve_whisper_audience() -> Array:
	var gm = get_node_or_null("/root/GuildManager")
	var bm = get_node_or_null("/root/BondManager")
	return resolve_whisper_audience(gm, bm, _local_player_id())


func _local_player_id() -> String:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_local_profile_id"):
		return str(gm.get_local_profile_id())
	var nm = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.local_profile != null and nm.local_profile.id != "":
		return str(nm.local_profile.id)
	return "local_player"


func _current_region() -> String:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_current_region_id"):
		return str(gm.get_current_region_id())
	return "hollow_wilds"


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
