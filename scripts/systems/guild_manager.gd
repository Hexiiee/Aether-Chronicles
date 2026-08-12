extends Node

const GuildData := preload("res://scripts/systems/guild_data.gd")
const PlayerWallet := preload("res://scripts/systems/player_wallet.gd")

# =============================================================================
# SECTION 21.3 — GUILD MANAGER ("Aether Enclaves") — autoload / orchestration
#
# Owns THREE things GuildData (the pure data model) does not:
#   1. PERSISTENCE        — save/load this member's GuildData under user://
#   2. NETWORK GLUE       — the merge hub + reconcile paths via NetworkManager
#   3. ECONOMY INTEGRATION — bounty (raid) contribution tracking + guild shop
#
# See guild_data.gd for the no-always-on-server rationale (P2P, eventual
# consistency). The single most important invariant here is LOOP AVOIDANCE:
#
#   - on_peer_guild_received()  is the HOST merge path. It mutates `current`
#     and returns whether anything changed. It NEVER calls the network itself.
#     NetworkManager does the *single* follow-up broadcast when it returns true.
#   - reconcile_from_sync()     is the CLIENT receive path. It folds the host's
#     authoritative view into `current` and clears our pending delta, but it
#     NEVER calls submit_guild_state(). That asymmetry is what stops an
#     RPC storm: host broadcasts once per real change, clients converge quietly.
# =============================================================================

signal guild_updated(guild_dict: Dictionary)

# Loop-surveillance counters (used by the two-process gate to prove no storm).
var merge_count: int = 0
var reconcile_count: int = 0

var current: GuildData = null
var _local_profile_id: String = ""
var _pending: Dictionary = {}            # profile_id -> additive activity delta awaiting sync
var _connected: bool = false            # client-only: becomes true on connected_to_server
var persist_enabled: bool = true

const ACTIVE_SAVE := "user://guild_active.save"

# Guild shop reuses the existing PlayerWallet economy (no parallel silo).
# Every item is resource/cosmetic ONLY — never a combat stat (integrity rule).
const GUILD_SHOP := {
	"resupply": {"cost": 50, "label": "Field Resupply", "kind": "currency", "value": 200},
	"scouting": {"cost": 30, "label": "Scout Cache", "kind": "currency", "value": 120},
	"banner": {"cost": 100, "label": "Enclave Banner", "kind": "title", "id": "enclave_banner", "name": "Banner of the Enclave"},
}

# --- deterministic guild-ID scheme -----------------------------------------
# Stable across processes: FNV-1a 32-bit over "founder_id|name". No RNG, no
# clock, so two peers that agree on founder+name compute the identical id and
# their GuildData.merge_from() accept each other (it rejects on id mismatch).
static func make_guild_id(founder_id: String, guild_name: String) -> String:
	var s := "%s|%s" % [founder_id, guild_name]
	var h := 0x811C9DC5
	for i in s.length():
		h ^= s.unicode_at(i)
		h = (h * 0x01000193) & 0xFFFFFFFF
	return "enc_%08x" % h


func _ready() -> void:
	if OS.has_environment("GUILD_PERSIST") and OS.get_environment("GUILD_PERSIST") == "false":
		persist_enabled = false
	var nm = _network_manager()
	if nm != null:
		nm.guild_state_updated.connect(_on_guild_state_updated)
		nm.connected_to_server.connect(_on_connected_to_server)
		nm.raid_reward_received.connect(_on_raid_reward_received)
		if nm.local_profile != null and nm.local_profile.id != "":
			_local_profile_id = nm.local_profile.id
	var gm = _game_manager()
	if gm != null and gm.dungeon_manager != null:
		if not gm.dungeon_manager.dungeon_cleared.is_connected(_on_dungeon_cleared):
			gm.dungeon_manager.dungeon_cleared.connect(_on_dungeon_cleared)
	if persist_enabled:
		load_active()


# --- identity / lifecycle ---------------------------------------------------

func set_local_profile_id(pid: String) -> void:
	_local_profile_id = pid


