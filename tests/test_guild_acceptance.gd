extends SceneTree

const GuildManagerScript := preload("res://scripts/systems/guild_manager.gd")

# Phase 6 (Section 21.3) live two-process gate. Mirrors
# test_network_foundation.gd: runs once as host, once as client, on loopback.
# Proves (a) two real Godot processes converge their guild views over RPC and
# (b) the merge/reconcile loop-avoidance holds — if reconcile re-submitted, the
# RPC storm would hang the process past the timeout, so VERIFIED implies no loop.
#
# Driven by run_guild_acceptance.ps1, or manually:
#   ROLE=host   godot --headless --path . --script res://tests/test_guild_acceptance.gd
#   ROLE=client godot --headless --path . --script res://tests/test_guild_acceptance.gd

var role := "host"
var nm: Node
var gm: Node
var result := "GUILD FAILED"
const FOUNDER := "host_peer"
const GUILD_NAME := "Loop Enclave"


func _init() -> void:
	role = OS.get_environment("ROLE") if OS.has_environment("ROLE") else "host"
	call_deferred("_run")


func _run() -> void:
	# Hard ceiling so a mis-invoked single-process run (this gate needs a host
	# AND a client on loopback) can never wedge the harness at its 300 s backstop.
	# The two-process driver (run_guild_acceptance.ps1) completes in well under a
	# minute; anything longer means the companion process never showed up.
	var watchdog := create_timer(60.0)
	watchdog.timeout.connect(func():
		printerr("GUILD ACCEPTANCE WATCHDOG: forced quit after 60s (companion process missing?)")
		quit(2)
	)

	var port := 19141
	if OS.has_environment("NET_PORT"):
		port = OS.get_environment("NET_PORT").to_int()
	print("=== PHASE 6 GUILD ACCEPTANCE [%s] port=%d ===" % [role, port])

	nm = _get_network_manager()
	gm = _get_guild_manager()
	# In-memory only: two processes must not clobber the same user:// guild save.
	gm.persist_enabled = false

	if role == "host":
		await _run_host(port)
	else:
		await _run_client(port)

	nm.disconnect_peer()
	print(result)
	print("MERGE_COUNT=%d RECONCILE_COUNT=%d" % [gm.merge_count, gm.reconcile_count])
	quit(0 if result == "GUILD VERIFIED" else 1)


func _run_host(port: int) -> void:
	nm.local_profile = _make_profile("host_peer", "Host")
	nm.host(port)
	gm.set_local_profile_id("host_peer")
	gm.create_guild(FOUNDER, GUILD_NAME, "Host")
	# host earns its own activity so the merged view is non-trivial
	gm.record_dungeon_clear("host_peer")

	var ok := await _wait_until(func(): return gm.current != null and gm.get_member_count() >= 2 and gm.get_member_contributions("host_peer") >= 10, 12.0)
	if ok:
		print("HOST digest: %s" % gm.digest())
		print("HOST bob_contrib=%d" % gm.get_member_contributions("client_peer"))
		await create_timer(1.5).timeout
		result = "GUILD VERIFIED"
	else:
		push_error("HOST: guild never converged (members=%d)" % gm.get_member_count())


func _run_client(port: int) -> void:
	nm.local_profile = _make_profile("client_peer", "Client")
	nm.join("127.0.0.1", port)
	# Wait until connected, then join the SAME deterministic guild & add activity.
	var connected := await _wait_until(func(): return nm.is_network_active() and not nm.is_hosting, 12.0)
	if not connected:
		push_error("CLIENT: never connected to host")
		return
	gm.set_local_profile_id("client_peer")
	var gid := GuildManagerScript.make_guild_id(FOUNDER, GUILD_NAME)
	gm.join_guild(gid, FOUNDER, "client_peer", "Client")
	for i in 3:
		gm.record_dungeon_clear("client_peer")

	# Converge: host folds our delta + broadcasts; we reconcile to >=2 members.
	var ok := await _wait_until(func(): return gm.current != null and gm.get_member_count() >= 2, 12.0)
	if ok:
		print("CLIENT digest: %s" % gm.digest())
		print("CLIENT bob_contrib=%d treasury=%d pending=%s" % [
			gm.get_member_contributions("client_peer"), gm.current.treasury, gm._pending])
		result = "GUILD VERIFIED"
	else:
		push_error("CLIENT: guild never converged (members=%d)" % (gm.current.member_count() if gm.current else -1))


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


func _get_guild_manager() -> Node:
	if root.has_node("/root/GuildManager"):
		return root.get_node("/root/GuildManager")
	var n = load("res://scripts/systems/guild_manager.gd").new()
	n.name = "GuildManager"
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
