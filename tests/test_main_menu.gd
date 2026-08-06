extends Node

## Style-A test (static funcs + static counters) — runs via _live_count_runner.tscn
## Tests that the Main Menu scene loads, all buttons exist, all autoloads are reachable.

static var _passed: int = 0
static var _failed: int = 0

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE MAIN MENU TEST ===")
	test_scene_loads()
	test_required_buttons_exist()
	test_autoloads_reachable_from_menu()
	test_stats_panel_nodes_exist()
	test_element_grid_node_exists()

static func test_scene_loads() -> void:
	print("\n--- Test 1: Main Scene Loads ---")
	var scene = load("res://scenes/main.tscn")
	assert_true(scene != null, "main.tscn loads from disk")
	if scene:
		var node = scene.instantiate()
		assert_true(node != null, "main.tscn instantiates cleanly")
		if node:
			var tree := (Engine.get_main_loop() as SceneTree)
			if tree:
				tree.root.add_child(node)
				assert_true(node.is_inside_tree(), "Main scene node added to scene tree without errors")
				node.queue_free()

static func test_required_buttons_exist() -> void:
	print("\n--- Test 2: All Menu Buttons Present ---")
	var scene = load("res://scenes/main.tscn")
	if scene == null:
		assert_true(false, "Cannot test buttons: scene missing")
		return
	var root = scene.instantiate()
	var tree := (Engine.get_main_loop() as SceneTree)
	if tree:
		tree.root.add_child(root)
	var btn_paths := [
		"MarginContainer/HBox/Left/VButtons/PlayButton",
		"MarginContainer/HBox/Left/VButtons/TeamButton",
		"MarginContainer/HBox/Left/VButtons/WardrobeButton",
		"MarginContainer/HBox/Left/VButtons/DelveButton",
		"MarginContainer/HBox/Left/VButtons/SettingsButton",
		"MarginContainer/HBox/Left/VButtons/QuitButton",
	]
	for path in btn_paths:
		var btn = root.get_node_or_null(path)
		assert_true(btn != null and btn is Button, "Button exists: %s" % path.split("/")[-1])
	root.queue_free()

static func test_autoloads_reachable_from_menu() -> void:
	print("\n--- Test 3: All Autoloads Reachable ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	if tree == null:
		assert_true(false, "No SceneTree — cannot test autoloads")
		return
	var autoloads := ["GameManager", "WardrobeManager", "CosmeticShopManager", "LoginRewardManager"]
	for name in autoloads:
		var node = tree.root.get_node_or_null(name)
		assert_true(node != null, "Autoload present at /root/%s" % name)

static func test_stats_panel_nodes_exist() -> void:
	print("\n--- Test 4: Stats Panel Labels Present ---")
	var scene = load("res://scenes/main.tscn")
	if scene == null:
		assert_true(false, "Cannot test stats panel: scene missing")
		return
	var root = scene.instantiate()
	var tree := (Engine.get_main_loop() as SceneTree)
	if tree:
		tree.root.add_child(root)
	var label_paths := [
		"MarginContainer/HBox/Right/StatsPanel/VBox/DiscoveryLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/HeroCountLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/TokenLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/LoginLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/LoginClaimButton",
	]
	for path in label_paths:
		var node = root.get_node_or_null(path)
		assert_true(node != null, "Stats panel node exists: %s" % path.split("/")[-1])
	root.queue_free()

static func test_element_grid_node_exists() -> void:
	print("\n--- Test 5: Element Grid Exists and Has Children ---")
	var scene = load("res://scenes/main.tscn")
	if scene == null:
		assert_true(false, "Cannot test element grid: scene missing")
		return
	var root = scene.instantiate()
	var tree := (Engine.get_main_loop() as SceneTree)
	if tree:
		tree.root.add_child(root)
	var grid = root.get_node_or_null("MarginContainer/HBox/Center/ScrollContainer/GridContainer")
	assert_true(grid != null, "GridContainer node exists in scene")
	if grid:
		# After _ready the element grid populates itself
		assert_true(grid.get_child_count() >= 6, "Element grid populated %d element cards (expect >= 6 core)" % grid.get_child_count())
	root.queue_free()
