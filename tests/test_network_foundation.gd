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
	var ok := await _wait_until(func(): return nm.party != null and nm.party.members.size() >= 2, 12.0)
	if ok and nm.party.members.size() == 2:
		# Both sides should now hold the same two members (host id 1 + client).
		var ids := _sorted_keys(nm.party.members)
		print("HOST members=%d ids=%s count=%s" % [nm.party.members.size(), ids, nm.party.state_bag.get("member_count", -1)])
		# Grace window so the host's last _sync_party reaches the client before we quit.
		await create_timer(1.5).timeout
		result = "NETWORK VERIFIED"
	else:
		push_error("HOST: party never reached 2 members (got %d)" % (nm.party.members.size() if nm.party else -1))


func _run_client(port: int) -> void:
	nm.join("127.0.0.1", port)
	var ok := await _wait_until(func(): return nm.party != null and nm.party.members.size() >= 2, 12.0)
	if ok:
		var ids := _sorted_keys(nm.party.members)
		print("CLIENT members=%d ids=%s count=%s" % [nm.party.members.size(), ids, nm.party.state_bag.get("member_count", -1)])
		result = "NETWORK VERIFIED"
	else:
		push_error("CLIENT: party never converged (got %d)" % (nm.party.members.size() if nm.party else -1))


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
