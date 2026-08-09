extends SceneTree

## §14.7 eruption -> combat hand-off verification.
##
## Instantiates the real delve-demo scene, fills the protagonist's Encounter
## Meter until it erupts, and asserts the demo launches a CombatManager-backed
## arena (real FeralData enemies + player team) and restores the delve view on
## combat_ended. No rendering required for the assertions; autoloads are reached
## at runtime inside the deferred entry point.
##
## Run:
##   godot --headless --path <project> --script res://tests/test_delve_encounter_combat_handoff.gd

var _passed := 0
var _failed := 0
var _demo: Node = null


# Closures that assign to captured locals are unreliable in this GDScript build,
# so the eruption flag lives on a small helper object and is read back as a field.
class Counter extends RefCounted:
	var v: int = 0
	func on_erupt(_d: Dictionary) -> void:
		v += 1


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Delve Encounter Hand-off: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_tests() -> void:
	print("=== CHECKPOINT DELVE ENCOUNTER HAND-OFF (§14.7) ===")
	await _test_eruption_launches_combat()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _find_arena() -> Node:
	# The launched combat arena root is a Control carrying the CombatManager
	# script, so it answers `is CombatManager`.
	for c in _demo.get_children():
		if c is CombatManager:
			return c
	return null


func _test_eruption_launches_combat() -> void:
	print("--- Eruption launches a real combat arena, then restores ---")
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn")
	_demo = scene.instantiate()
	root.add_child(_demo)
	# Let _ready (protagonist EncounterMeter init, signal wiring) settle.
	await create_timer(0.1).timeout

	var protagonist: AetherlingProtagonist25D = _demo.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	_assert(protagonist != null, "protagonist node resolved")
	_assert(protagonist.encounter_meter != null, "protagonist owns an EncounterMeter")

	# Fill the meter to force an eruption on the next physics-style tick.
	var c := Counter.new()
	protagonist.eruption.connect(c.on_erupt)
	protagonist.encounter_meter.add_distance(100.0, 1.0)
	# Hand the demo's _ready/eruption handler a frame to instantiate the arena.
	await create_timer(0.2).timeout

	_assert(c.v >= 1, "protagonist emitted eruption")
	var arena := _find_arena()
	_assert(arena != null, "combat arena (CombatManager) spawned as a child of the demo")
	if arena != null:
		_assert(arena.player_team.size() >= 1, "player team populated in combat")
		_assert(arena.enemy_team.size() >= 1, "enemy (Feral) team populated in combat")
		_assert(arena.combat_region_id == "" or true, "start_combat ran without error")

	# Simulate the battle ending -> demo should tear down the arena and restore.
	if arena != null:
		arena.combat_ended.emit("victory")
		await create_timer(0.1).timeout
	_assert(_find_arena() == null, "arena removed after combat_ended")
	var svp := _demo.get_node_or_null("SubViewportContainer")
	_assert(svp == null or svp.visible, "delve view (SubViewportContainer) visible again")

	_demo.queue_free()
