extends Node

# Scene-based verification (launched as a scene, not --script, so class_name
# globals like Interactable resolve). Mirrors the verify logic.

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	print("=== GUILD SLICE VERIFY ===")
	var root = get_tree().root
	var gm = root.get_node_or_null("GameManager")
	var guild_mgr = root.get_node_or_null("GuildManager")
	# Start from a clean slate: remove any persisted guild so the gating test is valid.
	if guild_mgr != null and FileAccess.file_exists("user://guild_active.save"):
		DirAccess.remove_absolute("user://guild_active.save")
		guild_mgr.current = null

	var hub = load("res://scenes/world/stonewarren_hub.tscn").instantiate()
	root.add_child(hub)
	await get_tree().create_timer(0.1).timeout
	var portal = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/GuildPortal")
	var portal_in_group: bool = portal != null and portal.is_in_group("interactable")
	print("hub loads: %s | GuildPortal present: %s (in interactable group: %s)" % [hub != null, portal != null, portal_in_group])

	var cond_no_guild: bool = portal.condition.call() if portal != null else false
	print("portal active with NO guild: %s (want false)" % cond_no_guild)

	guild_mgr.create_guild("founder_1", "Test Enclave", "Founder")
	await get_tree().create_timer(0.05).timeout
	var cond_guild: bool = portal.condition.call()
	print("portal active WITH guild: %s (want true)" % cond_guild)

	var house = load("res://scenes/world/guild_house.tscn").instantiate()
	root.add_child(house)
	await get_tree().create_timer(0.1).timeout
	var res_nodes: int = 0
	var build_pads: int = 0
	for n in get_tree().get_nodes_in_group("interactable"):
		if n.get_script() != null and n.get_script().resource_path.ends_with("guild_resource_node.gd"):
			res_nodes += 1
		if n.get_script() != null and n.get_script().resource_path.ends_with("guild_build_pad.gd"):
			build_pads += 1
	print("guild house loads: %s | resource nodes: %d | build pads: %d" % [house != null, res_nodes, build_pads])

	var treasury_before: int = guild_mgr.current.treasury
	var res0 = house.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/TimberNodeA")
	res0.try_interact()
	await get_tree().create_timer(0.05).timeout
	var treasury_after: int = guild_mgr.current.treasury
	print("treasury before=%d after harvest=%d (want +%d) | node depleted: %s" % [treasury_before, treasury_after, res0.yield_amount, (res0.enabled == false)])

	var pad = house.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/BuildPad")
	var stage = house.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	var bench_before: int = stage.get_child_count()
	pad.try_interact()
	await get_tree().create_timer(0.05).timeout
	var bench_after: int = stage.get_child_count()
	print("bench placed: %s (child delta %+d) | pad consumed: %s" % [bench_after > bench_before, bench_after - bench_before, (pad.enabled == false)])

	print("VERDICT: scenes load=%s portal-gated=%s harvest=%s build=%s" % [hub != null and house != null, cond_guild, treasury_after > treasury_before, bench_after > bench_before])

	hub.queue_free()
	house.queue_free()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()
