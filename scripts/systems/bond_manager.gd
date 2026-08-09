extends Node

const BondData := preload("res://scripts/systems/bond_data.gd")
const PlayerWallet := preload("res://scripts/systems/player_wallet.gd")

# =============================================================================
# SECTION 21.4 — PARTY AFFINITY ("BONDS") — autoload / orchestration
#
# Mirrors GuildManager (21.3): it owns PERSISTENCE + the NetworkManager glue +
# the leveling/gifting/break logic. Bonds carry the same "must survive beyond a
# session" constraint guilds did, so we REUSE the local+merge pattern rather
# than inventing a second persistence stack.
#
# LOOP AVOIDANCE (identical invariant to guilds):
#   - on_peer_bond_received()  is the HOST merge path. Mutates `bonds` and returns
#     whether anything changed; it NEVER calls the network. NetworkManager does the
#     single follow-up broadcast when it returns true.
#   - reconcile_from_sync()     is the CLIENT receive path. Folds the host's view
#     and does NOT call submit_bond() — that asymmetry is what prevents an RPC
#     storm. The merge operator is MAX per bond (idempotent, no double-count).
#
# BALANCE ENVELOPE (per approved plan): bond combat bonuses are CO-OP-ONLY and
# BOUNDED. Resolver compute_party_bonus() sums per-bond bonuses and clamps each
# stat axis to MAX_BOND_BONUS_PER_AXIS. Only COUPLE + BEST_FRIEND carry non-zero
# bonuses this slice; every other type is data-only (resolver-inert). The exact
# percentages are constants flagged for design sign-off — tune here, not in logic.
# =============================================================================

signal bond_updated(bonds_dict: Dictionary)

var merge_count: int = 0
var reconcile_count: int = 0

var bonds: Dictionary = {}              # bond_id -> BondData
var _local_profile_id: String = ""
var persist_enabled: bool = true

# --- bonus envelope (FLAGGED FOR SIGN-OFF: change these constants to retune) ---
const MAX_BOND_BONUS_PER_AXIS: float = 0.25   # 25% per stat axis (damage / cooldown / ...)
const COUPLE_BONUS_DAMAGE: float = 0.12       # +12% damage at L5
const BEST_FRIEND_BONUS_CD: float = 0.08      # +8% cooldown reduction at L5
# Only these two are non-zero this slice; all types are data-only otherwise.
const BONUS_TABLE := {
	BondData.Type.COUPLE: {"damage_pct": COUPLE_BONUS_DAMAGE},
	BondData.Type.BEST_FRIEND: {"cooldown_pct": BEST_FRIEND_BONUS_CD},
}
const SLICE_ACTIVE := [BondData.Type.COUPLE, BondData.Type.BEST_FRIEND]

# --- leveling / gifting tuning ---
const XP_PER_COOP_CLEAR: int = 25
const XP_PER_RAID: int = 40
const GIFT_XP_PER_UNIT: int = 5            # xp per gifted shard/material unit
const DAILY_GIFT_CAP_XP: int = 120         # hard daily cap on accepted gift xp
const BREAK_COOLDOWN_MS: int = 24 * 60 * 60 * 1000  # 24h before re-bond

# Slot rules for create validation. max_per_player < 0 == unlimited.
const SLOT_RULES := {
	BondData.Type.COUPLE: {"max_per_player": 1, "min": 2, "max": 2},
	BondData.Type.BEST_FRIEND: {"max_per_player": -1, "min": 2, "max": 2},
	BondData.Type.BROS: {"max_per_player": -1, "min": 3, "max": -1},
	BondData.Type.FAMILY: {"max_per_player": 1, "min": 2, "max": -1},
	BondData.Type.MENTOR_DISCIPLE: {"max_per_player": -1, "min": 2, "max": -1},
	BondData.Type.RIVAL: {"max_per_player": -1, "min": 2, "max": 2},
	BondData.Type.COMRADE: {"max_per_player": -1, "min": 2, "max": -1},
	BondData.Type.SOULBOUND: {"max_per_player": 1, "min": 2, "max": 2},
}


func _ready() -> void:
	if OS.has_environment("BOND_PERSIST") and OS.get_environment("BOND_PERSIST") == "false":
		persist_enabled = false
	var nm = _network_manager()
	if nm != null:
		if nm.has_signal("bond_state_updated"):
			nm.bond_state_updated.connect(_on_bond_state_updated)
		if nm.has_signal("connected_to_server"):
			nm.connected_to_server.connect(_on_connected_to_server)
		if nm.local_profile != null and nm.local_profile.id != "":
			_local_profile_id = nm.local_profile.id
	if persist_enabled:
		load_active()


# --- deterministic bond id (same FNV scheme as guilds) -----------------------
static func make_bond_id(member_ids: Array, bond_type: int) -> String:
	var arr := member_ids.duplicate()
	arr.sort()
	var s := ""
	for i in arr.size():
		s += str(arr[i]) + "|"
	s += str(bond_type)
	var h := 0x811C9DC5
	for i in s.length():
		h ^= s.unicode_at(i)
		h = (h * 0x01000193) & 0xFFFFFFFF
	return "bnd_%08x" % h


