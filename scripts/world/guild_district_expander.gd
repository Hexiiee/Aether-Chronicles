extends Interactable
class_name GuildDistrictExpander

# =============================================================================
# GUILD DISTRICT PLOT EXPANSION (Phase 2 — second slice)
#
# The District is a SHARED stage: plot A (own guild) and plot B (a seeded,
# read-only neighbour) sit side by side with a walkable aisle between them. An
# expanding plot must NEVER grow into the neighbour — the growth rule is
# grow-away-from-the-aisle: plot A expands only in +X (and both +-Z), its inner
# edge pinned at the aisle; plot B is fixed. guild_district.gd renders the
# geometry per tier (DISTRICT_TIERS there); this interactable only handles the
# ECONOMY side.
#
# Costs and persistence are SHARED with the Guild House plot (a guild owns ONE
# plot tier): same escalating GuildPlotExpander.PLOT_TIERS costs, same
# user://guild_plot_<gid>.save, so expanding in either world advances the same
# tier and both render it. Earnable in-game only (treasury + resources), no
# real money — consistent with the No Pay-To-Win manifesto.
# =============================================================================

signal plot_expanded(tier: int)

const GuildPlotExpander := preload("res://scripts/world/guild_plot_expander.gd")

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Expand the Guild Plot (District)"
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("Join a guild to expand its District plot.")
		return
	var gid: String = guild_mgr.current.guild_id
	var tier := GuildPlotExpander.load_tier(gid)
	if tier >= GuildPlotExpander.MAX_TIER:
		_show_hint("The plot is fully expanded — every tier is claimed.")
		return
	var spec: Dictionary = GuildPlotExpander.PLOT_TIERS[tier]
	if not _can_afford(guild_mgr, spec):
		_show_hint("Not enough to expand. Need %d treasury + %s — gather materials in the Resource Zone." % [int(spec["treasury"]), _res_cost_text(spec.get("resources", {}))])
		return
	# Afforded: spend treasury + resources atomically (checked above, spend below).
	guild_mgr.current.treasury -= int(spec["treasury"])
	for rkey in spec.get("resources", {}).keys():
		guild_mgr.current.spend_resource(rkey, int(spec["resources"][rkey]))
	guild_mgr._save_if_enabled()
	var new_tier := tier + 1
	GuildPlotExpander.save_tier(gid, new_tier)
	plot_expanded.emit(new_tier)
	_show_hint("District plot expanded to tier %d — it grew away from the neighbour." % new_tier)


func _can_afford(guild_mgr: Node, spec: Dictionary) -> bool:
	if guild_mgr.current.treasury < int(spec["treasury"]):
		return false
	for rkey in spec.get("resources", {}).keys():
		if guild_mgr.current.get_resource(rkey) < int(spec["resources"][rkey]):
			return false
	return true


func _res_cost_text(res: Dictionary) -> String:
	var parts := PackedStringArray()
	for rkey in res.keys():
		parts.append("%d %s" % [int(res[rkey]), rkey.capitalize()])
	return ", ".join(parts)


func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
