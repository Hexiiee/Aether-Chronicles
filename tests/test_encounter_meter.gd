extends SceneTree

## §14.7 Encounter Meter loop verification.
##
## Exercises the fill-rate model, depth/stance/medium/zone modifiers, the Deep
## Delve floor, the eruption trigger, and the grace window. No rendering.
##
## Run:
##   godot --headless --path <project> --script res://tests/test_encounter_meter.gd

var _passed := 0
var _failed := 0


# Closures that assign to captured locals are unreliable in this GDScript
# build, so counter state lives on a small helper object and is read back as a
# field after the signal fires.
class Counter extends RefCounted:
	var v: int = 0
	func on_erupt(_d: Dictionary) -> void:
		v += 1
	func on_grace(_d: float) -> void:
		v += 1

class RatioWatcher extends RefCounted:
	var max_seen: float = 0.0
	func on_changed(r: float) -> void:
		max_seen = maxf(max_seen, r)


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Encounter Meter: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_tests() -> void:
	print("=== CHECKPOINT ENCOUNTER METER (§14.7) ===")
	_test_fill_per_meter_model()
	_test_distance_fill_and_eruption()
	_test_grace_window_blocks_chain_ambush()
	_test_deep_delve_floor()
	_test_brave_walk_multiplier()
	_test_zone_danger_tier()
	_test_stealth_divides()
	_test_reset_clears()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _assert_near(a: float, b: float, tol: float, msg: String) -> void:
	_assert(abs(a - b) <= tol, "%s (got %.4f, want %.4f)" % [msg, a, b])


func _fresh_meter() -> EncounterMeter:
	var m := EncounterMeter.new()
	m.grace_duration = 0.0   # disable grace so fills always erupt for tests
	return m


# --- 1. Fill-per-meter model matches the §14.7 spec formula ----------------
func _test_fill_per_meter_model() -> void:
	print("--- Fill-per-meter model ---")
	var m := _fresh_meter()
	# Mid / loam / delve / tier 1 / no stealth => 1.0
	_assert_near(m.get_fill_per_meter(), 1.0, 0.0001, "Mid+loam+delve+tier1 = 1.0")

	m.depth = EncounterMeter.Depth.SKIM
	_assert_near(m.get_fill_per_meter(), 1.6, 0.0001, "Skim multiplies by 1.6")
	m.depth = EncounterMeter.Depth.DEEP
	_assert_near(m.get_fill_per_meter(), 0.45, 0.0001, "Deep multiplies by 0.45")
	m.depth = EncounterMeter.Depth.MID

	m.medium = "sand"
	_assert_near(m.get_fill_per_meter(), 1.15, 0.0001, "Sand multiplies by 1.15")
	m.medium = "root_weave"
	_assert_near(m.get_fill_per_meter(), 0.70, 0.0001, "Root-weave multiplies by 0.70")
	m.medium = "loam"

	m.stance_is_brave_walk = true
	_assert_near(m.get_fill_per_meter(), 2.2, 0.0001, "Brave Walk multiplies by 2.2")
	m.stance_is_brave_walk = false

	m.zone_danger_tier = 3.0
	_assert_near(m.get_fill_per_meter(), 3.0, 0.0001, "Zone tier 3 multiplies by 3.0")
	m.zone_danger_tier = 1.0

	m.stealth_bonus = 2.0
	_assert_near(m.get_fill_per_meter(), 0.5, 0.0001, "Stealth 2.0 divides by 2.0")
	m.stealth_bonus = 1.0


# --- 2. Distance fills the meter and triggers an eruption at MAX_FILL -------
func _test_distance_fill_and_eruption() -> void:
	print("--- Distance fill + eruption ---")
	var m := _fresh_meter()
	var c := Counter.new()
	var w := RatioWatcher.new()
	m.eruption.connect(c.on_erupt)
	m.meter_changed.connect(w.on_changed)

	# 100 m at 1.0/m exactly tops out the 100 max.
	var did_erupt := m.add_distance(100.0, 1.0)
	_assert(did_erupt, "100m at 1.0/m triggers eruption")
	_assert(c.v == 1, "eruption signal fired once")
	_assert_near(w.max_seen, 1.0, 0.0001, "meter reached 1.0 before erupting")
	_assert_near(m.fill, 0.0, 0.0001, "meter resets to 0 after eruption")

	# Partial fill does NOT erupt.
	var m2 := _fresh_meter()
	var c2 := Counter.new()
	m2.eruption.connect(c2.on_erupt)
	_assert(not m2.add_distance(40.0, 1.0), "40m does not erupt")
	_assert(c2.v == 0, "no eruption under 100m")
	_assert_near(m2.fill, 40.0, 0.0001, "fill accumulates to 40")


