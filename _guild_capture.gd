extends Node
## =============================================================================
## GUILD CAPTURE HARNESS (dev tool, not shipped)
##
## Captures the REAL Guild House world (after: resource portal + plot expander +
## tier-2 expanded ground; before: run against the stashed original scene) and
## the new Guild Resource Zone (stone nodes, ore veins, dig gauge). Saves the
## actual root-viewport frame (world + HUD) so the HUD panels show.
##
## Windowed run:
##   godot --path <project> res://_guild_capture.tscn -- mode=house outdir=C:/path
##   godot --path <project> res://_guild_capture.tscn -- mode=zone  outdir=C:/path
## =============================================================================

var _mode := "house"
var _outdir := "C:/Users/joshu/3D game/new-game-project/docs/screenshots"
var _scratch_gid := ""

const HOUSE_SHOTS := [
	{"name": "g1_resource_portal", "pos": Vector3(-12, 0, -4), "cam": Vector3(-8, 5.5, 10), "look": Vector3(-12, 1.2, -4)},
	{"name": "g2_plot_marker", "pos": Vector3(12, 0, 8), "cam": Vector3(17, 5.5, 2), "look": Vector3(12, 1.2, 8)},
	{"name": "g3_house_wide", "pos": Vector3(0, 0, 6), "cam": Vector3(0, 15, 33), "look": Vector3(0, 0, 0)},
]

const ZONE_SHOTS := [
	# New layout: stone nodes sit in the quarry by the excavated face.
	{"name": "z1_stone_nodes", "pos": Vector3(30, 0, -4)},
	# Ore veins + the mine-shaft opening (tunnel + arch + ember vent).
	{"name": "z2_ore_veins", "pos": Vector3(14, 0, 4)},
	# General field view with the Ore dig gauge HUD.
	{"name": "z3_dig_gauge", "pos": Vector3(-6, 0, -2)},
	# Cloth ruins by the quarry tailings.
	{"name": "z4_cloth_ruins", "pos": Vector3(30, 0, -16)},
	# The dedicated strata-wall quarry face (flagged asset, now built).
	{"name": "z5_strata_wall", "pos": Vector3(46, 0, 14)},
	# Timber log piles + the commission board in the grove.
	{"name": "z6_log_piles_board", "pos": Vector3(-16, 0, -6)},
]

# District shots: tier 0 (before) and tier 2 (after). The camera follows the
# protagonist, so parking the protagonist inside the grown plot frames the
# enlarged ground + border + the neighbor's red edge.
const DISTRICT_SHOTS := [
	{"name": "d1_district_tier0", "tier": 0, "pos": Vector3(20, 0, 8)},
	{"name": "d2_district_tier2", "tier": 2, "pos": Vector3(40, 0, 8)},
]

