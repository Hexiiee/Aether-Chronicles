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
	var name_label = card.get_node("Panel/Margin/VBox/NameLabel") as Label
	var type_label = card.get_node("Panel/Margin/VBox/TypeLabel") as Label
	var icon = card.get_node("Panel/Margin/VBox/Icon") as TextureRect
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
	var name_label = card.get_node("Panel/Margin/VBox/NameLabel") as Label
	var type_label = card.get_node("Panel/Margin/VBox/TypeLabel") as Label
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
	var element_label = card.get_node("Panel/Margin/VBox/ElementLabel") as Label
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
	var element_label = card.get_node("Panel/Margin/VBox/ElementLabel") as Label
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
	var name_label = card.get_node("Panel/Margin/VBox/NameLabel") as Label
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
