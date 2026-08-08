extends SceneTree

# =============================================================================
# PHASE 4 — WORLD & DUNGEON INTEGRATION TESTS
#
# Covers:
#   4A  Elemental Nations buff their native element +10% all stats inside their
#       borders (Section 3.2), and nowhere else.
#   4B  Hidden dungeons scale hazard difficulty with the number of hidden
#       elements unlocked; ordinary dungeons never scale.
#   4C  Philippines Difficulty dynamically selects 1-2 hidden elements for its
#       calamity mechanics, drawn only from elements the player has discovered.
#
# Run style matches Phase 3A/3B/3C: static entry point, run live in the game
#   var S = load("res://tests/test_world_dungeon_integration.gd")
#   S.run_all_tests()
# =============================================================================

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
	print("=== CHECKPOINT 4: WORLD & DUNGEON INTEGRATION TESTS ===")
	print()

	test_region_registry_integrity()
	print()
	test_nation_buff_multipliers()
	print()
	test_stat_block_buff_math()
	print()
	test_world_manager_travel()
	print()
	test_combat_region_buff()
	print()
	test_hazard_scaling_with_unlocks()
	print()
	test_ordinary_dungeon_does_not_scale()
	print()
	test_philippines_calamity_selection()
	print()
	test_game_manager_wiring()

	_restore_clean_state()


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static var _gm_node: Node = null

static func _get_gm() -> Node:
	if _gm_node != null and is_instance_valid(_gm_node):
		return _gm_node
	var main_loop = Engine.get_main_loop()
	if main_loop is SceneTree and main_loop.root != null:
		var node = main_loop.root.get_node_or_null("GameManager")
		if node != null:
			_gm_node = node
			return _gm_node
	_gm_node = load("res://scripts/systems/game_manager.gd").new()
	if main_loop is SceneTree and main_loop.root != null:
		main_loop.root.add_child(_gm_node)
	else:
		_gm_node._ready()
	return _gm_node

static func _mute_notifications() -> void:
	var gm = _get_gm()
	var discovery = gm.element_discovery
	if discovery.element_discovered.is_connected(gm._on_element_discovered):
		discovery.element_discovered.disconnect(gm._on_element_discovered)

static func _unmute_notifications() -> void:
	var gm = _get_gm()
	var discovery = gm.element_discovery
	if not discovery.element_discovered.is_connected(gm._on_element_discovered):
		discovery.element_discovered.connect(gm._on_element_discovered)

static func _reset_world_state() -> void:
	var gm = _get_gm()
	gm.element_discovery.reset_progress()
	gm.quest_progression.reset()
	gm.world_manager.reset()
	gm.dungeon_manager.reset()

static func _restore_clean_state() -> void:
	_reset_world_state()
	_unmute_notifications()

static func _unlock(elements: Array) -> void:
	var gm = _get_gm()
	for element in elements:
		gm.element_discovery.discover_element(element)

static func _make_hero(element: int, hero_name: String = "Test Hero") -> HeroData:
	var hero = HeroData.new()
	hero.display_name = hero_name
	hero.primary_element = element
	return hero


# -----------------------------------------------------------------------------
# Test 1: Region registry integrity
# -----------------------------------------------------------------------------

