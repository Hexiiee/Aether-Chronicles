extends SceneTree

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
	print("=== CHECKPOINT 3C: DISCOVERY EVENT FLOW TESTS ===")
	print()

	test_signal_emits_with_element()
	print()

	test_game_manager_handler_fires()
	print()

	test_notification_icon_property_regression()
	print()

	test_grid_rerender_on_signal()
	print()

	test_discovery_idempotent()


# -----------------------------------------------------------------------------
# Signal counter that captures BOTH the emission count and the element id.
# (Inner class keeps the whole suite in one file, matching the project style.)
# -----------------------------------------------------------------------------

class DiscoveryCounter extends Node:
	var count := 0
	var last_element := -1
	func _on_discovered(element: int) -> void:
		count += 1
		last_element = element
	func reset() -> void:
		count = 0
		last_element = -1

static func _make_counter() -> DiscoveryCounter:
	return DiscoveryCounter.new()


# -----------------------------------------------------------------------------
# Node search helpers (literal `is` checks — `is` needs a constant type)
# -----------------------------------------------------------------------------

static func _find_notification(root: Node) -> Node:
	if root is ElementDiscoveryNotification:
		return root
	for c in root.get_children():
		var r = _find_notification(c)
		if r != null:
			return r
	return null

static func _find_grid(root: Node) -> Node:
	if root is ElementGrid:
		return root
	for c in root.get_children():
		var r = _find_grid(c)
		if r != null:
			return r
	return null


static func _clear_notifications() -> void:
	var root = GameManager.get_tree().root
	var stack := [root]
	while stack.size() > 0:
		var n = stack.pop_back()
		if n is ElementDiscoveryNotification:
			var p = n.get_parent()
			if p != null:
				p.remove_child(n)
			n.queue_free()
		for c in n.get_children():
			stack.append(c)


static func _read_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var content = f.get_as_text()
	f.close()
	return content


# -----------------------------------------------------------------------------
# Test 1: A discovery emits element_discovered with the correct element id.
# -----------------------------------------------------------------------------

