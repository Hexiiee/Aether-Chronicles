extends SceneTree

# §14.9 — MOVEMENT ABILITIES: live integration test (run as a SCENE).
#
# Mirrors test_discovery_event_flow.gd: static run_all_tests() + assert
# helpers, driven by the _live_count_runner scene (NOT --script) so the
# GameManager autoload (and its element_discovery / world_manager children)
# exist at runtime — FastTravel reads GameManager.combat_active and the
# persistent save flags directly.
#
# Live run (correct method for autoload-dependent suites):
#   godot --headless --path <project> res://_live_count_runner.tscn
#     -- LIVE_TARGET=test_movement_abilities
#
# Covers:
#   Glide   — stamina drain rate, cutoff at 0, measurable fall-speed reduction,
#             regen when grounded.
#   FastTravel — undiscovered excluded, discovered listed, save/load persists,
#             teleport moves to correct region, blocked while in combat.

static var _passed: int = 0
static var _failed: int = 0


func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT 14.9: MOVEMENT ABILITIES ===")
	print()

	test_stamina_meter_drain_and_regen()
	print()

	test_glide_drains_stamina()
	print()

	test_glide_cutoff_at_zero()
	print()

	test_glide_fall_speed_reduction()
	print()

	test_glide_regen_when_grounded()
	print()

	test_undiscovered_excluded()
	print()

	test_discovered_included()
	print()

	test_save_load_persists()
	print()

	test_travel_blocked_in_combat()
	print()

	test_glide_gate_sinkhole()
	print()

	test_glide_gate_chasm()
	print()

	test_glide_gate_aether_rift()
	print()

	test_fast_travel_lands_at_waypoint()


# -----------------------------------------------------------------------------
# Isolated reset so waypoint flags / region / combat state never leak between
# tests. The discovery flags are cleared (and the save file removed) here.
# -----------------------------------------------------------------------------

static func _reset_state() -> void:
	GameManager.element_discovery.reset_progress()
	GameManager.quest_progression.reset()
	GameManager.world_manager.reset()
	GameManager.combat_active = false
	GameManager.set_player_flag("unlocked_glide", false)
	GameManager.world_spawn_override = Vector3.ZERO


# -----------------------------------------------------------------------------
# GLIDE / STAMINA
# -----------------------------------------------------------------------------

static func test_stamina_meter_drain_and_regen() -> void:
	print("--- Test 1: StaminaMeter drain/regen/depletion ---")
	var m := StaminaMeter.new()
	m.max_value = 100.0
	m.current = 100.0

	m.drain(18.0)
	assert_approx(m.current, 82.0, 0.001, "drain(18) reduces current by 18")
	assert_false(m.is_depleted(), "not depleted at 82")

	m.drain(1000.0)
	assert_equals(m.current, 0.0, "drain never goes below 0 (clamped)")
	assert_true(m.is_depleted(), "is_depleted() true at 0")
	assert_false(m.is_full(), "not full at 0")

	m.regen(25.0)
	assert_approx(m.current, 25.0, 0.001, "regen(25) raises current by 25")
	m.regen(1000.0)
	assert_equals(m.current, 100.0, "regen never exceeds max_value (clamped)")
	assert_true(m.is_full(), "is_full() true at max")

	m.refill()
	assert_equals(m.current, 100.0, "refill() restores to max")
	assert_approx(m.get_ratio(), 1.0, 0.001, "get_ratio() == 1.0 when full")
	print("PASS")


static func test_glide_drains_stamina() -> void:
	print("--- Test 2: GlideController drains stamina while gliding ---")
	var g := GlideController.new()
	g.unlocked = true
	g.stamina.max_value = 100.0
	g.stamina.current = 100.0

	# 1.0s of gliding (10 steps of 0.1s) while airborne + holding.
	for i in 10:
		g.update(0.1, true, true)

	assert_true(g.is_gliding(), "state is GLIDING while airborne + holding")
	assert_approx(g.stamina.current, 100.0 - GlideController.DRAIN_PER_SEC * 1.0, 0.5,
		"stamina drained ~DRAIN_PER_SEC*time (%f)" % g.stamina.current)
	assert_true(g.stamina.current < 100.0, "stamina strictly decreased while gliding")
	print("PASS")


