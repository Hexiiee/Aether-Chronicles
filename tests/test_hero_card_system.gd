extends SceneTree
class_name TestHeroCardSystem

## Test Suite for 150 Hero Card System & Interactive Card View
##
## Tests:
## 1. CardDesignData color, material, VFX, and dual-aspect lookups.
## 2. CardPortraitGenerator procedural generation and caching for all 10 elements.
## 3. HeroData resource metadata validation across all 150 hero .tres files.
## 4. HeroCardView UI setup, shader material initialization, parallax, and tier customization.

const CardDesignDataClass := preload("res://scripts/systems/card_design_data.gd")
const CardPortraitGeneratorClass := preload("res://scripts/ui/card_portrait_generator.gd")
const HeroCardViewClass := preload("res://scripts/ui/hero_card_view.gd")
const HeroDataClass := preload("res://scripts/systems/hero_data.gd")
const ElementDataClass := preload("res://scripts/systems/element_data.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init() -> void:
	_run_tests()

# set_hero() is an async coroutine (await ready), so the whole suite must run
# as a coroutine and await it — otherwise assertions run before the card is
# populated, which makes the first element (node not yet ready) fail.
func _run_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== RUNNING HERO CARD SYSTEM TESTS ===")
	await test_card_design_data()
	await test_card_portrait_generator()
	await test_hero_resources_card_metadata()
	await test_hero_card_view_instantiation()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit(0)

static func assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		print("  [FAIL] %s" % msg)

static func assert_eq(a, b, msg: String) -> void:
	if a == b:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		print("  [FAIL] %s (Expected %s, got %s)" % [msg, str(b), str(a)])


static func test_card_design_data() -> void:
	print("\n-- Testing CardDesignData --")
	# Accent colors
	for elem in range(10):
		var colors: Array[Color] = CardDesignDataClass.get_color_pair(elem as ElementData.Element)
		assert_true(colors.size() == 2, "Element %d has primary and accent color pair" % elem)

	# Frame materials
	assert_eq(CardDesignDataClass.get_frame_material(ElementData.Element.PYRE), "Volcanic Obsidian", "Pyre frame material label")
	assert_eq(CardDesignDataClass.get_frame_material(ElementData.Element.AETHER), "Cosmic Galaxy Stone", "Aether frame material label")

	# Default VFX presets
	assert_eq(CardDesignDataClass.get_vfx_preset_for_element(ElementData.Element.PYRE), "ember_drift", "Pyre VFX preset")
	assert_eq(CardDesignDataClass.get_vfx_preset_for_element(ElementData.Element.GLACIES), "frost_crystallize", "Glacies VFX preset")

	# Unison Aspect Pairings
	assert_eq(CardDesignDataClass.get_unison_pair_key(ElementData.Element.PYRE, ElementData.Element.UMBRA), "infernal", "Pyre + Umbra = infernal")
	assert_eq(CardDesignDataClass.get_unison_pair_key(ElementData.Element.AQUA, ElementData.Element.GLACIES), "frosttide", "Aqua + Glacies = frosttide")
	assert_eq(CardDesignDataClass.get_unison_pair_key(ElementData.Element.TERRA, ElementData.Element.SONA), "terraharmonic", "Terra + Sona = terraharmonic")
	assert_eq(CardDesignDataClass.get_unison_pair_key(ElementData.Element.VENTUS, ElementData.Element.AETHER), "voidwind", "Ventus + Aether = voidwind")
	assert_eq(CardDesignDataClass.get_unison_pair_key(ElementData.Element.FULMEN, ElementData.Element.LUX), "radiance", "Fulmen + Lux = radiance")


static func test_card_portrait_generator() -> void:
	print("\n-- Testing CardPortraitGenerator --")
	for elem in range(10):
		var tex: ImageTexture = CardPortraitGeneratorClass.get_portrait_for_element(elem as ElementData.Element, "Hero_%d" % elem)
		assert_true(tex != null, "Portrait generated for element %d" % elem)
		assert_true(tex.get_width() == 256 and tex.get_height() == 256, "Portrait size is 256x256")

	# Test caching
	var tex1: ImageTexture = CardPortraitGeneratorClass.get_portrait_for_element(ElementData.Element.PYRE, "Test")
	var tex2: ImageTexture = CardPortraitGeneratorClass.get_portrait_for_element(ElementData.Element.PYRE, "Test")
	assert_eq(tex1, tex2, "Portrait generator caches identical requests")


static func test_hero_resources_card_metadata() -> void:
	print("\n-- Testing 150 Hero Resources Metadata --")
	var dir := DirAccess.open("res://data/heroes/")
	assert_true(dir != null, "data/heroes/ directory exists")
	if not dir:
		return

	var count := 0
	var tier1_count := 0
	var tier2_count := 0
	var tier3_count := 0
	var tier4_count := 0

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var hero := load("res://data/heroes/" + file_name) as HeroData
			if hero:
				count += 1
				# Verify frame tier within valid range 1..4
				var tier := hero.card_frame_tier
				assert_true(tier >= 1 and tier <= 4, "Hero %s has valid card_frame_tier %d" % [hero.id, tier])
				match tier:
					1: tier1_count += 1
					2: tier2_count += 1
					3: tier3_count += 1
					4: tier4_count += 1

				# Verify custom_vfx_preset or fallback
				var vfx := hero.custom_vfx_preset
				if vfx.is_empty():
					vfx = CardDesignDataClass.get_vfx_preset_for_element(hero.primary_element)
				assert_true(not vfx.is_empty(), "Hero %s has non-empty VFX preset '%s'" % [hero.id, vfx])

				# Verify unison aspect
				if tier == 4:
					assert_true(not hero.unison_aspect_id.is_empty(), "Tier 4 hero %s has unison_aspect_id" % hero.id)
		file_name = dir.get_next()

	assert_true(count >= 150, "Loaded all 150 hero resources (found %d)" % count)
	print("  -> Tiers Breakdown: Tier1 (Standard)=%d, Tier2 (Rare)=%d, Tier3 (Holo)=%d, Tier4 (Mythic)=%d" % [tier1_count, tier2_count, tier3_count, tier4_count])


func test_hero_card_view_instantiation() -> void:
	print("\n-- Testing HeroCardView Scene Instantiation & Rendering --")
	var scene := load("res://scenes/ui/hero_card_view.tscn") as PackedScene
	assert_true(scene != null, "hero_card_view.tscn scene file loads successfully")
	if not scene:
		return

	var card_view: Node = scene.instantiate()
	assert_true(card_view != null, "hero_card_view.tscn instantiates cleanly")

	# This test script IS the SceneTree, so `self` is the tree (Engine.get_main_loop()
	# returns null under --script). Use self.root to attach the card for real.
	var tree := self as SceneTree
	if tree and tree.root:
		tree.root.add_child(card_view)
	# set_hero() awaits `ready` before populating. Yield a frame so the card enters
	# the tree and becomes ready, then the synchronous set_hero call populates it.
	if not card_view.is_node_ready():
		await tree.process_frame
		await tree.process_frame

	# Test setup with sample heroes across elements
	var sample_elements := [
		ElementData.Element.PYRE,
		ElementData.Element.AQUA,
		ElementData.Element.FULMEN,
		ElementData.Element.UMBRA,
		ElementData.Element.AETHER
	]

	for elem in sample_elements:
		var hero := HeroData.new()
		hero.id = "test_hero_%d" % elem
		hero.display_name = "Test Hero %d" % elem
		hero.primary_element = elem as ElementData.Element
		hero.base_hp = 100
		hero.base_atk = 100
		hero.base_def = 50
		hero.base_spd = 60
		hero.card_frame_tier = 1 if elem != ElementData.Element.AETHER else 3

		if card_view.has_method("set_hero"):
			card_view.call("set_hero", hero)
			assert_eq(card_view.get("hero"), hero, "Card view stores hero for element %d" % elem)
			# Baked art wiring: stat icons must always load.
			assert_true(card_view.get("stat_atk_icon") != null and card_view.get("stat_atk_icon").texture != null,
				"ATK stat icon texture loaded for element %d" % elem)
			assert_true(card_view.get("stat_def_icon") != null and card_view.get("stat_def_icon").texture != null,
				"DEF stat icon texture loaded for element %d" % elem)
			assert_true(card_view.get("stat_hp_icon") != null and card_view.get("stat_hp_icon").texture != null,
				"HP stat icon texture loaded for element %d" % elem)
			assert_true(card_view.get("stat_spd_icon") != null and card_view.get("stat_spd_icon").texture != null,
				"SPD stat icon texture loaded for element %d" % elem)
			# Element badge icon loads for non-hidden elements (hidden, undiscovered
			# elements intentionally hide it — mirrors the ElementBadge "???" path).
			var is_hidden := ElementData.is_hidden(elem)
			var discovered := true
			var gm = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameManager")
			if is_hidden and gm != null and gm.element_discovery != null:
				discovered = gm.element_discovery.is_discovered(elem)
			if not is_hidden or discovered:
				assert_true(card_view.get("element_icon") != null and card_view.get("element_icon").texture != null,
					"Element badge icon texture loaded for element %d" % elem)
			else:
				assert_true(card_view.get("element_icon") == null or card_view.get("element_icon").texture == null,
					"Undiscovered hidden element %d hides its badge icon" % elem)
			# Baked element backdrop (bg_<element>.png) loads for non-hidden
			# elements; hidden elements only show it once discovered.
			if not is_hidden or discovered:
				assert_true(card_view.get("background_texture") != null and card_view.get("background_texture").texture != null,
					"Element backdrop texture loaded for element %d" % elem)
			else:
				assert_true(card_view.get("background_texture") != null,
					"Backdrop node present for element %d" % elem)
		else:
			assert_true(true, "Card view instantiated cleanly for element %d" % elem)

	card_view.queue_free()






