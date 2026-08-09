extends Node

# SECTION 21.x — GUILD DEFENSE WEEKEND GATING
#
# Verifies the deferred weekend time-gate on GuildDefenseTrigger:
#   1. MapSystem._is_weekend() itself — the canonical check the trigger reuses.
#      Godot's real weekday space is 0=Sun..6=Sat; the predicate also accepts the
#      human 1..7 form (Sunday == 7) so injected overrides keep working.
#   2. The trigger is in-guild-gated AND weekend-gated: Sat/Sun launch the event,
#      off-window shows the "opens on the weekend" message and does NOT launch.
#   3. Date is INJECTABLE (override_weekday) so the test is deterministic and does
#      not depend on the real run date.

const MapSystem = preload("res://scripts/systems/map_system.gd")
const GuildDefenseTrigger = preload("res://scripts/world/guild_defense_trigger.gd")
const GuildData = preload("res://scripts/systems/guild_data.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT: GUILD DEFENSE WEEKEND GATING ===")
	# A single dedicated test-root keeps the world-factory self-contained: every
	# node the tests create lives under here and is freed wholesale at the end,
	# instead of being added straight to Engine.get_main_loop().root and leaked
	# (the "world-factory" hang/leak the regression harness hit).
	var test_root := Node.new()
	test_root.name = "GuildDefenseTestRoot"
	Engine.get_main_loop().root.add_child(test_root)
	_test_is_weekend_truth_table()
	_test_weekend_launches(test_root)
	_test_offwindow_blocks(test_root)
	_test_offwindow_message(test_root)
	test_root.queue_free()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


static func _test_is_weekend_truth_table() -> void:
	print("T1 MapSystem._is_weekend truth table (engine 0=Sun..6=Sat, also accepts 7=Sun)")
	# Exhaustive sweep over the engine space 0..6.
	for w in range(0, 7):
		var is_wk := MapSystem._is_weekend(w)
		var expect := (w == 0 or w == 6)   # Sun or Sat
		_assert(is_wk == expect, "weekday %d weekend=%s expected=%s" % [w, is_wk, expect])
	# Sunday is also accepted in the human 7 form for injected overrides.
	_assert(MapSystem._is_weekend(0) and MapSystem._is_weekend(6) and MapSystem._is_weekend(7), "Sat and Sun are weekend")
	_assert(not (MapSystem._is_weekend(1) or MapSystem._is_weekend(5)), "Mon..Fri are not weekend")


# Fake guild-house world that records defense launches and last dialogue hint.
class FakeWorld extends Node:
	var launches: int = 0
	var last_hint: String = ""
	func _launch_guild_defense() -> void:
		launches += 1
	func _show_dialogue(text: String) -> void:
		last_hint = text


# Build a trigger under a fake guild-house world. Uses the real GuildManager
# autoload (present under the live runner) and assigns a minimal GuildData so the
# in-guild gate passes. Returns a Dictionary with live references.
static func _make_trigger(weekday: int, in_guild: bool, root: Node) -> Dictionary:
	var world := FakeWorld.new()
	world.name = "FakeWorld"
	root.add_child(world)
	var trig := GuildDefenseTrigger.new()
	trig.override_weekday = weekday
	world.add_child(trig)
	if in_guild:
		var gm = root.get_node_or_null("/root/GuildManager")
		if gm != null:
			gm.current = GuildData.create_new("g1", "Testers", "founder", "Founder")
	return {"trig": trig, "world": world}


static func _test_weekend_launches(root: Node) -> void:
	print("T2 Sat/Sun launch the defense (in guild)")
	for wk in [6, 7]:
		var ctx := _make_trigger(wk, true, root)
		var trig: GuildDefenseTrigger = ctx["trig"]
		var world: FakeWorld = ctx["world"]
		trig._on_interacted(trig)
		_assert(world.launches == 1, "weekday %d should launch defense (launches=%d)" % [wk, world.launches])
		world.queue_free()


static func _test_offwindow_blocks(root: Node) -> void:
	print("T3 Mon..Fri do NOT launch the defense (in guild)")
	for wk in [1, 2, 3, 4, 5]:
		var ctx := _make_trigger(wk, true, root)
		var trig: GuildDefenseTrigger = ctx["trig"]
		var world: FakeWorld = ctx["world"]
		trig._on_interacted(trig)
		_assert(world.launches == 0, "weekday %d must NOT launch (launches=%d)" % [wk, world.launches])
		world.queue_free()


static func _test_offwindow_message(root: Node) -> void:
	print("T4 off-window shows clear 'opens on the weekend' message")
	var ctx := _make_trigger(3, true, root)  # Wednesday
	var trig: GuildDefenseTrigger = ctx["trig"]
	var world: FakeWorld = ctx["world"]
	trig._on_interacted(trig)
	_assert(world.last_hint != "", "off-window interaction should produce a message")
	_assert("weekend" in world.last_hint.to_lower(), "message should mention the weekend (got: '%s')" % world.last_hint)
	_assert(world.launches == 0, "no launch should occur off-window")
	world.queue_free()
