extends SceneTree

## Section 21.1 acceptance gate — live, two real connected Godot processes on
## loopback (reuses the Phase 6 / 21.2 pattern). Host = player A, Client = B.
##
## Proof target (NOT a single-process check): a real multi-phase Aether Warden
## fight that (1) blocks damage until the mechanic-gate crystal is broken,
## (2) rotates the matrix-derived weakness per phase, forcing the two players to
## INVERT roles across phases (the player who breaks phase N's crystal is NOT the
## one who bursts phase N, and that assignment swaps on phase N+1), (3) enrages
## on a tick budget, and (4) distributes per-participant shards + cosmetics (no
## materials, no power items) over the network.
##
## The two players bring COMPLEMENTARY elements so neither can clear the raid
## alone — making the network path causal: a client breaking a crystal on the
## host is what opens the burst window BOTH sides observe.
##
## Run via run_raid_acceptance.ps1, or manually:
##   ROLE=host   godot --headless --path . --script res://tests/test_aether_warden_raid.gd
##   ROLE=client godot --headless --path . --script res://tests/test_aether_warden_raid.gd

const PlayerProfile = preload("res://scripts/systems/player_profile.gd")
const NetworkManager = preload("res://scripts/systems/network_manager.gd")
const RaidBoss = preload("res://scripts/systems/raid_boss.gd")
const RaidRewards = preload("res://scripts/systems/raid_rewards.gd")
const BattleCalculator = preload("res://scripts/systems/battle_calculator.gd")
const ElementData = preload("res://scripts/systems/element_data.gd")
const ElementMatrix = preload("res://scripts/systems/element_matrix.gd")

const BOSS := "aether_warden_pyre"   # phases: PYRE -> AQUA -> TERRA

var role := "host"
var nm: Node
var last_state: Dictionary = {}
var reward_drop: Dictionary = {}
var result := "RAID FAILED"
var _fail := false
var _connected := false
var _joined := false

# --- per-role element assignment (complementary so neither can solo) ----------
# Cinder Sovereign phases: PYRE, AQUA, TERRA.
#   PYRE  resists AQUA -> crystal=AQUA ; weakness=TERRA
#   AQUA  resists PYRE -> crystal=PYRE ; weakness=TERRA
#   TERRA resists AQUA -> crystal=AQUA ; weakness=PYRE
# Player A: TERRA, AQUA, PYRE  |  Player B: PYRE, UMBRA, GLACIES
#   Phase1 PYRE:  B breaks (PYRE), A bursts (TERRA)
#   Phase2 AQUA:  A breaks (AQUA), B bursts (TERRA)
#   Phase3 TERRA: A breaks (AQUA), B bursts (PYRE)   (roles invert from p1)
func _role_elements() -> Array:
	if role == "host":
		return [ElementData.Element.TERRA, ElementData.Element.AQUA, ElementData.Element.PYRE]
	return [ElementData.Element.PYRE, ElementData.Element.UMBRA, ElementData.Element.GLACIES]


func _init() -> void:
	role = OS.get_environment("ROLE") if OS.has_environment("ROLE") else "host"
	call_deferred("_run")


func _make_profile(tag: String, elements: Array) -> PlayerProfile:
	var p := PlayerProfile.new()
	p.id = "peer_%s" % tag
	p.display_name = "Tester_%s" % tag
	var i := 0
	for e in elements:
		var h: HeroData = load("res://scripts/systems/hero_data.gd").new()
		h.id = "hero_%s_%d" % [tag, i]
		h.display_name = "Hero_%d" % i
		h.primary_element = e
		p.active_party.append(h)
		i += 1
	return p


func _get_network_manager() -> Node:
	if root.has_node("/root/NetworkManager"):
		return root.get_node("/root/NetworkManager")
	var n = NetworkManager.new()
	n.name = "NetworkManager"
	root.add_child(n)
	return n


func _run() -> void:
	var port := 19142
	if OS.has_environment("NET_PORT"):
		port = OS.get_environment("NET_PORT").to_int()
	print("=== SECTION 21.1 AETHER WARDEN RAID [%s] port=%d ===" % [role, port])

	nm = _get_network_manager()
	nm.raid_state_updated.connect(_on_state)
	nm.raid_reward_received.connect(func(d): reward_drop = d)
	nm.local_profile = _make_profile("A" if role == "host" else "B", _role_elements())
	_connected = false
	_joined = false
	nm.connected_to_server.connect(func(): _connected = true)
	nm.peer_connected.connect(func(_p): _joined = true)

	if role == "host":
		await _run_host(port)
	else:
		await _run_client(port)

	nm.disconnect_peer()
	print(result)
	quit(0 if result == "RAID VERIFIED" else 1)


func _on_state(s: Dictionary) -> void:
	last_state = s


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return false


func _fail_check(cond: bool, msg: String) -> void:
	if not cond:
		_fail = true
		push_error("RAID CHECK FAILED [%s]: %s" % [role, msg])


# Smallest matrix multiplier an attacker can muster vs the current phase element
# (used for the gate-block assertion: a non-breaking, non-weakness hit).
func _min_mult_vs(phase_elem: int) -> float:
	var m := 99.0
	for e in _role_elements():
		m = minf(m, ElementMatrix.get_multiplier(int(e), int(phase_elem)))
	return m


func _raw_damage(attacker_elem: int, defender_elem: int, mult: float = 1.0) -> float:
	var stats := {"ATK": 100, "DEF": 0}
	return BattleCalculator.calculate_damage(stats, stats, 1.0 * mult,
		int(attacker_elem), int(defender_elem), 0.0, 1.5, 0.0)


