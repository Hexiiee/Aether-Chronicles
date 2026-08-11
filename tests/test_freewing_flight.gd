extends SceneTree

# §16.1 — FREEWING MANTLE FLIGHT: live integration test (run as a SCENE).
#
# Mirrors test_movement_abilities.gd: static run_all_tests() + assert helpers,
# driven by the _live_count_runner scene (NOT --script) so the GameManager
# autoload (progression / element_discovery / world_manager) exists at runtime —
# the Freewing API reads GameManager's player flags and Aetherling level.
#
# Live run (correct method for autoload-dependent suites):
#   godot --headless --path <project> res://_live_count_runner.tscn
#     -- LIVE_TARGET=test_freewing_flight
#
# Covers:
#   Flight  — locked without the mantle, enabled at Level 100, draws shared
#             Vigor, cuts off when Vigor runs out, full horizontal control.
#   Ceiling — settlements get a LOW ceiling, open zones a higher one.
#   Gate    — siege / flight_restricted zones forbid flight; the runtime siege
#             restriction flag overrides everywhere.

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
	print("=== CHECKPOINT 16.1: FREEWING MANTLE FLIGHT ===")
	print()

	test_flight_locked_without_mantle()
	print()

	test_flight_granted_at_level_100()
	print()

	test_flight_draws_shared_vigor()
	print()

	test_flight_cutoff_at_empty_vigor()
	print()

	test_flight_full_horizontal_control()
	print()

	test_settlement_low_ceiling()
	print()

	test_open_zone_high_ceiling()
	print()

	test_siege_zone_flight_restricted()
	print()

	test_runtime_siege_restriction_overrides()
	print()

	test_level_gate_below_100()


# -----------------------------------------------------------------------------
# Isolated reset so player flags / level / Vigor never leak between tests.
# -----------------------------------------------------------------------------

static func _reset_state() -> void:
	GameManager.element_discovery.reset_progress()
	GameManager.quest_progression.reset()
	GameManager.world_manager.reset()
	GameManager.combat_active = false
	GameManager.set_player_flag("unlocked_freewing", false)
	GameManager.set_player_flag("unlocked_glide", false)
	GameManager.freewing_restricted = false
	if GameManager.progression != null:
		GameManager.progression.aetherling_level = 1
		GameManager.progression.aetherling_exp = 0
	if GameManager.get_vigor_pool() != null:
		GameManager.get_vigor_pool().refill_full()


## Grant the Freewing Mantle the canonical way: the Aetherling reaches Level 100
## and the level-up signal fires the auto-grant in GameManager.
static func _grant_mantle() -> void:
	GameManager.progression.aetherling_level = 100
	GameManager.progression.aetherling_exp = 0
	GameManager.progression.aetherling_leveled.emit(100)
	assert_true(GameManager.has_freewing(), "mantle owned after Lv100 level-up")


# -----------------------------------------------------------------------------
# FLIGHT
# -----------------------------------------------------------------------------

static func test_flight_locked_without_mantle() -> void:
	print("--- Test 1: Flight is locked without the Freewing Mantle ---")
	_reset_state()
	var f := FreewingFlight.new()
	f.vigor = GameManager.get_vigor_pool()

	# Owns no mantle: update() must never reach FLYING, even airborne + holding.
	for i in 10:
		f.update(0.1, true, true, "hollow_wilds")
	assert_false(f.is_flying(), "never FLYING without the mantle")
	assert_false(GameManager.has_freewing(), "has_freewing() false before Level 100")
	assert_false(GameManager.can_freewing_in("hollow_wilds"), "can_freewing_in() false pre-unlock")
	_reset_state()
	print("PASS")


