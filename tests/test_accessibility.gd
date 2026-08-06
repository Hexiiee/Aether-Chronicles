extends Node

## Style-A test — runs via _live_count_runner.tscn
## Verifies AccessibilityManager singleton, all modes, text scale clamping,
## colorblind colour tables, and settings persist/load round-trip.

static var _passed: int = 0
static var _failed: int = 0

static func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func assert_approx(a: float, b: float, msg: String = "", tol: float = 0.001) -> void:
	assert_true(abs(a - b) < tol, msg + " (expected %.4f, got %.4f)" % [b, a])

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE ACCESSIBILITY MANAGER TEST ===")
	test_singleton_present()
	test_colorblind_modes()
	test_element_color_tables()
	test_text_scale_clamp()
	test_simplified_controls()
	test_high_contrast()
	test_settings_persist_round_trip()

static func test_singleton_present() -> void:
	print("\n--- Test 1: Singleton Present ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	assert_true(am != null, "AccessibilityManager autoload present at /root/AccessibilityManager")

static func test_colorblind_modes() -> void:
	print("\n--- Test 2: Colorblind Mode Set/Get ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	am.set_colorblind_mode(0)  # NORMAL
	assert_true(am.get_colorblind_mode() == 0, "Mode NORMAL (0) set and read back")
	am.set_colorblind_mode(1)  # PROTANOPIA
	assert_true(am.get_colorblind_mode() == 1, "Mode PROTANOPIA (1) set and read back")
	am.set_colorblind_mode(2)  # DEUTERANOPIA
	assert_true(am.get_colorblind_mode() == 2, "Mode DEUTERANOPIA (2) set and read back")
	am.set_colorblind_mode(3)  # TRITANOPIA
	assert_true(am.get_colorblind_mode() == 3, "Mode TRITANOPIA (3) set and read back")
	am.set_colorblind_mode(4)  # MONOCHROME
	assert_true(am.get_colorblind_mode() == 4, "Mode MONOCHROME (4) set and read back")

	# Out-of-bounds clamp
	am.set_colorblind_mode(99)
	assert_true(am.get_colorblind_mode() == 4, "Mode clamped at max (4) when 99 supplied")
	am.set_colorblind_mode(-5)
	assert_true(am.get_colorblind_mode() == 0, "Mode clamped at min (0) when -5 supplied")

	# Reset to normal for subsequent tests
	am.set_colorblind_mode(0)

static func test_element_color_tables() -> void:
	print("\n--- Test 3: Element Color Tables — All Modes ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	var mode_names := ["NORMAL", "PROTANOPIA", "DEUTERANOPIA", "TRITANOPIA", "MONOCHROME"]
	for mode in range(5):
		am.set_colorblind_mode(mode)
		var colors_seen: Array = []
		var all_unique := true
		for elem in range(10):
			var c: Color = am.get_element_color(elem)
			assert_true(c is Color, "Mode %s Elem %d returns a valid Color" % [mode_names[mode], elem])
			if colors_seen.has(c):
				all_unique = false
			colors_seen.append(c)
		assert_true(all_unique, "Mode %s: all 10 element colours are unique (no collision)" % mode_names[mode])
	am.set_colorblind_mode(0)

static func test_text_scale_clamp() -> void:
	print("\n--- Test 4: Text Scale Clamp & ThemeDB Application ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	am.set_text_scale(1.0)
	assert_approx(am.get_text_scale(), 1.0, "Text scale 1.0 stored correctly")
	assert_true(ThemeDB.fallback_font_size == 16, "ThemeDB fallback_font_size = 16 at scale 1.0")

	am.set_text_scale(1.5)
	assert_approx(am.get_text_scale(), 1.5, "Text scale 1.5 stored correctly")
	assert_true(ThemeDB.fallback_font_size == 24, "ThemeDB fallback_font_size = 24 at scale 1.5")

	am.set_text_scale(2.0)
	assert_approx(am.get_text_scale(), 2.0, "Text scale 2.0 (max) stored correctly")

	# Clamp beyond max
	am.set_text_scale(5.0)
	assert_approx(am.get_text_scale(), 2.0, "Text scale clamped to 2.0 when 5.0 supplied")

	# Clamp below min
	am.set_text_scale(0.1)
	assert_approx(am.get_text_scale(), 0.75, "Text scale clamped to 0.75 when 0.1 supplied")

	# Restore default
	am.set_text_scale(1.0)

static func test_simplified_controls() -> void:
	print("\n--- Test 5: Simplified Controls Flag ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	am.set_simplified_controls(false)
	assert_true(am.get_simplified_controls() == false, "Simplified controls OFF by default")
	am.set_simplified_controls(true)
	assert_true(am.get_simplified_controls() == true, "Simplified controls ON after set")
	am.set_simplified_controls(false)
	assert_true(am.get_simplified_controls() == false, "Simplified controls OFF after reset")

static func test_high_contrast() -> void:
	print("\n--- Test 6: High Contrast Mode ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	am.set_high_contrast(false)
	assert_true(am.get_high_contrast() == false, "High contrast OFF by default")
	am.set_high_contrast(true)
	assert_true(am.get_high_contrast() == true, "High contrast ON after set")
	am.set_high_contrast(false)

static func test_settings_persist_round_trip() -> void:
	print("\n--- Test 7: Settings Persist & Load Round-Trip ---")
	var tree := (Engine.get_main_loop() as SceneTree)
	var am = tree.root.get_node_or_null("AccessibilityManager") if tree else null
	if am == null:
		assert_true(false, "Cannot test: AccessibilityManager not found")
		return

	# Write a known state
	am.set_colorblind_mode(2)       # DEUTERANOPIA
	am.set_text_scale(1.5)
	am.set_simplified_controls(true)
	am.set_high_contrast(true)

	# Reload from disk (simulates game restart)
	am._load_settings()
	assert_true(am.get_colorblind_mode() == 2,  "Round-trip: colorblind_mode = DEUTERANOPIA (2)")
	assert_approx(am.get_text_scale(), 1.5,     "Round-trip: text_scale = 1.5")
	assert_true(am.get_simplified_controls(),   "Round-trip: simplified_controls = true")
	assert_true(am.get_high_contrast(),         "Round-trip: high_contrast = true")

	# Clean up — restore defaults
	am.set_colorblind_mode(0)
	am.set_text_scale(1.0)
	am.set_simplified_controls(false)
	am.set_high_contrast(false)