func create_guild(founder_id: String, guild_name: String, founder_display: String = "", now_ms: int = 0) -> String:
	var gid := make_guild_id(founder_id, guild_name)
	var t := now_ms if now_ms > 0 else Time.get_ticks_msec()
	current = GuildData.create_new(gid, guild_name, founder_id, founder_display, t)
	_local_profile_id = founder_id
	_pending = {}
	_set_active(gid)
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return gid


func join_guild(guild_id: String, founder_id: String, member_id: String, member_display: String = "", now_ms: int = 0) -> bool:
	if current != null and current.guild_id == guild_id:
		return false
	var t := now_ms if now_ms > 0 else Time.get_ticks_msec()
	current = GuildData.new()
	current.guild_id = guild_id
	current.founder_id = founder_id
	current.name = ""
	current.created_at = 0
	current.add_member(member_id, GuildData.Role.MEMBER, member_display, t)
	_local_profile_id = member_id
	_pending = {}
	_set_active(guild_id)
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return true


func leave_guild() -> void:
	current = null
	_pending = {}
	_local_profile_id = ""
	if persist_enabled and FileAccess.file_exists(ACTIVE_SAVE):
		DirAccess.remove_absolute(ACTIVE_SAVE)
	_emit_updated()


# --- contribution tracking (bounty / dungeon / raid) ------------------------

func record_activity(kind: String, amount: int = 1, now_ms: int = 0, profile_id: String = "") -> int:
	if current == null:
		return 0
	var pid := profile_id if profile_id != "" else _local_profile_id
	if pid == "":
		var nm = _network_manager()
		if nm != null and nm.local_profile != null and nm.local_profile.id != "":
			pid = nm.local_profile.id
			_local_profile_id = pid
	if pid == "":
		return 0
	var t := now_ms if now_ms > 0 else Time.get_ticks_msec()
	var added := current.apply_activity(pid, kind, amount, t)
	if pid == _local_profile_id:
		_accumulate_pending(pid, kind, amount, t)
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return added


func record_dungeon_clear(profile_id: String = "") -> int:
	return record_activity("dungeon", 1, 0, profile_id)


func record_raid_participation(profile_id: String = "") -> int:
	return record_activity("raid", 1, 0, profile_id)


func get_member_contributions(profile_id: String) -> int:
	if current == null or not current.members.has(profile_id):
		return 0
	return int(current.members[profile_id].get("contributions", 0))


func get_member_count() -> int:
	return current.member_count() if current != null else 0


func get_level() -> int:
	return current.get_level() if current != null else 0


func digest() -> String:
	return current.digest() if current != null else "(no guild)"


# --- HOST merge (no auto-repropagate; NetworkManager does one sync if true) -

# The merge operator for per-member activity counters is MAX, not SUM. Each peer
# reports its FULL local counters in the dict, so on a repeat sync the host must
# take the highest known value for each member — summing would re-add activity
# the host already folded and corrupt contributions (and feed the loop). The
# `contributions` argument is accepted for API compatibility but the authoritative
# activity source is the dict (MAX-merged); it is intentionally ignored for counting.
func on_peer_guild_received(guild_dict: Dictionary, _contributions: Dictionary) -> bool:
	if guild_dict.is_empty():
		return false
	var inc := GuildData.new()
	inc.from_dict(guild_dict)

	if current == null:
		current = inc
		merge_count += 1
		_save_if_enabled()
		_emit_updated()
		return true

	if inc.guild_id != current.guild_id or inc.founder_id != current.founder_id:
		return false

	var changed := _fold_membership_and_metadata(inc)
	current.recompute_xp()
	merge_count += 1
	_save_if_enabled()
	_emit_updated()
	return changed