static func test_flight_granted_at_level_100() -> void:
	print("--- Test 2: Mantle granted at Aetherling Level 100 ---")
	_reset_state()

	# Below 100: unlock is refused.
	GameManager.progression.aetherling_level = 99
	assert_false(GameManager.unlock_freewing(), "unlock_freewing() false at Lv99")
	assert_false(GameManager.has_freewing(), "no mantle at Lv99")

	# At 100: the mantle is granted and flight becomes available.
	GameManager.progression.aetherling_level = 100
	assert_true(GameManager.unlock_freewing(), "unlock_freewing() true at Lv100")
	assert_true(GameManager.has_freewing(), "mantle owned at Lv100")
	assert_true(GameManager.can_freewing_in("hollow_wilds"),
		"can_freewing_in() true in open zone once owned")

	# Idempotent: a second call does not re-grant.
	assert_false(GameManager.unlock_freewing(), "unlock_freewing() false on repeat call")
	_reset_state()
	print("PASS")


static func test_flight_draws_shared_vigor() -> void:
	print("--- Test 3: Flight draws from the shared Vigor pool ---")
	_reset_state()
	_grant_mantle()
	var f := FreewingFlight.new()
	f.unlocked = true
	f.vigor = GameManager.get_vigor_pool()
	var pool := GameManager.get_vigor_pool()
	var before := pool.current

	# 1.0s of flight (10 steps of 0.1s) while airborne + holding.
	for i in 10:
		f.update(0.1, true, true, "hollow_wilds")

	assert_true(f.is_flying(), "state is FLYING while airborne + holding")
	assert_true(pool.current < before, "shared Vigor decreased while flying")
	assert_approx(pool.current, before - FreewingFlight.VIGOR_DRAIN_PER_SEC * 1.0, 0.5,
		"Vigor drain ~VIGOR_DRAIN_PER_SEC*time")
	_reset_state()
	print("PASS")


static func test_flight_cutoff_at_empty_vigor() -> void:
	print("--- Test 4: Flight cuts off when Vigor is exhausted ---")
	_reset_state()
	_grant_mantle()
	var f := FreewingFlight.new()
	f.unlocked = true
	f.vigor = GameManager.get_vigor_pool()
	var pool := GameManager.get_vigor_pool()
	pool.current = FreewingFlight.VIGOR_DRAIN_PER_SEC * 1.0  # ~1s of flight left

	# ~5s of holding flight: Vigor hits 0 and the flight disengages.
	for i in 50:
		f.update(0.1, true, true, "hollow_wilds")

	assert_true(pool.is_depleted(), "Vigor fully depleted after long flight")
	assert_false(f.is_flying(), "no longer FLYING once Vigor is gone")
	assert_equals(f.state, FreewingFlight.State.AIRBORNE, "fallback state is AIRBORNE (descent)")
	assert_false(f.can_fly(), "can_fly() false at empty Vigor")
	_reset_state()
	print("PASS")


static func test_flight_full_horizontal_control() -> void:
	print("--- Test 5: Flight gives full horizontal steering control ---")
	_reset_state()
	_grant_mantle()
	var f := FreewingFlight.new()
	f.unlocked = true
	f.vigor = GameManager.get_vigor_pool()

	# Not flying (airborne, NOT holding) -> normal control (1.0).
	f.update(0.1, true, false, "hollow_wilds")
	assert_equals(f.get_horizontal_control(), 1.0, "normal control is 1.0 when not flying")

	# Flying (airborne + holding) -> full control (still 1.0; flight is not drift).
	f.update(0.1, true, true, "hollow_wilds")
	assert_true(f.is_flying(), "now FLYING")
	assert_equals(f.get_horizontal_control(), FreewingFlight.HORIZONTAL_CONTROL,
		"horizontal control is full while flying")
	assert_approx(f.get_ascend_multiplier(), FreewingFlight.ASCEND_SPEED_MULTIPLIER, 0.001,
		"ascend multiplier present only while flying")
	_reset_state()
	print("PASS")


# -----------------------------------------------------------------------------
# CEILING
# -----------------------------------------------------------------------------

