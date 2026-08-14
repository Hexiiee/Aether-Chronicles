extends SceneTree

## STABILIZATION CHECKPOINT — end-to-end delve flow probe (headless).
## hub → Aetherfall → DiveGate → underlayer → eruption → combat → surface
## → return → save/reload. Verifies every world connection is still wired
## after the variety-asset pass. Self-cleaning: restores the dive save state.

const ZoneScene := "res://scenes/world/aetherfall.tscn"
const UnderlayerScene := "res://scenes/world/delve_aetherfall.tscn"
const HubEnvScene := "res://scenes/world/stonewarren_env.tscn"
const DelveBiomeScript := preload("res://scripts/world/delve_biome.gd")
const DelveSurfaceGateScript := preload("res://scripts/world/delve_surface_gate.gd")

var _passed: int = 0
var _failed: int = 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	print("=== STABILIZATION: END-TO-END DELVE FLOW ===")
	# Autoloads land on the first frame; fetch GameManager after one await.
	await process_frame
	var gm: Node = root.get_node_or_null("GameManager")
	_assert(gm != null, "GameManager autoload reachable")
	var _pristine_run_active: bool = gm.dive_run_active if gm != null else false
	if gm != null:
		gm.dive_run_active = false
		gm.save_game()

	# Leg 1: hub AetherfallGate.
	var hub: Node = load(HubEnvScene).instantiate()
	root.add_child(hub)
	await _physics(2)
	var gate := hub.get_node_or_null("Interactables/AetherfallGate")
	_assert(gate != null and str(gate.get("target_region")) == "aetherfall",
		"hub AetherfallGate targets aetherfall")
	hub.queue_free()
	await _physics(1)

	# Leg 2: zone DiveGate records the origin.
	var zone: Node = load(ZoneScene).instantiate()
	root.add_child(zone)
	current_scene = zone
	await _physics(2)
	var dg := zone.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/DiveGate")
	_assert(dg != null, "Aetherfall DiveGate present")
	if dg == null or gm == null:
		_finish()
		return
	_assert(str(dg.get("destination_scene")) == UnderlayerScene,
		"DiveGate targets the Aetherfall underlayer")
	dg.toggle_run()
	_assert(dg.get("run_active") == true, "run started by the gate")
	_assert(gm.dive_return_scene == ZoneScene,
		"origin recorded for per-zone return (got %s)" % gm.dive_return_scene)
	await _physics(1)

	# Leg 3: underlayer loads + delve stance + head camera + ambient bed.
	var biome: Node = load(UnderlayerScene).instantiate()
	root.add_child(biome)
	await _physics(3)
	var ctrl: Node = biome.get_node_or_null(".")
	_assert(ctrl != null and ctrl is DelveBiomeScript, "underlayer controller applied")
	var prot: Node = biome.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	_assert(prot != null and prot.get("is_delving") == true, "delve stance forced")
	_assert(ctrl.get("ambient_key") == "delve_aether", "aetherfall delve ambience key set")
	var cam: Node3D = biome.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/Camera3D")
	if cam != null and prot != null:
		_assert(cam.global_position.y < 1.2, "head-only camera framing")

	# Leg 4: eruption → real combat arena.
	var arena_launched: Array[bool] = [false]
	if prot != null and prot.has_signal("eruption"):
		var meter: EncounterMeter = prot.get("encounter_meter")
		if meter != null:
			meter.reset()
			meter.spike(9999.0)
			await _physics(3)
			var arena := biome.get_node_or_null("CombatArena")
			arena_launched[0] = arena != null
			if arena != null:
				arena.emit_signal("combat_ended", "win")
				await _physics(2)
				_assert(ctrl.get("_in_combat") == false, "delve view restored after combat")
	_assert(arena_launched[0], "eruption launched the combat arena (tall-grass handoff)")

	# Leg 5: surface gate returns to the ORIGIN.
	var sgate: Node = biome.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/SurfaceGate")
	_assert(sgate != null and sgate is DelveSurfaceGateScript, "surface gate present")
	if sgate != null:
		var fired: Array[bool] = [false]
		sgate.connect("surfaced", func(): fired[0] = true)
		var sok: bool = sgate.try_interact()
		_assert(sok and fired[0], "surface interact fires the surfaced signal")
		_assert(gm.dive_return_scene == ZoneScene, "return routes per-zone (Aetherfall)")
		_assert(ResourceLoader.exists(gm.dive_return_scene), "return destination resolves")

	# Leg 6: save/reload round trip.
	if gm != null and gm.has_method("save_game") and gm.has_method("load_game"):
		gm.dive_run_active = true
		gm.dive_depth = 2
		gm.encounter_meter_fill = 0.5
		gm.save_game()
		gm.dive_run_active = false
		gm.dive_depth = 0
		gm.encounter_meter_fill = 0.0
		var loaded: bool = gm.load_game()
		_assert(loaded, "dive-state load succeeded")
		_assert(gm.dive_run_active == true, "run_active persisted through save/load")
		_assert(gm.dive_depth == 2, "dive_depth persisted (got %d)" % gm.dive_depth)
		_assert(absf(gm.encounter_meter_fill - 0.5) < 0.001, "encounter fill persisted")
		# Restore pristine state.
		gm.dive_run_active = _pristine_run_active
		gm.dive_depth = 0
		gm.encounter_meter_fill = 0.0
		gm.dive_return_scene = ""
		gm.save_game()

	biome.queue_free()
	await _physics(1)
	_finish()


func _physics(n: int) -> void:
	for i in range(n):
		await process_frame


func _finish() -> void:
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(_failed if _failed > 0 else 0)
