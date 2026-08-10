extends SceneTree

## =============================================================================
## LIVE INTEGRATION TEST: PROTAGONIST EQUIPPED-GEAR VISUAL (grey-box, slice 1)
## Mirrors test_moplet_feet_slot.gd. Confirms:
##   * GearPassiveData.TIER_COLOR / TIER_EMISSION reuse the lantern's ladder,
##   * the ProtagonistGear3D primitive hides when bare and shows the correct
##     tier colour + emission when a tier is set,
##   * the Aetherling protagonist creates the gear node and READS its equipped
##     player-level gear from ProgressionManager on _ready (bare by default).
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

static var _tree: SceneTree = null

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")
const LanternSkinClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")
const GearVisualClass := preload("res://scripts/entities/protagonist_gear_3d.gd")
const ProtagonistClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")

var _ran := false


func _init() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	_tree = self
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


static func assert_color_eq(a: Color, b: Color, msg: String) -> void:
	var ok := absf(a.r - b.r) < 0.001 and absf(a.g - b.g) < 0.001 and absf(a.b - b.b) < 0.001
	if not ok:
		msg += " (expected %s, got %s)" % [b, a]
	assert_true(ok, msg)


static func _pm() -> Object:
	if _tree == null:
		return null
	var gm = _tree.root.get_node_or_null("GameManager")
	return gm.progression if gm != null else null


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE INTEGRATION TEST: PROTAGONIST GEAR VISUAL ===")
	test_tier_ladder_reuses_lantern()
	test_gear_node_bare_hidden()
	test_gear_node_tiers()
	test_protagonist_gear_node_created()
	test_protagonist_reads_equipped_gear()
	print("\nPassed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		push_error("Protagonist gear visual tests failed!")


## GearPassiveData.TIER_COLOR must reuse the lantern's F->SSS+ colour ladder.
static func test_tier_ladder_reuses_lantern() -> void:
	print("\n--- Test 1: TIER_COLOR reuses the lantern ladder ---")
	var keys := ["F", "E", "D", "C", "B", "A", "S", "SS", "SSS+"]
	for k in keys:
		assert_true(GearPassiveDataClass.TIER_COLOR.has(k),
			"TIER_COLOR has entry for %s" % k)
		assert_true(GearPassiveDataClass.TIER_EMISSION.has(k),
			"TIER_EMISSION has entry for %s" % k)
	assert_true(GearPassiveDataClass.TIER_COLOR.size() == 9,
		"Exactly 9 gear tiers map to the ladder (found %d)" % GearPassiveDataClass.TIER_COLOR.size())

	var map := {
		"F": LanternSkinClass.Tier.F, "E": LanternSkinClass.Tier.E,
		"D": LanternSkinClass.Tier.D, "C": LanternSkinClass.Tier.C,
		"B": LanternSkinClass.Tier.B, "A": LanternSkinClass.Tier.A,
		"S": LanternSkinClass.Tier.S, "SS": LanternSkinClass.Tier.SS,
		"SSS+": LanternSkinClass.Tier.SSS_PLUS,
	}
	for k in map.keys():
		var lantern_color: String = LanternSkinClass.TIER_INFO[map[k]]["color"]
		assert_true(GearPassiveDataClass.TIER_COLOR[k] == lantern_color,
			"Gear %s colour == lantern %s colour (%s)" % [k, map[k], lantern_color])


## The primitive hides when no gear is equipped (bare start, like cosmetics).
static func test_gear_node_bare_hidden() -> void:
	print("\n--- Test 2: Gear primitive hides when bare ---")
	var g = GearVisualClass.new() as GearVisualClass
	_tree.root.add_child(g)
	await _tree.process_frame
	assert_true(g.visible == false, "Bare gear primitive is hidden (visible == false)")
	assert_true(g.get_gear_tier() == "", "Bare gear reports empty tier")
	g.queue_free()


## Direct node check: each tier drives the correct colour + emission ramp.
static func test_gear_node_tiers() -> void:
	print("\n--- Test 3: Gear primitive shows correct colour/emission per tier ---")
	var cases := ["F", "A", "SSS+"]
	for t in cases:
		var g = GearVisualClass.new() as GearVisualClass
		_tree.root.add_child(g)
		await _tree.process_frame
		g.set_gear_tier(t)
		assert_true(g.visible == true, "[%s] gear visible when equipped" % t)
		assert_color_eq(g.get_gear_color(), GearPassiveDataClass.tier_color(t),
			"[%s] gear albedo_color == tier_color" % t)
		var em: float = GearPassiveDataClass.tier_emission(t)
		if em > 0.0:
			assert_true(g._mat.emission_enabled, "[%s] high tier glows (emission enabled)" % t)
			assert_true(absf(g._mat.emission_energy_multiplier - em) < 0.001,
				"[%s] emission energy == tier_emission" % t)
		else:
			assert_true(not g._mat.emission_enabled, "[%s] low tier does not glow" % t)
		g.queue_free()


## The protagonist instantiates its gear node (mirrors lantern / paperdoll slots).
static func test_protagonist_gear_node_created() -> void:
	print("\n--- Test 4: Protagonist creates the gear node ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene
	assert_true(p_scene != null, "Protagonist scene loads")
	if p_scene == null:
		return
	_pm().equip_player_gear("")
	var hero = p_scene.instantiate() as ProtagonistClass
	_tree.root.add_child(hero)
	await _tree.process_frame
	await _tree.process_frame
	assert_true(hero.gear_visual != null, "Protagonist gear node attached")
	assert_true(hero.gear_visual.visible == false, "Gear hidden when player has no gear (bare)")
	hero.queue_free()


## The protagonist READS equipped player gear on _ready (Section 27.3 path).
static func test_protagonist_reads_equipped_gear() -> void:
	print("\n--- Test 5: Protagonist reads equipped player gear on _ready ---")
	var p_scene := load("res://scenes/entities/aetherling_protagonist_25d.tscn") as PackedScene

	# No gear -> bare.
	_pm().equip_player_gear("")
	var bare = p_scene.instantiate() as ProtagonistClass
	_tree.root.add_child(bare)
	await _tree.process_frame
	await _tree.process_frame
	assert_true(bare.gear_visual != null, "Bare: gear node present")
	assert_true(bare.gear_visual.visible == false, "Bare: gear hidden")
	bare.queue_free()

	# Equip a tier, then a fresh protagonist must pick it up on _ready.
	_pm().equip_player_gear("SS")
	var geared = p_scene.instantiate() as ProtagonistClass
	_tree.root.add_child(geared)
	await _tree.process_frame
	await _tree.process_frame
	assert_true(geared.gear_visual != null, "Geared: gear node present")
	assert_true(geared.gear_visual.visible == true, "Geared: gear visible")
	assert_color_eq(geared.gear_visual.get_gear_color(), GearPassiveDataClass.tier_color("SS"),
		"Geared: gear colour == tier_color(SS)")
	geared.queue_free()

	# Cleanup so the test leaves no persisted player-gear side effect.
	_pm().equip_player_gear("")
