extends Node
## =============================================================================
## LIVE WILDS CAPTURE HARNESS (dev tool, not shipped)
##
## Launches the REAL Hollow Wilds scene (autoloads registered) and saves the
## actual game SubViewport frames to PNG — the exact pixels the player sees —
## so we can verify the south→north danger gradient, the breach scar and the
## feral roamers in the running game, not a standalone render.
##
## Windowed run (captures frames):
##   godot --path <project> res://_wilds_capture.tscn -- outdir=C:/path
##
## Headless run (structure check only, no pixels):
##   godot --headless --path <project> res://_wilds_capture.tscn
##
## Combat is suppressed for the capture (all roamers get contact_radius = 0) so
## a chase frame is captured instead of a scene swap to the arena.
## =============================================================================

## The four entry fringes (one per Stonewarren gate), then inward to the
## mid ring, deep ring, the central BreachScar, an encounter and a scale shot.
const SHOTS := [
	{"name": "w1_entry_north", "pos": Vector3(0, 0, -46)},
	{"name": "w1b_entry_south", "pos": Vector3(0, 0, 46)},
	{"name": "w1c_entry_east", "pos": Vector3(46, 0, 0)},
	{"name": "w1d_entry_west", "pos": Vector3(-46, 0, 0)},
	{"name": "w2_mid_ring", "pos": Vector3(0, 0, -32)},
	{"name": "w3_deep_ring", "pos": Vector3(16, 0, -16)},
	{"name": "w4_breach_scar", "pos": Vector3(0, 0, -4)},
	{"name": "w5_roamer_encounter", "pos": Vector3(20, 0, -10)},
	{"name": "w6_scale_moplet", "pos": Vector3(10, 0, -44)},
]

var _outdir := "C:/Users/joshu/3D Blending/wilds_capture"
var _prev_ceremony_flag: bool = false
var _had_flag := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("outdir="):
			_outdir = a.substr(7)
	DirAccess.make_dir_recursive_absolute(_outdir)
	call_deferred("_call")


func _call() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var wm: Node = gm.get("world_manager")
		if wm != null:
			# Region state without the auto scene swap (we drive the scene here).
			wm.current_region_id = "hollow_wilds"
	var scene: PackedScene = load("res://scenes/world/hollow_wilds.tscn")
	var wilds: Node = scene.instantiate()
	wilds.name = "HollowWildsLive"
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

	# Suppress combat for the capture: roamers chase but never touch-fight.
	var roamers := wilds.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
	if roamers != null:
		for r in roamers.get_children():
			r.set("contact_radius", 0.0)
			r.set("aggro_radius", 8.0)

	await get_tree().create_timer(0.6).timeout  # let the spawn camera settle
	for shot in SHOTS:
		prot.global_position = shot["pos"]
		prot.set_physics_process(false)
		(prot as CharacterBody3D).velocity = Vector3.ZERO
		await get_tree().create_timer(1.2).timeout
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