func _fold_membership_and_metadata(inc: GuildData) -> bool:
	var changed := false
	if inc.treasury > current.treasury:
		current.treasury = inc.treasury
		changed = true
	# Resource stockpile: higher wins per key (full-balance semantics).
	for rkey in inc.resources.keys():
		var oc: int = int(inc.resources[rkey])
		if oc > current.get_resource(rkey):
			current.resources[rkey] = oc
			changed = true
	# Commission ledger: first-completion wins — keep the earliest timestamp per
	# key so a duplicate completion from another peer cannot double-claim.
	for ckey in inc.commission_log.keys():
		var ot: float = float(inc.commission_log[ckey])
		if not current.commission_log.has(ckey) or ot < float(current.commission_log[ckey]):
			current.commission_log[ckey] = ot
			changed = true
	if current.name.is_empty() and not inc.name.is_empty():
		current.name = inc.name
		changed = true
	for pid in inc.members.keys():
		if not current.members.has(pid):
			current.members[pid] = inc.members[pid].duplicate()
			changed = true
			continue
		var a: Dictionary = current.members[pid]
		var b: Dictionary = inc.members[pid]
		# Activity counters: take the MAX (idempotent, no double-count on re-sync).
		var md: int = max(int(a.get("dungeons", 0)), int(b.get("dungeons", 0)))
		var mr: int = max(int(a.get("raids", 0)), int(b.get("raids", 0)))
		var mc: int = max(int(a.get("contributions", 0)), int(b.get("contributions", 0)))
		if md != int(a.get("dungeons", 0)) or mr != int(a.get("raids", 0)) or mc != int(a.get("contributions", 0)):
			changed = true
		a["dungeons"] = md
		a["raids"] = mr
		a["contributions"] = mc
		# Role: last-write-wins by priority (leader > officer > member).
		var pa: int = GuildData.ROLE_PRIORITY.get(int(a.get("role", GuildData.Role.MEMBER)), 0)
		var pb: int = GuildData.ROLE_PRIORITY.get(int(b.get("role", GuildData.Role.MEMBER)), 0)
		if pb > pa:
			a["role"] = int(b.get("role", GuildData.Role.MEMBER))
			changed = true
		a["last_seen"] = max(int(a.get("last_seen", 0)), int(b.get("last_seen", 0)))
	return changed



# --- CLIENT reconcile (folds host view; NEVER calls submit -> no loop) -------

func reconcile_from_sync(guild_dict: Dictionary) -> void:
	if guild_dict.is_empty():
		return
	var inc := GuildData.new()
	inc.from_dict(guild_dict)

	if current == null:
		current = inc
		_pending = {}
		reconcile_count += 1
		_save_if_enabled()
		_emit_updated()
		return

	if inc.guild_id != current.guild_id or inc.founder_id != current.founder_id:
		return

	if inc.treasury != current.treasury:
		current.treasury = inc.treasury
	# Resource stockpile folds like treasury (higher wins per key).
	for rkey in inc.resources.keys():
		var oc: int = int(inc.resources[rkey])
		if oc > current.get_resource(rkey):
			current.resources[rkey] = oc
	if current.name.is_empty() and not inc.name.is_empty():
		current.name = inc.name

	# Take the host's counters as canonical for everyone EXCEPT our own member,
	# whose local copy is the superset (host view + our not-yet-synced pending).
	for pid in inc.members.keys():
		if pid == _local_profile_id:
			continue
		current.members[pid] = inc.members[pid].duplicate()

	# Recompute our pending as the unsynced remainder; this is what guarantees
	# no double-counting and no need to re-submit what the host already has.
	if current.members.has(_local_profile_id) and inc.members.has(_local_profile_id):
		var a: Dictionary = current.members[_local_profile_id]
		var b: Dictionary = inc.members[_local_profile_id]
		var dd: int = int(a.get("dungeons", 0)) - int(b.get("dungeons", 0))
		var dr: int = int(a.get("raids", 0)) - int(b.get("raids", 0))
		var dc: int = int(a.get("contributions", 0)) - int(b.get("contributions", 0))
		if dd > 0 or dr > 0 or dc > 0:
			_pending[_local_profile_id] = {
				"dungeons": dd, "raids": dr, "contributions": dc,
				"last_seen": int(a.get("last_seen", 0)),
			}
		else:
			_pending.erase(_local_profile_id)

	current.recompute_xp()
	reconcile_count += 1
	_save_if_enabled()
	_emit_updated()



