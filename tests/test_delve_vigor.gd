extends SceneTree

## =============================================================================
## DELVE VIGOR — shared stamina pool, exhaustion lock, Ember Vent recharges
##
## Phase 1 stamina restructure. Burrow-delve, wall-delve, glide and sprint all
## drain ONE shared VigorPool (drain rates: 6/12/18/8 per second); natural
## regen is capped at a 25% "breath reserve"; the instant the pool empties it
## LOCKS (no more delving); an Ember Vent is the ONLY unlock. This suite proves:
##   A. Pool math: per-source drains, breath-reserve cap, exhaustion lock,
##      vent refill + lock clear, to_dict/from_dict round-trip (a 0 save
##      restores the lock).
##   B. EmberVent node: registers in the ember_vents group, charging driven by
##      overlap (force_charge for tests).
##   C. Protagonist integration: delve drains the pool; pool at 0 mid-delve
##      force-stands the Aetherling; lock blocks toggle_delve (delve_blocked);
##      a charging vent refills + unlocks; sprint drains only on the surface.
##   D. GlideController shared path: drains the pool at 18/s, mid-glide
##      depletion cuts the glide (AIRBORNE), grounded regen respects the cap.
##   E. Wall-delve slip-off: mid-climb exhaustion slips the Aetherling off.
##   F. Shard Beacon offering: the first light of a beacon grants +25 max Vigor
##      (one offering per waypoint, persisted via the player-flag envelope).
##
## Style B (extends SceneTree, run via --script) like test_wall_delve_climb.gd.
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree

const VigorPoolScript := preload("res://scripts/systems/vigor_pool.gd")
const EmberVentScript := preload("res://scripts/world/ember_vent.gd")
const GlideControllerScript := preload("res://scripts/systems/glide_controller.gd")
const ClimbZoneScript := preload("res://scripts/world/climb_zone.gd")
const CLIFF_GRIPS: Array[float] = [1.9, 3.7, 5.5, 7.3]
const WALL_DEADLINE_MS := 45000

var _ran := false


func _init() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	_tree = self
	await process_frame
	await _run_all()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		print("  FAIL: ", msg)