static func test_region_registry_integrity() -> void:
	print("--- Test 1: Region Registry Integrity ---")

	assert_true(RegionData.validate_nations(), "validate_nations(): 6 nations, one per core element, no duplicates")
	assert_true(RegionData.validate_regions(), "validate_regions(): every region carries the full key set")
	assert_equals(RegionData.get_nation_ids().size(), 6, "exactly 6 elemental nations")

	# Every core element has exactly one nation; no hidden element has one.
	for element in ElementData.get_all_core():
		var nation = RegionData.get_nation_for_element(element)
		assert_true(nation != "", "%s has a nation (%s)" % [ElementData.get_element_name(element), nation])
	for element in ElementData.get_all_hidden():
		assert_equals(RegionData.get_nation_for_element(element), "", "hidden element %s has no nation" % ElementData.get_element_name(element))

	# The four hidden-shard dungeons plus the Philippines dungeon are registered.
	var hidden_dungeons = RegionData.get_hidden_dungeon_ids()
	for id in ["whispering_catacombs", "frozen_summit", "symphony_of_spires", "aether_rift", "philippines_typhoon"]:
		assert_true(hidden_dungeons.has(id), "'%s' is registered as a hidden dungeon" % id)
	assert_true(RegionData.is_calamity_dungeon("philippines_typhoon"), "philippines_typhoon is the calamity dungeon")
	assert_false(RegionData.is_calamity_dungeon("whispering_catacombs"), "catacombs is not a calamity dungeon")

	# Unknown ids degrade gracefully instead of erroring.
	assert_false(RegionData.has_region("atlantis"), "unknown region reports has_region() == false")
	assert_equals(RegionData.get_native_element("atlantis"), RegionData.NONE_ELEMENT, "unknown region has no native element")
	assert_equals(RegionData.get_stat_multiplier("atlantis", ElementData.Element.PYRE), 1.0, "unknown region grants no buff")

	print("PASS")


# -----------------------------------------------------------------------------
# Test 2: Nation buff multipliers (Section 3.2 — +10%, borders only)
# -----------------------------------------------------------------------------

static func test_nation_buff_multipliers() -> void:
	print("--- Test 2: Nation Buff Multipliers ---")

	# Each nation buffs its own native element by exactly +10%.
	for nation in RegionData.get_nation_ids():
		var native = RegionData.get_native_element(nation)
		assert_equals(RegionData.get_stat_multiplier(nation, native),
			1.0 + RegionData.NATION_NATIVE_BUFF,
			"%s buffs native %s by +10%%" % [nation, ElementData.get_element_name(native)])

	# Non-native elements get nothing, in any nation.
	assert_equals(RegionData.get_stat_multiplier("emberhold", ElementData.Element.AQUA), 1.0, "Emberhold does not buff Aqua")
	assert_equals(RegionData.get_stat_multiplier("mirrorfen", ElementData.Element.PYRE), 1.0, "Mirrorfen does not buff Pyre")
	assert_equals(RegionData.get_stat_multiplier("dawnvault", ElementData.Element.UMBRA), 1.0, "Dawnvault does not buff Umbra")

	# Outside nation borders there is no buff at all.
	assert_equals(RegionData.get_stat_multiplier("hollow_wilds", ElementData.Element.PYRE), 1.0, "the wilds buff nothing")
	assert_equals(RegionData.get_stat_multiplier("", ElementData.Element.PYRE), 1.0, "no region = no buff")

	# Dungeons carry a thematic element but do NOT grant the nation buff:
	# Section 3.2 scopes the +10% to nation borders.
	assert_equals(RegionData.get_native_element("whispering_catacombs"), int(ElementData.Element.UMBRA), "catacombs are thematically Umbra")
	assert_equals(RegionData.get_stat_multiplier("whispering_catacombs", ElementData.Element.UMBRA), 1.0, "a dungeon's theme element gets no nation buff")
	assert_equals(RegionData.get_buff_element("whispering_catacombs"), RegionData.NONE_ELEMENT, "dungeons have no buff element")

	print("PASS")


# -----------------------------------------------------------------------------
# Test 3: Buff math on a real 640-point stat block
# -----------------------------------------------------------------------------