# --- GUILD DEFENSE WEEKEND SCHEDULING (v1: async vote, no live session) -------
# Thin wrappers over GuildData's per-member defense_vote + plurality tally. Votes
# merge across the P2P mesh exactly like contributions (each peer's full local
# record is MAX/union-merged in merge_from), so no two members need to be online
# together. _maybe_push() broadcasts the updated GuildData after a vote.

## Record this member's preferred defense slot. Returns true if stored.
func cast_defense_vote(pid: String, slot: String) -> bool:
	if current == null:
		return false
	var ok := current.cast_defense_vote(pid, slot)
	if ok:
		_save_if_enabled()
		_emit_updated()
		_maybe_push()
	return ok

## Plurality slot across all members who voted; "" if none.
func tally_defense_time() -> String:
	if current == null:
		return ""
	return current.tally_defense_time()

## Solo (non-guild) preferred slot, persisted locally so reminders can fire later.
## Independent of any guild vote.
const _DEFENSE_PREF_PATH := "user://defense_pref_solo.save"

func set_solo_defense_pref(slot: String) -> void:
	if slot != "" and not GuildData.DEFENSE_SLOTS.has(slot):
		return
	var f := FileAccess.open(_DEFENSE_PREF_PATH, FileAccess.WRITE)
	if f:
		f.store_var(slot)
		f.close()

func get_solo_defense_pref() -> String:
	if not FileAccess.file_exists(_DEFENSE_PREF_PATH):
		return ""
	var f := FileAccess.open(_DEFENSE_PREF_PATH, FileAccess.READ)
	if f == null:
		return ""
	var s = f.get_var()
	f.close()
	return s if s is String else ""

func get_current_guild_dict() -> Dictionary:
	if current == null:
		return {}
	return current.to_dict()


# --- guild economy: treasury pool + shop ------------------------------------

func contribute_treasury(amount: int) -> bool:
	if current == null or amount <= 0:
		return false
	current.treasury += amount
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return true


# --- guild resource stockpile (Phase 2 — Resource Zone) ----------------------

func get_resource(key: String) -> int:
	return current.get_resource(key) if current != null else 0


## Add gathered resources to the shared guild pool. Returns the amount added
## (0 if no guild or invalid input). Persists + broadcasts like treasury.
func add_resource(key: String, amount: int) -> int:
	if current == null or key == "" or amount <= 0:
		return 0
	var added := current.add_resource(key, amount)
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return added


## Commission ledger: record that a commission for `key` was completed mesh-wide
## (first completion wins; later duplicates are ignored for the reward). Persists
## + broadcasts like the stockpile.
func mark_commission_completed(key: String) -> void:
	if current == null or key == "":
		return
	if not current.commission_log.has(key):
		current.commission_log[key] = Time.get_unix_time_from_system()
		_save_if_enabled()
		_emit_updated()
		_maybe_push()


## True if this commission was already completed by ANY member (the ledger rides
## the P2P merge envelope, so a later peer sees it and skips the duplicate reward).
func is_commission_completed(key: String) -> bool:
	return current != null and current.commission_log.has(key)


## Spend `amount` of a resource from the shared pool (guild build costs).
## Returns false (and spends nothing) if underfunded.
func spend_resource(key: String, amount: int) -> bool:
	if current == null or not current.spend_resource(key, amount):
		return false
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return true


func get_shop_catalog() -> Dictionary:
	return GUILD_SHOP.duplicate(true)


func can_purchase(item_id: String, buyer_profile_id: String) -> Dictionary:
	if current == null:
		return {"ok": false, "reason": "no_guild"}
	if not current.members.has(buyer_profile_id):
		return {"ok": false, "reason": "not_member"}
	if not current.can_manage(buyer_profile_id):
		return {"ok": false, "reason": "no_permission"}
	var item: Dictionary = GUILD_SHOP.get(item_id, {})
	if item.is_empty():
		return {"ok": false, "reason": "unknown_item"}
	if current.treasury < int(item.get("cost", 0)):
		return {"ok": false, "reason": "insufficient_treasury"}
	return {"ok": true, "item": item}