static func test_glide_cutoff_at_zero() -> void:
	print("--- Test 3: GlideController cuts off at 0 stamina ---")
	var g := GlideController.new()
	g.unlocked = true
	g.stamina.max_value = 100.0
	g.stamina.current = 100.0

	# ~6s of gliding: 100 / 18 ~= 5.56s, so stamina hits 0 and disengages.
	for i in 60:
		g.update(0.1, true, true)

	assert_true(g.stamina.is_depleted(), "stamina fully depleted after long glide")
	assert_false(g.is_gliding(), "no longer GLIDING once stamina is gone")
	assert_equals(g.state, GlideController.State.AIRBORNE, "fallback state is AIRBORNE (normal fall)")
	assert_false(g.can_glide(), "can_glide() false at empty stamina")
	print("PASS")


static func test_glide_fall_speed_reduction() -> void:
	print("--- Test 4: GlideController gives measurable fall-speed reduction ---")
	var g := GlideController.new()
	g.unlocked = true
	g.stamina.max_value = 100.0
	g.stamina.current = 100.0

	# Not gliding (airborne, NOT holding) -> normal fall multiplier (1.0).
	g.update(0.1, true, false)
	var normal_mult := g.get_fall_speed_multiplier()
	assert_equals(normal_mult, 1.0, "normal fall multiplier is 1.0 (no reduction)")

	# Gliding (airborne + holding) -> reduced multiplier.
	g.update(0.1, true, true)
	var glide_mult := g.get_fall_speed_multiplier()
	assert_true(g.is_gliding(), "now GLIDING")
	assert_approx(glide_mult, GlideController.FALL_SPEED_MULTIPLIER, 0.001,
		"gliding fall-speed multiplier is the reduced constant")
	assert_true(glide_mult < normal_mult,
		"gliding multiplier (%f) is measurably less than normal fall (%f)" % [glide_mult, normal_mult])

	# Horizontal control is also reduced while gliding.
	assert_approx(g.get_horizontal_control(), GlideController.HORIZONTAL_CONTROL, 0.001,
		"horizontal control reduced while gliding")
	print("PASS")


static func test_glide_regen_when_grounded() -> void:
	print("--- Test 5: GlideController regenerates stamina when grounded ---")
	var g := GlideController.new()
	g.unlocked = true
	g.stamina.max_value = 100.0
	g.stamina.current = 40.0

	# Grounded (not airborne) regenerates.
	for i in 10:
		g.update(0.1, false, false)

	assert_equals(g.state, GlideController.State.GROUNDED, "state is GROUNDED when not airborne")
	assert_true(g.stamina.current > 40.0, "stamina increased while grounded")
	assert_approx(g.stamina.current, 40.0 + GlideController.REGEN_PER_SEC * 1.0, 0.5,
		"stamina regen ~REGEN_PER_SEC*time")
	print("PASS")


# -----------------------------------------------------------------------------
# FAST TRAVEL
# -----------------------------------------------------------------------------

static func test_undiscovered_excluded() -> void:
	print("--- Test 6: Undiscovered waypoints are excluded ---")
	_reset_state()
	var ft := FastTravel.new()

	assert_equals(ft.get_discovered_waypoints().size(), 0, "no waypoints discovered on fresh save")
	assert_false(ft.is_discovered("emberhold_spire"), "emberhold_spire not discovered initially")
	assert_false(ft.get_available_waypoints().has("emberhold_spire"),
		"undiscovered waypoint is NOT in the available list")
	assert_false(ft.travel_to("emberhold_spire"), "cannot travel to an undiscovered waypoint")
	assert_false(ft.can_travel_to("emberhold_spire"), "can_travel_to false for undiscovered")
	_reset_state()
	print("PASS")


