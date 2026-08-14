extends Node
## =============================================================================
## LIVE WILDS CAPTURE HARNESS (dev tool, not shipped)
##
## Launches the REAL wilds zone scene (autoloads registered) and saves the
## actual game SubViewport frames to PNG — the exact pixels the player sees —
## so we can verify the band danger gradients, the breach scars, the water and
## the feral roamers in the running game, not a standalone render. Also has a
## world-map mode that captures the real fullscreen map (authored layout).
##
## Windowed run (captures frames):
##   godot --path <project> res://_wilds_capture.tscn -- outdir=C:/path zone=hollow_wilds
##   godot --path <project> res://_wilds_capture.tscn -- mode=map outdir=C:/path
##
## Headless run (structure check only, no pixels):
##   godot --headless --path <project> res://_wilds_capture.tscn zone=ash_reaches
##
## Combat is suppressed for the capture (all roamers get contact_radius = 0) so
## a chase frame is captured instead of a scene swap to the arena.
## =============================================================================

const ZONE_SCENES := {
	"hollow_wilds": "res://scenes/world/hollow_wilds.tscn",
	"ash_reaches": "res://scenes/world/ash_reaches.tscn",
	"root_fen": "res://scenes/world/root_fen.tscn",
}

## All three zones share the same band geometry relative to the zone center
## (fringes at ±46/±48, mid ring, deep ring, central BreachScar at (0,0)), so
## the shot list transfers directly; each zone only varies its water/flavor.
const ZONE_SHOTS := {
	"hollow_wilds": [
		{"name": "w1_entry_north", "pos": Vector3(0, 0, -46)},
		{"name": "w1b_entry_south", "pos": Vector3(0, 0, 46)},
		{"name": "w1c_entry_east", "pos": Vector3(46, 0, 0)},
		{"name": "w1d_entry_west", "pos": Vector3(-46, 0, 0)},
		{"name": "w2_mid_ring", "pos": Vector3(0, 0, -32)},
		{"name": "w3_deep_ring", "pos": Vector3(16, 0, -16)},
		{"name": "w4_breach_scar", "pos": Vector3(0, 0, -4)},
		{"name": "w5_roamer_encounter", "pos": Vector3(20, 0, -10)},
		{"name": "w6_forest_vista", "pos": Vector3(24, 0, 10)},
		{"name": "w7_pool_ford", "pos": Vector3(16, 0, 12)},
		{"name": "w8_stream_spring", "pos": Vector3(-20, 0, 46)},
		{"name": "w9_forest_heart", "pos": Vector3(-28, 0, 26)},
		{"name": "w10_mushroom_grove", "pos": Vector3(-18, 0, -8)},
		{"name": "w11_mushroom_circle", "pos": Vector3(18, 0, -2)},
		{"name": "w12_relief_hillock", "pos": Vector3(12, 0, 30)},
	],
	"ash_reaches": [
		{"name": "a1_entry_north", "pos": Vector3(0, 0, -46)},
		{"name": "a2_mid_tarn", "pos": Vector3(-6, 0, 35)},
		{"name": "a3_deep_ring", "pos": Vector3(16, 0, -16)},
		{"name": "a4_breach_scar", "pos": Vector3(0, 0, -4)},
		{"name": "a5_roamer_encounter", "pos": Vector3(20, 0, -10)},
		{"name": "a6_ash_field_west", "pos": Vector3(-20, 0, 18)},
		{"name": "a7_charred_heart", "pos": Vector3(-26, 0, -10)},
		{"name": "a8_ash_field", "pos": Vector3(0, 0, 30)},
		{"name": "a9_dead_grass_circle", "pos": Vector3(14, 0, 22)},
	],
	"root_fen": [
		{"name": "f1_entry_south", "pos": Vector3(0, 0, 46)},
		{"name": "f2_mid_stream", "pos": Vector3(-6, 0, 35)},
		{"name": "f3_deep_ring", "pos": Vector3(16, 0, -16)},
		{"name": "f4_breach_scar", "pos": Vector3(0, 0, -4)},
		{"name": "f5_roamer_encounter", "pos": Vector3(20, 0, -10)},
		{"name": "f6_fen_root_grove", "pos": Vector3(-14, 0, 24)},
		{"name": "f7_root_cathedral", "pos": Vector3(26, 0, 26)},
		{"name": "f8_reed_ring", "pos": Vector3(13, 0, 11)},
		{"name": "f9_swamp_edge", "pos": Vector3(-24, 0, 8)},
	],
}

