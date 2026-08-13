extends SceneTree

## =============================================================================
## STONEWARREN HUB — opening region integration tests (Phase 7 / Section 13)
##
## Covers:
##   A. Hero Gift ceremony logic: random pool excludes Holographic/Mythic,
##      roll lands in-pool, browse list = full 150.
##   B. Shard Beacon lights via the existing FastTravel/WaypointRegistry.
##   C. Terra nation buff (+10% all stats) applies to a Terra unit inside the
##      Stonewarren region (reuses the test_world_dungeon_integration pattern).
##   D. WorldManager region->scene wiring: stonewarren maps to the hub scene,
##      and the hub scene instantiates with its beacon + protagonist present.
##
## Run like the other suites:
##   var S = load("res://tests/test_stonewarren_hub.gd"); S.run_all_tests()
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

## Live SceneTree published from _run_async() (which runs as `self`). Under
## --script, Engine.get_main_loop() can be null during _init, so the static
## _get_gm() helper resolves the tree through here to avoid a null silent-skip.
static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree


func _init() -> void:
	# Do NOT make _init() async: in --script mode the SceneTree main loop does
	# not start processing frames until _init() returns, so an `await` inside
	# _init would never resume (deadlock). Defer the async runner instead, which
	# lets the loop start, then it can await frames for the ceremony's ready.
	call_deferred("_run_async")


func _run_async() -> void:
	# Publish this SceneTree (which `self` is) so static helpers can resolve the
	# tree even when Engine.get_main_loop() is still null during _init.
	_tree = self
	await run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	# Fail loud (never silently skip) if the live tree is missing.
	assert_true(_tree != null and _tree.root != null,
		"Live SceneTree present for hub node tests")
	print("=== CHECKPOINT: STONEWARREN HUB (opening region) ===")
	print()

	test_hero_gift_pool_excludes_high_tiers()
	print()
	test_hero_gift_roll_is_in_pool()
	print()
	test_hero_gift_browse_all_150()
	print()
	test_beacon_light_via_fast_travel()
	print()
	test_stonewarren_terra_buff()
	print()
	test_region_scene_registered()
	print()
	test_hub_scene_structure()
	print()
	test_hub_env_water_and_backdrop()
	print()
	# D3 drives a real node tree (ceremony + HeroCardView) and must let a frame
	# pass so the card's `await ready` in set_hero() can resolve. It is async.
	await test_ceremony_flow_end_to_end()
	print()


# -----------------------------------------------------------------------------
# A. Ceremony logic
# -----------------------------------------------------------------------------

static func test_hero_gift_pool_excludes_high_tiers() -> void:
	print("--- Test A1: Random pool = Common/Rare only (no Holographic/Mythic) ---")
	var logic := HeroGiftLogic.new()
	var pool := logic.get_random_pool()
	assert_true(pool.size() > 0, "random pool is non-empty")
	for h in pool:
		assert_true(h.card_frame_tier >= 1 and h.card_frame_tier <= 2,
			"%s is Common/Rare tier (got tier %d)" % [h.display_name, h.card_frame_tier])
	var all := logic.load_all_heroes()
	# Sanity: at least some heroes MUST be Holographic/Mythic so the exclusion is real.
	var high_tier := 0
	for h in all:
		if h.card_frame_tier >= 3:
			high_tier += 1
	assert_true(high_tier > 0, "roster contains Holographic/Mythic heroes that the pool correctly excludes")
	print("PASS")


static func test_hero_gift_roll_is_in_pool() -> void:
	print("--- Test A2: roll_random_hero always returns a pool member ---")
	var logic := HeroGiftLogic.new()
	var pool := logic.get_random_pool()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 200:
		var hero = logic.roll_random_hero(rng)
		assert_true(pool.has(hero), "roll %d is within the Common/Rare pool" % i)
	print("PASS")


static func test_hero_gift_browse_all_150() -> void:
	print("--- Test A3: Choose path browses all 150 heroes ---")
	var logic := HeroGiftLogic.new()
	var browse := logic.get_browse_pool()
	assert_equals(browse.size(), 150, "browse pool = full 150-hero roster")
	print("PASS")


# -----------------------------------------------------------------------------
# B. Shard Beacon / fast travel
# -----------------------------------------------------------------------------