static func test_settlement_low_ceiling() -> void:
	print("--- Test 6: Settlement safe-zones keep a LOW flight ceiling ---")
	_reset_state()
	var f := FreewingFlight.new()
	# stonewarren is a safe zone (low ceiling); hollow_wilds is open (high).
	assert_approx(f.get_ceiling("stonewarren"), FreewingFlight.SETTLEMENT_CEILING, 0.001,
		"settlement ceiling is the low SETTLEMENT_CEILING")
	assert_true(f.get_ceiling("stonewarren") < f.get_ceiling("hollow_wilds"),
		"settlement ceiling is lower than the open-zone ceiling")
	assert_false(RegionData.get_flight_restricted("stonewarren"),
		"settlements are NOT fully restricted (low ceiling, not forbidden)")
	_reset_state()
	print("PASS")


static func test_open_zone_high_ceiling() -> void:
	print("--- Test 7: Open wilds allow the full flight ceiling ---")
	_reset_state()
	var f := FreewingFlight.new()
	assert_approx(f.get_ceiling("hollow_wilds"), FreewingFlight.DEFAULT_CEILING, 0.001,
		"open zone ceiling is DEFAULT_CEILING")
	assert_true(f.can_fly_in_region("hollow_wilds"), "open zone permits flight")
	_reset_state()
	print("PASS")


# -----------------------------------------------------------------------------
# GATE — siege / flight_restricted
# -----------------------------------------------------------------------------

static func test_siege_zone_flight_restricted() -> void:
	print("--- Test 8: Region-flagged siege zones forbid flight ---")
	_reset_state()
	_grant_mantle()
	var f := FreewingFlight.new()
	f.unlocked = true
	f.vigor = GameManager.get_vigor_pool()

	# A region flagged flight_restricted cannot be flown in, even with the mantle.
	var restricted_id := "siege_grounds"
	RegionData.REGIONS[restricted_id] = {"display_name": "Siege Grounds", "kind": 0,
		"safe_zone": false, "danger_tier": 5, "flight_restricted": true}
	assert_true(RegionData.get_flight_restricted(restricted_id), "region is flagged restricted")

	f.update(0.1, true, true, restricted_id)
	assert_false(f.is_flying(), "cannot FLY in a flight_restricted region")
	assert_false(GameManager.can_freewing_in(restricted_id),
		"can_freewing_in() false in a flight_restricted region")
	assert_equals(f.get_ceiling(restricted_id), 0.0, "ceiling is 0 where flight is forbidden")

	# Clean up the injected region so other suites are unaffected.
	RegionData.REGIONS.erase(restricted_id)
	_reset_state()
	print("PASS")


static func test_runtime_siege_restriction_overrides() -> void:
	print("--- Test 9: Runtime siege restriction overrides everywhere ---")
	_reset_state()
	_grant_mantle()
	assert_true(GameManager.can_freewing_in("hollow_wilds"),
		"flight allowed in open zone with mantle")

	# The siege scene sets this on enter; it must forbid flight regardless of region.
	GameManager.set_freewing_restricted(true)
	assert_true(GameManager.freewing_restricted, "runtime restriction flag set")
	assert_false(GameManager.can_freewing_in("hollow_wilds"),
		"can_freewing_in() false while siege restriction active")
	assert_false(GameManager.can_freewing_in("stonewarren"),
		"can_freewing_in() false in settlements while siege restriction active")

	# Leaving the siege clears it.
	GameManager.set_freewing_restricted(false)
	assert_true(GameManager.can_freewing_in("hollow_wilds"),
		"flight restored once siege restriction cleared")
	_reset_state()
	print("PASS")


static func test_level_gate_below_100() -> void:
	print("--- Test 10: Below Level 100 the mantle cannot be owned ---")
	_reset_state()
	# Simulate a level-up signal at Lv99 — should NOT grant the mantle.
	GameManager.progression.aetherling_level = 99
	GameManager.progression.aetherling_leveled.emit(99)
	assert_false(GameManager.has_freewing(), "Lv99 level-up does not grant the mantle")

	# Simulate a level-up signal crossing into Lv100 — should grant it.
	GameManager.progression.aetherling_level = 100
	GameManager.progression.aetherling_leveled.emit(100)
	assert_true(GameManager.has_freewing(), "crossing into Lv100 grants the mantle")
	_reset_state()
	print("PASS")


# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as test_discovery_event_flow.gd / movement)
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
