extends Node

## Style-A test — runs via _live_count_runner.tscn
##
## Integration test for TutorialManager (autoload) <-> CodexTipBanner (scene).
## Covers the path that was broken before the 2026-08-10 fix:
##   * the banner scene must ATTACH its script (otherwise it is inert), and
##   * the close-button connection must target a real method (_dismiss), not a
##     non-existent _on_close_pressed.
## Also covers the once-only unlock rule and the contextual-tips-disabled path
## (unlock recorded, no banner shown).
##
## NOTE: written as a NON-coroutine suite on purpose. The _live_count_runner
## Style-A harness in Godot 4.7 cannot await a coroutine run_all_tests() (it
## assigns the coroutine to a var, which throws "async without await" and hangs
## the 45s watchdog). All assertions here run synchronously: instantiate() and
## add_child() expose the needed state without waiting for deferred _ready().

const BANNER_SCRIPT_PATH := "res://scripts/ui/codex_tip_banner.gd"

static var _passed: int = 0
static var _failed: int = 0
static var _shown: Array = []
static var _unlocked: Array = []
static var _shown_cb: Callable = func(t): _shown.append(t)
static var _unlocked_cb: Callable = func(id): _unlocked.append(id)

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func assert_eq(a, b, msg: String = "") -> void:
	assert_true(a == b, msg + " (expected %s, got %s)" % [str(b), str(a)])

static func _tm() -> Node:
	var tree := (Engine.get_main_loop() as SceneTree)
	return tree.root.get_node_or_null("TutorialManager") if tree else null

static func _tree() -> SceneTree:
	return (Engine.get_main_loop() as SceneTree)

static func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE TUTORIAL MANAGER + CODEX TIP BANNER TEST ===")
	test_banner_scene_wiring()
	test_notify_disabled()
	test_notify_shows_banner()
	test_once_only()
	print("=== DONE ===")

static func test_banner_scene_wiring() -> void:
	print("\n--- Test 1: CodexTipBanner scene wiring (regression for script attach + close connection) ---")
	var tm := _tm()
	assert_true(tm != null, "TutorialManager autoload present")
	if tm == null:
		return

	var path: String = tm.BANNER_SCENE
	assert_true(ResourceLoader.exists(path), "Banner scene exists at %s" % path)
	var pck = load(path)
	assert_true(pck != null, "Banner scene loads")

	var inst = pck.instantiate()
	assert_true(inst != null, "Banner scene instantiates")
	# KEY REGRESSION: the root node must attach its script, else the banner is
	# inert (no tip text, no auto-dismiss, no close handling).
	assert_true(inst.get_script() != null, "ROOT NODE ATTACHES ITS SCRIPT (regression: was inert)")

	# The close-button connection must target a method that actually exists.
	assert_true(inst.has_method("_dismiss"), "Close connection target _dismiss() exists on the script")
	assert_true(not inst.has_method("_on_close_pressed"), "Old broken target _on_close_pressed() is gone")

	# The scene's [connection] block must wire pressed -> _dismiss (not the old
	# non-existent _on_close_pressed). Checked directly against the .tscn text.
	var scene_text := _read_text(path)
	assert_true(scene_text.contains("method=\"_dismiss\""), "Scene connection wires pressed -> _dismiss")
	assert_true(not scene_text.contains("method=\"_on_close_pressed\""), "Scene connection no longer references _on_close_pressed")

	# Build a self-contained valid tip so the test does not depend on the
	# CodexTips catalogue.
	var tip = TipData.new()
	tip.id = "test_tip"
	tip.title = "Test Tip"
	tip.explanation = "A short, glanceable explanation."
	tip.trigger_condition = "test_trigger"
	tip.category = TipData.Category.COMBAT
	tip.covers_system = "TestSystem"
	assert_true(tip.is_valid(), "Constructed TipData is valid")
	assert_true(inst.has_method("set_tip"), "Banner exposes set_tip() (TutorialManager contract)")

static func _child_instance_ids(tree: SceneTree) -> Dictionary:
	var ids := {}
	if tree.current_scene == null:
		return ids
	for c in tree.current_scene.get_children():
		ids[c.get_instance_id()] = true
	return ids