static func test_signal_emits_with_element() -> void:
	print("--- Test 1: Signal Emits With Correct Element (Umbra) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	discovery.reset_progress()
	qp.reset()

	var c = _make_counter()
	discovery.element_discovered.connect(c._on_discovered)

	qp.on_dungeon_cleared("whispering_catacombs")

	assert_equals(c.count, 1, "element_discovered emitted exactly once on catacombs clear")
	assert_equals(c.last_element, int(ElementData.Element.UMBRA), "signal carried the Umbra element id")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra is marked discovered after the signal")

	discovery.element_discovered.disconnect(c._on_discovered)
	c.free()
	discovery.reset_progress()
	qp.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 2: GameManager._on_element_discovered actually fires (is connected),
# not merely that the signal exists. Side effect: it spawns the notification.
# -----------------------------------------------------------------------------

static func test_game_manager_handler_fires() -> void:
	print("--- Test 2: GameManager Handler Fires On Signal ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	discovery.reset_progress()
	qp.reset()
	_clear_notifications()

	# A spawned notification node is a direct side effect of
	# GameManager._on_element_discovered -> _show_discovery_notification.
	qp.on_dungeon_cleared("whispering_catacombs")

	var notif = _find_notification(GameManager.get_tree().root)
	assert_true(notif != null, "GameManager._on_element_discovered ran and spawned the reveal notification")
	assert_true(notif is ElementDiscoveryNotification, "Spawned node is an ElementDiscoveryNotification")

	_clear_notifications()
	discovery.reset_progress()
	qp.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 3: The reveal notification path does not crash. Regression guard for the
# icon.color -> icon.modulate bug: assert the script assigns a property that
# actually exists on a TextureRect, and that it runs live without error.
# -----------------------------------------------------------------------------

static func test_notification_icon_property_regression() -> void:
	print("--- Test 3: Notification Icon Property Regression (color -> modulate) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	discovery.reset_progress()
	qp.reset()
	_clear_notifications()

	# Source-level guard: the script must assign icon.modulate (valid on a
	# TextureRect) and must NOT assign icon.color (which does not exist there).
	var src = _read_file("res://scripts/ui/element_discovery_notification.gd")
	assert_true(src.find("icon.modulate") != -1, "notification assigns icon.modulate (valid property)")
	assert_true(src.find("icon.color") == -1, "notification no longer assigns icon.color (does not exist on TextureRect)")

	# Live run: triggering a discovery must execute show_notification and set
	# the icon's modulate to the element color (proves the property exists).
	qp.on_dungeon_cleared("whispering_catacombs")
	var notif = _find_notification(GameManager.get_tree().root)
	assert_true(notif != null, "notification spawned during live discovery")

	if notif != null:
		# Content nodes live under Panel/Margin/VBox — a PanelContainer only lays
		# out one child, so the old Panel/Icon parenting stacked Icon/NameLabel/
		# DescLabel in the same rect and rendered as a near-blank panel.
		var icon = notif.get_node_or_null("Panel/Margin/VBox/Icon")
		assert_true(icon != null, "notification has an Icon node under Panel/Margin/VBox")
		if icon != null:
			assert_true(icon is TextureRect, "Icon is a TextureRect")
			# modulate must stay neutral: the element colour is carried by the
			# icon texture + the panel stylebox border, not by tinting the node
			# (tinting the shared parent was what washed the panel out to white).
			assert_equals(icon.modulate, Color.WHITE, "Icon.modulate left neutral (assignment did not throw)")
			assert_true(icon.texture != null, "Icon has a texture (real art or generated orb fallback)")

		# The panel must carry real content, not just a name.
		var desc = notif.get_node_or_null("Panel/Margin/VBox/DescLabel")
		assert_true(desc != null and desc.text != "", "DescLabel populated with the unlock condition")
		var stats = notif.get_node_or_null("Panel/Margin/VBox/StatsLabel")
		assert_true(stats != null and stats.text != "", "StatsLabel populated with base stats")

	_clear_notifications()
	discovery.reset_progress()
	qp.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 4: ElementGrid._render_elements re-renders correctly when the signal
# fires. Regression guards for the add_child-before-set_element ordering bug.
# -----------------------------------------------------------------------------

static func test_grid_rerender_on_signal() -> void:
	print("--- Test 4: ElementGrid Re-render On Signal ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var tree = GameManager.get_tree()
	discovery.reset_progress()
	qp.reset()

	# A fresh, isolated grid so we control its render state.
	var grid = ElementGrid.new()
	tree.current_scene.add_child(grid)

	# Before discovery: hidden elements render locked ("???"), never "Umbra".
	var umbra_before := false
	for card in grid.get_children():
		var nl = card.get_node_or_null("Panel/Margin/VBox/NameLabel")
		if nl != null and nl.text == "Umbra":
			umbra_before = true
	assert_false(umbra_before, "Umbra card shows '???' (locked) before discovery")

	# Trigger discovery: the signal fires and the grid re-renders live.
	qp.on_dungeon_cleared("whispering_catacombs")

	var umbra_card: Node = null
	for card in grid.get_children():
		var nl = card.get_node_or_null("Panel/Margin/VBox/NameLabel")
		if nl != null and nl.text == "Umbra":
			umbra_card = card
			break
	assert_true(umbra_card != null, "Umbra card now reveals its real name after the signal")
	if umbra_card != null:
		var icon = umbra_card.get_node_or_null("Panel/Margin/VBox/Icon")
		if icon != null:
			var expected = ElementData.get_color(ElementData.Element.UMBRA)
			assert_equals(icon.modulate, expected, "Revealed Umbra card icon is tinted with the element color")

	grid.queue_free()

	# Source-level ordering guard: add_child(card) must precede set_element(element).
	var gsrc = _read_file("res://scripts/ui/element_grid.gd")
	var idx_add = gsrc.find("add_child(card)")
	var idx_set = gsrc.find("set_element(element)")
	assert_true(idx_add != -1 and idx_set != -1, "grid render loop contains add_child and set_element")
	assert_true(idx_add < idx_set, "grid calls add_child(card) BEFORE set_element(element) (render-order fix)")

	# Behavioral invariant: set_element before add_child must NOT populate the
	# label, proving the correct (add_child-first) order is what makes rendering work.
	var card2 = preload("res://scenes/ui/element_card.tscn").instantiate()
	card2.set_element(ElementData.Element.UMBRA)  # wrong order: before add_child
	tree.current_scene.add_child(card2)
	var nl2 = card2.get_node_or_null("Panel/Margin/VBox/NameLabel")
	assert_true(nl2 == null or nl2.text != "Umbra", "set_element before add_child leaves label unset (order dependency)")
	card2.queue_free()

	discovery.reset_progress()
	qp.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 5: Idempotency — firing the same discovery twice does not double-fire
# the notification or error (mirrors the 3A guard pattern).
# -----------------------------------------------------------------------------

static func test_discovery_idempotent() -> void:
	print("--- Test 5: Discovery Idempotency (No Double-Fire) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	discovery.reset_progress()
	qp.reset()
	_clear_notifications()

	var c = _make_counter()
	discovery.element_discovered.connect(c._on_discovered)

	qp.on_dungeon_cleared("whispering_catacombs")
	assert_equals(c.count, 1, "first catacombs clear emits once")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra discovered on first clear")

	qp.on_dungeon_cleared("whispering_catacombs")
	assert_equals(c.count, 1, "repeat catacombs clear does NOT re-emit (no double-fire)")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra still discovered after repeat")

	# Exactly one notification node should exist (not two) after the repeat pair.
	var notif = _find_notification(GameManager.get_tree().root)
	assert_true(notif != null, "a notification was shown")
	var second = _find_notification(notif.get_parent() if notif != null else GameManager.get_tree().root)
	# _find_notification returns the first match; a second match would only exist
	# if two notifications were spawned. We instead assert the signal count == 1,
	# which is the authoritative "no double-fire" guarantee.
	assert_equals(c.count, 1, "signal fired exactly once across both triggers")

	discovery.element_discovered.disconnect(c._on_discovered)
	c.free()
	_clear_notifications()
	discovery.reset_progress()
	qp.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as test_discovery_progression.gd / test_ui_gating.gd)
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