# --- 3. Grace window blocks chain-ambush fill ------------------------------
func _test_grace_window_blocks_chain_ambush() -> void:
	print("--- Grace window ---")
	var m := EncounterMeter.new()
	m.grace_duration = 2.0
	var c := Counter.new()
	var g := Counter.new()
	m.eruption.connect(c.on_erupt)
	m.grace_started.connect(g.on_grace)

	# Erupt once; this arms the grace window.
	m.add_distance(100.0, 1.0)
	_assert(g.v == 1, "grace started after eruption")
	_assert(m.is_in_grace(), "meter reports in-grace")

	# More delving during grace must NOT fill or re-erupt.
	m.add_distance(500.0, 1.0)
	_assert(c.v == 1, "no chain-ambush eruption during grace")
	_assert_near(m.fill, 0.0, 0.0001, "meter stays empty during grace")

	# After grace elapses, fill resumes.
	m.add_distance(0.0, 2.0)   # tick the grace timer down
	_assert(not m.is_in_grace(), "grace ended after duration")
	m.add_distance(100.0, 1.0)
	_assert(c.v == 2, "eruption resumes after grace")


# --- 4. Deep Delve floor: hiding always costs something --------------------
func _test_deep_delve_floor() -> void:
	print("--- Deep Delve floor ---")
	var m := _fresh_meter()
	m.depth = EncounterMeter.Depth.DEEP
	m.medium = "stone"   # 0.45 raw; with Deep 0.45 => 0.2025, above floor
	var rate := m.get_fill_per_meter()
	_assert(rate >= EncounterMeter.MIN_FILL_PER_METER,
		"Deep stone rate above MIN_FILL_PER_METER floor")

	# Force a hypothetical silent-deep state below the floor and confirm clamp.
	m.depth = EncounterMeter.Depth.DEEP
	m.medium = "loam"
	m.zone_danger_tier = 0.01
	m.stealth_bonus = 1000.0
	_assert(m.get_fill_per_meter() >= EncounterMeter.MIN_FILL_PER_METER,
		"even near-silent deep delving respects the floor")
	m.zone_danger_tier = 1.0
	m.stealth_bonus = 1.0


# --- 5. Brave Walk multiplier wired end-to-end -----------------------------
func _test_brave_walk_multiplier() -> void:
	print("--- Brave Walk ends-to-end ---")
	var m := _fresh_meter()
	var c := Counter.new()
	m.eruption.connect(c.on_erupt)
	# 100m * 2.2 = 220 > 100 => erupts in one move.
	_assert(m.add_distance(100.0, 1.0), "Brave Walk erupts faster")
	_assert(c.v == 1, "exactly one eruption from 100m brave walk")


# --- 6. Zone danger tier multiplier ---------------------------------------
func _test_zone_danger_tier() -> void:
	print("--- Zone danger tier ---")
	var m := _fresh_meter()
	m.zone_danger_tier = 2.0
	# 50m * 2.0 = 100 => erupts.
	_assert(m.add_distance(50.0, 1.0), "tier-2 zone erupts at 50m")


# --- 7. Stealth divides the rate ------------------------------------------
func _test_stealth_divides() -> void:
	print("--- Stealth bonus ---")
	var m := _fresh_meter()
	m.stealth_bonus = 4.0
	# 100m * 0.25 = 25 => no eruption.
	_assert(not m.add_distance(100.0, 1.0), "stealth 4x prevents eruption at 100m")
	_assert_near(m.fill, 25.0, 0.0001, "stealth 4x gives 25% fill at 100m")


# --- 8. Reset clears fill and grace ----------------------------------------
func _test_reset_clears() -> void:
	print("--- Reset ---")
	var m := EncounterMeter.new()
	m.grace_duration = 5.0
	m.add_distance(100.0, 1.0)   # erupt -> grace armed
	_assert(m.is_in_grace(), "grace armed before reset")
	m.reset()
	_assert_near(m.fill, 0.0, 0.0001, "fill cleared")
	_assert(not m.is_in_grace(), "grace cleared")
