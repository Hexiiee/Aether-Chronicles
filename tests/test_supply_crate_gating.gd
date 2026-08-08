extends Node

# SECTION 21.x — SOLO SUPPLY CRATE DEFENSE WEEKEND GATING + IN-GUILD CHOICE
#
# Mirrors test_guild_defense_gating, applied to the hub's crate trigger:
#   1. Weekend gate: off-window (Mon..Fri) blocks; Sat/Sun allow.
#   2. Not in a guild -> straight to solo defense (no choice, unchanged behavior).
#   3. In a guild -> "choice" result (Defend Solo / Defend in Guild World).
# Date is INJECTABLE via the hub's _override_weekday so the test is deterministic.

const MapSystem = preload("res://scripts/systems/map_system.gd")
const StonewarrenHub = preload("res://scripts/world/stonewarren_hub.gd")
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
	print("=== CHECKPOINT: SUPPLY CRATE WEEKEND GATING + CHOICE ===")
	_test_gate_offwindow_blocks()
	_test_gate_weekend_allows()
	_test_guildless_is_solo()
	_test_inguild_is_choice()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


static func _make_hub(weekday: int, in_guild: bool) -> Node:
	var root := (Engine.get_main_loop() as SceneTree).root
	var hub := StonewarrenHub.new()
	hub._override_weekday = weekday
	root.add_child(hub)
	var gm = root.get_node_or_null("/root/GuildManager")
	if gm != null:
		if in_guild:
			gm.current = GuildData.create_new("g1", "Testers", "founder", "Founder")
		else:
			gm.current = null
	return hub


static func _test_gate_offwindow_blocks() -> void:
	print("T1 Mon..Fri crate gate is off_window")
	for wk in [1, 2, 3, 4, 5]:
		var hub := _make_hub(wk, true)
		_assert(hub._crate_gate_result() == "off_window", "weekday %d should be off_window (got %s)" % [wk, hub._crate_gate_result()])
		hub.queue_free()


static func _test_gate_weekend_allows() -> void:
	print("T2 Sat/Sun crate gate allows (solo or choice, not off_window)")
	for wk in [6, 7]:
		var hub := _make_hub(wk, true)
		_assert(hub._crate_gate_result() != "off_window", "weekday %d should not be off_window" % wk)
		hub.queue_free()


static func _test_guildless_is_solo() -> void:
	print("T3 guildless player -> solo (no choice)")
	for wk in [6, 7]:
		var hub := _make_hub(wk, false)
		_assert(hub._crate_gate_result() == "solo", "guildless weekend should be solo (got %s)" % hub._crate_gate_result())
		hub.queue_free()


static func _test_inguild_is_choice() -> void:
	print("T4 in-guild player -> choice")
	for wk in [6, 7]:
		var hub := _make_hub(wk, true)
		_assert(hub._crate_gate_result() == "choice", "in-guild weekend should be choice (got %s)" % hub._crate_gate_result())
		hub.queue_free()
