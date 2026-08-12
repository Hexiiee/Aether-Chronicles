extends Node
## =============================================================================
## LIVE HUB CAPTURE HARNESS (dev tool, not shipped)
##
## Launches the REAL Stonewarren hub scene (autoloads registered, ceremony flag
## pre-set so the gift overlay doesn't cover the world) and saves the actual
## game SubViewport frames to PNG — the exact pixels the player sees — so we can
## verify the wired-in environment kit in the running game, not a standalone
## render.
##
## Windowed run (captures frames):
##   godot --path <project> res://_hub_capture.tscn -- outdir=C:/path
##
## Headless run (structure check only, no pixels):
##   godot --headless --path <project> res://_hub_capture.tscn
##
## The harness re-parents itself to /root so it survives the scene swap, and it
## restores the ceremony flag afterwards so the player's first-run flow is
## untouched.
## =============================================================================

const SHOTS := [
	{"name": "1_spawn_arrival", "pos": Vector3(0, 0, 6), "delve": false},
	{"name": "2_plaza_view", "pos": Vector3(0, 0, 9), "delve": false},
	{"name": "3_warden_door", "pos": Vector3(-4, 0, -8.5), "delve": false},
	{"name": "3b_settlement_tunnel", "pos": Vector3(-6, 0, -12), "delve": false},
	{"name": "4_beacon_rock", "pos": Vector3(7, 0, 0), "delve": false},
	{"name": "5_delve_root", "pos": Vector3(-13, 0, 7), "delve": true},
	{"name": "6_north_gate", "pos": Vector3(0, 0, -14), "delve": false},
	{"name": "10_lamp_glow", "pos": Vector3(-6.5, 0, 1), "delve": false},
	{"name": "11_sky_sun", "pos": Vector3(0, 0, 4), "delve": false},
	{"name": "12_hut_close", "pos": Vector3(2, 0, -8), "delve": false},
	{"name": "13_hall_scale", "pos": Vector3(8.5, 0, -13.2), "delve": false},
	# Wall pass (2026-08-12): fortified-boundary frames — gate arches at the
	# WildsGate positions, wall-line lamps, corner sentry lamps.
	{"name": "w1_north_gate", "pos": Vector3(0, 0, -17.5), "delve": false},
	{"name": "w2_west_gate", "pos": Vector3(-17.5, 0, 4), "delve": false},
	{"name": "w3_east_gate", "pos": Vector3(17.5, 0, 4), "delve": false},
	{"name": "w4_corner_se", "pos": Vector3(17, 0, 17), "delve": false},
	{"name": "w5_wall_lamps_n", "pos": Vector3(-12, 0, -16.5), "delve": false},
]

## Wall-Delve climb shots: the harness burrows the protagonist at the zone's
## REAL grab point, holds W to latch onto the face, climbs to a real handhold
## height (grip index into the zone's `grips` array), releases W to rest there,
## and captures. `finish` continues the climb over the lip and captures the
## summit. Zone names match the env scene's ClimbZones children.
const CLIMB_SHOTS := [
	{"name": "7_climb_cliff_mid", "zone": "ClimbCliffNW", "grip": 2, "finish": true},
	{"name": "8_climb_rootwall_mid", "zone": "ClimbRootWallW", "grip": 2, "finish": false},
]

var _outdir := "C:/Users/joshu/3D Blending/hub_capture"
var _prev_ceremony_flag: bool = false
var _had_flag := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("outdir="):
			_outdir = a.substr(7)
	DirAccess.make_dir_recursive_absolute(_outdir)

	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		_had_flag = gm.has_method("get_player_flag")
		if _had_flag:
			_prev_ceremony_flag = bool(gm.get_player_flag("stonewarren_ceremony_done", false))
		gm.set_player_flag("stonewarren_ceremony_done", true)
	# Defer the whole flow: instantiate the hub as a child of /root rather than
	# using change_scene (which would free THIS scene — the capture node — out
	# from under the awaiting coroutine).
	call_deferred("_call")


func _call() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			# Region state without the auto scene swap.
			wm.current_region_id = "stonewarren"
	var hub_scene: PackedScene = load("res://scenes/world/stonewarren_hub.tscn")
	var hub: Node = hub_scene.instantiate()
	hub.name = "StonewarrenHubLive"
	get_tree().root.add_child(hub)

	# Wait for the hub _ready + first frames.
	for i in 60:
		await get_tree().process_frame

	print("HUB_CAPTURE: scene = " + hub_scene.resource_path)
	_report(hub)

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("HUB_CAPTURE: headless — skipping frame capture (black viewport by design)")
		_restore_and_quit(0)
		return

	var sub: SubViewport = hub.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var prot: Node3D = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	var env: Node3D = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/StonewarrenEnv") as Node3D
	if sub == null or prot == null or env == null:
		print("HUB_CAPTURE: SubViewport / protagonist / env missing")
		_restore_and_quit(1)
		return

	await get_tree().create_timer(0.6).timeout  # let the spawn camera settle
	for shot in SHOTS:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		(prot as CharacterBody3D).velocity = Vector3.ZERO
		var delving: bool = bool(prot.get("is_delving"))
		if bool(shot["delve"]) and not delving:
			prot.call("toggle_delve")
		elif not bool(shot["delve"]) and delving:
			prot.call("toggle_delve")
		# Camera lerp (5.0/s) settles in ~0.7s; 1.1s is comfortable.
		await get_tree().create_timer(1.1).timeout
		await RenderingServer.frame_post_draw
		var img: Image = sub.get_texture().get_image()
		if img.is_empty():
			print("HUB_CAPTURE: empty image for " + str(shot["name"]))
			continue
		var path := _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(path)
		print("HUB_CAPTURE: saved " + path + "  " + str(img.get_size()))
		prot.set_physics_process(true)

	# Wall-Delve climb shots (real input-driven climb through the game code).
	for shot in CLIMB_SHOTS:
		await _capture_climb(sub, prot, env, shot)

	_restore_and_quit(0)


