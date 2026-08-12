extends SceneTree

## =============================================================================
## COURAGE METER (§14.2) — the Brave Walk resource
##
## Courage is the counterpart to Delve Vigor: Vigor gates *movement*, Courage
## gates *bravery*. The player may force upright walking outside a safe zone
## (Brave Walk, key B / char_brave), but it burns Courage (14/s) and multiplies
## the Encounter Meter fill rate (×2.2 via EncounterMeter.stance_is_brave_walk).
## When Courage empties mid-walk the Aetherling is FORCED back into Delve
## Stance with a fear-stagger ("scared") pose; outside Brave Walk the pool
## regenerates (10/s) toward full. Save rides the GameManager envelope as
## "courage": { "current": float }.
##
## Suite:
##   A. Pool math: enter/exit, drain, depletion (depleted + forced_delve) vs
##      regen (refilled), enter-refused-when-empty, save/load round-trip.
##   B. Protagonist integration: toggle_brave_walk stands the Aetherling up and
##      flags the Encounter Meter; mid-walk depletion force-stands it back into
##      Delve Stance with the fear-stagger path.
##
## Run:
##   godot --headless --path <project> --script res://tests/test_courage_meter.gd
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree

const CourageMeterScript := preload("res://scripts/systems/courage_meter.gd")
const PROTAGONIST_SCENE := "res://scenes/entities/aetherling_protagonist_25d.tscn"
const WALL_DEADLINE_MS := 20000

var _ran := false


func _init() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	_tree = self
	await process_frame
	print("=== CHECKPOINT COURAGE METER (§14.2) ===")
	await _test_pool_math()
	await _test_protagonist_integration()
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


static func assert_near(a: float, b: float, tol: float, msg: String = "") -> void:
	if absf(a - b) <= tol:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		print("  FAIL: %s (got %.3f, want %.3f)" % [msg, a, b])


