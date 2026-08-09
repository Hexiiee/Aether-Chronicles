extends SceneTree

## =============================================================================
## LIVE INTEGRATION TEST: MOPLET FEET COSMETIC SLOT (boots)
## Mirrors the rigor of test_reliquary_lantern_3d.gd. Confirms equipping /
## unequipping boots actually changes what PaperdollSlot3D renders on the
## Aetherling protagonist, that the Feet slot follows the Head-slot pattern,
## and that per Â§13.3 a fresh Moplet starts BARE (no auto-equip) while the
## starter boots are owned-but-unequipped in the Wardrobe inventory.
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

## Live SceneTree published from _initialize() (which runs as `self`, the
## SceneTree main loop). Mirrors test_reliquary_lantern_3d.gd: under --script,
## Engine.get_main_loop() is null during _init, so static test functions must
## resolve the tree through here (or risk silently skipping with a null guard).
static var _tree: SceneTree = null

static func _get_tree() -> SceneTree:
	if _tree != null:
		return _tree
	return Engine.get_main_loop() as SceneTree

const Protagonist25DClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")
const PaperdollSlotClass := preload("res://scripts/entities/paperdoll_slot_3d.gd")
const WardrobeManagerClass := preload("res://scripts/systems/wardrobe_manager.gd")


var _ran := false


func _init() -> void:
	# Entry point for --script execution. The SceneTree main loop drives the
	# deferred frame + the async run_all_tests() coroutine; without this the suite
	# has no _init and (when mis-dispatched through the scene harness) the async
	# run_all_tests() is never awaited, firing the 45s watchdog.
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	# Publish this SceneTree (which `self` is) so static test functions can
	# parent real nodes even when Engine.get_main_loop() is still null.
	_tree = self
	# Let one frame process so node _ready() callbacks (which create the
	# protagonist's Head/Feet slots) actually fire in headless --script mode.
	await process_frame
	await run_all_tests()
	quit(0 if _failed == 0 else 1)


static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)


