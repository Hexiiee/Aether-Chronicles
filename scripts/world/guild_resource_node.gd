extends Interactable
class_name GuildResourceNode

# =============================================================================
# GUILD RESOURCE NODE (Section 21 — Guild slice, v1)
#
# A choppable/pickable node scattered in the Guild House world. Reuses the
# reusable Interactable pattern (same flow as the Supply Crate). On interact it
# grants guild resources (added to GuildManager.current.treasury, which
# persists) and then depletes: it is disabled and visibly dimmed so it can't be
# farmed infinitely without a respawn (respawn is out of scope for the slice).
# =============================================================================

## How much this node yields per harvest.
@export var yield_amount: int = 50
@export var resource_label: String = "Timber"
## Optional shared-pool resource key ("stone", "timber", "ore", ...). When set,
## the harvest adds to the guild's RESOURCE STOCKPILE (GuildData.resources) —
## the Phase 2 Resource Zone economy. When empty, the legacy behavior holds:
## the harvest adds straight to the guild treasury (currency pool).
@export var resource_key: String = ""

func _ready() -> void:
	add_to_group("interactable")
	var target: String = resource_key if resource_key != "" else "Guild Resources"
	prompt_text = "[E] Harvest %s (+%d %s)" % [resource_label, yield_amount, target]
	interacted.connect(_on_interacted)

func _on_interacted(_interactable: Interactable) -> void:
	if not enabled:
		return
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		_show_hint("Join a guild to bank resources here.")
		return
	if resource_key != "":
		# Phase 2: add to the shared resource stockpile (persists + broadcasts via
		# GuildManager, exactly like the treasury path below).
		guild_mgr.add_resource(resource_key, yield_amount)
		_show_hint("Harvested %s — +%d %s (stockpile now %d)." % [resource_label, yield_amount, resource_key.capitalize(), guild_mgr.get_resource(resource_key)])
	else:
		# Legacy: straight to the treasury currency pool.
		guild_mgr.current.treasury += yield_amount
		guild_mgr._save_if_enabled()
		_show_hint("Harvested %s — +%d Guild Resources (treasury now %d)." % [resource_label, yield_amount, guild_mgr.current.treasury])
	# Deplete: disable + dim so it reads as harvested. Respawn is a later slice.
	enabled = false
	prompt_text = "%s (harvested)" % resource_label
	if has_node("MeshInstance3D"):
		var mesh := get_node("MeshInstance3D") as MeshInstance3D
		if mesh != null and mesh.material_override is StandardMaterial3D:
			(mesh.material_override as StandardMaterial3D).albedo_color = Color(0.25, 0.25, 0.25)

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