func purchase(item_id: String, buyer_profile_id: String, wallet: PlayerWallet) -> Dictionary:
	var check: Dictionary = can_purchase(item_id, buyer_profile_id)
	if not check.get("ok", false):
		return check
	var item: Dictionary = check["item"]
	current.treasury -= int(item.get("cost", 0))
	var result := {"ok": true, "item_id": item_id}
	if item.get("kind") == "currency" and wallet != null:
		var v: int = int(item.get("value", 0))
		wallet.soft_currency += v
		result["currency_granted"] = v
	elif item.get("kind") == "title" and wallet != null:
		result["title_granted"] = wallet.grant_title(item.get("id", ""), item.get("name", ""))
	_save_if_enabled()
	_emit_updated()
	_maybe_push()
	return result


# --- network-induced activity hooks ----------------------------------------

func _on_guild_state_updated(guild_dict: Dictionary) -> void:
	reconcile_from_sync(guild_dict)


func _on_connected_to_server() -> void:
	_connected = true
	_maybe_push()


func _on_raid_reward_received(_drop: Dictionary) -> void:
	record_raid_participation()


func _on_dungeon_cleared(_dungeon_id: String) -> void:
	record_dungeon_clear()


# --- push: host broadcasts, client submits ONCE; reconcile never resubmits --
func _maybe_push() -> void:
	if current == null:
		return
	var nm = _network_manager()
	if nm == null or not nm.is_network_active():
		return
	if nm.is_hosting:
		nm.sync_guild_state(get_current_guild_dict())
	elif _connected:
		# Client only submits once the ENet link is fully up; the connected_to_server
		# signal sets _connected. This avoids "peer not connected" RPC errors and
		# the early no-op pushes before the link is ready.
		nm.submit_guild_state(get_current_guild_dict(), _pending.duplicate())


func _accumulate_pending(pid: String, kind: String, amount: int, t: int) -> void:
	if not _pending.has(pid):
		_pending[pid] = {"dungeons": 0, "raids": 0, "contributions": 0, "last_seen": t}
	var p: Dictionary = _pending[pid]
	var xp := 0
	if kind == "dungeon":
		p["dungeons"] += amount
		xp = GuildData.XP_PER_DUNGEON_CLEAR * amount
	elif kind == "raid":
		p["raids"] += amount
		xp = GuildData.XP_PER_RAID_PARTICIPATION * amount
	p["contributions"] += xp
	p["last_seen"] = max(int(p.get("last_seen", 0)), t)


# --- persistence -------------------------------------------------------------

func _save_path(id: String) -> String:
	return "user://guild_%s.save" % id


func _save_if_enabled() -> void:
	if not persist_enabled or current == null:
		return
	var f := FileAccess.open(_save_path(current.guild_id), FileAccess.WRITE)
	if f:
		f.store_var(current.to_dict())
		f.close()


func save_progress() -> void:
	_save_if_enabled()


func _set_active(id: String) -> void:
	if not persist_enabled:
		return
	var f := FileAccess.open(ACTIVE_SAVE, FileAccess.WRITE)
	if f:
		f.store_var({"guild_id": id})
		f.close()


func load_active() -> bool:
	if not FileAccess.file_exists(ACTIVE_SAVE):
		return false
	var f := FileAccess.open(ACTIVE_SAVE, FileAccess.READ)
	if not f:
		return false
	var d = f.get_var()
	f.close()
	if not (d is Dictionary):
		return false
	return load_guild(d.get("guild_id", ""))


func load_guild(id: String) -> bool:
	var path := _save_path(id)
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		return false
	var data = f.get_var()
	f.close()
	if not (data is Dictionary):
		return false
	current = GuildData.new()
	current.from_dict(data)
	var nm = _network_manager()
	if nm != null and nm.local_profile != null and nm.local_profile.id != "":
		_local_profile_id = nm.local_profile.id
	_pending = {}
	_emit_updated()
	return true


# --- helpers ----------------------------------------------------------------

func _emit_updated() -> void:
	if is_inside_tree():
		guild_updated.emit(get_current_guild_dict())


func _network_manager():
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/NetworkManager")


func _game_manager():
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameManager")