func set_local_profile_id(pid: String) -> void:
	_local_profile_id = pid


# --- create / validate / break ------------------------------------------------
func can_create_bond(bond_type: int, my_id: String, other_ids: Array) -> bool:
	var ids := other_ids.duplicate()
	if my_id != "":
		ids.append(my_id)
	if bonds.has(make_bond_id(ids, bond_type)):
		return false
	var rule: Dictionary = SLOT_RULES.get(bond_type, {})
	var n := ids.size()
	var mn: int = int(rule.get("min", 2))
	var mx: int = int(rule.get("max", -1))
	if n < mn:
		return false
	if mx >= 0 and n > mx:
		return false
	var maxpp: int = int(rule.get("max_per_player", -1))
	if maxpp >= 0:
		var count := 0
		for bid in bonds.keys():
			var b: BondData = bonds[bid]
			if b.type == bond_type and not b.is_broken() and b.members.has(my_id):
				count += 1
		if count >= maxpp:
			return false
	return true


func create_bond(bond_type: int, my_id: String, other_ids: Array, now_ms: int = 0) -> String:
	var ids := other_ids.duplicate()
	ids.append(my_id)
	var id := make_bond_id(ids, bond_type)
	if bonds.has(id):
		return id
	if not can_create_bond(bond_type, my_id, other_ids):
		return ""
	var t := now_ms if now_ms > 0 else Time.get_ticks_msec()
	bonds[id] = BondData.create_new(bond_type, ids, t)
	if my_id != "":
		_local_profile_id = my_id
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	# AETHERWALKER'S CODEX — fire the bond-formation contextual tip the first
	# time a bond is created. Guarded by is_inside_tree() because, like the
	# NetworkManager helper, this must be a safe no-op when the manager isn't
	# attached to the live scene tree (e.g. headless tests).
	if is_inside_tree():
		var tm = get_node_or_null("/root/TutorialManager")
		if tm != null:
			tm.notify("first_bond_formed")
	return id


func break_bond(bond_id: String, now_ms: int = 0) -> bool:
	if not bonds.has(bond_id):
		return false
	var t := now_ms if now_ms > 0 else Time.get_ticks_msec()
	bonds[bond_id].broken_until = t + BREAK_COOLDOWN_MS
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return true


func is_breakable_now(bond_id: String, now_ms: int = 0) -> bool:
	if not bonds.has(bond_id):
		return false
	return not bonds[bond_id].is_broken(now_ms)


# --- leveling via REAL activity only (never purchasable) ----------------------
func record_coop_clear(bond_id: String, profile_id: String = "", now_ms: int = 0) -> int:
	return _add_xp(bond_id, XP_PER_COOP_CLEAR, now_ms)


func record_raid_participation(bond_id: String, profile_id: String = "", now_ms: int = 0) -> int:
	return _add_xp(bond_id, XP_PER_RAID, now_ms)


func _add_xp(bond_id: String, amount: int, now_ms: int) -> int:
	if not bonds.has(bond_id):
		return 0
	var b: BondData = bonds[bond_id]
	if b.is_broken(now_ms):
		return 0
	b.xp += amount
	b.last_activity = now_ms
	b.level = clampi(int(floor(float(b.xp) / 100.0)) + 1, 1, BondData.MAX_LEVEL)
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return amount


# --- gifting: reuses PlayerWallet shards/materials; daily cap + diminishing ----
# `day_override` (epoch-day int) injects "today" for deterministic tests.
func gift(bond_id: String, from_pid: String, element: int, count: int, wallet: PlayerWallet, day_override: int = -1) -> Dictionary:
	if not bonds.has(bond_id):
		return {"ok": false, "reason": "no_bond"}
	var b: BondData = bonds[bond_id]
	if b.is_broken():
		return {"ok": false, "reason": "broken"}
	if not b.members.has(from_pid):
		return {"ok": false, "reason": "not_member"}

	var day: int = day_override if day_override >= 0 else int(Time.get_unix_time_from_system() / 86400)
	if day != _gift_day:
		_gift_day = day
		_gifts_today = 0
		_gift_spent = 0

	var available := 0
	if wallet != null:
		available = wallet.get_shard(element)
	var used := mini(count, available)
	if used <= 0:
		return {"ok": false, "reason": "no_shards"}

	var raw := used * GIFT_XP_PER_UNIT
	var mult: float = pow(0.5, _gifts_today)   # diminishing returns per gift that day
	var accepted := int(floor(raw * mult))
	accepted = mini(accepted, DAILY_GIFT_CAP_XP - _gift_spent)
	if accepted <= 0:
		return {"ok": false, "reason": "daily_cap_reached"}

	if wallet != null:
		wallet.hero_shards[element] = int(wallet.hero_shards.get(element, 0)) - used
	_gift_spent += accepted
	_gifts_today += 1
	_add_xp(bond_id, accepted, 0)
	return {"ok": true, "xp": accepted, "shards_used": used}


var _gift_day: int = -1
var _gifts_today: int = 0
var _gift_spent: int = 0