static func test_discovered_included() -> void:
	print("--- Test 7: Discovered waypoints appear and teleport works ---")
	_reset_state()
	var ft := FastTravel.new()

	assert_true(ft.discover_waypoint("emberhold_spire"), "discover_waypoint returns true for a valid id")
	assert_true(ft.is_discovered("emberhold_spire"), "waypoint is discovered after discovery")
	assert_true(ft.get_available_waypoints().has("emberhold_spire"),
		"discovered waypoint IS in the available list")
	assert_true(ft.can_travel_to("emberhold_spire"),
		"can_travel_to true for discovered (not in combat)")

	assert_true(ft.travel_to("emberhold_spire"), "travel_to succeeds for discovered waypoint")
	assert_equals(GameManager.get_current_region_id(), "emberhold",
		"teleport moved player into the waypoint's region (emberhold)")
	assert_equals(ft.last_travel_waypoint, "emberhold_spire", "recorded last travelled waypoint")
	assert_equals(ft.last_travel_region, "emberhold", "recorded last travelled region")

	# An unrelated waypoint remains undiscovered.
	assert_false(ft.is_discovered("mirrorfen_dock"), "other waypoints remain undiscovered")
	_reset_state()
	print("PASS")


static func test_save_load_persists() -> void:
	print("--- Test 8: Waypoint discovery persists across save/load ---")
	_reset_state()
	var ft := FastTravel.new()
	ft.discover_waypoint("mirrorfen_dock")

	# Fresh ElementDiscoveryManager that loads from the on-disk save.
	var reloaded := ElementDiscoveryManager.new()
	reloaded._load_progress()
	assert_true(reloaded.get_flag("waypoint_mirrorfen_dock", false),
		"discovered waypoint flag survived a fresh load (save/load round-trip)")
	assert_false(reloaded.get_flag("waypoint_stonewarren_gate", false),
		"undiscovered waypoint did NOT falsely persist")
	_reset_state()
	print("PASS")


static func test_travel_blocked_in_combat() -> void:
	print("--- Test 9: Fast travel is blocked while in combat ---")
	_reset_state()
	var ft := FastTravel.new()
	ft.discover_waypoint("stonewarren_gate")

	GameManager.combat_active = true
	assert_false(ft.can_travel_to("stonewarren_gate"), "can_travel_to false during combat")
	assert_false(ft.travel_to("stonewarren_gate"), "travel_to blocked during combat")
	assert_equals(GameManager.get_current_region_id(), "hollow_wilds",
		"region unchanged when travel blocked (no partial move)")

	GameManager.combat_active = false
	assert_true(ft.travel_to("stonewarren_gate"), "travel_to allowed again after combat ends")
	assert_equals(GameManager.get_current_region_id(), "stonewarren",
		"teleport succeeds once combat is over")
	_reset_state()
	print("PASS")


# -----------------------------------------------------------------------------
# §14.9 — METROIDVANIA GLIDE GATES
# Glide is a real progression gate, not just a movement perk. Each gate is
# locked without the "unlocked_glide" flag and opens once it is set.
# -----------------------------------------------------------------------------

static func test_glide_gate_sinkhole() -> void:
	print("--- Test 10: Hollow Wilds Sinkhole gated behind glide (secret, soft) ---")
	_reset_state()
	var ft := FastTravel.new()

	# Without glide: the glide-gated waypoint cannot be discovered or reached.
	assert_false(ft.discover_waypoint("hollow_wilds_sinkhole"),
		"cannot discover glide-gated sinkhole without unlocked_glide")
	assert_false(ft.is_discovered("hollow_wilds_sinkhole"),
		"glide-gated sinkhole is not discovered without glide")
	assert_false(ft.can_travel_to("hollow_wilds_sinkhole"),
		"cannot travel to glide-gated sinkhole without glide")

	# With glide: discovery + teleport succeed and land in the secret area.
	GameManager.set_player_flag("unlocked_glide", true)
	assert_true(ft.discover_waypoint("hollow_wilds_sinkhole"),
		"discover glide-gated sinkhole once unlocked_glide is set")
	assert_true(ft.is_discovered("hollow_wilds_sinkhole"), "sinkhole discovered with glide")
	assert_true(ft.can_travel_to("hollow_wilds_sinkhole"), "can travel to sinkhole with glide")
	assert_true(ft.travel_to("hollow_wilds_sinkhole"), "travel_to sinkhole succeeds with glide")
	assert_equals(GameManager.get_current_region_id(), "hollow_wilds",
		"teleport to sinkhole lands in hollow_wilds")
	_reset_state()
	print("PASS")


