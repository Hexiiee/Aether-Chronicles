extends SceneTree

## Phase 3C integration test (standalone):
##   discover UMBRA -> notification fires -> ElementGrid re-renders ->
##   save -> reload (fresh ElementDiscoveryManager) -> discovery persists.
##
## Run:
##   godot --headless --path <project> --script res://tests/test_save_load_roundtrip.gd
##
## NOTE: This runs as a `--script` (SceneTree) entry, the same discipline as the
## other tests/*.gd files. Because `--script` does NOT register project autoloads
## (GameManager, etc.) as compile-time globals, this script references them only
## at RUNTIME, inside a deferred (first-frame) method, via
## `get_root().get_node("GameManager")` and `ResourceLoader.load(...)` so that
## those scripts compile once the autoload globals are registered (after project
## init). Class_name globals (ElementData, ElementDiscoveryManager,
## ElementDiscoveryNotification) are available at compile time.

var _passed := 0
var _failed := 0

func _init() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("=== CHECKPOINT 3C: SAVE/LOAD ROUND-TRIP ===")
	print()

	var root = get_root()
	var gm = root.get_node_or_null("GameManager")
	if gm == null or gm.element_discovery == null:
		# GameManager autoload not initialized yet — cannot exercise the live
		# wiring. Fail fast so this is visible, not silent.
		_failed += 1
		push_error("GameManager/element_discovery not available at runtime")
		_finish()
		return

	var discovery = gm.element_discovery
	var qp = gm.quest_progression

	# --- Reset to a known-clean state (fresh project, no save file) ---
	discovery.reset_progress()
	qp.reset()
	assert_false(FileAccess.file_exists("user://element_progress.save"), "no save file after reset")

	# --- Wire a signal counter (discovery fires exactly once) ---
	var counter = load("res://scripts/systems/signal_counter.gd").new()
	discovery.element_discovered.connect(counter._on_element_discovered)

	# --- Add the real ElementGrid to the live tree so _ready connects its
	# signal to element_discovered (verifies signal reconnect at runtime). ---
	var grid_script = ResourceLoader.load("res://scripts/ui/element_grid.gd")
	var grid = grid_script.new()
	grid.name = "TestElementGrid"
	root.add_child(grid)
	# Let _ready() fire so the grid connects its discovery signal.
	await create_timer(0.1).timeout

	# Umbra is the 7th element (index 6) in ElementData.get_all() order:
	# PYRE, AQUA, TERRA, VENTUS, FULMEN, LUX, UMBRA, ...
	var umbra_card = grid.get_child(6)
	var umbra_label = umbra_card.get_node("Panel/Margin/VBox/NameLabel") as Label
	assert_equals(umbra_label.text, "???", "grid starts with Umbra card LOCKED before discovery")

	# --- DISCOVERY (real path: QuestProgression -> ElementDiscoveryManager -> signal) ---
	qp.on_dungeon_cleared("whispering_catacombs")

	# Notification fires (GameManager._on_element_discovered -> _show_discovery_notification).
	var notif = _find_notification(root)
	assert_true(notif != null, "discovery spawned a notification node (add_child-before-show ordering)")
	# Signal fired exactly once despite multiple connected slots.
	assert_equals(counter.count, 1, "element_discovered signal fired exactly once (count=%d)" % counter.count)

	# Grid re-rendered on the signal: Umbra card is now revealed.
	umbra_card = grid.get_child(6)
	umbra_label = umbra_card.get_node("Panel/Margin/VBox/NameLabel") as Label
	assert_equals(umbra_label.text, "Umbra", "ElementGrid re-rendered Umbra card as REVEALED")

	# Let the 0.5s reveal animation finish -> notification queue_frees.
	await create_timer(0.9).timeout
	notif = _find_notification(root)
	assert_true(notif == null, "notification freed itself after reveal animation")

	# --- SAVE: discover_element already called _save_progress(). Confirm file written ---
	assert_true(FileAccess.file_exists("user://element_progress.save"), "element_progress.save written on discover")

	# --- RELOAD: brand-new ElementDiscoveryManager, simulating a fresh session ---
	discovery.element_discovered.disconnect(counter._on_element_discovered)
	var reloaded = ElementDiscoveryManager.new()
	reloaded._load_progress()

	var reloaded_is_discovered = reloaded.is_discovered(ElementData.Element.UMBRA)
	assert_true(reloaded_is_discovered, "Umbra discovery survived save -> reload (is_discovered)")
	assert_true(reloaded.discovered_elements.has(int(ElementData.Element.UMBRA)),
		"discovered_elements array persisted in element_progress.save (full discovery state)")

	# Cross-check: an undiscovered hidden element must NOT survive as a false positive.
	assert_false(reloaded.is_discovered(ElementData.Element.GLACIES),
		"Glacies still locked after reload (no false positives)")

	# --- cleanup ---
	grid.queue_free()
	counter.queue_free()
	discovery.reset_progress()

	_finish()


func _find_notification(root_node: Node) -> Node:
	for child in root_node.get_children():
		if child is ElementDiscoveryNotification:
			return child
	return null


func _finish() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		call_deferred("quit", 1)
	else:
		call_deferred("quit")


func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: %s (got %s, expected %s)" % [message, str(actual), str(expected)])
	else:
		_passed += 1

func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: %s" % message)
	else:
		_passed += 1

func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: %s" % message)
	else:
		_passed += 1