## The hub camera is FIXED (does not follow the protagonist), so each shot
## parks the camera itself and aims it via look_at.
const HUB_SHOTS := [
	{"name": "h1_hub_sw_water", "pos": Vector3(-19, 0, 13), "cam": Vector3(-22, 2.4, 11.5), "look": Vector3(-17, 1.2, 17)},
	{"name": "h2_hub_north_skyline", "pos": Vector3(0, 0, 4), "cam": Vector3(0, 3.2, 10), "look": Vector3(0, 6, -34)},
	{"name": "h3_hub_plaza_south", "pos": Vector3(0, 0, -6), "cam": Vector3(0, 2.4, -17), "look": Vector3(-14, 1.2, 16)},
]

var _outdir := "C:/Users/joshu/3D Blending/wilds_capture"
var _zone := "hollow_wilds"
var _mode := "zone"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("outdir="):
			_outdir = a.substr(7)
		elif a.begins_with("zone="):
			_zone = a.substr(5)
		elif a == "mode=map":
			_mode = "map"
		elif a == "mode=hub":
			_mode = "hub"
	DirAccess.make_dir_recursive_absolute(_outdir)
	call_deferred("_call")


func _call() -> void:
	if _mode == "map":
		_capture_map()
		return
	if _mode == "hub":
		_capture_hub()
		return
	if not ZONE_SCENES.has(_zone):
		print("WILDS_CAPTURE: unknown zone '" + _zone + "' — use " + str(ZONE_SCENES.keys()))
		get_tree().quit(1)
		return
	var scene_path: String = ZONE_SCENES[_zone]
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			# Region state without the auto scene swap (we drive the scene here).
			wm.current_region_id = _zone
	var scene: PackedScene = load(scene_path)
	var wilds: Node = scene.instantiate()
	wilds.name = "WildsLive"
	get_tree().root.add_child(wilds)

	for i in 60:
		await get_tree().process_frame

	print("WILDS_CAPTURE: scene = " + scene.resource_path)
	_report(wilds)

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("WILDS_CAPTURE: headless — skipping frame capture (black viewport by design)")
		get_tree().quit(0)
		return

	var sub: SubViewport = wilds.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var prot: Node3D = wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	if sub == null or prot == null:
		print("WILDS_CAPTURE: SubViewport / protagonist missing")
		get_tree().quit(1)
		return

	# Suppress combat AND movement for the capture: roamers are parked out of
	# sight (far corners) so they never photobomb a frame or chase the shot.
	# patrol_points are ABSOLUTE world positions, so clearing them stops the
	# walk-back that would otherwise drag a feral into the camera mid-shot.
	var roamers := wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
	if roamers != null:
		for i in roamers.get_child_count():
			var r: Node3D = roamers.get_child(i)
			r.set("contact_radius", 0.0)
			r.set("aggro_radius", 0.0)
			r.set("patrol_points", [])
			r.set("world_height", 0.0)
			r.global_position = Vector3(-40.0 - i * 4.0, r.global_position.y, 40.0 + i * 4.0)

	await get_tree().create_timer(0.6).timeout  # let the spawn camera settle
	var cam: Camera3D = wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Camera3D") as Camera3D
	for shot in ZONE_SHOTS[_zone]:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		(prot as CharacterBody3D).velocity = Vector3.ZERO
		# Snap the follow camera to its SETTLED rig pose instead of capturing
		# mid-lerp (the lerp swing can point the lens at the north wall and
		# produce timing-dependent dark frames). The rig pose is static between
		# shots (no input in capture), so the settled pose is deterministic.
		if cam != null and cam.has_method("get_yaw"):
			var yaw: float = cam.get_yaw()
			var pitch: float = cam.get_pitch()
			var dist: float = cam.get_distance()
			var aim: float = cam.get("aim_height") if cam.get("aim_height") != null else 0.9
			var horiz := cos(pitch) * dist
			var desired := prot.global_position + Vector3(sin(yaw) * horiz, sin(pitch) * dist, cos(yaw) * horiz)
			cam.global_position = desired
			cam.look_at(prot.global_position + Vector3(0, aim, 0), Vector3.UP)
			# Freeze the follow rig so it cannot drift back into a mid-lerp
			# pose before the capture (deterministic settled framing).
			cam.set_process(false)
			cam.set_physics_process(false)
		await get_tree().create_timer(0.25).timeout
		if cam != null:
			print("WILDS_CAPTURE: cam for " + str(shot["name"]) + " at " + str(cam.global_position))
		await RenderingServer.frame_post_draw
		var img: Image = sub.get_texture().get_image()
		if img.is_empty():
			print("WILDS_CAPTURE: empty image for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("WILDS_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	get_tree().quit(0)


## Captures the Stonewarren hub's Pass-1 additions: the SW stream/pond and the
## distant backdrop silhouettes against the tuned dusk sky.
func _capture_hub() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			wm.current_region_id = "stonewarren"
	var scene: PackedScene = load("res://scenes/world/stonewarren_hub.tscn")
	var hub: Node = scene.instantiate()
	hub.name = "HubLive"
	get_tree().root.add_child(hub)

	for i in 60:
		await get_tree().process_frame

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("WILDS_CAPTURE: hub headless — skipping frame capture")
		get_tree().quit(0)
		return
	var sub: SubViewport = hub.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var prot: Node3D = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	if sub == null or prot == null:
		print("WILDS_CAPTURE: hub SubViewport / protagonist missing")
		get_tree().quit(1)
		return
	var camera: Camera3D = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Camera3D") as Camera3D
	await get_tree().create_timer(0.6).timeout
	for shot in HUB_SHOTS:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		(prot as CharacterBody3D).velocity = Vector3.ZERO
		if camera != null:
			camera.global_position = shot["cam"]
			camera.look_at(shot["look"], Vector3.UP)
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		var img: Image = sub.get_texture().get_image()
		if img.is_empty():
			print("WILDS_CAPTURE: empty hub image for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("WILDS_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	get_tree().quit(0)


## Captures the real fullscreen world map (authored layout, all built regions
## marked visited so the fog tiles are revealed) straight from the root viewport.
func _capture_map() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			wm.current_region_id = "stonewarren"
			wm.visited_regions.clear()
			for rid in WorldManager.REGION_SCENES.keys():
				wm.visited_regions[rid] = true
	var scene: PackedScene = load("res://scenes/ui/world_map.tscn")
	var map: Node = scene.instantiate()
	map.name = "WorldMapLive"
	get_tree().root.add_child(map)

	for i in 90:
		await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("WILDS_CAPTURE: map headless — skipping frame capture")
		get_tree().quit(0)
		return

	var img: Image = get_tree().root.get_texture().get_image()
	if img.is_empty():
		print("WILDS_CAPTURE: empty map image")
		get_tree().quit(1)
		return
	var path := _outdir + "/m1_world_map.png"
	img.save_png(path)
	print("WILDS_CAPTURE: saved " + path + "  " + str(img.get_size()))
	get_tree().quit(0)


func _report(wilds: Node) -> void:
	var stage := wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage == null:
		print("WILDS_CAPTURE: World3DStage missing")
		return
	var env := stage.get_node_or_null("HollowWildsEnv")
	var meshes := 0
	if env != null:
		var stack: Array[Node] = [env]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				meshes += 1
			for c in n.get_children():
				stack.append(c)
		print("WILDS_CAPTURE: env meshes = " + str(meshes))
		for child in env.get_children():
			var path: String = ""
			if child.scene_file_path != "":
				path = child.scene_file_path.get_file()
			print("  env: " + child.name + "  " + path + "  pos=" + str(child.global_position))
	var prot := stage.get_node_or_null("AetherlingProtagonist25D") as Node3D
	if prot != null:
		print("WILDS_CAPTURE: protagonist pos=" + str(prot.global_position) + " height=" + str(prot.get("world_height")))
	var roamers := stage.get_node_or_null("Roamers")
	if roamers != null:
		for r in roamers.get_children():
			print("WILDS_CAPTURE: roamer " + r.name + " feral=" + str(r.get("feral_data").display_name if r.get("feral_data") != null else "?"))