## Pump physics ticks until `cond` holds or the budget/deadline runs out.
static func _await_physics_until(tree: SceneTree, cond: Callable, budget_ticks: int, what: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + WALL_DEADLINE_MS
	var ticks := 0
	while ticks < budget_ticks and not cond.call():
		if Time.get_ticks_msec() > deadline:
			print("  TIMEOUT waiting for: ", what)
			return false
		await tree.physics_frame
		ticks += 1
	return cond.call()


# Signal counters for the pool's RefCounted signals (closures on captured
# locals are unreliable in this GDScript build, so counts live on objects).
class Flags extends RefCounted:
	var changed := 0
	var depleted := 0
	var refilled := 0
	var forced_delve := 0
	func on_changed(_c: float, _m: float) -> void:
		changed += 1
	func on_depleted() -> void:
		depleted += 1
	func on_refilled() -> void:
		refilled += 1
	func on_forced_delve() -> void:
		forced_delve += 1


# --- A. Pool math -------------------------------------------------------------

static func _test_pool_math() -> void:
	print("--- A: pool math ---")

	var m = CourageMeterScript.new()
	assert_true(m.is_full(), "fresh pool starts full (100)")
	assert_true(not m.is_brave_walk, "fresh pool is not brave-walking")
	assert_true(m.enter_brave_walk(), "enter_brave_walk accepted at full")
	assert_true(m.is_brave_walk, "pool reports brave walking after enter")
	m.exit_brave_walk()
	assert_true(not m.is_brave_walk, "exit_brave_walk clears the stance")

	# Drain: 14/s while brave walking.
	assert_true(m.enter_brave_walk(), "re-enter for drain")
	m.tick(1.0)
	assert_near(m.current, 86.0, 0.001, "1s of Brave Walk drains 14 (100 -> 86)")
	m.tick(5.0)
	assert_near(m.current, 16.0, 0.001, "5 more seconds lands at 16")

	# Regen: 10/s once the stance is dropped.
	m.exit_brave_walk()
	m.tick(1.0)
	assert_near(m.current, 26.0, 0.001, "regen begins after exit (16 -> 26)")

	# Depletion: pool empties mid-walk -> depleted + forced_delve + stance drop.
	var f := Flags.new()
	m.changed.connect(f.on_changed)
	m.depleted.connect(f.on_depleted)
	m.refilled.connect(f.on_refilled)
	m.forced_delve.connect(f.on_forced_delve)
	var before := f.changed
	assert_true(m.enter_brave_walk(), "enter for depletion run")
	m.tick(3.0)  # 26 - 42 -> clamps at 0
	assert_near(m.current, 0.0, 0.001, "drain clamps at 0, never negative")
	assert_true(f.depleted == 1 and f.forced_delve == 1, "depleted + forced_delve fire on emptying")
	assert_true(not m.is_brave_walk, "pool drops the stance itself on depletion")
	assert_true(f.changed > before, "changed still fires on the depletion tick")

	# Empty pool refuses Brave Walk.
	assert_true(not m.enter_brave_walk(), "empty pool refuses Brave Walk")
	assert_true(not m.is_brave_walk, "refused enter leaves stance off")

	# Regen climbs back to full and announces refilled (drive tick manually —
	# the bare pool has no physics driver).
	var regen_ticks := 0
	while not m.is_full() and regen_ticks < 700:
		m.tick(1.0 / 60.0)
		regen_ticks += 1
	assert_true(m.is_full(), "regen reaches full on its own")
	assert_true(f.refilled >= 1, "refilled fires once the pool refills")

	# Idle at full: no regen work, no signal spam.
	before = f.changed
	m.tick(1.0)
	assert_true(f.changed == before, "no changed emissions while full and idle")

	# Save/load envelope.
	m.current = 42.0
	var d := m.to_dict()
	assert_near(float(d.get("current", -1.0)), 42.0, 0.001, "to_dict stores current")
	m.from_dict({"current": 7.0})
	assert_near(m.current, 7.0, 0.001, "from_dict restores current")
	m.from_dict({"current": 999.0})
	assert_true(m.is_full(), "from_dict clamps above max")
	m.from_dict({"current": -5.0})
	assert_near(m.current, 0.0, 0.001, "from_dict clamps below zero")
	m.from_dict({})
	assert_true(m.is_full(), "missing save field restores full (old saves stay safe)")

	# set_max: raising keeps current, lowering clamps it.
	m.set_max(200.0)
	assert_near(m.effective_max(), 200.0, 0.001, "set_max raises the ceiling")
	m.set_max(30.0)
	assert_near(m.current, 30.0, 0.001, "set_max clamps current to the new ceiling")


# --- B. Protagonist integration ----------------------------------------------

static func _test_protagonist_integration() -> void:
	print("--- B: protagonist integration ---")
	var tree := _get_tree()

	var pool = CourageMeterScript.new()
	var brave_changes := [0]  # brave_walk_changed emissions
	var hero: CharacterBody3D = (load(PROTAGONIST_SCENE) as PackedScene).instantiate() as CharacterBody3D
	# Inject BEFORE entering the tree so _resolve_courage() keeps the
	# deterministic test pool over the GameManager autoload's pool.
	hero.set("courage", pool)
	var flags := Flags.new()
	hero.connect("courage_depleted", flags.on_depleted)
	hero.connect("brave_walk_changed", func(_active: bool) -> void:
		brave_changes[0] += 1)
	tree.root.add_child(hero)
	hero.global_position = Vector3(0, 0.3, 0)
	await tree.physics_frame
	await tree.physics_frame

	# Brave Walk from the surface: upright stance stays upright, encounter
	# meter is flagged for the ×2.2 stance modifier.
	hero.call("toggle_brave_walk")
	assert_true(hero.get("is_brave_walk") == true, "toggle_brave_walk engages Brave Walk")
	assert_true(hero.get("is_delving") == false, "Brave Walk is an upright stance")
	var meter = hero.get("encounter_meter")
	assert_true(meter != null and meter.get("stance_is_brave_walk") == true, "Encounter Meter flagged ×2.2")
	assert_true(brave_changes[0] == 1, "brave_walk_changed fired on enter")

	# From Delve Stance, Brave Walk stands the Aetherling up.
	hero.call("toggle_delve")
	assert_true(hero.get("is_delving") == true, "delve stance entered for the stand-up check")
	hero.call("toggle_brave_walk")
	assert_true(hero.get("is_brave_walk") == true, "Brave Walk engages from delve")
	assert_true(hero.get("is_delving") == false, "Brave Walk stands the Aetherling up out of delve")

	# Mid-walk depletion: pools drains to zero while brave-walking -> the
	# forced stand-down back into Delve Stance + fear-stagger path, clears the
	# encounter flag and fires courage_depleted.
	pool.current = 5.0
	var stood_down: bool = await _await_physics_until(
		tree, func(): return hero.get("is_brave_walk") == false, 240,
		"pool depletion to drop Brave Walk")
	assert_true(stood_down, "mid-walk depletion drops Brave Walk")
	var delve_back: bool = await _await_physics_until(
		tree, func(): return hero.get("is_delving") == true, 240,
		"the forced return to Delve Stance")
	assert_true(delve_back, "empty Courage force-returns the Aetherling to Delve Stance")
	assert_true(meter.get("stance_is_brave_walk") == false, "depletion clears the Encounter Meter flag")
	assert_true(flags.depleted >= 1, "courage_depleted fires on the forced stand-down")

	# Empty pool refuses Brave Walk entirely (the forced stand-down already put
	# the Aetherling back in Delve Stance — the refusal must not touch it).
	var delve_kept: bool = hero.get("is_delving") == true
	pool.current = 0.0
	hero.call("toggle_brave_walk")
	assert_true(hero.get("is_brave_walk") == false, "empty pool refuses Brave Walk")
	assert_true(delve_kept and hero.get("is_delving") == true,
		"refused Brave Walk leaves the delve stance alone")

	hero.queue_free()
	await tree.process_frame