# --- HOST merge (no auto-repropagate) ----------------------------------------
func on_peer_bond_received(bonds_dict: Dictionary, _contrib: Dictionary = {}) -> bool:
	var inner: Dictionary = bonds_dict.get("bonds", bonds_dict)
	if inner.is_empty():
		return false
	var inc: Dictionary = {}
	for id in inner.keys():
		var bd := BondData.new()
		bd.from_dict(inner[id])
		inc[id] = bd

	var changed := false
	for id in inc.keys():
		if not bonds.has(id):
			bonds[id] = inc[id]
			changed = true
		else:
			if bonds[id].merge_from(inc[id]):
				changed = true
	merge_count += 1
	_save_if_enabled()
	_emit_updated()
	return changed


# --- CLIENT reconcile (folds host view; NEVER resubmits -> no loop) ----------
func reconcile_from_sync(bonds_dict: Dictionary) -> void:
	var inner: Dictionary = bonds_dict.get("bonds", bonds_dict)
	if inner.is_empty():
		return
	for id in inner.keys():
		var bd := BondData.new()
		bd.from_dict(inner[id])
		if bonds.has(id):
			bonds[id].merge_from(bd)
		else:
			bonds[id] = bd
	reconcile_count += 1
	_save_if_enabled()
	_emit_updated()


func get_current_bond_dict() -> Dictionary:
	var out := {}
	for id in bonds.keys():
		out[id] = (bonds[id] as BondData).to_dict()
	return {"bonds": out}


func get_bond(bond_id: String) -> BondData:
	return bonds.get(bond_id, null)


func get_bond_level(bond_id: String) -> int:
	return bonds[bond_id].get_level() if bonds.has(bond_id) else 0


func bond_count() -> int:
	return bonds.size()


# --- bounded co-op-only combat resolver --------------------------------------
# Returns a per-axis bonus dict, clamped to MAX_BOND_BONUS_PER_AXIS per axis.
# Only counts bonds whose members are ALL co-present in `party_ids` (so bonuses
# are strictly co-op-only) and only types present in BONUS_TABLE (this slice:
# COUPLE + BEST_FRIEND). Scaling: base * (0.5 + 0.5*level/MAX) so fresh bonds
# are modest and max-level bonds reach the base value, then clamped.
func compute_party_bonus(party_ids: Array) -> Dictionary:
	var totals := {"damage_pct": 0.0, "crit_pct": 0.0, "cooldown_pct": 0.0, "defense_pct": 0.0, "offense_pct": 0.0}
	if bonds.is_empty():
		return totals
	var present := {}
	for p in party_ids:
		present[p] = true
	for id in bonds.keys():
		var b: BondData = bonds[id]
		if b.is_broken():
			continue
		if not is_active_in_party(b, present):
			continue
		var desc: Dictionary = BONUS_TABLE.get(b.type, {})
		if desc.is_empty():
			continue
		var factor: float = 0.5 + 0.5 * float(b.level) / float(BondData.MAX_LEVEL)
		for axis in desc.keys():
			if totals.has(axis):
				totals[axis] += float(desc[axis]) * factor
	for axis in totals.keys():
		totals[axis] = mini_f(totals[axis], MAX_BOND_BONUS_PER_AXIS)
	return totals


func is_active_in_party(b: BondData, present: Dictionary) -> bool:
	for m in b.members:
		if not present.has(m):
			return false
	return true


func mini_f(a: float, b: float) -> float:
	return a if a < b else b


# --- network glue -------------------------------------------------------------
func _on_bond_state_updated(bonds_dict: Dictionary) -> void:
	reconcile_from_sync(bonds_dict.get("bonds", {}))


func _maybe_push() -> void:
	if bonds.is_empty():
		return
	var nm = _network_manager()
	if nm == null or not nm.is_network_active():
		return
	if nm.is_hosting:
		nm.sync_state("bond", get_current_bond_dict())
	elif _connected:
		nm.submit_state("bond", get_current_bond_dict())


var _connected: bool = false


func _on_connected_to_server() -> void:
	_connected = true
	_maybe_push()


# --- persistence (reuses GuildManager's local+merge shape) -------------------
const SAVE_PATH := "user://bonds.save"


func _save_if_enabled() -> void:
	if not persist_enabled:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_var(get_current_bond_dict())
		f.close()


func save_progress() -> void:
	_save_if_enabled()


func load_active() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return false
	var data = f.get_var()
	f.close()
	if not (data is Dictionary):
		return false
	var bdict: Dictionary = data.get("bonds", {})
	bonds.clear()
	for id in bdict.keys():
		var bd := BondData.new()
		bd.from_dict(bdict[id])
		bonds[id] = bd
	var nm = _network_manager()
	if nm != null and nm.local_profile != null and nm.local_profile.id != "":
		_local_profile_id = nm.local_profile.id
	_emit_updated()
	return true


# --- helpers ------------------------------------------------------------------
func _emit_updated() -> void:
	if is_inside_tree():
		bond_updated.emit(get_current_bond_dict())


func _network_manager():
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/NetworkManager")
