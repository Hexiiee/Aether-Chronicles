extends Node
## =============================================================================
## AETHERFALL UNDERLAYER CAPTURE HARNESS (dev tool, not shipped)
##
## The delve subviewport's texture renders once per process and never refreshes
## (UPDATE_ALWAYS notwithstanding), so each shot runs as its OWN process:
## park the protagonist at `pos`, let delve_biome's head-only camera follow,
## capture the first (settled) render, quit. One process per shot.
##
## Windowed run:
##   godot --path <project> res://_ae_delve_capture.tscn -- shot=ad2 outdir=C:/p
## =============================================================================

const ZONE_SCENE := "res://scenes/world/delve_aetherfall.tscn"

var _outdir := "C:/Users/joshu/3D Blending/aetherfall_capture"
var _shot := "ad1_root_corridor"

# (name, protagonist park, look target) — camera follows the head at +0.62/1.35.
const SHOTS := {
	"ad1_root_corridor": {"pos": Vector3(0, 0, -2), "look": Vector3(-3, 0.8, 4)},
	"ad2_under_river": {"pos": Vector3(0, 0, 4), "look": Vector3(6, 0.4, 1)},
	"ad3_falls_pool": {"pos": Vector3(0, 0, -14), "look": Vector3(3, 0.4, -15)},
	"ad4_buried_ruin": {"pos": Vector3(10, 0, -2), "look": Vector3(21, 1.6, -7)},
	"ad5_crystal_pocket": {"pos": Vector3(14, 0, -12), "look": Vector3(15, 1.0, -13)},
	"ad6_eruption_combat": {"pos": Vector3(0, 0, -2), "look": Vector3(-3, 0.8, 4)},
}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("outdir="):
			_outdir = a.substr(7)
		elif a.begins_with("shot="):
			_shot = a.substr(5)
	DirAccess.make_dir_recursive_absolute(_outdir)
	call_deferred("_call")


func _call() -> void:
	var scene: PackedScene = load(ZONE_SCENE)
	var zone: Node = scene.instantiate()
	zone.name = "AeDelveLive"
	get_tree().root.add_child(zone)
	var prev_scene: Node = get_tree().current_scene
	get_tree().current_scene = zone
	var sub: SubViewport = zone.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var stage: Node3D = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage") as Node3D
	var prot: Node3D = stage.get_node_or_null("AetherlingProtagonist25D") as Node3D
	var cam: Camera3D = stage.get_node_or_null("Camera3D") as Camera3D
	if sub == null or stage == null or prot == null or cam == null:
		print("AEL_CAPTURE: viewport/stage/protagonist/camera missing")
		get_tree().quit(1)
		return
	# Park BEFORE the settle: the delve subviewport only renders once, so the
	# protagonist must be in place before the entrance/head-follow settles.
	var cfg: Dictionary = SHOTS[_shot]
	prot.global_position = cfg["pos"]
	cam.global_position = cfg["pos"] + Vector3(0, 0.62, 1.35)
	cam.look_at(cfg["look"], Vector3.UP)
	for i in 90:
		await get_tree().process_frame

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("AEL_CAPTURE: headless — skipping frames")
		get_tree().quit(0)
		return

	# Eruption shot: top the EncounterMeter through the protagonist's public
	# API; the controller's tall-grass handoff swaps the delve view for the
	# combat arena (added to the root viewport, so it renders live).
	if _shot == "ad6_eruption_combat":
		var meter: EncounterMeter = prot.get("encounter_meter")
		if meter != null:
			meter.spike(9999.0)
		for i in 60:
			await get_tree().process_frame
		var root_img := get_viewport().get_texture().get_image()
		var root_out: String = _outdir + "/ad6_eruption_combat.png"
		root_img.save_png(root_out)
		print("AEL_CAPTURE: wrote " + root_out)
		get_tree().current_scene = prev_scene
		get_tree().quit(0)
		return

	await get_tree().create_timer(0.5).timeout
	var img := sub.get_texture().get_image()
	var out: String = _outdir + "/" + _shot + ".png"
	img.save_png(out)
	print("AEL_CAPTURE: wrote " + out)
	get_tree().current_scene = prev_scene
	get_tree().quit(0)
