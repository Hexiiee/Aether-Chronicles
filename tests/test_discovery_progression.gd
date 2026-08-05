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
	print("=== CHECKPOINT 3A: DISCOVERY PROGRESSION TESTS ===")
	print()

	test_conflict_check()
	print()
	test_delegation()
	print()
	test_umbra_exactly_once()
	print()
	test_glacies_requires_umbra_and_summit()
	print()
	test_sona_diverse_battles()
	print()
	test_aether_typhoon()
	print()
	test_no_premature_unlocks()


# -----------------------------------------------------------------------------
# Setup: create a signal counter to verify exactly-once firing
# -----------------------------------------------------------------------------

static func _make_counter() -> Node:
	var sc = load("res://scripts/systems/signal_counter.gd").new()
	return sc


# -----------------------------------------------------------------------------
# Test 1: Pre-migration conflict check — all 3 stores must agree
# -----------------------------------------------------------------------------

static func test_conflict_check() -> void:
	print("--- Test 1: Conflict Check (3 Stores Agree) ---")
	var discovery = GameManager.element_discovery
	var gm = GameManager
	discovery.reset_progress()
	var conflicts := 0
	for elem in ElementData.get_all_hidden():
		var elem_name = ElementData.get_element_name(elem)
		var s1 = ElementData.is_unlocked(elem, discovery.player_flags)
		var s2 = ElementData.is_unlocked(elem, gm.player_flags)
		var s3 = discovery.is_discovered(elem)
		if not (s1 == s2 and s2 == s3):
			conflicts += 1
			push_error("CONFLICT on %s: EDM=%s GM=%s is_discovered=%s" % [elem_name, s1, s2, s3])
	assert_equals(conflicts, 0, "No conflicts across 3 stores after reset")
	assert_true(not FileAccess.file_exists("user://element_progress.save"), "No save file (fresh project)")
	print("  EDM flags: %s" % discovery.player_flags)
	print("  GM flags: %s" % gm.player_flags)
	print("✓ All 3 stores agree — no conflicts, no save file")


# -----------------------------------------------------------------------------
# Test 2: Single source of truth — GameManager delegates to ElementDiscoveryManager
# -----------------------------------------------------------------------------

static func test_delegation() -> void:
	print("--- Test 2: Single Source of Truth (Delegation) ---")
	var discovery = GameManager.element_discovery
	var gm = GameManager
	discovery.reset_progress()
	gm.set_player_flag("test_deleg_flag", true)
	assert_true(discovery.get_flag("test_deleg_flag"), "set_player_flag delegates to get_flag")
	assert_true(gm.get_player_flag("test_deleg_flag") == true, "get_player_flag reflects value")
	assert_true(discovery.get_flag("test_deleg_flag") == gm.get_player_flag("test_deleg_flag"), "get_flag == get_player_flag")
	gm.set_player_flag("test_deleg_flag", false)
	assert_false(discovery.get_flag("test_deleg_flag", true), "Clearing flag propagates to ElementDiscoveryManager")
	discovery.reset_progress()
	print("✓ GameManager.player_flags → ElementDiscoveryManager (single source)")


# -----------------------------------------------------------------------------
# Test 3: Umbra unlock fires exactly once via Whispering Catacombs
# -----------------------------------------------------------------------------