# Delve biome shots: entry framing for both biomes, the sink mid-tween, and
# the head-only delve view. The controller follows the protagonist, so parking
# the protagonist frames each biome; the sink shot parks it mid-tween.
const DELVE_SHOTS := [
	{"name": "v1_grassland_entry", "biome": "res://scenes/world/delve_grassland.tscn", "pos": Vector3(0, 0, 2), "mid_sink": false},
	{"name": "v2_snow_entry", "biome": "res://scenes/world/delve_snow.tscn", "pos": Vector3(0, 0, 2), "mid_sink": false},
	{"name": "v3_grassland_sink", "biome": "res://scenes/world/delve_grassland.tscn", "pos": Vector3(0, 0, 2), "mid_sink": true},
	{"name": "v4_head_only_delve", "biome": "res://scenes/world/delve_grassland.tscn", "pos": Vector3(4, 0, -3), "mid_sink": false},
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mode="):
			_mode = a.trim_prefix("mode=")
		elif a.begins_with("outdir="):
			_outdir = a.trim_prefix("outdir=")
	# Defer so root finishes its own child-setup before we add the world scene
	# (adding straight from _ready fails with "parent node is busy setting up
	# children").
	call_deferred("_call")


func _call() -> void:
	if _mode == "house":
		_capture_house()
	elif _mode == "zone":
		_capture_zone()
	elif _mode == "district":
		_capture_district()
	elif _mode == "delve":
		_capture_delve()
	else:
		print("GUILD_CAPTURE: unknown mode " + _mode)
		get_tree().quit(1)


## A scratch guild so the portals / plot expander are active (they gate on
## GuildManager.current). Persistence disabled so nothing leaks to the player's
## real guild saves.
func _setup_scratch_guild() -> void:
	var g_mgr = get_node_or_null("/root/GuildManager")
	if g_mgr == null:
		return
	g_mgr.persist_enabled = false
	g_mgr.create_guild("capture_founder", "Capture Guild")
	_scratch_gid = g_mgr.current.guild_id


func _capture_house() -> void:
	_setup_scratch_guild()
	# Park the plot at tier 2 so the expanded ground + builder bounds show
	# (the house reads this on _ready). Static helper on the expander script.
	var expander_script = load("res://scripts/world/guild_plot_expander.gd")
	if expander_script != null:
		expander_script.save_tier(_scratch_gid, 2)

	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			wm.current_region_id = "guild_house"
	var scene: PackedScene = load("res://scenes/world/guild_house.tscn")
	var house: Node = scene.instantiate()
	house.name = "GuildHouseLive"
	get_tree().root.add_child(house)
	for i in 60:
		await get_tree().process_frame

	if DisplayServer.get_name() == "headless":
		print("GUILD_CAPTURE: headless — skipping frame capture")
		get_tree().quit(0)
		return
	var prot: Node3D = house.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	var camera: Camera3D = house.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Camera3D") as Camera3D
	if prot == null:
		print("GUILD_CAPTURE: house protagonist missing")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.6).timeout
	for shot in HOUSE_SHOTS:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		if camera != null:
			camera.global_position = shot["cam"]
			camera.look_at(shot["look"], Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var img: Image = get_tree().root.get_texture().get_image()
		if img.is_empty():
			print("GUILD_CAPTURE: empty frame for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("GUILD_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	# Cleanup the tier save so real guilds never inherit a capture tier.
	var plot_path := "user://guild_plot_%s.save" % _scratch_gid
	if FileAccess.file_exists(plot_path):
		DirAccess.remove_absolute(plot_path)
	get_tree().quit(0)


func _capture_district() -> void:
	_setup_scratch_guild()
	var scene: PackedScene = load("res://scenes/world/guild_district_world.tscn")
	var world: Node = scene.instantiate()
	world.name = "GuildDistrictLive"
	get_tree().root.add_child(world)
	for i in 60:
		await get_tree().process_frame

	if DisplayServer.get_name() == "headless":
		print("GUILD_CAPTURE: headless — skipping frame capture")
		get_tree().quit(0)
		return
	var prot: Node3D = world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict/AetherlingProtagonist25D") as Node3D
	if prot == null:
		print("GUILD_CAPTURE: district protagonist missing")
		get_tree().quit(1)
		return
	var district: Node = world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict")
	await get_tree().create_timer(0.6).timeout
	for shot in DISTRICT_SHOTS:
		# Write the tier BEFORE the district's deferred setup reads it, then
		# force a fresh setup on the already-loaded world.
		var expander_script = load("res://scripts/world/guild_plot_expander.gd")
		expander_script.save_tier(_scratch_gid, int(shot["tier"]))
		if district != null:
			district._apply_plot_tier(int(shot["tier"]))
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var img: Image = get_tree().root.get_texture().get_image()
		if img.is_empty():
			print("GUILD_CAPTURE: empty frame for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("GUILD_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	var plot_path := "user://guild_plot_%s.save" % _scratch_gid
	if FileAccess.file_exists(plot_path):
		DirAccess.remove_absolute(plot_path)
	get_tree().quit(0)


## Delve biome capture: load each biome scene, park the protagonist, and grab
## the entry frame; the sink shot pauses mid-tween (scale ~0.55, y below ground).
func _capture_delve() -> void:
	for shot in DELVE_SHOTS:
		var scene: PackedScene = load(shot["biome"])
		var biome: Node = scene.instantiate()
		biome.name = "DelveLive"
		get_tree().root.add_child(biome)
		for i in 90:
			await get_tree().process_frame

		if DisplayServer.get_name() == "headless":
			print("GUILD_CAPTURE: headless — skipping frame capture")
			get_tree().quit(0)
			return
		var prot: Node3D = biome.get_node_or_null(
			"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
		var ctrl: Node = biome.get_node_or_null(".")
		if prot == null:
			print("GUILD_CAPTURE: delve protagonist missing")
			get_tree().quit(1)
			return
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		# Re-run the sink entrance so the tween is live when we grab the frame;
		# pause it mid-flight for the sink shot, let it finish for the entries.
		if ctrl != null and ctrl.has_method("_play_sink_in"):
			ctrl._play_sink_in()
		if shot["mid_sink"]:
			await get_tree().create_timer(0.18).timeout
		else:
			await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		var img: Image = get_tree().root.get_texture().get_image()
		if img.is_empty():
			print("GUILD_CAPTURE: empty frame for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("GUILD_CAPTURE: saved " + path + "  " + str(img.get_size()))
		get_tree().root.remove_child(biome)
		biome.free()

	get_tree().quit(0)


func _capture_zone() -> void:
	_setup_scratch_guild()
	var scene: PackedScene = load("res://scenes/world/guild_resource_zone.tscn")
	var zone: Node = scene.instantiate()
	zone.name = "GuildZoneLive"
	get_tree().root.add_child(zone)
	for i in 60:
		await get_tree().process_frame

	if DisplayServer.get_name() == "headless":
		print("GUILD_CAPTURE: headless — skipping frame capture")
		get_tree().quit(0)
		return
	var prot: Node3D = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	if prot == null:
		print("GUILD_CAPTURE: zone protagonist missing")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.6).timeout
	for shot in ZONE_SHOTS:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		prot.dig_fill = 0.8  # show a partly-filled Ore gauge on the HUD
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var img: Image = get_tree().root.get_texture().get_image()
		if img.is_empty():
			print("GUILD_CAPTURE: empty frame for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("GUILD_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	get_tree().quit(0)
