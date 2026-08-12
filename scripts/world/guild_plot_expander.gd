extends Interactable
class_name GuildPlotExpander

# =============================================================================
# GUILD HOUSE PLOT EXPANSION (Phase 2 — first slice: 2 tiers, escalating cost)
#
# A placed Interactable in the Guild House World. Each tier enlarges the plot's
# ground + buildable bounds (see PLOT_TIERS) so the guild can grow over time.
# Costs come ONLY from in-game earnings — the pooled guild treasury and the
# shared resource stockpile (Stone/Ore from the Guild Resource Zone) — never
# real money, consistent with the main menu's "No Pay-To-Win" manifesto.
#
# Tier costs escalate: each successive expansion is strictly more expensive
# than the last. The District's shared neighbor-plot conflict is deliberately
# NOT addressed here (Guild House plot is single-guild, no neighbors) — flagged
# for a later phase.
#
# Persistence: user://guild_plot_<guild_id>.save -> {tier: int} (store_var
# convention, same as GuildBuilder). Static helpers so the hosting world and
# tests read/write the same file.
# =============================================================================

signal plot_expanded(tier: int)

## Escalating tier table: index = tier AFTER expansion (1, 2, ...). Each entry
## is the ground half-extents (meters) the plot grows to, the GuildBuilder's
## buildable half-extents (a 2 m margin inside the ground), and the cost to
## reach THIS tier from the previous one. Tier 0 is the shipped 80x60 m plot.
const PLOT_TIERS := [
	# tier 1 (from 80x60): +20m x, +16m z. Cost: 150 treasury + 4 Stone.
	{"ground_half_x": 50.0, "ground_half_z": 38.0, "build_half_x": 48.0, "build_half_z": 36.0, "treasury": 150, "resources": {"stone": 4}},
	# tier 2 (from tier 1): +20m x, +16m z again. Cost escalates: 350 treasury
	# + 10 Stone + 4 Ore — strictly more than tier 1.
	{"ground_half_x": 60.0, "ground_half_z": 46.0, "build_half_x": 58.0, "build_half_z": 44.0, "treasury": 350, "resources": {"stone": 10, "ore": 4}},
]

## Max expansion tier (= number of PLOT_TIERS entries). Static (not const) so it
## can derive from the table's size at runtime.
static var MAX_TIER: int = PLOT_TIERS.size()

## The shipped (tier-0) ground half-extents — the builder defaults already
## match (DEFAULT_GROUND_HALF_X/Z are 38/28 inside an 80x60 ground).
const TIER0_GROUND := {"ground_half_x": 40.0, "ground_half_z": 30.0, "build_half_x": 38.0, "build_half_z": 28.0}

const SAVE_TEMPLATE := "user://guild_plot_%s.save"


# --- persistence (static so the hosting world + tests share one source) ------

static func load_tier(guild_id: String) -> int:
	var path := SAVE_TEMPLATE % guild_id
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var d = f.get_var()
	f.close()
	if d is Dictionary:
		return clampi(int(d.get("tier", 0)), 0, MAX_TIER)
	return 0


static func save_tier(guild_id: String, tier: int) -> void:
	var f := FileAccess.open(SAVE_TEMPLATE % guild_id, FileAccess.WRITE)
	if f:
		f.store_var({"tier": clampi(tier, 0, MAX_TIER)})
		f.close()


## The tier entry for a given tier (0 = shipped plot, 1..MAX_TIER = expansions).
static func tier_spec(tier: int) -> Dictionary:
	if tier <= 0:
		return TIER0_GROUND
	return PLOT_TIERS[clampi(tier, 1, MAX_TIER) - 1]


func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Expand the Guild Plot"
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("Join a guild to expand its plot.")
		return
	var gid: String = guild_mgr.current.guild_id
	var tier := load_tier(gid)
	if tier >= MAX_TIER:
		_show_hint("The plot is fully expanded — every tier is claimed.")
		return
	var spec: Dictionary = PLOT_TIERS[tier]
	if not _can_afford(guild_mgr, spec):
		_show_hint("Not enough to expand. Need %d treasury + %s — gather Stone/Ore in the Resource Zone." % [int(spec["treasury"]), _res_cost_text(spec.get("resources", {}))])
		return
	# Afforded: spend treasury + resources atomically (checked above, spend below).
	guild_mgr.current.treasury -= int(spec["treasury"])
	for rkey in spec.get("resources", {}).keys():
		guild_mgr.current.spend_resource(rkey, int(spec["resources"][rkey]))
	guild_mgr._save_if_enabled()
	var new_tier := tier + 1
	save_tier(gid, new_tier)
	plot_expanded.emit(new_tier)
	_show_hint("Plot expanded to tier %d! The ground has grown — build further out." % new_tier)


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