static func test_stat_block_buff_math() -> void:
	print("--- Test 3: Stat Block Buff Math (+10% all stats) ---")

	var base = ElementData.get_base_stats(ElementData.Element.PYRE)
	var base_total = 0
	for key in RegionData.STAT_KEYS:
		base_total += int(base[key])
	assert_equals(base_total, 640, "Pyre base block is the validated 640 points")

	var buffed = RegionData.apply_region_buff("emberhold", ElementData.Element.PYRE, base)

	# Every one of the seven stats is raised — not just the peak stat.
	# Expectations are derived from the live table so the test tracks rebalances
	# instead of encoding stale numbers. Buff = round(base * 1.1).
	var pyre_base := ElementData.get_base_stats(ElementData.Element.PYRE)
	for key in RegionData.STAT_KEYS:
		var expected: int = int(round(float(pyre_base[key]) * 1.1))
		assert_equals(buffed[key], expected, "%s %d -> %d (live table)" % [key, int(pyre_base[key]), expected])

	var buffed_total = 0
	for key in RegionData.STAT_KEYS:
		buffed_total += int(buffed[key])
	# 640 * 1.10 = 704 exactly when summed before integer rounding of each stat;
	# integer rounding of the .5 cases adds at most a couple points.
	assert_equals(buffed_total, 704, "buffed total = 704 (640 * 1.1, no rounding drift)")
	assert_true(abs(buffed_total - int(round(base_total * 1.1))) <= 4, "buffed total stays within rounding distance of 704")

	# The source table must not be mutated by buffing (balance table is locked).
	var pyre_atk_now: int = int(ElementData.get_base_stats(ElementData.Element.PYRE)["ATK"])
	assert_equals(pyre_atk_now, int(pyre_base["ATK"]), "ElementData.BASE_STATS untouched after buffing")

	# A non-native element in the same nation is returned unchanged.
	var aqua_base = ElementData.get_base_stats(ElementData.Element.AQUA)
	var aqua_here = RegionData.apply_region_buff("emberhold", ElementData.Element.AQUA, aqua_base)
	assert_equals(aqua_here["HP"], aqua_base["HP"], "non-native Aqua HP unchanged inside Emberhold")
	assert_equals(aqua_here["ATK"], aqua_base["ATK"], "non-native Aqua ATK unchanged inside Emberhold")

	# Levelling must not corrupt the shared base-stat table either.
	var pyre_hero = _make_hero(ElementData.Element.PYRE)
	var _lv10 = pyre_hero.get_total_stats(10)
	assert_equals(int(ElementData.get_base_stats(ElementData.Element.PYRE)["ATK"]), int(pyre_base["ATK"]), "ElementData.BASE_STATS untouched after get_total_stats(10)")

	print("PASS")


# -----------------------------------------------------------------------------
# Test 4: WorldManager travel + signals
# -----------------------------------------------------------------------------

static func test_world_manager_travel() -> void:
	print("--- Test 4: WorldManager Travel & Signals ---")
	var world = _get_gm().world_manager
	world.reset()

	var events: Array = []
	var recorder := func(region_id: String, previous: String): events.append([region_id, previous])
	world.region_entered.connect(recorder)

	assert_equals(world.current_region_id, WorldManager.DEFAULT_REGION, "starts in the wilds")
	assert_false(world.is_in_safe_zone(), "the wilds are not a safe zone")

	assert_true(world.enter_region("emberhold"), "entering Emberhold succeeds")
	assert_equals(world.current_region_id, "emberhold", "current region updated")
	assert_equals(events.size(), 1, "region_entered fired exactly once")
	assert_equals(events[0][1], WorldManager.DEFAULT_REGION, "signal carried the previous region")
	assert_true(world.is_in_safe_zone(), "a nation is a safe zone")

	assert_true(world.enter_region("emberhold"), "re-entering the same region is a no-op success")
	assert_equals(events.size(), 1, "no duplicate signal when the region did not change")

	assert_false(world.enter_region("atlantis"), "entering an unknown region fails")
	assert_equals(world.current_region_id, "emberhold", "failed travel does not move the player")
	assert_equals(events.size(), 1, "failed travel emits nothing")

	# Buff queries resolve against the current region by default.
	assert_equals(world.get_stat_multiplier(ElementData.Element.PYRE), 1.1, "Pyre is buffed while inside Emberhold")
	assert_equals(world.get_stat_multiplier(ElementData.Element.AQUA), 1.0, "Aqua is not buffed inside Emberhold")
	assert_true(world.is_buffed(ElementData.Element.PYRE), "is_buffed() true for the native element")
	assert_false(world.is_buffed(ElementData.Element.AQUA), "is_buffed() false for a visitor element")

	var summary = world.get_buff_summary()
	assert_equals(summary["buff_element"], int(ElementData.Element.PYRE), "summary names Pyre as the buffed element")
	assert_equals(summary["bonus_percent"], 10.0, "summary reports +10%")
	assert_equals(summary["display_name"], "Emberhold", "summary names the region")

	world.enter_region("hollow_wilds")
	assert_equals(world.get_stat_multiplier(ElementData.Element.PYRE), 1.0, "leaving the borders removes the buff")
	assert_equals(world.get_buff_summary()["buff_element"], RegionData.NONE_ELEMENT, "the wilds favour nobody")
	assert_true(world.has_visited("emberhold"), "visited regions are remembered")

	world.region_entered.disconnect(recorder)
	world.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 5: CombatManager applies the region buff to units