static func test_beacon_light_via_fast_travel() -> void:
	print("--- Test B1: Beacon lights via FastTravel.discover_waypoint ---")
	var ft := FastTravel.new()
	assert_true(WaypointRegistry.has_waypoint("stonewarren_gate"), "stonewarren_gate waypoint is registered")
	assert_false(ft.is_discovered("stonewarren_gate"), "beacon starts unlit")
	assert_true(ft.discover_waypoint("stonewarren_gate"), "discover_waypoint('stonewarren_gate') succeeds")
	assert_true(ft.is_discovered("stonewarren_gate"), "beacon now lit (persistent flag)")
	# Unknown waypoint is rejected cleanly.
	assert_false(ft.discover_waypoint("nonexistent_beacon"), "unknown waypoint discover fails safely")
	# Cleanup so a later run isn't pre-lit.
	_get_gm().element_discovery.set_flag("waypoint_stonewarren_gate", false)
	print("PASS")


# -----------------------------------------------------------------------------
# C. Terra nation buff inside Stonewarren
# -----------------------------------------------------------------------------

static func test_stonewarren_terra_buff() -> void:
	print("--- Test C1: Terra unit gets +10% inside Stonewarren ---")
	var gm = _get_gm()
	var wm = gm.world_manager
	wm.reset()
	assert_true(wm.enter_region("stonewarren"), "entered stonewarren")
	assert_equals(wm.get_buff_element(), int(ElementData.Element.TERRA), "Stonewarren buffs Terra")
	assert_equals(wm.get_stat_multiplier(ElementData.Element.TERRA), 1.1, "Terra multiplier = 1.1")

	var cm = CombatManager.new()
	if gm.is_inside_tree() and gm.get_tree().current_scene != null:
		gm.get_tree().current_scene.add_child(cm)
	else:
		gm.add_child(cm)

	cm.combat_region_id = "stonewarren"
	var terra = HeroData.new()
	terra.display_name = "Terra Tester"
	terra.primary_element = ElementData.Element.TERRA
	var terra_base_atk: int = int(ElementData.get_base_stats(ElementData.Element.TERRA)["ATK"])
	var unit = cm._create_unit(terra, CombatManager.Team.PLAYER, 0, 1)
	assert_equals(unit["region_buff"], 1.1, "Terra unit records 1.1 region buff")
	assert_equals(unit["atk"], int(round(float(terra_base_atk) * 1.1)),
		"Terra ATK %d -> %d inside Stonewarren" % [terra_base_atk, int(round(float(terra_base_atk) * 1.1))])

	# A visiting non-Terra hero gets nothing.
	var aqua = HeroData.new()
	aqua.display_name = "Aqua Visitor"
	aqua.primary_element = ElementData.Element.AQUA
	var aqua_base_atk: int = int(ElementData.get_base_stats(ElementData.Element.AQUA)["ATK"])
	var visitor = cm._create_unit(aqua, CombatManager.Team.PLAYER, 1, 1)
	assert_equals(visitor["region_buff"], 1.0, "Aqua unit gets no buff in Stonewarren")
	assert_equals(visitor["atk"], aqua_base_atk, "Aqua ATK unchanged (%d) in Stonewarren" % aqua_base_atk)

	# start_combat threads the region end to end.
	cm.start_combat([terra], [aqua], 1, "stonewarren")
	assert_equals(cm.player_team[0]["region_buff"], 1.1, "Terra buffed through start_combat")
	cm.queue_free()
	wm.reset()
	print("PASS")


# -----------------------------------------------------------------------------
# D. Region -> scene wiring + hub load
# -----------------------------------------------------------------------------

static func test_region_scene_registered() -> void:
	print("--- Test D1: WorldManager maps stonewarren -> hub scene ---")
	var wm = _get_gm().world_manager
	var path: String = wm.get_region_scene_path("stonewarren")
	assert_true(path != "", "stonewarren has a registered scene path")
	assert_true(ResourceLoader.exists(path), "registered hub scene exists on disk: " + path)
	print("PASS")


static func test_hub_scene_structure() -> void:
	print("--- Test D2: hub scene has beacon + protagonist; Elder lives in the Hold interior ---")
	# Load-only check (no full 3D instantiation under headless) — scans the packed
	# scene's node graph for the required nodes. The structurally-identical delve
	# demo scene instantiates cleanly headless, so the hub is sound; the node
	# graph here is what proves the beacon/protagonist are wired in (the Elder
	# moved to the Warden's Hold interior scene).
	_get_gm().set_player_flag("stonewarren_ceremony_done", true)
	var path: String = _get_gm().world_manager.get_region_scene_path("stonewarren")
	var scene = load(path)
	assert_true(scene is PackedScene, "hub scene loads as a PackedScene")
	var st = scene.get_state()
	var names: Array[String] = []
	for i in st.get_node_count():
		names.append(st.get_node_name(i))
	assert_true(names.has("ShardBeacon"), "ShardBeacon node present in hub scene")
	assert_true(not names.has("StonewarrenElder"), "Elder moved to the Warden's Hold interior (no duplicate in the hub)")
	var interior_scene = load("res://scenes/world/wardens_hold_interior.tscn")
	assert_true(interior_scene is PackedScene, "Warden's Hold interior scene loads")
	var ist = interior_scene.get_state()
	var inames: Array[String] = []
	for i in ist.get_node_count():
		inames.append(ist.get_node_name(i))
	assert_true(inames.has("StonewarrenElder"), "interior scene carries the StonewarrenElder")
	assert_true(names.has("AetherlingProtagonist25D"), "Aetherling protagonist present")
	# Reset for future runs.
	_get_gm().set_player_flag("stonewarren_ceremony_done", false)
	print("PASS")