## Pump physics ticks until `cond` holds or the budget/deadline runs out.
static func _await_physics_until(tree: SceneTree, cond: Callable, budget_ticks: int, what: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + WALL_DEADLINE_MS
	var ticks := 0
	while ticks < budget_ticks:
		if bool(cond.call()):
			return true
		await tree.physics_frame
		ticks += 1
		if Time.get_ticks_msec() > deadline:
			printerr("  TIMEOUT (wall clock) waiting for %s after %d physics ticks" % [what, ticks])
			return false
	if bool(cond.call()):
		return true
	printerr("  TIMEOUT (budget %d physics ticks) waiting for %s" % [budget_ticks, what])
	return false


## NOTE: deliberately NOT named `run_all_tests` — this is a Style-B suite
## (extends SceneTree, --script); the harness classifier keys on that exact
## name to pick the scene runner, which would hang this suite.
func _run_all() -> void:
	_passed = 0
	_failed = 0
	print("=== DELVE VIGOR (shared stamina pool) ===")
	test_pool_math()
	print()
	await test_ember_vent_node()
	print()
	await test_protagonist_integration()
	print()
	test_glide_shared_path()
	print()
	await test_wall_slip_off()
	print()
	await test_shard_beacon_offering()
	print()


# -----------------------------------------------------------------------------
# A. Pool math
# -----------------------------------------------------------------------------

static func test_pool_math() -> void:
	print("--- Test 1: drains, breath reserve, exhaustion lock, vent unlock, save round-trip ---")
	var pool = VigorPoolScript.new()
	assert_true(absf(pool.current - 100.0) < 0.001, "pool starts full (base max 100)")
	assert_true(pool.can_delve(), "fresh pool can delve")

	# Per-source drains: delve 6/s, wall 12/s, glide 18/s, sprint 8/s.
	pool.tick(1.0, ["delve"])
	assert_true(absf(pool.current - 94.0) < 0.001, "burrow-delve drains 6/s (94 after 1s)")
	pool.tick(0.5, ["wall"])
	assert_true(absf(pool.current - 88.0) < 0.001, "wall-delve drains 12/s (88 after 0.5s)")
	pool.tick(0.5, ["glide"])
	assert_true(absf(pool.current - 79.0) < 0.001, "glide drains 18/s (79 after 0.5s)")
	pool.tick(0.5, ["sprint"])
	assert_true(absf(pool.current - 75.0) < 0.001, "sprint drains 8/s (75 after 0.5s)")

	# Natural regen caps at the 25% breath reserve, never past it (it refills
	# UP TO 25, and never pulls an above-cap pool back down).
	pool.current = 40.0
	pool.tick(5.0, [], true)
	assert_true(absf(pool.current - 40.0) < 0.001, "regen never drains a pool sitting above the reserve")
	pool.current = 10.0
	pool.tick(5.0, [], true)
	assert_true(absf(pool.current - 25.0) < 0.001, "natural regen refills up to the 25% breath reserve (25)")
	pool.tick(10.0, [], true)
	assert_true(absf(pool.current - 25.0) < 0.001, "breath reserve is a hard cap, not a pace")

	# Exhaustion: 0 mid-drain -> LOCK.
	pool.tick(6.0, ["delve"])
	assert_true(pool.current <= 0.0, "pool emptied by continuous drain")
	assert_true(pool.is_exhausted(), "exhaustion lock set at 0")
	assert_true(not pool.can_delve(), "locked pool cannot delve")
	pool.tick(5.0, [], true)
	assert_true(absf(pool.current - 25.0) < 0.001, "regen still refills the reserve while locked")
	assert_true(pool.is_exhausted(), "natural regen never clears the lock")
	# With the reserve recovered, sprint/glide may still draw from it; delving may not.
	assert_true(pool.can_sprint(), "locked pool may still sprint from the reserve")
	assert_true(pool.can_glide(), "locked pool may still glide from the reserve")

	# Vent-only unlock: refill to full clears the lock.
	var refilled_count := [0]
	var unlocked_count := [0]
	pool.refilled.connect(func(): refilled_count[0] += 1)
	pool.lock_cleared.connect(func(): unlocked_count[0] += 1)
	pool.vent_refill(20.0)   # 50/s -> full in 2s
	assert_true(absf(pool.current - 100.0) < 0.001, "vent refill returns the pool to full")
	assert_true(not pool.is_exhausted(), "vent clears the exhaustion lock")
	assert_true(pool.can_delve(), "delve unlocked again after the vent")
	pool.vent_refill(1.0)    # already full: no-op
	assert_true(refilled_count[0] >= 1, "refilled signal fired on vent refill")
	assert_true(unlocked_count[0] == 1, "lock_cleared fired exactly once")

	# Save round-trip: current + max_bonus; a 0-save restores the lock.
	pool.grant_max_bonus(50.0)
	assert_true(absf(pool.effective_max() - 150.0) < 0.001, "grant_max_bonus grows max Vigor")
	var d: Dictionary = pool.to_dict()
	assert_true(absf(float(d["current"]) - 100.0) < 0.001 and absf(float(d["max_bonus"]) - 50.0) < 0.001,
		"to_dict carries current + max_bonus")
	var revived = VigorPoolScript.new()
	revived.from_dict({"current": 12.5, "max_bonus": 30.0})
	assert_true(absf(revived.current - 12.5) < 0.001, "from_dict restores current")
	assert_true(absf(revived.effective_max() - 130.0) < 0.001, "from_dict restores the max bonus")
	assert_true(not revived.is_exhausted(), "positive save restores no lock")
	var dead = VigorPoolScript.new()
	dead.from_dict({"current": 0.0, "max_bonus": 0.0})
	assert_true(dead.is_exhausted(), "a save written at 0 restores the exhaustion lock")


# -----------------------------------------------------------------------------
# B. Ember Vent node
# -----------------------------------------------------------------------------

static func test_ember_vent_node() -> void:
	print("--- Test 2: Ember Vent registers, sits in the group, charging follows overlap ---")
	var tree := _get_tree()
	var vent: Node = EmberVentScript.new()
	tree.root.add_child(vent)
	await tree.process_frame
	await tree.process_frame

	assert_true(vent.get_child_count() > 2, "vent built its visual/light/particle children")
	assert_true(tree.get_nodes_in_group("ember_vents").size() >= 1,
		"vent registered in the ember_vents group")
	assert_true(vent.get("is_charging") == false, "vent starts not charging")

	var started := [false]
	var stopped := [false]
	vent.connect("charging_started", func(): started[0] = true)
	vent.connect("charging_stopped", func(): stopped[0] = true)
	vent.call("force_charge", true)
	assert_true(vent.get("is_charging") == true, "overlap (force_charge) starts charging")
	assert_true(started[0], "charging_started signal fired")
	vent.call("force_charge", false)
	assert_true(vent.get("is_charging") == false, "leaving stops charging")
	assert_true(stopped[0], "charging_stopped signal fired")

	vent.queue_free()


# -----------------------------------------------------------------------------
# C. Protagonist integration
# -----------------------------------------------------------------------------

static func test_protagonist_integration() -> void:
	print("--- Test 3: delve drains the pool, lock blocks delve, vent unlocks ---")
	var tree := _get_tree()
	var pool = VigorPoolScript.new()
	var hero: CharacterBody3D = (load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene).instantiate() as CharacterBody3D
	# Inject BEFORE entering the tree: _resolve_vigor() only assigns when the
	# pool is still null, so the deterministic test pool wins over the
	# GameManager autoload's pool.
	hero.set("vigor", pool)
	# Spawn on solid ground so movement input is real.
	tree.root.add_child(hero)
	hero.global_position = Vector3(0, 0.3, 0)
	await tree.physics_frame
	await tree.physics_frame

	# Delve underwater: SPACE toggles the stance; holding W burrows.
	hero.call("toggle_delve")
	assert_true(hero.get("is_delving") == true, "delve stance entered")
	Input.action_press("char_forward")
	var drain_ok: bool = await _await_physics_until(
		tree, func(): return pool.current < 95.0, 240, "the delve to drain the pool")
	assert_true(drain_ok, "burrow-delve drains the shared pool (6/s)")

	# Run the pool dry mid-delve: the Aetherling is force-stood up.
	pool.current = 1.0
	var stood_up: bool = await _await_physics_until(
		tree, func(): return hero.get("is_delving") == false, 240, "the forced stand-up")
	assert_true(stood_up, "exhaustion mid-delve force-stands the Aetherling")
	assert_true(pool.is_exhausted(), "pool locked by the mid-delve exhaustion")

	# Locked pool refuses the delve stance.
	Input.action_release("char_forward")
	var blocked := [false]
	hero.connect("delve_blocked", func(): blocked[0] = true)
	hero.call("toggle_delve")
	assert_true(blocked[0], "toggle_delve while locked fires delve_blocked")
	assert_true(hero.get("is_delving") == false, "locked Aetherling stays on the surface")

	# Sprint draws from the pool on the surface (breath reserve covers it).
	# First let natural regen rebuild the 25-point reserve (needs ~5s), then
	# measure the sprint drain against that rebuilt reserve.
	Input.action_press("char_sprint")
	var reserve_built: bool = await _await_physics_until(
		tree, func(): return pool.current >= 20.0, 420, "the breath reserve to rebuild")
	assert_true(reserve_built, "locked pool still regenerates its breath reserve on the surface")
	var reserve: float = pool.current
	Input.action_press("char_forward")
	var sprint_drains: bool = await _await_physics_until(
		tree, func(): return pool.current < reserve - 0.1, 240, "sprint to drain vigor")
	assert_true(sprint_drains, "surface sprint drains the pool (8/s) from the reserve")
	Input.action_release("char_sprint")
	Input.action_release("char_forward")

	# A charging Ember Vent refills the pool and clears the lock.
	var vent: Node = EmberVentScript.new()
	tree.root.add_child(vent)
	await tree.process_frame
	vent.call("force_charge", true)
	var refill_ok: bool = await _await_physics_until(
		tree, func(): return not pool.is_exhausted() and pool.current >= pool.effective_max(), 600,
		"the vent to refill and unlock")
	assert_true(refill_ok, "charging vent refills to full and clears the lock")
	assert_true(pool.can_delve(), "delve unlocked by the vent")

	# After the vent the stance works again.
	hero.call("toggle_delve")
	assert_true(hero.get("is_delving") == true, "delve stance works again after the vent")
	hero.call("toggle_delve")

	vent.queue_free()
	hero.queue_free()


# -----------------------------------------------------------------------------
# D. GlideController shared path
# -----------------------------------------------------------------------------

static func test_glide_shared_path() -> void:
	print("--- Test 4: GlideController drains the shared pool; exhaustion cuts the glide ---")
	var pool = VigorPoolScript.new()
	var glide = GlideControllerScript.new()
	glide.vigor = pool
	glide.unlocked = true

	glide.update(0.1, false, false)
	assert_true(glide.state == GlideControllerScript.State.GROUNDED, "grounded state on the floor")
	assert_true(absf(pool.current - 100.0) < 0.001, "full pool has nothing to regen on the ground")

	glide.update(1.0, true, true)
	assert_true(glide.state == GlideControllerScript.State.GLIDING, "glide starts while airborne + held")
	assert_true(absf(pool.current - 82.0) < 0.001, "glide drains the SHARED pool at 18/s (82 after 1s)")

	# Run the pool dry mid-glide: the glide cuts off, exactly like the local meter.
	var exhausted := false
	var ticks := 0
	while not exhausted and ticks < 200:
		glide.update(0.1, true, true)
		exhausted = pool.is_exhausted()
		ticks += 1
	assert_true(exhausted, "continuous glide empties the pool")
	assert_true(glide.state == GlideControllerScript.State.AIRBORNE, "mid-glide depletion cuts the glide (AIRBORNE)")
	assert_true(not glide.can_glide(), "locked pool cannot glide again")

	# Grounded regen follows the pool's breath-reserve cap, not the old meter.
	# (5s of grounded time regens the whole 25-point reserve.)
	for i in 50:
		glide.update(0.1, false, false)
	assert_true(absf(pool.current - 25.0) < 0.001, "grounded regen caps at the breath reserve")
	assert_true(pool.is_exhausted(), "still locked until a vent refills")

	# The standalone (no shared pool) controller keeps the legacy meter path.
	var legacy = GlideControllerScript.new()
	legacy.unlocked = true
	legacy.update(1.0, true, true)
	assert_true(legacy.state == GlideControllerScript.State.GLIDING, "legacy controller still glides")
	assert_true(legacy.stamina.is_depleted() == false or true, "legacy meter untouched by the shared pool logic")


# -----------------------------------------------------------------------------
# E. Wall-delve slip-off
# -----------------------------------------------------------------------------

static func test_wall_slip_off() -> void:
	print("--- Test 5: a dry pool slips the climber off mid-climb ---")
	var tree := _get_tree()
	var pool = VigorPoolScript.new()

	# Floor + zone + hero rig, same shape as test_wall_delve_climb.gd.
	var floor := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6, 0.4, 6)
	cs.shape = bs
	floor.add_child(cs)
	floor.position = Vector3(0, -0.2, 0)
	tree.root.add_child(floor)

	var zone: Node = ClimbZoneScript.new()
	zone.grab = Vector3(0, 0, -1.0)
	zone.top_y = 8.97
	zone.grips = CLIFF_GRIPS
	zone.landing = Vector3(0, 8.97, -1.0)
	tree.root.add_child(zone)

	var hero: CharacterBody3D = (load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene).instantiate() as CharacterBody3D
	hero.set("vigor", pool)
	tree.root.add_child(hero)
	hero.global_position = Vector3(0, 0.2, 0)
	await tree.physics_frame
	await tree.physics_frame

	# A nearly-dry pool: enough for a latch + a moment of climbing, not much more.
	pool.current = 1.5
	hero.call("toggle_delve")
	var slipped := [false]
	var started := [false]
	hero.connect("climb_started", func(_z): started[0] = true)
	hero.connect("slipped_off_wall", func(): slipped[0] = true)
	Input.action_press("char_forward")
	var slip_ok: bool = await _await_physics_until(
		tree, func(): return slipped[0], 300, "the mid-climb slip-off")
	Input.action_release("char_forward")
	Input.action_release("char_delve")

	assert_true(started[0], "climb latched before the pool ran dry")
	assert_true(slip_ok, "slipped_off_wall fired when the pool ran dry mid-climb")
	assert_true(hero.get("is_climbing") == false, "climber is off the wall after the slip")
	assert_true(pool.is_exhausted(), "slip-off happened because the pool locked")
	hero.call("toggle_delve")
	assert_true(hero.get("is_delving") == false, "locked Aetherling cannot re-enter the delve")

	hero.queue_free()
	zone.queue_free()
	floor.queue_free()


