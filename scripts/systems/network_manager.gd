extends Node

const RaidBoss := preload("res://scripts/systems/raid_boss.gd")
const RaidRewards := preload("res://scripts/systems/raid_rewards.gd")
const AccountManager := preload("res://scripts/systems/account_manager.gd")
const AccountBackendConfig := preload("res://scripts/systems/account_backend_config.gd")
const AccountBackendHttp := preload("res://scripts/systems/account_backend_http.gd")

## Phase 6 networking foundation — transport-agnostic peer lifecycle.
##
## The ONLY thing that knows about ENet is _create_peer(). Swapping to a
## headless-Godot dedicated server, WebRTC (mobile NAT traversal, Q5), or a
## backend later means changing just that factory — game code (Party, and all
## of Section 21) talks to this class, never to a concrete transport.
##
## Topology: listen-server (one player hosts). No accounts, no hosting cost
## (decisions Q1/Q3). Friend-code join supported via make_room_code()/resolve_room_code().

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal connected_to_server
signal connection_failed
## Emitted on every peer (clients + host-received) when the host broadcasts a
## computed squad result (Section 21.2 acceptance + future co-op combat sync).
signal resonance_squad_result(result: Dictionary)
## Host-only: emitted when try_start_run() succeeds (all members ready).
signal run_started
## Section 21.1 — host broadcasts authoritative raid state to every peer.
signal raid_state_updated(state: Dictionary)
## Section 21.1 — host delivers a participant's raid reward drop to that peer.
signal raid_reward_received(drop: Dictionary)
## Section 21.3 — host broadcasts authoritative guild state (local+merge model) so
## connected peers can reconcile their own persisted copy.
signal guild_state_updated(state: Dictionary)
## Host-only: emitted when an explicit peer-verification RPC is received, i.e. a
## peer has locally observed the converged Party and reports the exact member id
## list it independently saw. The host uses this for a two-sided proof: it must
## BOTH locally observe >=2 real members AND confirm the peer's reported list
## matches its own converged member list before latching success.
signal peer_verified(member_ids: Array, member_count: int)

const DEFAULT_PORT := 19140

var local_profile: PlayerProfile
var party: Party
var is_hosting: bool = false

## Section 21.1 — host-authoritative raid boss instance (null on clients until
## the host starts a raid and they receive synced state). Lives only on the host.
var raid_boss: RaidBoss = null

## Section 27.10 — ACCOUNT / LOGIN (live instance). The project is guest-first
## and currently offline (no real backend), so this falls back to the in-process
## MockAccountBackend. It is the single source of other-players' ONLINE SNAPSHOT
## data that the social features pull from asynchronously:
##   - AetherwalkerManager.pull_snapshots  (Wandering Aetherwalker echoes)
##   - LeaderboardBoard (Voltspire billboard rankings)
## Exposing it here (an autoload) means world objects can resolve it via
## get_node_or_null("/root/NetworkManager").get_account_manager() instead of
## each feature re-instantiating its own backend.
##
## BACKEND SWAP (the one-line change when you commit to a provider): when
## AccountBackendConfig.is_live() is true, get_account_manager() uses
## AccountBackendHttp instead of MockAccountBackend. The consumer contract
## (duck-typed backend.call surface) is identical, so no feature code changes.
var account_manager: RefCounted = null


## Returns the live §27.10 account manager (creating + wiring the backend on
## first use). Uses the provider-agnostic HTTP adapter when the backend config
## is live; otherwise the in-process MockAccountBackend (guest-first, offline,
## behaviourally identical to before). Never returns null once _ready has run.
func get_account_manager() -> RefCounted:
	if account_manager == null:
		var am = AccountManager.new()
		if _backend_config() != null and _backend_config().is_live():
			var http = AccountBackendHttp.new()
			http.config = _backend_config()
			http.tree = self
			am.backend = http
		else:
			am.backend = AccountManager.MockAccountBackend.new()
		if local_profile != null:
			am.start_guest(local_profile)
		account_manager = am
	return account_manager


## Lazily-built backend config (empty/disabled by default — fill via
## set_from_dict() at deploy time once a provider is committed).
var _backend_cfg: RefCounted = null
func _backend_config():
	if _backend_cfg == null:
		_backend_cfg = AccountBackendConfig.new()
	return _backend_cfg


func _ready() -> void:
	var mp = multiplayer
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected_to_server)
	mp.connection_failed.connect(_on_connection_failed)
	mp.server_disconnected.connect(_on_server_disconnected)


# --- transport-agnostic factory (the single swap point) ----------------------
func _create_peer() -> ENetMultiplayerPeer:
	return ENetMultiplayerPeer.new()