static func test_umbra_exactly_once() -> void:
	print("--- Test 3: Umbra Unlock (Exactly Once) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var gm = GameManager
	discovery.element_discovered.disconnect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	var sc = _make_counter() as Node
	sc.reset_count()
	discovery.element_discovered.connect(sc._on_element_discovered)

	assert_false(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra not discovered before catacombs")
	qp.on_dungeon_cleared("whispering_catacombs")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra discovered after catacombs cleared")
	assert_equals(sc.count, 1, "element_discovered signal fires exactly once (count=%d)" % sc.count)
	qp.on_dungeon_cleared("whispering_catacombs")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra still discovered after repeat clear")
	assert_equals(sc.count, 1, "No duplicate signal on repeat (count=%d)" % sc.count)

	discovery.element_discovered.disconnect(sc._on_element_discovered)
	discovery.element_discovered.connect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	print("✓ Umbra: exactly one signal, idempotent on repeat")


# -----------------------------------------------------------------------------
# Test 4: Glacies requires Umbra in collection + Frozen Summit visited
# -----------------------------------------------------------------------------

static func test_glacies_requires_umbra_and_summit() -> void:
	print("--- Test 4: Glacies Unlock (Umbra + Summit) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var gm = GameManager
	discovery.element_discovered.disconnect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()

	assert_false(discovery.is_discovered(ElementData.Element.GLACIES), "Glacies not discovered initially")
	qp.on_location_visited("frozen_summit")
	assert_false(discovery.is_discovered(ElementData.Element.GLACIES), "Glacies NOT unlocked with summit alone (no Umbra)")
	qp.on_dungeon_cleared("whispering_catacombs")
	assert_true(discovery.is_discovered(ElementData.Element.UMBRA), "Umbra unlocked via catacombs")
	assert_false(discovery.is_discovered(ElementData.Element.GLACIES), "Glacies NOT unlocked without Umbra hero in collection")
	var uh = HeroData.new()
	uh.display_name = "Test Umbra"
	uh.primary_element = ElementData.Element.UMBRA
	qp.on_hero_added_to_collection(uh)
	assert_true(discovery.is_discovered(ElementData.Element.GLACIES), "Glacies unlocked with Umbra hero + summit")

	discovery.element_discovered.connect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	print("✓ Glacies: requires Umbra hero capture AND summit visit (both, not either)")


# -----------------------------------------------------------------------------
# Test 5: Sona — 10 battles with 3+ distinct elements
# -----------------------------------------------------------------------------

static func test_sona_diverse_battles() -> void:
	print("--- Test 5: Sona Unlock (10 Diverse Battles) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var gm = GameManager
	discovery.element_discovered.disconnect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()

	assert_false(discovery.is_discovered(ElementData.Element.SONA), "Sona not discovered initially")

	var h1 = HeroData.new(); h1.primary_element = ElementData.Element.PYRE
	var h2 = HeroData.new(); h2.primary_element = ElementData.Element.AQUA
	var h3 = HeroData.new(); h3.primary_element = ElementData.Element.TERRA
	var low_team: Array[HeroData] = [h1, h2]
	var diverse_team: Array[HeroData] = [h1, h2, h3]

	for i in 9:
		qp.on_battle_victory(low_team)
	assert_equals(qp.diverse_battle_wins, 0, "Low-diversity battles (2 elements) don't count")

	for i in 9:
		qp.on_battle_victory(diverse_team)
		assert_false(discovery.is_discovered(ElementData.Element.SONA), "Sona not unlocked at battle %d (need 10)" % (i + 1))
	assert_equals(qp.diverse_battle_wins, 9, "Diverse wins at 9")

	qp.on_battle_victory(diverse_team)
	assert_true(discovery.is_discovered(ElementData.Element.SONA), "Sona unlocked after 10th diverse battle")
	assert_equals(qp.diverse_battle_wins, 10, "Diverse wins at 10")

	discovery.element_discovered.connect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	print("✓ Sona: 10 wins with 3+ elements; low-diversity battles don't count")


# -----------------------------------------------------------------------------
# Test 6: Aether — Philippines Typhoon Dungeon
# -----------------------------------------------------------------------------

static func test_aether_typhoon() -> void:
	print("--- Test 6: Aether Unlock (Typhoon Dungeon) ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var gm = GameManager
	discovery.element_discovered.disconnect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()

	assert_false(discovery.is_discovered(ElementData.Element.AETHER), "Aether not discovered initially")
	qp.on_dungeon_cleared("philippines_typhoon")
	assert_true(discovery.is_discovered(ElementData.Element.AETHER), "Aether unlocked after typhoon cleared")
	qp.on_dungeon_cleared("philippines_typhoon")
	assert_true(discovery.is_discovered(ElementData.Element.AETHER), "Aether still discovered on repeat")

	discovery.element_discovered.connect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	print("✓ Aether: unlocked by Philippines Typhoon victory (idempotent)")


# -----------------------------------------------------------------------------
# Test 7: No premature unlocks — incomplete conditions must not fire
# -----------------------------------------------------------------------------

static func test_no_premature_unlocks() -> void:
	print("--- Test 7: No Premature Unlocks ---")
	var discovery = GameManager.element_discovery
	var qp = GameManager.quest_progression
	var gm = GameManager
	discovery.element_discovered.disconnect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()

	for elem in ElementData.get_all_hidden():
		assert_false(discovery.is_discovered(elem), "No hidden elements before any condition met")

	qp.on_location_visited("frozen_summit")
	for elem in ElementData.get_all_hidden():
		assert_false(discovery.is_discovered(elem), "No unlocks from summit visit alone")

	var ch = HeroData.new(); ch.primary_element = ElementData.Element.PYRE
	qp.on_hero_added_to_collection(ch)
	for elem in ElementData.get_all_hidden():
		assert_false(discovery.is_discovered(elem), "No unlocks from core hero collection alone")

	discovery.element_discovered.connect(gm._on_element_discovered)
	discovery.reset_progress()
	qp.reset()
	print("✓ No hidden elements unlock until specific conditions are met")


# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as test_reaction_system.gd)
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
