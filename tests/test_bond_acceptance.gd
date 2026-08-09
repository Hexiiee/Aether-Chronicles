extends SceneTree

const BondManagerScript := preload("res://scripts/systems/bond_manager.gd")
const BondData := preload("res://scripts/systems/bond_data.gd")

# Phase 6 (Section 21.4) live two-process gate. Run as host + client on loopback.
# Proves: a Couple bond FORMS, LEVELS via real co-op activity, and PERSISTS/MERGES
# across a disconnect+reconnect — same bar as the guild gate. The bounded co-op-only
# resolver is unit-tested separately; here we exercise the live merge/loop-avoidance.
#
#   ROLE=host   godot --headless --path . --script res://tests/test_bond_acceptance.gd
#   ROLE=client godot --headless --path . --script res://tests/test_bond_acceptance.gd

var role := "host"
var nm: Node
var bm: Node
var result := "BOND FAILED"
const ALICE := "host_peer"
const BOB := "client_peer"


func _init() -> void:
	role = OS.get_environment("ROLE") if OS.has_environment("ROLE") else "host"
	call_deferred("_run")


func _run() -> void:
	var port := 19142
	if OS.has_environment("NET_PORT"):
		port = OS.get_environment("NET_PORT").to_int()
	print("=== PHASE 6 BOND ACCEPTANCE [%s] port=%d ===" % [role, port])

	nm = _get_network_manager()
	bm = _get_bond_manager()
	bm.persist_enabled = false
	if OS.has_environment("BOND_PERSIST") and OS.get_environment("BOND_PERSIST") == "false":
		bm.persist_enabled = false

	if role == "host":
		await _run_host(port)
	else:
		await _run_client(port)

	nm.disconnect_peer()
	print(result)
	print("MERGE_COUNT=%d RECONCILE_COUNT=%d" % [bm.merge_count, bm.reconcile_count])
	quit(0 if result == "BOND VERIFIED" else 1)


func _run_host(port: int) -> void:
	nm.local_profile = _make_profile(ALICE, "Alice")
	nm.host(port)
	bm.set_local_profile_id(ALICE)
	var bid := BondManagerScript.make_bond_id([ALICE, BOB], BondData.Type.COUPLE)
	bm.create_bond(BondData.Type.COUPLE, ALICE, [BOB], 1)
	for i in 4:
		bm.record_coop_clear(bid, ALICE)   # 4 clears -> 100 xp -> level 2

	# Wait for the client to connect, form the same bond, and converge to L2.
	#
	# The two waits below are load-bearing and must come FIRST. The host's own 4
	# clears already put ITS copy of the bond at level 2, so the level check
	# alone is satisfied by purely local state and fired on the very first poll:
	# the host then tore the session down and re-hosted before the client had
	# even finished booting, and the client could never reach L2. That made the
	# gate a timing coin-flip -- it passed when run alone and failed when run
	# back-to-back with the other gates, where CPU contention slows the client.
	# So require real evidence of the peer before proceeding:
	#   1. a peer is actually connected, and
	#   2. that peer's bond state has been merged into ours (merge_count),
	#      which can only happen after the client created its bond and pushed.
	var peer_joined := await _wait_until(func(): return nm.multiplayer.get_peers().size() >= 1, 20.0)
	if not peer_joined:
		push_error("HOST: no client ever connected (peers=%d)" % nm.multiplayer.get_peers().size())
		return
	var merged := await _wait_until(func(): return bm.merge_count >= 1, 20.0)
	if not merged:
		push_error("HOST: client bond state never merged (merge_count=%d)" % bm.merge_count)
		return
	# Let the merged result propagate back to the client before we disconnect.
	await create_timer(0.5).timeout

	var ok := await _wait_until(func(): return bm.bond_count() >= 1 and bm.get_bond_level(bid) >= 2, 15.0)
	if not ok:
		push_error("HOST: bond never converged (count=%d lvl=%d)" % [bm.bond_count(), bm.get_bond_level(bid)])
		return

	# disconnect + reconnect: bond must survive in memory and keep leveling
	var lvl_before: int = bm.get_bond_level(bid)
	nm.disconnect_peer()
	await create_timer(1.0).timeout
	nm.host(port)
	for i in 4:
		bm.record_coop_clear(bid, ALICE)   # +100 xp -> 200 xp -> level 3
	var ok2 := await _wait_until(func(): return bm.get_bond_level(bid) >= 3, 15.0)
	if not ok2:
		push_error("HOST: bond did not persist/level across reconnect (lvl=%d)" % bm.get_bond_level(bid))
		return
	if lvl_before < 2:
		push_error("HOST: bond level did not persist across disconnect")
		return

	print("HOST bond: %s" % bm.bonds[bid].digest())
	await create_timer(1.0).timeout
	result = "BOND VERIFIED"


func _run_client(port: int) -> void:
	nm.local_profile = _make_profile(BOB, "Bob")
	nm.join("127.0.0.1", port)
	var connected := await _wait_until(func(): return nm.is_network_active() and not nm.is_hosting, 12.0)
	if not connected:
		push_error("CLIENT: never connected")
		return
	bm.set_local_profile_id(BOB)
	var bid := BondManagerScript.make_bond_id([ALICE, BOB], BondData.Type.COUPLE)
	bm.create_bond(BondData.Type.COUPLE, BOB, [ALICE], 1)
	bm.record_coop_clear(bid, BOB)
	bm.record_coop_clear(bid, BOB)   # 2 clears -> 50 xp -> level 1

	var ok := await _wait_until(func(): return bm.bond_count() >= 1 and bm.get_bond_level(bid) >= 2, 15.0)
	if not ok:
		push_error("CLIENT: bond never converged (count=%d lvl=%d)" % [bm.bond_count(), bm.get_bond_level(bid)])
		return

	# reconnect (host drops + re-hosts); bond stays in memory and re-merges to L3.
	await _wait_until(func(): return not nm.is_network_active(), 15.0)
	nm.join("127.0.0.1", port)
	await _wait_until(func(): return nm.is_network_active(), 12.0)
	var ok2 := await _wait_until(func(): return bm.get_bond_level(bid) >= 3, 15.0)
	if not ok2:
		push_error("CLIENT: bond did not survive reconnect (lvl=%d)" % bm.get_bond_level(bid))
		return

	print("CLIENT bond: %s" % bm.bonds[bid].digest())
	result = "BOND VERIFIED"


func _make_profile(pid: String, name: String):
	var p = load("res://scripts/systems/player_profile.gd").new()
	p.id = pid
	p.display_name = name
	return p


func _get_network_manager() -> Node:
	if root.has_node("/root/NetworkManager"):
		return root.get_node("/root/NetworkManager")
	var n = load("res://scripts/systems/network_manager.gd").new()
	n.name = "NetworkManager"
	root.add_child(n)
	return n


func _get_bond_manager() -> Node:
	if root.has_node("/root/BondManager"):
		return root.get_node("/root/BondManager")
	var n = load("res://scripts/systems/bond_manager.gd").new()
	n.name = "BondManager"
	root.add_child(n)
	return n


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return false
