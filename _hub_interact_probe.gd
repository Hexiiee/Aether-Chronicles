extends Node
## =============================================================================
## LIVE HUB INTERACTABLE PROBE (dev tool, not shipped)
##
## Boots the REAL Stonewarren hub (autoloads registered — must run as a SCENE,
## not --script) and drives a REAL player interaction at every interactable:
## teleports the protagonist into the interact radius, asserts the prompt
## appears (proves reachability — nothing buried/blocked), presses E, and
## asserts the expected response (dialogue / map / ceremony / defense /
## excavation reward / portal hint). Prints INTERACT_PROBE lines.
##
##   godot --headless --path <project> res://_hub_interact_probe.tscn
## =============================================================================

var hub: Node = null
var prot: Node3D = null
var _passed := 0
var _failed := 0


func _ready() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("set_player_flag"):
		gm.set_player_flag("stonewarren_ceremony_done", true)
	call_deferred("_run")


func _run() -> void:
	hub = (load("res://scenes/world/stonewarren_hub.tscn") as PackedScene).instantiate()
	hub.name = "StonewarrenHubLive"
	get_tree().root.add_child(hub)
	for i in 60:
		await get_tree().process_frame
	prot = hub.get_node("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	if prot == null:
		_result("hub_boot", false, "protagonist missing")
		_quit()
		return

	await _check_elder()
	await _check_beacon()
	await _check_map_button()
	await _check_altar()
	await _check_crate()
	await _check_clay()
	await _check_portal()

	print("INTERACT_PROBE: %d passed, %d failed" % [_passed, _failed])
	_quit()


func _quit() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("set_player_flag"):
		gm.set_player_flag("stonewarren_ceremony_done", false)
	get_tree().quit(1 if _failed > 0 else 0)


func _result(name: String, ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("INTERACT_PROBE: %s %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _teleport(pos: Vector3) -> void:
	prot.set_physics_process(false)
	prot.global_position = pos
	(prot as CharacterBody3D).velocity = Vector3.ZERO
	prot.set_physics_process(true)


func _prompt_text() -> String:
	var lbl: Label = hub.get_node_or_null("HUD/InteractPrompt") as Label
	if lbl == null:
		return ""
	return lbl.text


func _dialogue_visible() -> bool:
	var panel: Control = hub.get_node_or_null("HUD/DialoguePanel") as Control
	return panel != null and panel.visible


func _dialogue_text() -> String:
	var lbl: Label = hub.get_node_or_null("HUD/DialoguePanel/DialogueLabel") as Label
	if lbl == null:
		return ""
	return lbl.text


func _close_dialogue() -> void:
	var panel: Control = hub.get_node_or_null("HUD/DialoguePanel") as Control
	if panel != null:
		panel.visible = false


func _press_e() -> void:
	Input.action_press("char_interact")
	await _frames(3)
	Input.action_release("char_interact")
	await _frames(8)


# -----------------------------------------------------------------------------

func _check_elder() -> void:
	_teleport(Vector3(-4.5, 0, -10.6))
	await _frames(8)
	var prompt := _prompt_text()
	var ok := prompt.contains("Warden Cinder")
	await _press_e()
	var dlg := _dialogue_text()
	ok = ok and _dialogue_visible() and dlg.length() > 4
	_result("elder_dialogue", ok, "prompt='%s' dialogue='%s'" % [prompt, dlg])
	_close_dialogue()


func _check_beacon() -> void:
	_teleport(Vector3(7, 0, -3))
	await _frames(8)
	var prompt := _prompt_text()
	var ok := prompt.contains("Shard Beacon")
	await _press_e()
	var map_overlay: Node = hub.get("_map_overlay")
	ok = ok and map_overlay != null and is_instance_valid(map_overlay)
	var beacon: Node = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/ShardBeacon")
	var lit: bool = beacon != null and bool(beacon.get("is_lit")) if beacon != null and beacon.get("is_lit") != null else false
	_result("beacon_map", ok, "prompt='%s' map_open=%s beacon_lit=%s" % [prompt, map_overlay != null, lit])
	if map_overlay != null and is_instance_valid(map_overlay):
		map_overlay.queue_free()
		hub.set("_map_overlay", null)


func _check_map_button() -> void:
	var btn: BaseButton = hub.get_node_or_null("HUD/TopPanel/HBoxContainer/MapButton") as BaseButton
	if btn == null:
		_result("map_button", false, "HUD MapButton missing")
		return
	btn.pressed.emit()
	await _frames(6)
	var map_overlay: Node = hub.get("_map_overlay")
	var ok: bool = map_overlay != null and is_instance_valid(map_overlay)
	_result("map_button", ok, "button present, map_opens=%s" % [map_overlay != null])
	if map_overlay != null and is_instance_valid(map_overlay):
		map_overlay.queue_free()
		hub.set("_map_overlay", null)


func _check_altar() -> void:
	_teleport(Vector3(0, 0, -8))
	await _frames(8)
	var prompt := _prompt_text()
	var ok := prompt.contains("Hero Gift Altar")
	await _press_e()
	var ceremony: Node = hub.get("_ceremony")
	ok = ok and ceremony != null and is_instance_valid(ceremony)
	_result("altar_ceremony", ok, "prompt='%s' ceremony=%s" % [prompt, ceremony != null])
	if ceremony != null and is_instance_valid(ceremony):
		ceremony.queue_free()
		hub.set("_ceremony", null)
	prot.set_physics_process(true)


func _check_crate() -> void:
	_teleport(Vector3(0, 0, 0))
	await _frames(8)
	var prompt := _prompt_text()
	var ok := prompt.contains("Defend the Supply Crate")
	await _press_e()
	var defense: Node = hub.get("_defense")
	var running: bool = defense != null and is_instance_valid(defense) and bool(defense.call("is_running"))
	ok = ok and running
	_result("crate_defense", ok, "prompt='%s' defense_running=%s" % [prompt, running])
	if defense != null and is_instance_valid(defense):
		defense.call("_end_defense", true)  # real end path -> hub frees it
		await _frames(10)
	_close_dialogue()
	prot.set_physics_process(true)


func _check_clay() -> void:
	var gm := get_node_or_null("/root/GameManager")
	var wallet: RefCounted = gm.get("wallet") if gm != null else null
	var coins_before: int = int(wallet.get("soft_currency")) if wallet != null else -1
	var shards_before: int = int(wallet.call("get_shard", 2)) if wallet != null else -1  # TERRA
	_teleport(Vector3(-10, 0, 4))
	await _frames(8)
	prot.call("toggle_delve")  # SPACE — delve into the patch
	await _frames(15)
	var coins_after: int = int(wallet.get("soft_currency")) if wallet != null else -1
	var shards_after: int = int(wallet.call("get_shard", 2)) if wallet != null else -1
	var dlg := _dialogue_text()
	var ok: bool = wallet != null and coins_after - coins_before >= 250 \
		and shards_after - shards_before >= 3 and dlg.contains("Excavation")
	_result("clay_excavation", ok,
		"coins %d->%d terra %d->%d dialogue='%s'" % [coins_before, coins_after, shards_before, shards_after, dlg])
	if bool(prot.get("is_delving")):
		prot.call("toggle_delve")
	_close_dialogue()


func _check_portal() -> void:
	_teleport(Vector3(-7, 0, -6))
	await _frames(8)
	var prompt := _prompt_text()
	var portal: Node = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/GuildPortal")
	var in_guild: bool = false
	var guild_mgr := get_node_or_null("/root/GuildManager")
	if guild_mgr != null and guild_mgr.get("current") != null:
		in_guild = true
	# No-guild expectations (per test_guild_district_portal): the portal is
	# SUPPRESSED — no prompt, and try_interact declines (returns false).
	var accepted: bool = false
	if portal != null:
		accepted = bool(portal.call("try_interact"))
	await _frames(5)
	var ok: bool = portal != null and prompt.is_empty() and not in_guild and not accepted
	_result("portal_gated", ok, "prompt='%s' try_interact_accepted=%s in_guild=%s" % [prompt, accepted, in_guild])
