extends SceneTree

## Unit test for Item 1: TeamBuilder & HeroCard fix

static var _passed: int = 0
static var _failed: int = 0

const TeamBuilderClass := preload("res://scripts/ui/team_builder.gd")
const HeroCardClass := preload("res://scripts/ui/hero_card.gd")

func _init() -> void:
	print("=== TESTING ITEM 1: TEAM BUILDER & HERO CARD FIXES ===")
	test_hero_card_instantiation_and_set_selected()
	test_team_builder_roster_and_selection()
	print("\nTEST RESULTS: %d Passed, %d Failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func test_hero_card_instantiation_and_set_selected() -> void:
	print("\n--- Test HeroCard Instantiation & set_selected Method ---")
	var scene := load("res://scenes/ui/hero_card.tscn") as PackedScene
	assert_true(scene != null, "hero_card.tscn loads cleanly")
	if scene:
		var card = scene.instantiate() as Control
		assert_true(card != null, "hero_card.tscn instantiates cleanly")
		assert_true(card.custom_minimum_size == Vector2(180, 240), "HeroCard has custom_minimum_size = Vector2(180, 240)")
		assert_true(card.has_method("set_selected"), "HeroCard has set_selected method")
		
		card.set_selected(true)
		assert_true(card.get("is_selected") == true, "set_selected(true) sets is_selected = true")
		
		card.set_selected(false)
		assert_true(card.get("is_selected") == false, "set_selected(false) sets is_selected = false")
		card.free()

static func test_team_builder_roster_and_selection() -> void:
	print("\n--- Test TeamBuilder Roster Loading & 3-Hero Selection ---")
	var scene := load("res://scenes/ui/team_builder.tscn") as PackedScene
	assert_true(scene != null, "team_builder.tscn loads cleanly")
	if scene:
		var tb = scene.instantiate() as TeamBuilder
		assert_true(tb != null, "TeamBuilder instantiates cleanly")
		
		# Call _ready / load heroes
		tb._ready()
		assert_true(tb.all_heroes.size() == 150, "TeamBuilder loaded full 150-hero roster (found %d)" % tb.all_heroes.size())
		assert_true(tb.hero_list.get_child_count() == 150, "GridContainer populated with 150 HeroCard children")
		
		# Test selecting 3 heroes
		var h1: HeroData = tb.all_heroes[0]
		var h2: HeroData = tb.all_heroes[1]
		var h3: HeroData = tb.all_heroes[2]
		
		tb._on_hero_selected(h1)
		tb._on_hero_selected(h2)
		tb._on_hero_selected(h3)
		assert_true(tb.selected_heroes.size() == 3, "Selected 3 heroes successfully")
		
		# Test selecting 4th hero (should be ignored / capped at 3)
		var h4: HeroData = tb.all_heroes[3]
		tb._on_hero_selected(h4)
		assert_true(tb.selected_heroes.size() == 3, "Max team size capped at 3 heroes")
		
		# Test start combat signal
		var signal_fired: Array = []
		tb.team_confirmed.connect(func(team): signal_fired.append(team))
		tb._on_start_pressed()
		assert_true(signal_fired.size() == 1, "team_confirmed signal emitted on start pressed")
		assert_true(signal_fired[0].size() == 3, "Confirmed team contains 3 selected heroes")
		tb.free()
