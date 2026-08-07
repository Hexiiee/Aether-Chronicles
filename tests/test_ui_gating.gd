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
	print("=== CHECKPOINT 3B: UI GATING TESTS ===")
	print()
	test_element_card_locked_state()
	print()
	test_element_card_revealed_state()
	print()
	test_hero_card_locked_state()
	print()
	test_hero_card_revealed_state()
	print()
	test_element_grid_re_render()


# -----------------------------------------------------------------------------
# Resilient card-node lookup
# -----------------------------------------------------------------------------
#
# The card scenes have been restructured before (labels moved from
# "Panel/VBox/..." to "Panel/Margin/VBox/..."). A bare get_node() on a stale
# path returns null, and the first property access on it throws -- which aborts
# the whole test body silently, leaving passed=0 failed=0 that the harness
# happily scores as PASS.
#
# This helper tries the current path, then the legacy path, then a recursive
# find_child. If nothing resolves it records a real failure and returns null.
static func _get_card_node(card: Node, node_name: String) -> Node:
	if card == null:
		_failed += 1
		push_error("ASSERT FAILED: card is null when looking up '%s'" % node_name)
		return null
	var candidates := [
		"Panel/Margin/VBox/" + node_name,  # current layout
		"Panel/VBox/" + node_name,         # pre-Margin legacy layout
	]
	for path in candidates:
		var found = card.get_node_or_null(path)
		if found != null:
			return found
	var fallback = card.find_child(node_name, true, false)
	if fallback != null:
		push_warning("Card node '%s' not at an expected path; recovered via find_child. Update the test paths." % node_name)
		return fallback
	_failed += 1
	push_error("ASSERT FAILED: could not locate '%s' on card '%s' (tried %s). Card layout likely changed." % [node_name, card.name, ", ".join(candidates)])
	return null


# -----------------------------------------------------------------------------
# Test 1: ElementCard shows "???" for undiscovered hidden elements
# -----------------------------------------------------------------------------

static func test_element_card_locked_state() -> void:
	print("--- Test 1: ElementCard Locked State ---")
	var tree = GameManager.get_tree()
	var d = GameManager.element_discovery
	d.reset_progress()
	var card = preload("res://scenes/ui/element_card.tscn").instantiate()
	tree.current_scene.add_child(card)
	card.set_element(ElementData.Element.UMBRA)
	var name_label = _get_card_node(card, "NameLabel") as Label
	var type_label = _get_card_node(card, "TypeLabel") as Label
	var icon = _get_card_node(card, "Icon") as TextureRect
	if name_label == null or type_label == null or icon == null:
		card.queue_free()
		d.reset_progress()
		print("FAIL (card layout lookup failed)")
		return
	assert_equals(name_label.text, "???", "Locked element name shows '???'")
	assert_equals(type_label.text, "Locked", "Locked element type shows 'Locked'")
	assert_null(icon.texture, "Locked element icon has no texture")
	assert_equals(icon.modulate, Color(0.3, 0.3, 0.3, 1), "Locked element icon is grayed out")
	card.queue_free()
	d.reset_progress()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 2: ElementCard shows real data for discovered hidden elements
# -----------------------------------------------------------------------------

static func test_element_card_revealed_state() -> void:
	print("--- Test 2: ElementCard Revealed State ---")
	var tree = GameManager.get_tree()
	var d = GameManager.element_discovery
	d.reset_progress()
	d.discover_element(ElementData.Element.UMBRA)
	var card = preload("res://scenes/ui/element_card.tscn").instantiate()
	tree.current_scene.add_child(card)
	card.set_element(ElementData.Element.UMBRA)
	var name_label = _get_card_node(card, "NameLabel") as Label
	var type_label = _get_card_node(card, "TypeLabel") as Label
	if name_label == null or type_label == null:
		card.queue_free()
		d.reset_progress()
		print("FAIL (card layout lookup failed)")
		return
	assert_equals(name_label.text, "Umbra", "Revealed element name shows 'Umbra'")
	assert_equals(type_label.text, "Hidden Element", "Revealed element type shows 'Hidden Element'")
	card.queue_free()
	d.reset_progress()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 3: HeroCard shows "???" for undiscovered hidden element heroes
# -----------------------------------------------------------------------------

static func test_hero_card_locked_state() -> void:
	print("--- Test 3: HeroCard Locked State ---")
	var tree = GameManager.get_tree()
	var d = GameManager.element_discovery
	d.reset_progress()
	var hero = HeroData.new()
	hero.display_name = "Shadow Walker"
	hero.primary_element = ElementData.Element.UMBRA
	var card = preload("res://scenes/ui/hero_card.tscn").instantiate()
	tree.current_scene.add_child(card)
	card.set_hero(hero)
	var element_label = _get_card_node(card, "ElementLabel") as Label
	if element_label == null:
		card.queue_free()
		d.reset_progress()
		print("FAIL (card layout lookup failed)")
		return
	assert_equals(element_label.text, "???", "Locked hero element shows '???'")
	assert_equals(element_label.modulate, Color(0.5, 0.5, 0.5, 1), "Locked hero element is grayed")
	card.queue_free()
	d.reset_progress()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 4: HeroCard shows real data for discovered hidden element heroes
# -----------------------------------------------------------------------------

static func test_hero_card_revealed_state() -> void:
	print("--- Test 4: HeroCard Revealed State ---")
	var tree = GameManager.get_tree()
	var d = GameManager.element_discovery
	d.reset_progress()
	d.discover_element(ElementData.Element.UMBRA)
	var hero = HeroData.new()
	hero.display_name = "Shadow Walker"
	hero.primary_element = ElementData.Element.UMBRA
	var card = preload("res://scenes/ui/hero_card.tscn").instantiate()
	tree.current_scene.add_child(card)
	card.set_hero(hero)
	var element_label = _get_card_node(card, "ElementLabel") as Label
	if element_label == null:
		card.queue_free()
		d.reset_progress()
		print("FAIL (card layout lookup failed)")
		return
	assert_equals(element_label.text, "Umbra", "Revealed hero element shows 'Umbra'")
	assert_equals(element_label.modulate, ElementData.get_color(ElementData.Element.UMBRA), "Revealed hero element has correct color")
	card.queue_free()
	d.reset_progress()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 5: ElementGrid re-renders on discovery signal
# -----------------------------------------------------------------------------

static func test_element_grid_re_render() -> void:
	print("--- Test 5: ElementGrid Re-render ---")
	var tree = GameManager.get_tree()
	var d = GameManager.element_discovery
	d.reset_progress()
	var card = preload("res://scenes/ui/element_card.tscn").instantiate()
	tree.current_scene.add_child(card)
	card.set_element(ElementData.Element.GLACIES)
	var name_label = _get_card_node(card, "NameLabel") as Label
	if name_label == null:
		card.queue_free()
		d.reset_progress()
		print("FAIL (card layout lookup failed)")
		return
	var name_before = name_label.text
	d.discover_element(ElementData.Element.GLACIES)
	card.set_element(ElementData.Element.GLACIES)
	var name_after = name_label.text
	var ok = name_before == "???" and name_after == "Glacies"
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: before=%s after=%s" % [name_before, name_after])
	card.queue_free()
	d.reset_progress()
	print("PASS" if ok else "FAIL")


# -----------------------------------------------------------------------------
# Assertion helpers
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

static func assert_null(value, message: String) -> void:
	if value != null:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (expected null)")
	else:
		_passed += 1
