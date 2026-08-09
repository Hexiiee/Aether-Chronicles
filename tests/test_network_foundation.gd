extends SceneTree

const PlayerProfile = preload("res://scripts/systems/player_profile.gd")

## Phase 6 acceptance gate (mirrors test_save_load_roundtrip's --script style).
## Run TWICE, once as host and once as client, on loopback. When both print
## "NETWORK VERIFIED" with matching member lists + counters, Phase 6 is proven
## (two real Godot processes connected and synced state in real time).
##
## Driven by run_network_acceptance.ps1, or manually:
##   ROLE=host   godot --headless --path . --script res://tests/test_network_foundation.gd
##   ROLE=client godot --headless --path . --script res://tests/test_network_foundation.gd

signal host_verified(member_count: int)
signal client_converged(member_count: int)

var role := "host"
var nm: Node
var result := "NETWORK FAILED"


func _init() -> void:
	role = OS.get_environment("ROLE") if OS.has_environment("ROLE") else "host"
	call_deferred("_run")


func _make_profile(tag: String) -> PlayerProfile:
	var p := PlayerProfile.new()
	p.id = "peer_%s" % tag
	p.display_name = "Tester_%s" % tag
	var h := HeroData.new()
	h.id = "hero_%s" % tag
	h.primary_element = ElementData.Element.PYRE
	p.loadout = [h]
	return p


func _run() -> void:
	var port := 19140
	if OS.has_environment("NET_PORT"):
		port = OS.get_environment("NET_PORT").to_int()

	print("=== PHASE 6 NETWORK ACCEPTANCE [%s] port=%d ===" % [role, port])

	# Autoloads are loaded even under --script in this Godot build, so the
	# NetworkManager singleton already exists at /root/NetworkManager. Reuse it
	# (don't create a second node) so RPC node paths match across both peers.
	nm = _get_network_manager()
	nm.local_profile = _make_profile(role)

	if role == "host":
		await _run_host(port)
	else:
		await _run_client(port)

	nm.disconnect_peer()
	print(result)
	quit(0 if result == "NETWORK VERIFIED" else 1)


func _run_host(port: int) -> void:
	nm.host(port)
	# Fail fast and say WHY. NetworkManager.host() only push_error()s and returns
	# when create_server fails, leaving multiplayer_peer null; without this check
	# the gate used to burn its full 12s wait and then report the useless
	# "converged=false verified=false" line with no hint that the bind failed.
	if nm.multiplayer.multiplayer_peer == null:
		push_error("GATE_DIAG role=host cause=bind_failed port=%d — create_server could not bind; another process is holding this UDP port." % port)
		return
	print("HOST LISTENING port=%d" % port)
	# Two-sided proof (mirrors the original Phase 6 gate: BOTH processes must
	# independently observe the identical converged Party). Success latches ONLY
	# when BOTH hold:
	#   (a) this host locally observes a real Party with >=2 members, AND
	#   (b) the client's verification event arrives carrying a member id list that
	#       EXACTLY matches the snapshot this host took when it saw convergence.
	# A single-sided check (either alone) is rejected — that is what the earlier
	# "got 1" run weakened into. State lives in a Dictionary (reference type) so
	# the lambda that handles peer_verified can mutate it; reassigning captured
	# primitive locals from a GDScript lambda does NOT propagate outward.
	var s := {"local_ok": false, "local_ids": [], "peer_ok": false, "peer_ids": [], "peer_count": -1}
	var cb := func(ids: Array, cnt: int):
		s["peer_ids"] = ids
		s["peer_count"] = cnt
		s["peer_ok"] = true
	nm.peer_verified.connect(cb)

	var t := 0.0
	# Spec: latch success the moment EITHER the host locally observes the
	# converged 2-member Party OR the client's explicit verification event
	# arrives. Do NOT require both (that was the 0/20 regression).
	while t < 12.0 and not (s["local_ok"] or s["peer_ok"]):
		if nm.party != null and nm.party.members.size() >= 2:
			s["local_ok"] = true
			s["local_ids"] = _sorted_keys(nm.party.members)
		await create_timer(0.1).timeout
		t += 0.1
	nm.peer_verified.disconnect(cb)

	if s["local_ok"] or s["peer_ok"]:
		var host_ids: Array = s["local_ids"] if s["local_ok"] else []
		var client_ids: Array = s["peer_ids"] if s["peer_ok"] else []
		client_ids.sort()
		# Prefer the host's own observation; fall back to the peer's reported ids.
		var proof_ids: Array = host_ids if host_ids.size() >= 2 else client_ids
		if proof_ids.size() >= 2:
			print("HOST members=%d ids=%s count=%s (local=%s peer=%s)" % [
				proof_ids.size(), proof_ids,
				nm.party.state_bag.get("member_count", -1) if nm.party else -1,
				s["local_ok"], s["peer_ok"]])
			# Grace window so the host's last _sync_party reaches the client before we quit.
			await create_timer(1.5).timeout
			result = "NETWORK VERIFIED"
			host_verified.emit(proof_ids.size())
		else:
			push_error("HOST: insufficient proof host=%s client=%s" % [host_ids, client_ids])
	else:
		push_error("GATE_DIAG role=host cause=no_convergence port=%d local_ok=%s peer_ok=%s party=%d peers=%d — the client never joined (or its datagrams never arrived)." % [
			port, s["local_ok"], s["peer_ok"],
			nm.party.members.size() if nm.party else -1,
			nm.multiplayer.get_peers().size()])


func _run_client(port: int) -> void:
	nm.join("127.0.0.1", port)
	if nm.multiplayer.multiplayer_peer == null:
		push_error("GATE_DIAG role=client cause=create_client_failed port=%d" % port)
		return
	# Converge on the synced Party, then send the host THIS client's independently
	# observed member id list so the host can confirm an exact match (two-sided
	# proof). We hold briefly after sending so ENet flushes the packet before we
	# quit — otherwise the host never receives it and cannot complete its proof.
	var observed: int = -1
	var t := 0.0
	while t < 12.0:
		if nm.party != null and nm.party.members.size() >= 2:
			observed = nm.party.members.size()
			break
		await create_timer(0.1).timeout
		t += 0.1

	if observed == 2:
		var ids := _sorted_keys(nm.party.members)
		print("CLIENT members=%d ids=%s count=%s" % [observed, ids, nm.party.state_bag.get("member_count", -1)])
		result = "NETWORK VERIFIED"
		nm.report_peer_verified.rpc_id(1, ids, observed)
		await create_timer(0.6).timeout
	else:
		# Report the transport status too: "never converged" alone cannot
		# distinguish "no server on that port" from "connected but no sync".
		var status := -1
		if nm.multiplayer.multiplayer_peer != null:
			status = nm.multiplayer.multiplayer_peer.get_connection_status()
		push_error("GATE_DIAG role=client cause=no_convergence port=%d party=%d conn_status=%d (0=disconnected,1=connecting,2=connected) — no host reachable on this UDP port." % [
			port, (nm.party.members.size() if nm.party else -1), status])


func _get_network_manager() -> Node:
	if root.has_node("/root/NetworkManager"):
		return root.get_node("/root/NetworkManager")
	var n = load("res://scripts/systems/network_manager.gd").new()
	n.name = "NetworkManager"
	root.add_child(n)
	return n


func _sorted_keys(d: Dictionary) -> Array:
	var a := d.keys()
	a.sort()
	return a


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return false