func _report(hub: Node) -> void:
	var stage := hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage == null:
		print("HUB_CAPTURE: World3DStage missing")
		return
	var env := stage.get_node_or_null("StonewarrenEnv")
	var meshes := 0
	if env != null:
		var stack: Array[Node] = [env]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				meshes += 1
			for c in n.get_children():
				stack.append(c)
		print("HUB_CAPTURE: env meshes = " + str(meshes))
		# List the top-level kit placements with their instance scene path.
		for child in env.get_children():
			var path: String = ""
			if child.scene_file_path != "":
				path = child.scene_file_path.get_file()
			print("  env: " + child.name + "  " + path + "  pos=" + str(child.global_position))
	var prot := stage.get_node_or_null("AetherlingProtagonist25D") as Node3D
	if prot != null:
		print("HUB_CAPTURE: protagonist pos=" + str(prot.global_position) + " height=" + str(prot.get("world_height")))
	for name in ["ShardBeacon", "StonewarrenElder", "GuildPortal", "HubGround", "HeroAltar", "SupplyCrate", "BurrowPatches", "StonewarrenEnv"]:
		var n := stage.get_node_or_null(name)
		if n != null:
			print("HUB_CAPTURE: node " + name + " present at " + str(n.global_position if n is Node3D else "-"))


func _save_frame(sub: SubViewport, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = sub.get_texture().get_image()
	if img.is_empty():
		print("HUB_CAPTURE: empty image for " + name)
		return
	var path := _outdir + "/" + name
	img.save_png(path)
	print("HUB_CAPTURE: saved " + path + "  " + str(img.get_size()))


## Drive a REAL climb: burrow at the zone's grab point, hold W to latch, climb
## to the target grip (a real ledge / grip-knot height), rest there, capture.
## With `finish`, resume and pull over the lip onto the landing, then capture
## the summit. Uses the same input the player uses, so the frames are honest.
func _capture_climb(sub: SubViewport, prot: Node3D, env: Node3D, shot: Dictionary) -> void:
	var zone := env.get_node_or_null("ClimbZones/" + str(shot["zone"])) as Node3D
	if zone == null:
		print("HUB_CAPTURE: climb zone missing: " + str(shot["zone"]))
		return
	var grab: Vector3 = zone.get("grab")
	Input.action_release("char_forward")
	prot.set_physics_process(true)
	if bool(prot.get("is_delving")):
		prot.call("toggle_delve")
	prot.global_position = grab
	(prot as CharacterBody3D).velocity = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout
	prot.call("toggle_delve")  # burrow at the face
	await get_tree().create_timer(0.3).timeout

	Input.action_press("char_forward")
	var t0 := Time.get_ticks_msec()
	while not bool(prot.get("is_climbing")) and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().physics_frame
	if not bool(prot.get("is_climbing")):
		print("HUB_CAPTURE: latch failed for " + str(shot["name"]))
		Input.action_release("char_forward")
		return
	print("HUB_CAPTURE: latched " + str(shot["name"]) + " at " + str(prot.global_position))

	# Climb to the target handhold and rest there (releases W mid-pause).
	var target: int = int(shot["grip"])
	t0 = Time.get_ticks_msec()
	while int(prot.get("_climb_grip")) < target and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().physics_frame
	Input.action_release("char_forward")
	await get_tree().create_timer(1.3).timeout  # camera settles on the climber
	print("HUB_CAPTURE: gripping hold #%d at y=%.1f" % [target, prot.global_position.y])
	await _save_frame(sub, str(shot["name"]) + ".png")

	if bool(shot.get("finish", false)):
		Input.action_press("char_forward")
		t0 = Time.get_ticks_msec()
		while bool(prot.get("is_climbing")) and Time.get_ticks_msec() - t0 < 30000:
			await get_tree().physics_frame
		Input.action_release("char_forward")
		if bool(prot.get("is_climbing")):
			print("HUB_CAPTURE: summit climb timed out for " + str(shot["name"]))
			return
		await get_tree().create_timer(1.3).timeout
		print("HUB_CAPTURE: summit at " + str(prot.global_position))
		await _save_frame(sub, "9_cliff_summit.png")
	Input.action_release("char_forward")


func _restore_and_quit(code: int) -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and _had_flag:
		gm.set_player_flag("stonewarren_ceremony_done", _prev_ceremony_flag)
	get_tree().quit(code)