## Count rendered child meshes under a node's MeshRoot (proxy for "what is drawn").
## Recurses, since boots are nested under BootL/BootR Node3Ds.
static func _mesh_count(slot: PaperdollSlot3D) -> int:
	if slot == null or slot.mesh_root == null:
		return 0
	var n := 0
	var stack := [slot.mesh_root]
	while not stack.is_empty():
		var node := stack.pop_back() as Node
		if node == null:
			continue
		if node is MeshInstance3D:
			n += 1
		for ch in node.get_children():
			stack.push_back(ch)
	return n


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	# Fail loud (never silently skip) if the live tree is missing.
	assert_true(_get_tree() != null and _get_tree().root != null,
		"Live SceneTree present for Feet-slot node tests")

	# Clear any persisted wardrobe save so bare-by-default assertions don't
	# inherit a prior run's equipped Head/Feet state.
	if FileAccess.file_exists(WardrobeManagerClass.SAVE_PATH):
		DirAccess.remove_absolute(WardrobeManagerClass.SAVE_PATH)
	print("=== LIVE INTEGRATION TEST: MOPLET FEET COSMETIC SLOT ===")
	test_catalog_entry()
	test_boots_build_geometry()
	test_slot_equip_changes_render()
	test_protagonist_feet_attachment()
	await test_bare_by_default_option_b()
	await test_equip_unequip_toggle()
	test_gender_independent()
	await test_starter_inventory_owned_unequipped()

	print("\nPassed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		push_error("Feet slot tests failed!")


static func test_catalog_entry() -> void:
	print("\n--- Test 1: Feet catalog entry exists ---")
	var cat: Dictionary = PaperdollSlotClass.get_catalog()
	assert_true(cat.has("Feet"), "Catalog has a 'Feet' slot key")
	if cat.has("Feet"):
		assert_true(cat["Feet"].has("mud_treader_boots"), "Feet slot has mud_treader_boots cosmetic")
		var d = cat["Feet"]["mud_treader_boots"]
		assert_true(d.slot == "Feet", "boot CosmeticData.slot == 'Feet'")
		assert_true(int(d.mesh_type) == PaperdollSlotClass.CosmeticDataClass.MeshType.BOOTS, "boot mesh_type == BOOTS")


static func test_boots_build_geometry() -> void:
	print("\n--- Test 2: Boots build rendered geometry ---")
	var slot: PaperdollSlot3D = PaperdollSlotClass.new() as PaperdollSlot3D
	slot.name = "PaperdollFeet"
	slot.slot_name = "Feet"
	var tree := _get_tree()
	if tree and tree.root:
		tree.root.add_child(slot)
		slot.equip("mud_treader_boots")
		var n := _mesh_count(slot)
		# 2 boots (L/R) x [foot + toe + sole] = 6 MeshInstance3D.
		assert_true(n == 6, "Boots render geometry (6 MeshInstance3D: 2 boots x foot+toe+sole) (found %d)" % n)
		slot.queue_free()


static func test_slot_equip_changes_render() -> void:
	print("\n--- Test 3: Equip changes rendered child count ---")
	var slot: PaperdollSlot3D = PaperdollSlotClass.new() as PaperdollSlot3D
	slot.name = "PaperdollFeet"
	slot.slot_name = "Feet"
	var tree := _get_tree()
	if tree and tree.root:
		tree.root.add_child(slot)
		slot.equip("")
		var empty := _mesh_count(slot)
		slot.equip("mud_treader_boots")
		var booted := _mesh_count(slot)
		assert_true(empty == 0, "Unequipped Feet slot renders nothing")
		assert_true(booted > empty, "Equipping boots increases rendered geometry (%d -> %d)" % [empty, booted])
		slot.queue_free()


static func test_protagonist_feet_attachment() -> void:
	print("\n--- Test 4: Feet slot attached to protagonist (mirrors Head) ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	assert_true(p_scene != null, "Aetherling protagonist scene loads")
	if p_scene:
		var hero = p_scene.instantiate() as AetherlingProtagonist25D
		var tree := _get_tree()
		if tree and tree.root:
			tree.root.add_child(hero)
			assert_true(hero.head_slot != null, "Head slot attached (pattern baseline)")
			assert_true(hero.feet_slot != null, "Feet slot attached to Aetherling protagonist")
			assert_true(hero.feet_slot.slot_name == "Feet", "Feet slot wired to 'Feet' slot_name")
			hero.queue_free()


## Force WardrobeManager's in-memory Head/Feet slots to bare so the
## "fresh Moplet starts BARE" assertions don't inherit a cosmetic equipped by an
## earlier suite (the autoload loads its state at boot, so deleting the save
## file alone is not enough — the in-memory state must be cleared too).
static func _reset_cosmetics(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	var wm = tree.root.get_node_or_null("WardrobeManager")
	if wm != null:
		wm.equip_cosmetic("Head", "")
		wm.equip_cosmetic("Feet", "")


static func test_bare_by_default_option_b() -> void:
	print("\n--- Test 5: Fresh Moplet starts BARE (§13.3, Option B) ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	var hero = p_scene.instantiate() as AetherlingProtagonist25D
	var tree := _get_tree()
	if tree and tree.root:
		_reset_cosmetics(tree)
		tree.root.add_child(hero)
		# Two frames: the protagonist's nested _ready chain (protagonist -> Head/Feet
		# slot -> MeshRoot -> WardrobeManager equip connection) needs more than one
		# frame to fully settle before the bare-state measurement is meaningful.
		await tree.process_frame
		await tree.process_frame
		assert_true(_mesh_count(hero.head_slot) == 0, "Head slot renders nothing on a fresh Moplet")
		assert_true(_mesh_count(hero.feet_slot) == 0, "Feet slot renders nothing on a fresh Moplet (Option B)")
		hero.queue_free()


static func test_equip_unequip_toggle() -> void:
	print("\n--- Test 6: Wardrobe equip/unequip reflects on protagonist Feet render ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	var hero = p_scene.instantiate() as AetherlingProtagonist25D
	var tree := _get_tree()
	if tree and tree.root:
		_reset_cosmetics(tree)
		tree.root.add_child(hero)
		await tree.process_frame
		var before := _mesh_count(hero.feet_slot)
		hero.feet_slot.equip("mud_treader_boots")
		await tree.process_frame
		var after_equip := _mesh_count(hero.feet_slot)
		hero.feet_slot.equip("")
		await tree.process_frame
		var after_unequip := _mesh_count(hero.feet_slot)
		assert_true(before == 0, "Feet slot starts with no rendered geometry")
		assert_true(after_equip > 0, "Equipping boots renders geometry on the protagonist")
		assert_true(after_unequip == 0, "Unequipping boots clears rendered geometry on the protagonist")
		hero.queue_free()


static func test_gender_independent() -> void:
	print("\n--- Test 7: Feet cosmetic renders identically for both genders ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	var hero = p_scene.instantiate() as AetherlingProtagonist25D
	var tree := _get_tree()
	if tree and tree.root:
		tree.root.add_child(hero)
		hero.set_gender(AetherlingProtagonist25D.Gender.MALE)
		hero.feet_slot.equip("mud_treader_boots")
		var male_n := _mesh_count(hero.feet_slot)
		hero.set_gender(AetherlingProtagonist25D.Gender.FEMALE)
		var female_n := _mesh_count(hero.feet_slot)
		assert_true(male_n > 0 and female_n == male_n, "Boots render same geometry on male and female bases (%d == %d)" % [male_n, female_n])
		hero.queue_free()


static func test_starter_inventory_owned_unequipped() -> void:
	print("\n--- Test 8: Starter boots owned but unequipped in Wardrobe ---")
	# Start from a clean save so results don't depend on prior runs' persisted
	# equip state (user://wardrobe.save survives across --script invocations).
	var save_path: String = WardrobeManagerClass.SAVE_PATH
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	var wardrobe = WardrobeManagerClass.new() as Node
	var tree := _get_tree()
	if tree and tree.root:
		tree.root.add_child(wardrobe)
		# load_wardrobe() grants starter cosmetics.
		wardrobe.load_wardrobe()
		assert_true(wardrobe.has_cosmetic("mud_treader_boots"), "Starter boots present in inventory")
		assert_true(wardrobe.has_cosmetic("ember_circlet"), "Starter circlet present in inventory")
		assert_true(wardrobe.get_equipped_cosmetic("Feet") == "", "Feet slot NOT auto-equipped (bare by default)")
		assert_true(wardrobe.get_equipped_cosmetic("Head") == "", "Head slot NOT auto-equipped (bare by default)")
		wardrobe.queue_free()