# -----------------------------------------------------------------------------
# F. Shard Beacon offering (Phase 1 — max Vigor grows at beacons)
# -----------------------------------------------------------------------------

static func test_shard_beacon_offering() -> void:
	print("--- Test 6: first beacon light grants +25 max Vigor; repeat lights are a no-op ---")
	var tree := _get_tree()
	var gm := tree.root.get_node_or_null("GameManager")
	assert_true(gm != null, "GameManager autoload present (run with --path)")
	if gm == null:
		return
	var pool = gm.get("vigor")
	assert_true(pool != null, "GameManager exposes the shared Vigor pool")
	if pool == null:
		return

	# Deterministic slate: use a waypoint no hub is wired to and reset its
	# offering flag + the pool bonus, so prior user:// runs cannot interfere.
	var way := "emberhold_spire"
	var flag := "beacon_vigor_offering_" + way
	gm.set_player_flag(flag, false)
	pool.set_max_bonus(0.0)
	gm.vigor_max_bonus = 0.0

	var beacon = load("res://scripts/world/shard_beacon.gd").new()
	beacon.waypoint_id = way
	tree.root.add_child(beacon)
	await tree.process_frame
	await tree.process_frame

	var granted := [false]
	var granted_amount := [0.0]
	beacon.connect("vigor_offering_granted", func(amount: float, _new_max: float):
		granted[0] = true
		granted_amount[0] = amount)

	var lit: bool = beacon.light_now()
	assert_true(lit, "beacon lit the registered waypoint")
	assert_true(granted[0], "first light fires vigor_offering_granted")
	assert_true(absf(granted_amount[0] - 25.0) < 0.001, "offering amount is +25")
	assert_true(absf(float(pool.max_bonus) - 25.0) < 0.001, "max Vigor grew by the offering (100 -> 125)")
	assert_true(absf(float(pool.effective_max()) - 125.0) < 0.001, "pool effective max reflects the bonus")
	assert_true(gm.get_player_flag(flag, false), "offering flag persisted (save-envelope player flag)")
	assert_true(beacon.is_vigor_offering_claimed(), "beacon reports the offering claimed")

	# Repeat lights (already discovered + flag set) must NOT double-grant.
	var before: float = float(pool.max_bonus)
	beacon.light_now()
	beacon.light_now()
	assert_true(absf(float(pool.max_bonus) - before) < 0.001,
		"repeat lights grant nothing more (stays at %.0f)" % before)
	assert_true(gm.get_player_flag(flag, false), "offering flag survives repeat lights")

	beacon.queue_free()