func host(port: int = DEFAULT_PORT) -> void:
	var peer := _create_peer()
	var err := peer.create_server(port)
	if err != OK:
		push_error("NetworkManager.host: create_server failed (%d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	is_hosting = true
	_ensure_party()
	party.add_member(1, local_profile)   # server is always peer id 1


func join(address: String, port: int = DEFAULT_PORT) -> void:
	var peer := _create_peer()
	var err := peer.create_client(address, port)
	if err != OK:
		push_error("NetworkManager.join: create_client failed (%d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	is_hosting = false
	_ensure_party()


func disconnect_peer() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_hosting = false


func is_network_active() -> bool:
	var p = multiplayer.multiplayer_peer
	return p != null and p.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED


func _ensure_party() -> void:
	if party == null:
		party = Party.new()
		party.name = "Party"
		add_child(party)


# --- friend-code join (Q6): no server/relay needed --------------------------
func make_room_code(port: int = DEFAULT_PORT) -> String:
	return "%04d" % (port % 10000)


func resolve_room_code(code: String, address: String = "127.0.0.1") -> Dictionary:
	var port := DEFAULT_PORT
	if code.is_valid_int():
		port = code.to_int() % 10000
	return {"address": address, "port": port}


# --- Section 21.2 — ready-check + result delivery --------------------------
## Mark this peer ready (host records its own; clients tell the host via RPC).
func set_ready(ready: bool) -> void:
	if is_hosting:
		party.set_ready(1, ready)
		_replicate_party()
	else:
		rpc_id(1, "_receive_ready", ready)


## Host gate (requirement 4): only true once every member is ready. On success
## emits run_started so the host can begin the run/battle.
func try_start_run() -> bool:
	if not is_hosting or party == null:
		return false
	if not party.is_all_ready():
		return false
	run_started.emit()
	return true


## Host broadcasts an authoritative computed result to all clients.
func deliver_to_all(d: Dictionary) -> void:
	if is_hosting:
		rpc("_deliver_squad_result", d)


# --- Section 21.1 — Raid Boss ("Aether Wardens") ----------------------------
## Host starts a raid for the current party (reuses Party.MAX_MEMBERS cap and the
## connected member set from 21.2 — no duplicate partying). Rotation is explicit
## (weekly scheduler is out of scope for this slice). Returns the RaidBoss or null.
func start_raid(boss_id: String, rotation_index: int = 0, dungeon_manager = null) -> RaidBoss:
	if not is_hosting or party == null:
		return null
	if not party.members.size() >= 1:
		return null
	var id := boss_id
	if id.is_empty():
		id = RaidBoss.select_boss(rotation_index)
	raid_boss = RaidBoss.new(id, party.members.size(), null, dungeon_manager)
	var state := raid_boss.to_dict()
	_broadcast_raid_state(state)
	return raid_boss


## Submit a raid action (break_crystal | attack | tick_enrage). Clients RPC to the
## host; the host applies locally. `attacker_element` is the performer's element.
## `raw_damage` must already include the ElementMatrix multiplier (caller uses
## BattleCalculator.calculate_damage with the boss phase element as defender).
func submit_raid_action(action_type: String, attacker_element: int = -1, raw_damage: float = 0.0) -> void:
	if is_hosting:
		_apply_raid_action(action_type, attacker_element, raw_damage)
	else:
		rpc_id(1, "_receive_raid_action", action_type, int(attacker_element), float(raw_damage))


## Host: force-resolve the fight and emit each participant's reward drop.
## Deterministic given `rng` (injected). Each peer receives its OWN drop via RPC
## so duplicates never become dead loot (the §23 wallet converts dup cosmetics
## to +50% currency, which requires a nonzero currency base — hence currency is
## included, matching the approved C2 decision).
func finish_raid(rng = null) -> void:
	if not is_hosting or raid_boss == null:
		return
	if not raid_boss.is_cleared():
		return
	var boss_id := raid_boss.boss_id
	var dungeon_id := raid_boss.dungeon_id
	var phases: int = int(raid_boss.to_dict().get("phase_index", 0)) + 1
	var size := raid_boss.party_size
	var lck := party.get_combined_elements()
	for pid in party.members.keys():
		var drop := RaidRewards.roll_raid_drop(boss_id, dungeon_id, phases, size, lck, rng)
		if pid == 1:
			_apply_raid_reward(drop)
		else:
			rpc_id(int(pid), "_deliver_raid_reward", drop)
		# Section 21.3 bounty integration: every participant's raid counts toward
		# their guild contribution. The GuildManager autoload records it locally;
		# peers reconcile on the next guild sync (no new transport messages).
		var gm = get_node_or_null("/root/GuildManager")
		if gm != null:
			gm.record_raid_participation(str(pid))


# --- social API: preset phrases / emotes ONLY (Q7, no free text) ------------
func send_preset_phrase(phrase_id: int) -> void:
	if is_hosting:
		party.add_preset_phrase(1, phrase_id)
		_replicate_party()
	else:
		rpc_id(1, "_receive_preset_phrase", phrase_id)


func send_emote(emote_id: int) -> void:
	if is_hosting:
		party.add_emote(1, emote_id)
		_replicate_party()
	else:
		rpc_id(1, "_receive_emote", emote_id)


# --- RPCs (node lives at /root/NetworkManager on every peer) ----------------
@rpc("any_peer", "call_remote", "reliable")
func report_peer_verified(member_ids: Array, member_count: int) -> void:
	peer_verified.emit(member_ids, member_count)

@rpc("any_peer", "call_remote", "reliable")
func _receive_client_profile(p: Dictionary) -> void:
	if not is_hosting:
		return
	var pid: int = multiplayer.get_remote_sender_id()
	party.add_member(pid, PlayerProfile.from_dict(p))
	_replicate_party()


@rpc("authority", "call_remote", "reliable")
func _sync_party(p: Dictionary) -> void:
	if is_hosting:
		return
	party.from_dict(p)


@rpc("any_peer", "call_remote", "reliable")
func _receive_ready(ready: bool) -> void:
	if not is_hosting:
		return
	party.set_ready(multiplayer.get_remote_sender_id(), ready)
	_replicate_party()


@rpc("any_peer", "call_remote", "reliable")
func _receive_preset_phrase(phrase_id: int) -> void:
	if not is_hosting:
		return
	party.add_preset_phrase(multiplayer.get_remote_sender_id(), phrase_id)
	_replicate_party()


@rpc("any_peer", "call_remote", "reliable")
func _receive_emote(emote_id: int) -> void:
	if not is_hosting:
		return
	party.add_emote(multiplayer.get_remote_sender_id(), emote_id)
	_replicate_party()


@rpc("authority", "call_remote", "reliable")
func _deliver_squad_result(d: Dictionary) -> void:
	resonance_squad_result.emit(d)


func _replicate_party() -> void:
	rpc("_sync_party", party.to_dict())


# --- Section 21.1 RPC handlers ----------------------------------------------
@rpc("any_peer", "call_remote", "reliable")
func _receive_raid_action(action_type: String, attacker_element: int, raw_damage: float) -> void:
	if not is_hosting or raid_boss == null:
		return
	_apply_raid_action(action_type, attacker_element, raw_damage)


@rpc("authority", "call_remote", "reliable")
func _sync_raid_state(state: Dictionary) -> void:
	# Clients reconstruct the authoritative state; the host keeps its live instance.
	if is_hosting:
		return
	if raid_boss == null:
		raid_boss = RaidBoss.new(state.get("boss_id", ""), 1)
	raid_boss.from_dict(state)
	raid_state_updated.emit(state)


@rpc("authority", "call_remote", "reliable")
func _deliver_raid_reward(drop: Dictionary) -> void:
	_apply_raid_reward(drop)


## Host applies a raid action and re-broadcasts the resulting state. `result` is
## folded into the synced state so clients can SEE the outcome (e.g. "gate_closed")
## without re-simulating. This is what makes the gate causal over the network:
## a client breaking a crystal on the host is what opens the burst window both sides observe.
func _apply_raid_action(action_type: String, attacker_element: int, raw_damage: float) -> void:
	if raid_boss == null:
		return
	var res := {}
	match action_type:
		"break_crystal":
			res = {"kind": "break", "broke": raid_boss.break_crystal(attacker_element)}
		"attack":
			res = {"kind": "attack"}.merged(raid_boss.attempt_damage(attacker_element, raw_damage))
		"tick_enrage":
			res = {"kind": "tick", "enraged_now": raid_boss.tick_enrage()}
		_:
			res = {"kind": "unknown"}
	var state := raid_boss.to_dict()
	state["last_action"] = res
	_broadcast_raid_state(state)


func _broadcast_raid_state(state: Dictionary) -> void:
	# Authoritative: clients receive the state via the _sync_raid_state RPC; the
	# host emits locally too so its own gate logic observes the same transition.
	rpc("_sync_raid_state", state)
	raid_state_updated.emit(state)


func _apply_raid_reward(drop: Dictionary) -> void:
	# PlayerWallet is not an autoload; construct one and bank the drop in memory
	# (we deliberately do NOT save_progress() in the acceptance gate so the two
	# loopback processes don't clobber user://player_wallet.save — C3).
	var wallet := PlayerWallet.new()
	wallet.apply_drop(drop)
	raid_reward_received.emit(drop)


# --- signal forwarders ------------------------------------------------------
func _on_peer_connected(peer_id: int) -> void:
	peer_connected.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if is_hosting and party != null:
		party.remove_member(peer_id)
		_replicate_party()
	peer_disconnected.emit(peer_id)


func _on_connected_to_server() -> void:
	connected_to_server.emit()
	if local_profile != null:
		rpc_id(1, "_receive_client_profile", local_profile.to_dict())


func _on_connection_failed() -> void:
	connection_failed.emit()


func _on_server_disconnected() -> void:
	peer_disconnected.emit(1)


# --- Section 21.3 — Guild ("Aether Enclaves") -------------------------------
## The guild is LOCAL + MERGE (no always-on server in the P2P model). These RPCs
## implement the reconcile step: the host's GuildManager is the merge hub while a
## session is live; each peer keeps its own persisted copy (GuildData) otherwise.
## GuildManager (autoload) owns the actual state; NetworkManager only carries
## dictionaries between peers so the two processes can converge their views.

## A peer reports its local guild state to the host for merging. `guild_dict` is a
## GuildData.to_dict(); `contributions` is the sender's own per-member activity the
## host should fold in. Clients send; host merges into its GuildManager.
func submit_guild_state(guild_dict: Dictionary, contributions: Dictionary) -> void:
	if is_hosting:
		_apply_guild_state(guild_dict, contributions)
	else:
		rpc_id(1, "_receive_guild_state", guild_dict, contributions)


## Host pushes the merged, authoritative guild view back to every peer.
func sync_guild_state(guild_dict: Dictionary) -> void:
	if is_hosting:
		rpc("_sync_guild_state", guild_dict)


@rpc("any_peer", "call_remote", "reliable")
func _receive_guild_state(guild_dict: Dictionary, contributions: Dictionary) -> void:
	if not is_hosting:
		return
	_apply_guild_state(guild_dict, contributions)


@rpc("authority", "call_remote", "reliable")
func _sync_guild_state(guild_dict: Dictionary) -> void:
	if is_hosting:
		return
	guild_state_updated.emit(guild_dict)


func _apply_guild_state(guild_dict: Dictionary, contributions: Dictionary) -> void:
	# Delegated to GuildManager (autoload) so NetworkManager stays free of the
	# guild data model. Safe no-op if GuildManager isn't loaded (e.g. some tests).
	# The merge itself does NOT re-propagate; we broadcast the single merged view
	# ONLY when the merge actually changed something, which keeps the RPC count
	# bounded (no infinite resync storm across the P2P mesh).
	var gm = get_node_or_null("/root/GuildManager")
	if gm == null:
		return
	var changed: bool = gm.on_peer_guild_received(guild_dict, contributions)
	if changed:
		sync_guild_state(gm.get_current_guild_dict())


# --- Section 21.4 — generalized channeled state-merge transport (guild + bond) -
# Reuses the SAME RPC pair for every Section 21 local+merge system instead of
# spawning a second persistence/RPC stack. `channel` is "guild" or "bond"; the
# host routes the received dict to the matching manager, which merges and (only on
# change) triggers the single broadcast back out. Clients receive via the
# per-channel signal (guild_state_updated / bond_state_updated).
signal bond_state_updated(state: Dictionary)


func submit_state(channel: String, dict: Dictionary) -> void:
	if is_hosting:
		_apply_state(channel, dict)
	else:
		rpc_id(1, "_receive_state", channel, dict)


func sync_state(channel: String, dict: Dictionary) -> void:
	if is_hosting:
		rpc("_sync_state", channel, dict)


@rpc("any_peer", "call_remote", "reliable")
func _receive_state(channel: String, dict: Dictionary) -> void:
	if not is_hosting:
		return
	_apply_state(channel, dict)


@rpc("authority", "call_remote", "reliable")
func _sync_state(channel: String, dict: Dictionary) -> void:
	if is_hosting:
		return
	if channel == "guild":
		guild_state_updated.emit(dict)
	elif channel == "bond":
		bond_state_updated.emit(dict)


func _apply_state(channel: String, dict: Dictionary) -> void:
	if channel == "guild":
		var gm = get_node_or_null("/root/GuildManager")
		if gm == null:
			return
		var changed: bool = gm.on_peer_guild_received(dict, {})
		if changed:
			sync_state("guild", gm.get_current_guild_dict())
	elif channel == "bond":
		var bm = get_node_or_null("/root/BondManager")
		if bm == null:
			return
		# Always re-broadcast the host's canonical view after a peer sync. The
		# merge may be a no-op (peer had lower data), but the peer still needs the
		# host's higher view to converge. Safe: clients reconcile silently and
		# never resubmit, so this cannot become an RPC storm.
		bm.on_peer_bond_received(dict)
		sync_state("bond", bm.get_current_bond_dict())
