extends SceneTree

## §14.6 Delve Verbs + §14.7 eruption hand-off verification.
##
## Instantiates the real delve-demo scene and exercises each of the five delve
## verbs (Periscope Peek, Dive-Dash, Burrow Ambush, Hold Breath, Mound Bait),
## asserting they drive the already-built Encounter Meter / Vigor / Courage
## systems correctly, and that Burrow Ambush's first-strike advantage rides the
## eruption data into the CombatManager (the eruption hand-off).
##
## Run:
##   godot --headless --path <project> --script res://tests/test_delve_verbs.gd

var _passed := 0
var _failed := 0
var _demo: Node = null


# Closures that assign to captured locals are unreliable in this GDScript build,
# so the eruption flags live on a small helper object and are read back as fields.
class VerbCounter extends RefCounted:
	var erupted := false
	var first_strike := false
	var feral_passed := false
	func on_erupt(d: Dictionary) -> void:
		erupted = true
		first_strike = d.get("first_strike", false)
	func on_feral_passed() -> void:
		feral_passed = true


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Delve Verbs (§14.6): Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_tests() -> void:
	print("=== CHECKPOINT DELVE VERBS (§14.6) ===")
	await _test_verbs()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _prot() -> AetherlingProtagonist25D:
	return _demo.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as AetherlingProtagonist25D


## Find a launched combat arena (CombatManager child of the demo).
func _find_arena() -> Node:
	for c in _demo.get_children():
		if c is CombatManager:
			return c
	return null


func _test_verbs() -> void:
	print("--- Delve verbs drive Encounter Meter / Vigor / Courage ---")
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn")
	_demo = scene.instantiate()
	root.add_child(_demo)
	await create_timer(0.1).timeout

	var p := _prot()
	_assert(p != null, "protagonist resolved")
	_assert(p.encounter_meter != null, "protagonist owns an EncounterMeter")
	_assert(p.vigor != null, "protagonist owns a shared Vigor pool")
	_assert(p.courage != null, "protagonist owns a Courage meter")
	# Verbs are only active while Delving (outside a safe zone).
	p.is_delving = true

	# 1) Periscope Peek — toggle, zero fill, no movement.
	p.periscope_peek()
	_assert(p.is_periscoping, "Periscope Peek engages")
	p.end_periscope()
	_assert(not p.is_periscoping, "Periscope Peek disengages")

	# 2) Dive-Dash — big meter spike (no eruption when low) + spends Vigor.
	p.encounter_meter.reset()
	var vigor_before := p.vigor.current
	var ratio_before := p.encounter_meter.get_ratio()
	p.dive_dash()
	_assert(p.encounter_meter.get_ratio() > ratio_before, "Dive-Dash spikes the Encounter Meter")
	_assert(p.vigor.current < vigor_before, "Dive-Dash spends Vigor")
	_assert(p.encounter_meter.get_ratio() < 1.0, "Dive-Dash on a low meter does not erupt")

	# 3) Hold Breath — freezes; an imminent feral slips by (meter cleared).
	p.encounter_meter.fill = p.encounter_meter.MAX_FILL * 0.95
	var cb2 := VerbCounter.new()
	p.feral_passed.connect(cb2.on_feral_passed)
	p.hold_breath()
	_assert(p.is_holding_breath, "Hold Breath engages")
	_assert(cb2.feral_passed, "Hold Breath lets an imminent feral pass")
	_assert(p.encounter_meter.get_ratio() == 0.0, "Hold Breath clears the meter (no combat)")
	p.hold_breath()  # toggle off
	_assert(not p.is_holding_breath, "Hold Breath disengages")

	# 4) Mound Bait — consumable drops a decoy that quiets the delve.
	p.mound_bait_count = 1
	p.encounter_meter.stealth_bonus = 1.0
	p.drop_mound_bait()
	_assert(p.mound_bait_count == 0, "Mound Bait consumed one charge")
	_assert(p.encounter_meter.stealth_bonus > 1.0, "Mound Bait boosts stealth_bonus (quieter delve)")

	# 5) Burrow Ambush — erupts beneath a detected feral with first-strike.
	# Clear any leftover grace window (e.g. from Hold Breath) so the ambush can fire.
	# NOTE: use a Counter object, not a closure over a local — GDScript in this
	# build does not reliably assign captured locals inside connect() callbacks.
	p.encounter_meter.reset()
	p.encounter_meter.fill = p.encounter_meter.MAX_FILL * 0.9
	var cb := VerbCounter.new()
	p.eruption.connect(cb.on_erupt)
	p.burrow_ambush()
	await create_timer(0.2).timeout
	_assert(cb.erupted, "Burrow Ambush forces an eruption")
	_assert(cb.first_strike, "Burrow Ambush carries first_strike into the eruption data")
	var arena := _find_arena()
	_assert(arena != null, "eruption hand-off launched a CombatManager arena")
	if arena != null:
		_assert(arena.player_first_strike == true,
			"hand-off passes first_strike to the CombatManager (player opens)")

	_demo.queue_free()
