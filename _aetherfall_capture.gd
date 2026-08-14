extends Node
## =============================================================================
## AETHERFALL VALLEY CAPTURE HARNESS (dev tool, not shipped)
##
## Captures the REAL Aetherfall zone (region scene + env + HUD). Saves the
## actual root-viewport frame (world + HUD) so the HUD panels show.
##
## Windowed run:
##   godot --path <project> res://_aetherfall_capture.tscn -- outdir=C:/path
## =============================================================================

const ZONE_SCENE := "res://scenes/world/aetherfall.tscn"

# Each shot parks the protagonist at `pos` and aims the camera from `cam`
# toward `look`. Coordinates from gen_aetherfall_scene.py's layout.
const SHOTS := [
	# 1. Entry — the forest path head in the south meadow, falls visible north.
	{"name": "ae1_entry", "pos": Vector3(0, 0, 46), "cam": Vector3(-6, 3.4, 56), "look": Vector3(0, 6, -30)},
	# 2. Valley overview — high south view down the whole valley.
	{"name": "ae2_valley_overview", "pos": Vector3(0, 0, 20), "cam": Vector3(-30, 22, 55), "look": Vector3(0, 2, -20)},
	# 3. River crossing — the path fords the river at z = -6.
	{"name": "ae3_river_ford", "pos": Vector3(0, 0, -6), "cam": Vector3(9, 3.2, -2), "look": Vector3(-6, 0.8, -14)},
	# 4. Ancient ruin — east meadow composition.
	{"name": "ae4_ruin", "pos": Vector3(14, 0, -18), "cam": Vector3(9, 3.6, -9), "look": Vector3(22, 1.5, -17)},
	# 5. Hidden cave entrance — west, near the falls base.
	{"name": "ae5_cave", "pos": Vector3(-14, 0, -26), "cam": Vector3(-8, 3.0, -21), "look": Vector3(-19, 1.5, -30)},
	# 6. Aether shrine — observation ridge top.
	{"name": "ae6_shrine", "pos": Vector3(48, 8, 2), "cam": Vector3(41, 11, 12), "look": Vector3(48, 9, 2)},
	# 7. The Aetherfall — main sheet + cascades + pool, framed by rocks.
	{"name": "ae7_waterfall", "pos": Vector3(0, 0, -33), "cam": Vector3(-13, 2.2, -27), "look": Vector3(0, 9, -40)},
	# 8. Observation point — looking out over the valley from the ridge.
	{"name": "ae8_observation", "pos": Vector3(48, 8, -10), "cam": Vector3(48, 11.5, 2), "look": Vector3(-6, 2, -8)},
	# 9. Floating island — distant sky curiosity over the north rim. Framed
	# with the valley + new ridge below it so the shot has depth, not blank sky.
	{"name": "ae9_floating_island", "pos": Vector3(0, 0, 8), "cam": Vector3(-14, 6.0, 30), "look": Vector3(18, 26, -40)},
	# 10. Village edge — abandoned hamlet framing the west path.
	{"name": "ae10_village_edge", "pos": Vector3(-18, 0, -6), "cam": Vector3(-12, 3.4, 1), "look": Vector3(-24, 1.5, -12)},
	# 11. Abandoned camp story — logs, dead fire, fallen lamp.
	{"name": "ae11_abandoned_camp", "pos": Vector3(-30, 0, -2), "cam": Vector3(-24, 3.2, 4), "look": Vector3(-34, 0.8, -3)},
	# 12. Great oak + standing stones — the density landmarks south of the falls.
	{"name": "ae12_great_oak", "pos": Vector3(5, 0, -12), "cam": Vector3(-4, 3.0, -4), "look": Vector3(7, 4, -15)},
	# 13. Forest core (Checkpoint 4) — the dense east grove with undergrowth.
	{"name": "ae13_forest_core", "pos": Vector3(15, 0, 40), "cam": Vector3(9, 2.6, 46), "look": Vector3(18, 3, 36)},
	# 14. Ridge lookout (Checkpoint 4) — the new viewpoint rock over the valley.
	{"name": "ae14_ridge_viewpoint", "pos": Vector3(46.5, 8, -23), "cam": Vector3(42, 10.2, -28), "look": Vector3(-4, 2, -14)},
]

var _outdir := "C:/Users/joshu/3D Blending/aetherfall_capture"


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
			wm.current_region_id = "aetherfall"
	var scene: PackedScene = load(ZONE_SCENE)
	var zone: Node = scene.instantiate()
	zone.name = "AetherfallLive"
	get_tree().root.add_child(zone)

	for i in 60:
		await get_tree().process_frame

	print("AE_CAPTURE: scene = " + scene.resource_path)
	_report(zone)

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("AE_CAPTURE: headless — skipping frame capture (black viewport by design)")
		get_tree().quit(0)
		return

	var sub: SubViewport = zone.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var stage: Node3D = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage") as Node3D
	var prot: Node3D = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as Node3D
	if sub == null or stage == null or prot == null:
		print("AE_CAPTURE: SubViewport / stage / protagonist missing")
		get_tree().quit(1)
		return

	# Suppress combat for the capture: roamers chase but never touch-fight.
	var roamers := zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/Roamers")
	if roamers != null:
		for r in roamers.get_children():
			r.set("contact_radius", 0.0)
			r.set("aggro_radius", 8.0)

	var cam: Camera3D = stage.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		print("AE_CAPTURE: no Camera3D in stage")
		get_tree().quit(1)
		return

	await get_tree().create_timer(0.6).timeout
	for shot in SHOTS:
		prot.global_position = shot["pos"]
		# Park the camera, look at the target, wait a beat for the tween-free
		# frame, then capture.
		cam.global_position = shot["cam"]
		var look: Vector3 = shot["look"]
		cam.look_at(look, Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
		var img := sub.get_texture().get_image()
		var out: String = _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(out)
		print("AE_CAPTURE: wrote " + out)

	print("AE_CAPTURE: done")
	get_tree().quit(0)


func _report(zone: Node) -> void:
	var stage: Node = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	if stage == null:
		return
	var env := stage.get_node_or_null("AetherfallEnv")
	print("AE_CAPTURE: env = " + str(env != null))
	var gates := stage.get_node_or_null("Gates")
	if gates != null:
		for g in gates.get_children():
			print("AE_CAPTURE: gate = " + g.name)
	var roamers := stage.get_node_or_null("Roamers")
	if roamers != null:
		print("AE_CAPTURE: roamers = " + str(roamers.get_child_count()))
	var beacon := stage.get_node_or_null("ShardBeacon")
	if beacon != null:
		print("AE_CAPTURE: beacon = " + beacon.name + " at " + str(beacon.global_position))
	var treasure := stage.get_node_or_null("CaveTreasure")
	if treasure != null:
		print("AE_CAPTURE: treasure = " + treasure.name)
	var shrine := stage.get_node_or_null("AetherShrine")
	if shrine != null:
		print("AE_CAPTURE: shrine = " + shrine.name)