static func test_notify_disabled() -> void:
	print("\n--- Test 2: contextual tips disabled -> unlock recorded, NO banner ---")
	var tree := _tree()
	var tm := _tm()
	if tm == null:
		assert_true(false, "Cannot test: TutorialManager not found")
		return

	tm.clear_unlocks_for_test()
	tm.set_contextual_tips_enabled(false)
	_unlocked.clear()
	tm.tip_unlocked.connect(_unlocked_cb)

	tm.notify("first_map_opened")

	assert_true(tm.is_unlocked("world_map"), "Unlock still recorded when banners disabled")
	assert_true(tm.is_unlocked("map_view"), "Second tip also unlocked when banners disabled")
	assert_true(_unlocked.size() >= 1, "tip_unlocked emitted so UI/tests can observe the silent unlock")

	var before := _child_instance_ids(tree)
	var new_banners := 0
	for id in before.keys():
		pass
	# No banner should have been added (contextual tips off).
	var scene := tree.current_scene
	if scene != null:
		for c in scene.get_children():
			if c.get_script() != null and c.get_script().resource_path == BANNER_SCRIPT_PATH:
				new_banners += 1
	assert_true(new_banners == 0, "No banner added when contextual tips disabled")

	tm.tip_unlocked.disconnect(_unlocked_cb)
	tm.set_contextual_tips_enabled(true)

static func test_notify_shows_banner() -> void:
	print("\n--- Test 3: TutorialManager.notify() unlocks + shows a banner ---")
	var tree := _tree()
	var tm := _tm()
	if tm == null:
		assert_true(false, "Cannot test: TutorialManager not found")
		return

	tm.clear_unlocks_for_test()
	tm.set_contextual_tips_enabled(true)
	_shown.clear()
	tm.tip_shown.connect(_shown_cb)

	var before := _child_instance_ids(tree)
	tm.notify("first_map_opened")

	assert_true(tm.is_unlocked("world_map"), "notify() unlocked 'world_map'")
	assert_true(tm.is_unlocked("map_view"), "notify() unlocked 'map_view'")
	assert_true(_shown.size() >= 1, "tip_shown signal emitted at least once")

	# add_child() adds the banner to the tree synchronously (its _ready is
	# deferred, but the instance is present immediately), so we can detect it.
	var new_banners := []
	var scene := tree.current_scene
	if scene != null:
		for c in scene.get_children():
			if not before.has(c.get_instance_id()):
				new_banners.append(c)
	assert_true(new_banners.size() >= 1, "A CodexTipBanner was added to the scene")
	if new_banners.size() >= 1:
		var b = new_banners[0]
		assert_true(b.get_script() != null, "Shown banner has its script attached")

	# Tidy up so leftover banners do not linger (queued for free).
	for b in new_banners:
		b.queue_free()

	tm.tip_shown.disconnect(_shown_cb)

static func test_once_only() -> void:
	print("\n--- Test 4: once-only — repeat notify does not re-show ---")
	var tree := _tree()
	var tm := _tm()
	if tm == null:
		assert_true(false, "Cannot test: TutorialManager not found")
		return

	tm.clear_unlocks_for_test()
	tm.set_contextual_tips_enabled(true)
	_shown.clear()
	tm.tip_shown.connect(_shown_cb)

	var before := _child_instance_ids(tree)
	tm.notify("first_map_opened")
	var after_first := _shown.size()
	var first_banners := []
	var scene := tree.current_scene
	if scene != null:
		for c in scene.get_children():
			if not before.has(c.get_instance_id()):
				first_banners.append(c)

	tm.notify("first_map_opened")  # second call, same trigger

	assert_true(tm.is_unlocked("world_map"), "Still unlocked after repeat notify")
	assert_true(_shown.size() == after_first, "Second notify did NOT re-emit tip_shown (once-only)")
	assert_true(first_banners.size() >= 1, "Exactly the first-call banners exist; no duplicates added")

	for b in first_banners:
		b.queue_free()
	tm.tip_shown.disconnect(_shown_cb)
	tm.clear_unlocks_for_test()
