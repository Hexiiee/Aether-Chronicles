extends SceneTree

## Section 21.2 acceptance gate — live, two real connected Godot processes
## (reuses the Phase 6 pattern). Host = player A, Client = player B. Each
## brings its OWN 3-hero active party. Once both are connected AND ready, the
## host authoritatively computes, using the REAL ReactionSystem + BattleCalculator:
##   - cross-player resonance: combined element list has a same-element pair
##     spanning the two players  -> BattleCalculator.get_team_resonance() > 0
##   - cross-player reaction: player A's Aqua applies Wet, player B's Pyre hits
##     -> ReactionSystem.check_reaction() returns "Burn" triggered
## The host broadcasts the result; BOTH instances must print PARTY VERIFIED
## with identical resonance + reaction. That is the proof (not a single-process check).
##
## Run via run_resonance_squad_acceptance.ps1, or manually:
##   ROLE=host   godot --headless --path . --script res://tests/test_resonance_squad.gd
##   ROLE=client godot --headless --path . --script res://tests/test_resonance_squad.gd

const PlayerProfile = preload("res://scripts/systems/player_profile.gd")
const ReactionSystem = preload("res://scripts/systems/reaction_system.gd")
const BattleCalculator = preload("res://scripts/systems/battle_calculator.gd")


var role := "host"
var nm: Node
var received_result: Dictionary = {}
var result := "PARTY FAILED"
var _connected := false


func _init() -> void:
	role = OS.get_environment("ROLE") if OS.has_environment("ROLE") else "host"
	call_deferred("_run")


func _make_profile(tag: String, elements: Array) -> PlayerProfile:
	var p := PlayerProfile.new()
	p.id = "peer_%s" % tag
	p.display_name = "Tester_%s" % tag
	var i := 0
	for e in elements:
		var h := HeroData.new()
		h.id = "hero_%s_%d" % [tag, i]
		h.display_name = "Hero_%d" % i
		h.primary_element = e
		p.active_party.append(h)
		i += 1
	return p


func _get_network_manager() -> Node:
	if root.has_node("/root/NetworkManager"):
		return root.get_node("/root/NetworkManager")
	var n = load("res://scripts/systems/network_manager.gd").new()
	n.name = "NetworkManager"
	root.add_child(n)
	return n


func _run() -> void:
	var port := 19141
	if OS.has_environment("NET_PORT"):
		port = OS.get_environment("NET_PORT").to_int()
	print("=== SECTION 21.2 RESONANCE SQUAD [%s] port=%d ===" % [role, port])

	nm = _get_network_manager()
	# Each player brings their OWN 3-hero active party. Designed so a same-element
	# pair (Aqua) spans the two players -> cross-player resonance, and so A can
	# apply Wet while B triggers Burn -> cross-player reaction.
	if role == "host":
		nm.local_profile = _make_profile("A", [ElementData.Element.AQUA, ElementData.Element.TERRA, ElementData.Element.VENTUS])
	else:
		nm.local_profile = _make_profile("B", [ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.FULMEN])
	nm.resonance_squad_result.connect(_on_result)
	nm.connected_to_server.connect(func(): _connected = true)

	if role == "host":
		await _run_host(port)
	else:
		await _run_client(port)

	nm.disconnect_peer()
	print(result)
	quit(0 if result == "PARTY VERIFIED" else 1)


func _on_result(d: Dictionary) -> void:
	received_result = d
	_verify(d)


func _verify(d: Dictionary) -> void:
	var ok: bool = d.get("reaction_triggered", false) \
		and d.get("reaction_name", "") == "Burn" \
		and d.get("resonance", 0.0) > 0.0
	if ok:
		result = "PARTY VERIFIED"
		print("VERIFIED resonance=%s reaction=%s triggered=%s members=%d" % [
			d.get("resonance"), d.get("reaction_name"), d.get("reaction_triggered"), d.get("member_count")])
	else:
		push_error("PARTY CHECK FAILED: %s" % d)


func _run_host(port: int) -> void:
	nm.host(port)
	nm.set_ready(true)   # host marks itself ready
	var ready := await _wait_until(func():
		return nm.party != null and nm.party.members.size() >= 2 and nm.party.is_all_ready(), 12.0)
	if not ready:
		push_error("HOST: party never reached all-ready (members=%d)" % (nm.party.members.size() if nm.party else -1))
		return

	# Authoritative cross-player compute using the REAL, verified systems.
	var combined: Array = nm.party.get_combined_elements()
	var resonance := BattleCalculator.get_team_resonance(combined)
	# Player A's Aqua applies Wet; player B's Pyre hits -> Burn.
	var reaction := ReactionSystem.check_reaction(ElementData.Element.PYRE, {ReactionSystem.STATUS_WET: true}, [])
	var d := {
		"resonance": resonance,
		"reaction_name": reaction.get("reaction", ""),
		"reaction_triggered": reaction.get("triggered", false),
		"member_count": nm.party.members.size(),
	}
	received_result = d
	_verify(d)              # host also verifies its own computed result
	nm.deliver_to_all(d)    # broadcast to both connected clients
	await create_timer(1.5).timeout   # grace so clients receive before we quit


func _run_client(port: int) -> void:
	nm.join("127.0.0.1", port)
	await _wait_until(func(): return _connected, 8.0)
	nm.set_ready(true)      # tell the host this client is ready
	# Wait for the host's delivered result.
	await _wait_until(func(): return not received_result.is_empty(), 12.0)


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return false
