extends Node
## =============================================================================
## WEATHER CAPTURE HARNESS (dev tool, not shipped)
##
## Captures delve_snow under SUNNY vs SNOW weather to prove the shared
## WeatherManager state drives the same scene's lighting/fog/particles.
##
## Windowed run:
##   godot --path <project> res://_weather_capture.tscn -- outdir=C:/path
## =============================================================================

const ZONE_SCENE := "res://scenes/world/delve_snow.tscn"

var _outdir := "C:/Users/joshu/3D Blending/weather_capture"

const SHOTS := [
	{"name": "w_snow_sunny", "weather": "SUNNY"},
	{"name": "w_snow_snowing", "weather": "SNOW"},
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("outdir="):
			_outdir = a.substr(7)
	DirAccess.make_dir_recursive_absolute(_outdir)
	call_deferred("_call")


func _call() -> void:
	var scene: PackedScene = load(ZONE_SCENE)
	var zone: Node = scene.instantiate()
	zone.name = "WeatherLive"
	get_tree().root.add_child(zone)
	# WeatherManager anchors to tree.current_scene's stage — point it at the
	# zone so the env/sun tweens actually target the live scene.
	var prev_scene: Node = get_tree().current_scene
	get_tree().current_scene = zone
	for i in 60:
		await get_tree().process_frame

	var headless := DisplayServer.get_name() == "headless"
	if headless:
		print("WX_CAPTURE: headless — skipping frames")
		get_tree().quit(0)
		return

	var sub: SubViewport = zone.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	var stage: Node3D = zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage") as Node3D
	if sub == null or stage == null:
		print("WX_CAPTURE: viewport/stage missing")
		get_tree().quit(1)
		return
	var prot: Node3D = stage.get_node_or_null("AetherlingProtagonist25D") as Node3D
	var cam: Camera3D = stage.get_node_or_null("Camera3D") as Camera3D
	var wm := get_node_or_null("/root/WeatherManager")

	await get_tree().create_timer(0.6).timeout
	# Pre-warm the refs: delve_biome's SUNNY set ran before the stage was
	# discoverable (current_scene swap), so force a refresh via a rain ping.
	if wm != null and wm.get("_env") == null and wm.has_method("set_weather"):
		wm.set_weather(wm.Weather.RAIN, true)
		wm.set_weather(wm.Weather.SUNNY, true)
	await get_tree().create_timer(1.0).timeout
	for shot in SHOTS:
		if prot != null:
			prot.global_position = Vector3(0, 0, 2)
		if cam != null:
			cam.global_position = Vector3(0, 6, 16)
			cam.look_at(Vector3(0, 0, 0), Vector3.UP)
		if wm != null and wm.has_method("set_weather"):
			if shot["weather"] == "SNOW":
				wm.set_weather(wm.Weather.SNOW, false)
			else:
				wm.set_weather(wm.Weather.SUNNY, false)
		await get_tree().create_timer(2.6).timeout  # let the transition tween land
		var img := sub.get_texture().get_image()
		var out: String = _outdir + "/" + str(shot["name"]) + ".png"
		img.save_png(out)
		print("WX_CAPTURE: wrote " + out)

	get_tree().current_scene = prev_scene
	print("WX_CAPTURE: done")
	get_tree().quit(0)