# -----------------------------------------------------------------------------

static func test_combat_region_buff() -> void:
	print("--- Test 5: Combat Units Inherit The Region Buff ---")
	var gm = _get_gm()
	var cm = CombatManager.new()
	if gm.is_inside_tree() and gm.get_tree().current_scene != null:
		gm.get_tree().current_scene.add_child(cm)
	else:
		gm.add_child(cm)

	var pyre = _make_hero(ElementData.Element.PYRE, "Ember")
	var aqua = _make_hero(ElementData.Element.AQUA, "Marina")

	# Inside Emberhold: the Pyre hero fights at +10%.
	cm.combat_region_id = "emberhold"
	var pyre_base := ElementData.get_base_stats(ElementData.Element.PYRE)
	var aqua_base := ElementData.get_base_stats(ElementData.Element.AQUA)
	var pyre_home = cm._create_unit(pyre, CombatManager.Team.PLAYER, 0, 1)
	assert_equals(pyre_home["region_buff"], 1.1, "Pyre unit records a 1.1 region buff")
	assert_equals(pyre_home["atk"], int(round(float(pyre_base["ATK"]) * 1.1)),
		"Pyre ATK %d -> %d inside Emberhold" % [int(pyre_base["ATK"]), int(round(float(pyre_base["ATK"]) * 1.1))])
	# HP is the one stat that leaves the 640-point block scaled into a combat
	# pool by HeroData.HP_POOL_SCALE (§8.4a one-shot fix), so derive the
	# expectation instead of hardcoding it — the assertion under test is the
	# +10% region buff, not the pool scale.
	var pyre_hp_expected := int(round(float(pyre_base["HP"]) * HeroData.HP_POOL_SCALE * 1.1))
	assert_equals(pyre_home["max_hp"], pyre_hp_expected,
		"Pyre HP %d (x%.0f pool) -> %d inside Emberhold" % [int(pyre_base["HP"]), HeroData.HP_POOL_SCALE, pyre_hp_expected])
	assert_equals(pyre_home["hp"], pyre_home["max_hp"], "unit starts at full buffed HP")

	# The visiting Aqua hero gets nothing.
	var aqua_away = cm._create_unit(aqua, CombatManager.Team.PLAYER, 1, 1)
	assert_equals(aqua_away["region_buff"], 1.0, "Aqua unit records no region buff")
	assert_equals(aqua_away["atk"], int(aqua_base["ATK"]), "Aqua ATK unchanged inside Emberhold")

	# The buff belongs to the land, not the team: feral Pyre units get it too.
	var pyre_enemy = cm._create_unit(pyre, CombatManager.Team.ENEMY, 0, 1)
	assert_equals(pyre_enemy["region_buff"], 1.1, "enemy Pyre unit is buffed by the same land")
	assert_equals(pyre_enemy["atk"], int(round(float(pyre_base["ATK"]) * 1.1)), "enemy Pyre ATK also buffed")

	# Outside the borders, nobody is buffed.
	cm.combat_region_id = "hollow_wilds"
	var pyre_wilds = cm._create_unit(pyre, CombatManager.Team.PLAYER, 0, 1)
	assert_equals(pyre_wilds["region_buff"], 1.0, "no buff in the wilds")
	assert_equals(pyre_wilds["atk"], int(pyre_base["ATK"]), "Pyre ATK back to base inside the wilds")

	# start_combat threads the region through end to end.
	var players: Array[HeroData] = [pyre]
	var enemies: Array[HeroData] = [aqua]
	cm.start_combat(players, enemies, 1, "emberhold")
	assert_equals(cm.combat_region_id, "emberhold", "start_combat stores the battle region")
	assert_equals(cm.player_team[0]["region_buff"], 1.1, "player Pyre buffed through start_combat")
	assert_equals(cm.enemy_team[0]["region_buff"], 1.0, "enemy Aqua unbuffed through start_combat")
	assert_equals(cm.get_region_buff_summary()["buff_element"], int(ElementData.Element.PYRE), "combat reports the active land buff")

	cm.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 6: Hidden dungeon hazards scale with hidden-element unlocks