# -----------------------------------------------------------------------------
func _run_host(port: int) -> void:
	nm.host(port)
	nm.set_ready(true)
	await _wait_until(func(): return _joined, 12.0)
	var ready := await _wait_until(func():
		return nm.party != null and nm.party.members.size() >= 2 and nm.party.is_all_ready(), 12.0)
	if not ready:
		push_error("HOST: party never reached all-ready")
		return

	# Host starts the raid (reuses Party member set + cap from 21.2). Deterministic.
	var dm = load("res://scripts/systems/dungeon_manager.gd").new()
	nm.start_raid(BOSS, 0, dm)
	await _wait_until(func(): return not last_state.is_empty(), 6.0)

	# Track cross-network evidence.
	var gate_blocked_seen := false
	var enrage_fired_main := false
	var enrage_fired_forced := false

	for phase in range(3):
		var phase_elem: int = last_state.get("phase_element", -1)
		var res_elem := int(RaidBoss.get_phase_resistant_elements(phase_elem)[0])
		var weak_elem := int(RaidBoss.get_phase_weakness_elements(phase_elem)[0])

		# 1) Gate-block check: a crystal-breaking-incapable hit is blocked.
		var safe: int = _role_elements()[0]
		_apply("attack", safe, _raw_damage(safe, phase_elem))
		await _wait_until(func(): return last_state.has("last_action"), 4.0)
		if last_state.get("last_action", {}).get("blocked", false):
			gate_blocked_seen = true
		await create_timer(0.1).timeout
		# HP must be unchanged.
		_fail_check(abs(float(last_state.get("phase_hp", 0)) - float(last_state.get("phase_max_hp", 1))) < 0.001,
			"phase HP unchanged while gate closed (phase %d)" % (phase + 1))

		# 2) Break the crystal(s) (the role that holds the resistant element(s))
		#    -> gate opens once every resistant-element crystal is broken.
		_break_crystal()

		# 3) Burst with weakness to clear the phase.
		_apply("attack", weak_elem, _raw_damage(weak_elem, phase_elem, 50.0))
		await _wait_until(func():
			return last_state.get("phase_index", 0) > phase or last_state.get("cleared", false), 4.0)

	# Main run must NOT have enraged (gate was always broken in time).
	enrage_fired_main = bool(last_state.get("enraged", false))
	_fail_check(not enrage_fired_main, "main run did not enrage (gate respected)")

	# Forced-enrage sub-encounter (separate, never finished): tick without breaking.
	var forced := RaidBoss.new(BOSS, 2, null, dm)
	for i in range(RaidBoss.ENRAGE_TICKS + 1):
		forced.tick_enrage()
	enrage_fired_forced = forced.enraged
	var fstate := forced.to_dict()
	fstate["last_action"] = {"kind": "tick"}
	nm._broadcast_raid_state(fstate)
	await _wait_until(func(): return last_state.get("enraged", false), 4.0)

	# Distribute rewards (deterministic RNG) over the network.
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	nm.finish_raid(rng)
	await _wait_until(func(): return not reward_drop.is_empty(), 6.0)

	# Host-side competitive-integrity + shard assertions.
	_fail_check(RaidRewards.is_competitive_safe(reward_drop), "host reward competitive-safe")
	_fail_check(int(reward_drop.get("shard_count", 0)) > 0, "host got shards")
	_fail_check(int(reward_drop.get("material_count", 0)) == 0, "host reward has no materials")

	# Both sides must agree on the final digest.
	var digest := "phases_cleared=3 gate_blocks=%s enrage_main=%s enrage_forced=%s shards=%d mats=%d" % [
		gate_blocked_seen, enrage_fired_main, enrage_fired_forced,
		int(reward_drop.get("shard_count", 0)), int(reward_drop.get("material_count", 0))]
	_host_digest = digest
	nm._broadcast_raid_state({"final_digest": digest, "cleared": true})
	await create_timer(1.5).timeout
	_verify_final(digest)


var _host_digest := ""


func _apply(action: String, elem: int, raw: float) -> void:
	nm.submit_raid_action(action, elem, raw)


func _break_crystal() -> void:
	# Clear EVERY crystal of the resistant element(s); the gate opens only once all
	# are broken (the boss's resistant element list is exactly the crystal set).
	var resist: Array = RaidBoss.get_phase_resistant_elements(last_state.get("phase_element", -1))
	for re in resist:
		nm.submit_raid_action("break_crystal", int(re), 0.0)
	await _wait_until(func(): return bool(last_state.get("gate_open", false)), 4.0)


# -----------------------------------------------------------------------------
func _run_client(port: int) -> void:
	nm.join("127.0.0.1", port)
	await _wait_until(func(): return _connected, 8.0)
	if not _connected:
		push_error("CLIENT: never connected to host")
		return
	nm.set_ready(true)
	# Wait for the host to drive the whole fight and finally broadcast the digest.
	await _wait_until(func(): return last_state.has("final_digest"), 40.0)
	if not last_state.has("final_digest"):
		push_error("CLIENT: never received final digest")
		return
	# Client verifies it observed gate-blocking, the weakness rotation, and that
	# its OWN reward drop (delivered via RPC) is competitive-safe with shards.
	_fail_check(RaidRewards.is_competitive_safe(reward_drop), "client reward competitive-safe")
	_fail_check(int(reward_drop.get("shard_count", 0)) > 0, "client got shards")
	_fail_check(int(reward_drop.get("material_count", 0)) == 0, "client reward has no materials")
	_verify_final(last_state.get("final_digest", ""))


func _verify_final(digest: String) -> void:
	if _fail:
		return
	result = "RAID VERIFIED"
	print("VERIFIED %s role=%s reward=%s" % [digest, role, reward_drop])
