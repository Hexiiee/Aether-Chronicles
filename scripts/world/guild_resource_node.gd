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
## Real minutes until a harvested node respawns. 0 disables respawn (the old
## permanent-deplete behavior). Respawn is per-guild and persists across
## sessions via user://guild_node_respawn_<guild_id>.save, so a node harvested
## last session stays depleted until the cooldown passes — no same-session
## infinite farming, but the zone stays farmable long-term.
@export var respawn_minutes: float = 5.0

## The node's own material instance (duplicated from the shared scene material
## so dim/restore is per-node, not per-scene), and its original albedo.
var _mat: StandardMaterial3D = null
var _orig_albedo: Color = Color.WHITE
var _respawn_key: String = ""
var _respawn_check_timer: float = 0.0

func _ready() -> void:
	add_to_group("interactable")
	_respawn_key = name if name != "" else "node"
	# Own the material: the generated scene shares one sub_resource across all
	# nodes of a type, so dimming node A would otherwise dim nodes B and C too.
	if has_node("MeshInstance3D"):
		var mesh := get_node("MeshInstance3D") as MeshInstance3D
		if mesh != null and mesh.material_override is StandardMaterial3D:
			_mat = (mesh.material_override as StandardMaterial3D).duplicate()
			_orig_albedo = _mat.albedo_color
			mesh.material_override = _mat
	_set_prompt()
	interacted.connect(_on_interacted)
	# Restore any expired respawn from a previous session, or re-apply the
	# depleted look if the cooldown is still running.
	_apply_respawn_state()

func _set_prompt() -> void:
	var target: String = resource_key if resource_key != "" else "Guild Resources"
	prompt_text = "[E] Harvest %s (+%d %s)" % [resource_label, yield_amount, target] if enabled else "%s (harvested)" % resource_label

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
	# Deplete: disable + dim so it reads as harvested, and schedule the respawn.
	enabled = false
	_set_prompt()
	if _mat != null:
		_mat.albedo_color = Color(0.25, 0.25, 0.25)
	if respawn_minutes > 0.0:
		var at: float = Time.get_unix_time_from_system() + respawn_minutes * 60.0
		set_respawn_at(guild_mgr.current.guild_id, _respawn_key, at)

func _process(delta: float) -> void:
	# Cheap periodic check so an in-session respawn flips the node back live
	# without a scene reload (every 2 s while the zone is open).
	if respawn_minutes <= 0.0 or enabled:
		return
	_respawn_check_timer += delta
	if _respawn_check_timer >= 2.0:
		_respawn_check_timer = 0.0
		_apply_respawn_state()

## Restore a respawned node (or keep it depleted while the cooldown runs).
func _apply_respawn_state() -> void:
	var guild_mgr = get_node_or_null("/root/GuildManager")
	if guild_mgr == null or guild_mgr.current == null:
		return
	var due: float = get_respawn_at(guild_mgr.current.guild_id, _respawn_key)
	if due <= 0.0:
		return
	if Time.get_unix_time_from_system() >= due:
		enabled = true
		_set_prompt()
		if _mat != null:
			_mat.albedo_color = _orig_albedo
		clear_respawn_at(guild_mgr.current.guild_id, _respawn_key)
	elif enabled:
		# Still cooling down (e.g. a fresh scene load after last session's
		# harvest): re-apply the depleted look — disabled + dimmed.
		enabled = false
		_set_prompt()
		if _mat != null:
			_mat.albedo_color = Color(0.25, 0.25, 0.25)


# --- respawn persistence (per guild, static so hosts + tests share one source) ---

const RESPAWN_SAVE_TEMPLATE := "user://guild_node_respawn_%s.save"

static func _respawn_path(guild_id: String) -> String:
	return RESPAWN_SAVE_TEMPLATE % guild_id

static func get_respawn_at(guild_id: String, key: String) -> float:
	var path := _respawn_path(guild_id)
	if not FileAccess.file_exists(path):
		return 0.0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0.0
	var d = f.get_var()
	f.close()
	if d is Dictionary:
		return float(d.get(key, 0.0))
	return 0.0

static func set_respawn_at(guild_id: String, key: String, at: float) -> void:
	var path := _respawn_path(guild_id)
	var d: Dictionary = {}
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			d = f.get_var()
			f.close()
	if not d is Dictionary:
		d = {}
	d[key] = at
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w != null:
		w.store_var(d)
		w.close()

static func clear_respawn_at(guild_id: String, key: String) -> void:
	var path := _respawn_path(guild_id)
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var d = f.get_var()
	f.close()
	if d is Dictionary and d.has(key):
		d.erase(key)
		var w := FileAccess.open(path, FileAccess.WRITE)
		if w != null:
			w.store_var(d)
			w.close()

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
