extends Interactable
class_name GuildCommissionBoard

# =============================================================================
# GUILD COMMISSION BOARD (Resource Zone quest hook)
#
# A placed Interactable in the Guild Resource Zone that turns the harvest loop
# into a small goal: the guild stockpile (GuildData.resources — the SAME shared
# pool the harvest nodes bank into) must hold a target amount of one resource.
# When the pool reaches the target the commission completes and the reward is
# paid to the guild treasury (contribute_treasury). One active commission per
# guild; completing one rolls the next. Nothing is spent, no new currency, no
# per-player state — progress is read live off the persisted guild pool, so a
# reload mid-commission just works.
#
# State persists per guild: user://guild_commission_<guild_id>.save
#   {active: bool, resource_key: String, target: int}
# Static helpers so the hosting scene and tests share one source, mirroring
# GuildPlotExpander's persistence convention.
# =============================================================================

signal commission_completed(resource_key: String, reward: int)
signal commission_updated(resource_key: String, target: int, current: int)

## Commission pool: resource -> (target stockpile, treasury reward). Kept small
## and escalating so later tiers can slot in. Stone is the cheap starter, Ore
## the deep reward (it only comes from the dig gauge).
const COMMISSIONS: Dictionary = {
	"stone": {"target": 8, "reward": 120},
	"timber": {"target": 6, "reward": 90},
	"ore": {"target": 4, "reward": 180},
}

const SAVE_TEMPLATE := "user://guild_commission_%s.save"
const POOL_ORDER := ["stone", "timber", "ore"]

var _guild_id := ""


func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Read the Commission Board"
	condition = func() -> bool:
		var gm = get_node_or_null("/root/GuildManager")
		return gm != null and gm.current != null
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GuildManager")
	if gm == null or gm.current == null:
		_show_dialogue("Join a guild to take commissions here.")
		return
	_guild_id = gm.current.guild_id
	var state := _load_state(_guild_id)
	if not state.active:
		# Roll the next commission: cycle deterministically through the pool.
		var key: String = POOL_ORDER[POOL_ORDER.size() - 1]
		var last: String = state.get("last_key", "")
		if last != "":
			var idx := POOL_ORDER.find(last)
			key = POOL_ORDER[(idx + 1) % POOL_ORDER.size()]
		var spec: Dictionary = COMMISSIONS[key]
		state = {"active": true, "resource_key": key, "target": spec.target, "last_key": key}
		_save_state(_guild_id, state)
		_show_dialogue("New commission: bank %d %s into the guild stockpile. Reward: %d treasury." % [
			spec.target, key.capitalize(), spec.reward])
		commission_updated.emit(key, spec.target, gm.get_resource(key))
		return

	var key2: String = state.resource_key
	var target: int = state.target
	var spec2: Dictionary = COMMISSIONS.get(key2, {})
	var reward: int = spec2.get("reward", 0)
	var current: int = gm.get_resource(key2)
	commission_updated.emit(key2, target, current)
	if current >= target:
		# P2P guard: the commission ledger rides the merged guild envelope, so a
		# second member completing the same commission sees the first claim and
		# does NOT collect a duplicate reward (the ledger is first-wins).
		if gm.is_commission_completed(key2):
			_save_state(_guild_id, {"active": false, "last_key": key2})
			_show_dialogue("A guildmate already completed this commission — the reward was paid. The board pins a new one.")
			return
		gm.mark_commission_completed(key2)
		gm.contribute_treasury(reward)
		_save_state(_guild_id, {"active": false, "last_key": key2})
		_show_dialogue("Commission complete! +%d treasury to the guild. The board pins a new one." % reward)
		commission_completed.emit(key2, reward)
	else:
		_show_dialogue("Commission: the stockpile needs %d %s (currently %d). Keep harvesting!" % [
			target, key2.capitalize(), current])


func _show_dialogue(text: String) -> void:
	var world := get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)


# --- persistence (static so hosts + tests share one source) ------------------

static func _load_state(guild_id: String) -> Dictionary:
	var path := SAVE_TEMPLATE % guild_id
	if not FileAccess.file_exists(path):
		return {"active": false, "last_key": ""}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"active": false, "last_key": ""}
	var d = f.get_var()
	f.close()
	if d is Dictionary:
		return d
	return {"active": false, "last_key": ""}


static func _save_state(guild_id: String, state: Dictionary) -> void:
	var f := FileAccess.open(SAVE_TEMPLATE % guild_id, FileAccess.WRITE)
	if f:
		f.store_var(state)
		f.close()


## Static read for tests/HUD: current commission (or null) + live pool progress.
static func get_active_commission(guild_id: String) -> Dictionary:
	var state := _load_state(guild_id)
	if not state.active:
		return {}
	var gm: Node = null
	if Engine.get_main_loop() is SceneTree:
		gm = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("/root/GuildManager")
	var current := 0
	if gm != null and gm.has_method("get_resource"):
		current = int(gm.call("get_resource", state.resource_key))
	return {"resource_key": state.resource_key, "target": int(state.target), "current": current}


## Static: complete the active commission for a guild (used by tests). Returns
## the reward paid, or 0 if there was no active commission or it was already
## claimed mesh-wide.
static func complete_commission(guild_id: String) -> int:
	var state := _load_state(guild_id)
	if not state.active:
		return 0
	var spec: Dictionary = COMMISSIONS.get(state.resource_key, {})
	var reward: int = spec.get("reward", 0)
	var gm: Node = null
	if Engine.get_main_loop() is SceneTree:
		gm = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("/root/GuildManager")
	var key: String = state.resource_key
	if gm != null and gm.has_method("is_commission_completed") and gm.call("is_commission_completed", key):
		_save_state(guild_id, {"active": false, "last_key": key})
		return 0
	if gm != null and gm.has_method("mark_commission_completed"):
		gm.call("mark_commission_completed", key)
	if gm != null and gm.has_method("contribute_treasury"):
		gm.call("contribute_treasury", reward)
	_save_state(guild_id, {"active": false, "last_key": state.resource_key})
	return reward