# -----------------------------------------------------------------------------

static func test_hazard_scaling_with_unlocks() -> void:
	print("--- Test 6: Hidden Dungeon Hazard Scaling ---")
	_mute_notifications()
	_reset_world_state()
	var dungeons = _get_gm().dungeon_manager

	# 0 unlocks: base hazards only. No hidden mechanic may leak (Section 11.5).
	var p0 = dungeons.get_hazard_profile("whispering_catacombs")
	assert_equals(p0["hazard_tier"], 0, "tier 0 with no hidden elements unlocked")
	assert_equals(p0["intensity"], 1.0, "intensity 1.0 at tier 0")
	assert_equals(p0["hazard_slots"], 1, "1 hazard slot at tier 0")
	assert_equals(p0["mechanic_ids"], ["collapsing_floor"], "only the dungeon's own base hazard runs")
	for mech in p0["mechanics"]:
		assert_equals(mech["element"], RegionData.NONE_ELEMENT, "no hidden-element hazard before discovery")

	# 1 unlock: Umbra darkness joins the rotation.
	_unlock([ElementData.Element.UMBRA])
	var p1 = dungeons.get_hazard_profile("whispering_catacombs")
	assert_equals(p1["hazard_tier"], 1, "tier 1 after Umbra")
	assert_true(is_equal_approx(p1["intensity"], 1.15), "intensity 1.15 at tier 1")
	assert_equals(p1["hazard_slots"], 2, "2 hazard slots at tier 1")
	assert_true(p1["mechanic_ids"].has("creeping_darkness"), "Umbra contributes creeping_darkness")
	assert_false(p1["mechanic_ids"].has("gravity_well"), "undiscovered Aether contributes nothing")

	# Monotonic growth as the remaining elements come online.
	var previous_tier = 1
	var previous_count = p1["mechanic_ids"].size()
	for element in [ElementData.Element.GLACIES, ElementData.Element.SONA, ElementData.Element.AETHER]:
		_unlock([element])
		var p = dungeons.get_hazard_profile("whispering_catacombs")
		assert_true(p["hazard_tier"] > previous_tier, "hazard tier rises with %s" % ElementData.get_element_name(element))
		assert_true(p["mechanic_ids"].size() > previous_count, "mechanic count rises with %s" % ElementData.get_element_name(element))
		previous_tier = p["hazard_tier"]
		previous_count = p["mechanic_ids"].size()

	# 4 unlocks: the full hazard suite.
	var p4 = dungeons.get_hazard_profile("whispering_catacombs")
	assert_equals(p4["hazard_tier"], 4, "tier 4 with all hidden elements unlocked")
	assert_true(is_equal_approx(p4["intensity"], 1.6), "intensity 1.6 at tier 4")
	assert_equals(p4["hazard_slots"], 5, "5 hazard slots at tier 4")
	for hazard_id in ["collapsing_floor", "creeping_darkness", "flash_freeze", "resonant_quake", "gravity_well"]:
		assert_true(p4["mechanic_ids"].has(hazard_id), "tier 4 includes %s" % hazard_id)
	assert_equals(p4["mechanic_ids"].size(), p4["hazard_slots"], "mechanics exactly fill the available slots")

	_reset_world_state()
	_unmute_notifications()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 7: Ordinary dungeons never scale