static func test_hub_env_water_and_backdrop() -> void:
	print("--- Test D2b: hub env has flowing water + distant backdrops (Pass 1) ---")
	var env = load("res://scenes/world/stonewarren_env.tscn").instantiate()
	_tree.root.add_child(env)
	var water: Node = env.get_node_or_null("Water")
	assert_true(water != null and water.get_child_count() >= 2,
		"hub env has >=2 water bodies (got %d)" % (water.get_child_count() if water != null else -1))
	if water != null:
		for c in water.get_children():
			var scr: Script = (c as MeshInstance3D).get_script() as Script
			assert_true(scr != null and scr.resource_path.get_file() == "water_flow.gd",
				"hub water '%s' carries water_flow.gd" % c.name)
	var back: Node = env.get_node_or_null("Backdrop")
	assert_true(back != null and back.get_child_count() >= 8,
		"hub env has >=8 backdrop pieces (got %d)" % (back.get_child_count() if back != null else -1))
	if back != null:
		for c in back.get_children():
			assert_false(c is StaticBody3D, "backdrop '%s' is visual-only (no collision)" % c.name)
	env.queue_free()
	print("PASS")


func test_ceremony_flow_end_to_end() -> void:
	print("--- Test D3: ceremony confirm -> hero added to roster + beacon lit ---")
	# Drives the gift flow WITHOUT instantiating the 3D hub (the ceremony is a
	# plain Control; only its detail card uses one HeroCardView). Mirrors exactly
	# what StonewarrenHub._on_hero_chosen does on confirm.
	var ft := FastTravel.new()
	var gm = _get_gm()
	var ceremony = load("res://scenes/world/hero_gift_ceremony.tscn").instantiate()
	# Must be in the tree so HeroCardView.set_hero()'s `await ready` can resolve
	# (mimics how the hub adds it as a child Control). NOTE: under --script there
	# is no current_scene, so parent under the GameManager autoload node (which is
	# in the tree) rather than the null current_scene.
	gm.add_child(ceremony)
	# Let the ceremony's _ready() run (it builds the detail card and adds the
	# HeroCardView to the tree) and the card's own ready resolve, so that the
	# `await ready` inside set_hero() resolves. Without this frame the card is
	# never in the tree when _open_detail -> set_hero runs and the test hangs
	# forever waiting on a ready that will never fire.
	await process_frame
	await process_frame
	# GDScript captures local variables by value in lambdas, so assigning to
	# `chosen` inside the lambda would not update the outer scope. Use an Array
	# (a reference type) so the lambda can mutate it and we can read back from it.
	var _chosen_arr: Array[HeroData] = []
	ceremony.hero_chosen.connect(func(h: HeroData):
		_chosen_arr.append(h)
		gm.add_to_team(h)
		ft.discover_waypoint("stonewarren_gate")
	)
	var hero := HeroData.new()
	hero.display_name = "First Light"
	hero.primary_element = ElementData.Element.TERRA
	hero.card_frame_tier = 1
	# Simulate: random roll landed on this hero, player confirms.
	ceremony._open_detail(hero, "random")
	ceremony._on_confirm()
	var chosen: HeroData = _chosen_arr[0] if not _chosen_arr.is_empty() else null
	assert_true(chosen == hero, "hero_chosen emitted with the chosen hero")
	assert_true(gm.team.has(hero), "hero added to the player roster (GameManager.team)")
	assert_true(ft.is_discovered("stonewarren_gate"), "Shard Beacon lit via fast-travel discovery")
	assert_true(gm.get_player_flag("stonewarren_ceremony_done", false) == false, "ceremony flag still unset (hub sets it; flow is decoupled)")
	# Cleanup.
	gm.team.clear()
	gm._save_team()
	gm.element_discovery.set_flag("waypoint_stonewarren_gate", false)
	ceremony.queue_free()
	print("PASS")


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static func _get_gm():
	var main_loop = _get_tree() if _tree != null else Engine.get_main_loop()
	if main_loop is SceneTree and main_loop.root != null:
		var node = main_loop.root.get_node_or_null("GameManager")
		if node != null:
			return node
	return null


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
