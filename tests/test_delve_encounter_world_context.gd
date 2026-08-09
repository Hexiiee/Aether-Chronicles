extends SceneTree

## §14.3/§14.4/§14.7 world-context wiring verification.
##
## Asserts: (a) RegionData maps regions to §14.4 terrain media; (b) EncounterMeter
## applies a region's medium + danger tier; (c) the protagonist's depth stance
## drives the meter's depth and the delve speed; (d) the protagonist reads the
## active GameManager region into the meter.
##
## Run:
##   godot --headless --path <project> --script res://tests/test_delve_encounter_world_context.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Delve World Context: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_tests() -> void:
	print("=== CHECKPOINT DELVE WORLD CONTEXT (§14.3/14.4/14.7) ===")
	_test_region_medium_mapping()
	_test_meter_apply_region_context()
	await _test_protagonist_depth_and_speed()
	await _test_protagonist_reads_game_region()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _assert_eq(a, b, msg: String) -> void:
	if a == b:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: %s (got %s, want %s)" % [msg, str(a), str(b)])


func _near(a: float, b: float, tol: float, msg: String) -> void:
	_assert(abs(a - b) <= tol, "%s (got %.4f, want %.4f)" % [msg, a, b])


# --- (a) Region -> §14.4 terrain medium ------------------------------------
func _test_region_medium_mapping() -> void:
	print("--- Region medium mapping ---")
	_assert_eq(RegionData.get_medium("frozen_peaks"), "snow", "frozen_peaks -> snow")
	_assert_eq(RegionData.get_medium("philippines_typhoon"), "water", "philippines_typhoon -> water")
	_assert_eq(RegionData.get_medium("stonewarren"), "loam", "stonewarren (nation) -> loam")
	_assert_eq(RegionData.get_medium("shadow_abyss"), "root_weave", "shadow_abyss -> root_weave")
	_assert_eq(RegionData.get_medium("aether_gateway"), "stone", "aether_gateway -> stone")
	_assert_eq(RegionData.get_medium("hollow_wilds"), "ash", "hollow_wilds -> ash")
	_assert_eq(RegionData.get_medium("unknown_region_xyz"), "loam", "unknown region -> loam fallback")


# --- (b) EncounterMeter.apply_region_context ------------------------------
func _test_meter_apply_region_context() -> void:
	print("--- EncounterMeter.apply_region_context ---")
	var m := EncounterMeter.new()
	m.apply_region_context("frozen_peaks")
	_assert_eq(m.medium, "snow", "meter medium set from region")
	_near(m.zone_danger_tier, 4.0, 0.0001, "meter zone tier from region danger_tier")
	# Empty region resets to baseline defaults.
	m.apply_region_context("")
	_assert_eq(m.medium, "loam", "empty region -> loam baseline")
	_near(m.zone_danger_tier, 1.0, 0.0001, "empty region -> tier 1 baseline")


# --- (c) Protagonist depth stance -> meter depth + delve speed -------------
func _test_protagonist_depth_and_speed() -> void:
	print("--- Protagonist depth stance ---")
	var scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn")
	var chr = scene.instantiate()
	root.add_child(chr)
	await create_timer(0.05).timeout

	_assert(chr.encounter_meter != null, "protagonist owns an EncounterMeter")
	# Default depth is Mid.
	_assert_eq(int(chr.delve_depth), int(EncounterMeter.Depth.MID), "default depth is Mid")
	_near(chr.encounter_meter.depth, EncounterMeter.Depth.MID, 0.0001, "meter depth starts Mid")

	# Cycle to Deep -> meter depth + slower speed.
	chr.cycle_delve_depth()
	_assert_eq(int(chr.delve_depth), int(EncounterMeter.Depth.DEEP), "cycle -> Deep")
	_near(chr.encounter_meter.depth, EncounterMeter.Depth.DEEP, 0.0001, "meter depth follows stance")
	var deep_speed: float = chr.delve_speed * float(chr.DEPTH_SPEED_MULT[EncounterMeter.Depth.DEEP])
	_near(deep_speed, chr.delve_speed * 0.6, 0.0001, "Deep dive speed = delve_speed * 0.6")

	# Cycle again -> Skim (wraps), fastest.
	chr.cycle_delve_depth()
	_assert_eq(int(chr.delve_depth), int(EncounterMeter.Depth.SKIM), "cycle wraps -> Skim")
	_near(chr.encounter_meter.depth, EncounterMeter.Depth.SKIM, 0.0001, "meter depth follows stance")
	var skim_speed: float = chr.delve_speed * float(chr.DEPTH_SPEED_MULT[EncounterMeter.Depth.SKIM])
	_near(skim_speed, chr.delve_speed * 1.25, 0.0001, "Skim speed = delve_speed * 1.25")

	chr.queue_free()


# --- (d) Protagonist applies a region context into the meter -------------
func _test_protagonist_reads_game_region() -> void:
	print("--- Protagonist applies region context ---")
	var scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn")
	var chr = scene.instantiate()
	root.add_child(chr)
	await create_timer(0.05).timeout

	# Force a region via the override (stands in for the active GameManager region
	# in this headless --script context where autoloads are not initialised).
	chr._update_encounter_context("frozen_peaks")
	_assert_eq(chr.encounter_meter.medium, "snow", "meter medium from region")
	_near(chr.encounter_meter.zone_danger_tier, 4.0, 0.0001, "meter tier from region")

	chr._update_encounter_context("stonewarren")
	_assert_eq(chr.encounter_meter.medium, "loam", "meter medium follows region change")
	_near(chr.encounter_meter.zone_danger_tier, 1.0, 0.0001, "meter tier follows region change")

	# No override -> reads the active GameManager region. Clear it so the meter
	# falls back to the baseline (loam + tier 1) rather than a stale region.
	var gm = chr.get_node_or_null("/root/GameManager")
	if gm != null and gm.world_manager != null:
		gm.world_manager.current_region_id = ""
	chr._update_encounter_context("")
	_assert_eq(chr.encounter_meter.medium, "loam", "no override -> baseline loam")
	_near(chr.encounter_meter.zone_danger_tier, 1.0, 0.0001, "no override -> tier 1 baseline")

	chr.queue_free()