# -----------------------------------------------------------------------------

static func test_ordinary_dungeon_does_not_scale() -> void:
	print("--- Test 7: Ordinary Dungeons Do Not Scale ---")
	_mute_notifications()
	_reset_world_state()
	var dungeons = _get_gm().dungeon_manager

	_unlock(ElementData.get_all_hidden())
	assert_equals(dungeons.get_unlocked_hidden_count(), 4, "all four hidden elements unlocked")

	var ordinary = dungeons.get_hazard_profile("gate_verge_warrens")
	assert_false(ordinary["is_hidden_dungeon"], "gate_verge_warrens is an ordinary dungeon")
	assert_equals(ordinary["hazard_tier"], 0, "ordinary dungeon stays at tier 0")
	assert_equals(ordinary["intensity"], 1.0, "ordinary dungeon intensity stays 1.0")
	assert_equals(ordinary["mechanic_ids"], ["feral_burrows"], "ordinary dungeon runs base hazards only")

	var hidden = dungeons.get_hazard_profile("aether_rift")
	assert_equals(hidden["hazard_tier"], 4, "the hidden dungeon next door is at tier 4")

	_reset_world_state()
	_unmute_notifications()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 8: Philippines calamity selects 1-2 discovered hidden elements
# -----------------------------------------------------------------------------

static func test_philippines_calamity_selection() -> void:
	print("--- Test 8: Philippines Calamity Element Selection ---")
	_mute_notifications()
	_reset_world_state()
	var dungeons = _get_gm().dungeon_manager

	# Nothing discovered: the calamity runs mundane. Secrecy rule holds.
	var none_yet = dungeons.get_calamity_profile("typhoon", 1234)
	assert_equals(none_yet["elements"], [], "no hidden elements used before any discovery")
	assert_false(none_yet["uses_hidden_elements"], "uses_hidden_elements false at zero unlocks")
	assert_equals(none_yet["mechanic_ids"], ["storm_surge", "gale_walls"], "only mundane typhoon hazards run")

	# One discovered: exactly one element is woven in.
	_unlock([ElementData.Element.UMBRA])
	var one = dungeons.roll_calamity_elements("typhoon", 1234)
	assert_equals(one.size(), 1, "exactly 1 element when only one is known")
	assert_equals(one[0], int(ElementData.Element.UMBRA), "that element is Umbra")

	# Two discovered, affinity partially matched: affinity first, then fill.
	_unlock([ElementData.Element.GLACIES])
	var two = dungeons.roll_calamity_elements("typhoon", 1234)
	assert_equals(two.size(), 2, "exactly 2 elements once two are known")
	assert_true(two.has(int(ElementData.Element.UMBRA)), "typhoon prefers its Umbra affinity")
	assert_true(two.has(int(ElementData.Element.GLACIES)), "the second slot is filled from the unlocked pool")
	assert_false(two.has(int(ElementData.Element.AETHER)), "an undiscovered affinity element is never used")

	# All four discovered: affinity pairs win outright, and never more than 2.
	_unlock([ElementData.Element.SONA, ElementData.Element.AETHER])
	var typhoon = dungeons.roll_calamity_elements("typhoon", 7)
	assert_equals(typhoon.size(), 2, "never more than 2 hidden elements per calamity")
	assert_equals(typhoon, [int(ElementData.Element.UMBRA), int(ElementData.Element.AETHER)], "typhoon = Umbra darkness + Aether vortex")
	var quake = dungeons.roll_calamity_elements("earthquake", 7)
	assert_equals(quake, [int(ElementData.Element.AETHER), int(ElementData.Element.SONA)], "earthquake = Aether gravity wells + Sona aftershocks")

	# Determinism: identical seed and unlock set produce identical results.
	assert_equals(dungeons.roll_calamity_elements("typhoon", 99), dungeons.roll_calamity_elements("typhoon", 99), "same seed, same selection")
	assert_equals(dungeons.pick_calamity(42), dungeons.pick_calamity(42), "calamity type pick is deterministic per seed")
	assert_true(dungeons.get_calamity_ids().has(dungeons.pick_calamity(42)), "picked calamity is a registered calamity")

	# Profile wiring: mechanics carry the selected elements, plus 4B intensity.
	var profile = dungeons.get_calamity_profile("typhoon", 7)
	assert_true(profile["uses_hidden_elements"], "profile flags hidden-element usage")
	assert_true(profile["mechanic_ids"].has("creeping_darkness"), "profile includes the Umbra mechanic")
	assert_true(profile["mechanic_ids"].has("gravity_well"), "profile includes the Aether mechanic")
	assert_true(is_equal_approx(profile["intensity"], 1.6), "calamity intensity uses the 4B hazard tier")
	assert_equals(profile["element_names"], ["Umbra", "Aether"], "profile reports readable element names")

	# Unknown calamity id degrades gracefully.
	assert_equals(dungeons.roll_calamity_elements("meteor_shower", 1), [], "unknown calamity selects nothing")
	assert_false(dungeons.get_calamity_profile("meteor_shower", 1)["exists"], "unknown calamity profile reports exists=false")

	_reset_world_state()
	_unmute_notifications()
	print("PASS")