static func test_glide_gate_chasm() -> void:
	print("--- Test 11: Emberhold–Kitehollow chasm gates far-side waypoint (shortcut, soft) ---")
	_reset_state()
	var ft := FastTravel.new()

	# Without glide: the far-side perch (across the chasm) is unreachable.
	assert_false(ft.discover_waypoint("kitehollow_perch"),
		"cannot discover far-side perch without glide")
	assert_false(ft.can_travel_to("kitehollow_perch"), "cannot travel to perch without glide")

	# With glide: the shortcut opens.
	GameManager.set_player_flag("unlocked_glide", true)
	assert_true(ft.discover_waypoint("kitehollow_perch"),
		"discover far-side perch once glide unlocked")
	assert_true(ft.travel_to("kitehollow_perch"), "travel_to perch succeeds with glide")
	assert_equals(GameManager.get_current_region_id(), "kitehollow",
		"chasm shortcut lands in kitehollow")
	_reset_state()
	print("PASS")


static func test_glide_gate_aether_rift() -> void:
	print("--- Test 12: Aether Rift approach gated behind glide (required, hard) ---")
	_reset_state()

	# Without glide: entering the region is blocked (required critical path).
	assert_false(GameManager.travel_to("aether_rift"),
		"cannot travel to aether_rift without glide")
	assert_equals(GameManager.get_current_region_id(), "hollow_wilds",
		"region unchanged when aether_rift entry is blocked")

	# With glide: entry succeeds.
	GameManager.set_player_flag("unlocked_glide", true)
	assert_true(GameManager.travel_to("aether_rift"),
		"travel_to aether_rift succeeds once glide unlocked")
	assert_equals(GameManager.get_current_region_id(), "aether_rift",
		"aether_rift entered with glide (hard gate satisfied)")

	# Non-gated regions are unaffected by the glide requirement.
	GameManager.set_player_flag("unlocked_glide", false)
	assert_true(GameManager.travel_to("emberhold"),
		"non-glide-gated region still enterable without glide")
	_reset_state()
	print("PASS")


static func test_fast_travel_lands_at_waypoint() -> void:
	print("--- Test 13: Fast travel hands the beacon landing to the destination ---")
	_reset_state()
	var ft := FastTravel.new()
	assert_true(ft.discover_waypoint("ash_reaches_beacon"), "discover the ash_reaches beacon")
	# Cross-region travel: park in Stonewarren, teleport to the Ash Reaches beacon.
	assert_true(GameManager.travel_to("stonewarren"), "park in stonewarren")
	GameManager.world_spawn_override = Vector3.ZERO
	assert_true(ft.travel_to("ash_reaches_beacon"), "travel to ash_reaches_beacon")
	assert_equals(GameManager.get_current_region_id(), "ash_reaches", "region switched to ash_reaches")
	assert_equals(GameManager.world_spawn_override, Vector3(0, 0, 47),
		"spawn override set to the beacon's world landing")
	# Same-region re-travel: accepted, but must NOT leave a stale override for
	# the next scene swap (the destination is already loaded).
	GameManager.world_spawn_override = Vector3.ZERO
	assert_true(ft.travel_to("ash_reaches_beacon"), "same-region re-travel accepted")
	assert_equals(GameManager.world_spawn_override, Vector3.ZERO,
		"no stale override for a same-region re-travel")
	# A waypoint without an authored world landing (emberhold) never sets one.
	GameManager.world_spawn_override = Vector3.ZERO
	assert_true(ft.discover_waypoint("emberhold_spire"), "discover emberhold_spire")
	assert_true(GameManager.travel_to("ash_reaches"), "park in ash_reaches")
	assert_true(ft.travel_to("emberhold_spire"), "travel to emberhold_spire")
	assert_equals(GameManager.world_spawn_override, Vector3.ZERO,
		"no override for a waypoint without a world_position")
	_reset_state()
	print("PASS")


# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as test_discovery_event_flow.gd)
# -----------------------------------------------------------------------------

static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1


static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1


static func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1


static func assert_approx(actual: float, expected: float, tolerance: float, message: String) -> void:
	if abs(actual - expected) > tolerance:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected ~" + str(expected) + ")")
	else:
		_passed += 1
