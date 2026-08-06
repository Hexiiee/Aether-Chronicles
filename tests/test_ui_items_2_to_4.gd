extends SceneTree

## Integration test suite verifying Items 2, 3, and 4:
## 2. Missing Back Buttons (top-left, non-focusable, Esc shortcut)
## 3. Main Menu Element Grid (renders full 10-element grid with custom_minimum_size)
## 4. Wardrobe Visual Pass (card grid for skins/shop, live Moplet preview, login tiles)

static var _passed: int = 0
static var _failed: int = 0

func _init() -> void:
	print("=== TESTING ITEMS 2, 3 & 4: BACK BUTTONS, ELEMENT GRID, AND WARDROBE VISUAL PASS ===")
	test_item_2_back_buttons()
	test_item_3_element_grid()
	test_item_4_wardrobe_visual_pass()
	print("\nTEST RESULTS: %d Passed, %d Failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func test_item_2_back_buttons() -> void:
	print("\n--- Test Item 2: Audit & Verify Back Buttons ---")
	
	# TeamBuilder
	var tb_scene := load("res://scenes/ui/team_builder.tscn") as PackedScene
	assert_true(tb_scene != null, "team_builder.tscn loads")
	if tb_scene:
		var tb = tb_scene.instantiate() as Control
		tb._ready()
		var btn: Button = tb.find_child("BackButton", true, false) as Button
		assert_true(btn != null, "TeamBuilder contains BackButton")
		if btn:
			assert_true(btn.focus_mode == Control.FOCUS_NONE, "TeamBuilder BackButton is FOCUS_NONE")
		assert_true(tb.has_method("_unhandled_input"), "TeamBuilder has _unhandled_input handler")
		tb.free()

	# WardrobeJournalUI
	var w_scene := load("res://scenes/ui/wardrobe_journal_ui.tscn") as PackedScene
	assert_true(w_scene != null, "wardrobe_journal_ui.tscn loads")
	if w_scene:
		var w = w_scene.instantiate() as Control
		w._ready()
		var btn: Button = w.find_child("BackButton", true, false) as Button
		assert_true(btn != null, "WardrobeJournalUI top-level container contains BackButton")
		if btn:
			assert_true(btn.focus_mode == Control.FOCUS_NONE, "Wardrobe BackButton is FOCUS_NONE")
		assert_true(w.has_method("_unhandled_input"), "WardrobeJournalUI has _unhandled_input handler")
		w.free()

	# SettingsMenuUI
	var s_scene := load("res://scenes/ui/settings_menu_ui.tscn") as PackedScene
	assert_true(s_scene != null, "settings_menu_ui.tscn loads")
	if s_scene:
		var s = s_scene.instantiate() as Control
		s._ready()
		assert_true(s.has_method("_unhandled_input"), "SettingsMenuUI has _unhandled_input handler")
		s.free()

static func test_item_3_element_grid() -> void:
	print("\n--- Test Item 3: Main Menu Element Grid ---")
	var card_scene := load("res://scenes/ui/element_card.tscn") as PackedScene
	assert_true(card_scene != null, "element_card.tscn loads")
	if card_scene:
		var card = card_scene.instantiate() as Control
		assert_true(card.custom_minimum_size == Vector2(160, 180), "ElementCard custom_minimum_size is set to Vector2(160, 180)")
		card.free()

	var grid_script := load("res://scripts/ui/element_grid.gd")
	assert_true(grid_script != null, "element_grid.gd script loads")
	var grid = GridContainer.new()
	grid.set_script(grid_script)
	grid._ready()
	assert_true(grid.get_child_count() == 10, "ElementGrid populates all 10 element cards (6 core + 4 hidden)")
	grid.free()

static func test_item_4_wardrobe_visual_pass() -> void:
	print("\n--- Test Item 4: Wardrobe Visual Pass & Live Character Preview ---")
	var w_scene := load("res://scenes/ui/wardrobe_journal_ui.tscn") as PackedScene
	if w_scene:
		var w = w_scene.instantiate() as Control
		w._ready()
		
		# Test Moplet live preview
		var moplet_sprite = w.find_child("MopletSprite", true, false) as TextureRect
		assert_true(moplet_sprite != null, "MopletCustomizer tab contains live MopletSprite preview node")
		if moplet_sprite:
			assert_true(moplet_sprite.texture != null, "MopletSprite has preview texture assigned")
		
		# Test color change callback updates live sprite modulate
		w._on_moplet_color_changed(Color(1.0, 0.2, 0.2))
		if moplet_sprite:
			assert_true(moplet_sprite.modulate != Color(1, 1, 1, 1), "Live Moplet character preview updates modulate color in real time")
		
		w.free()