# -----------------------------------------------------------------------------
# Test 9: GameManager wiring — world/dungeon events reach QuestProgression
# -----------------------------------------------------------------------------

static func test_game_manager_wiring() -> void:
	print("--- Test 9: GameManager Wiring (World -> Progression) ---")
	_mute_notifications()
	_reset_world_state()

	var gm = _get_gm()
	assert_true(gm.world_manager is WorldManager, "GameManager owns a WorldManager")
	assert_true(gm.dungeon_manager is DungeonManager, "GameManager owns a DungeonManager")
	assert_true(gm.dungeon_manager.discovery == gm.element_discovery, "DungeonManager reads the single discovery store")

	# Travelling to a location feeds QuestProgression (Phase 3A condition).
	assert_false(gm.quest_progression.frozen_summit_visited, "summit not visited yet")
	assert_true(gm.travel_to("frozen_summit"), "travel_to('frozen_summit') succeeds")
	assert_true(gm.quest_progression.frozen_summit_visited, "arriving at the summit marks the quest flag")
	assert_false(gm.element_discovery.is_discovered(ElementData.Element.GLACIES), "summit alone still does not unlock Glacies")

	# Clearing a dungeon feeds QuestProgression too — full world -> unlock loop.
	assert_false(gm.element_discovery.is_discovered(ElementData.Element.UMBRA), "Umbra locked before the catacombs")
	assert_true(gm.dungeon_manager.clear_dungeon("whispering_catacombs"), "clearing the catacombs succeeds")
	assert_true(gm.element_discovery.is_discovered(ElementData.Element.UMBRA), "clearing the catacombs unlocks Umbra end to end")

	# And that unlock immediately raises hidden-dungeon hazard difficulty.
	assert_equals(gm.dungeon_manager.get_hazard_tier("frozen_summit"), 1, "hazard tier reacts to the new unlock")

	# enter_dungeon reports the live profile and remembers where we are.
	var entered = gm.dungeon_manager.enter_dungeon("frozen_summit")
	assert_equals(gm.dungeon_manager.current_dungeon_id, "frozen_summit", "current dungeon tracked")
	assert_true(entered["mechanic_ids"].has("creeping_darkness"), "entered profile carries the unlocked hazard")
	assert_false(gm.dungeon_manager.clear_dungeon("atlantis"), "clearing an unknown dungeon fails safely")

	# The region buff is reachable from the GameManager façade as well.
	gm.travel_to("voltspire")
	assert_equals(gm.get_region_stat_multiplier(ElementData.Element.FULMEN), 1.1, "Voltspire buffs Fulmen via GameManager")
	assert_equals(gm.get_current_region_id(), "voltspire", "GameManager reports the current region")

	_reset_world_state()
	_unmute_notifications()
	print("PASS")


# -----------------------------------------------------------------------------
# Assertion helpers (same pattern as the Phase 3 suites)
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
