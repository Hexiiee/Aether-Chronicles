extends SceneTree

## Verifies gear visuals extend to hero cards (HeroCard + HeroCardView) and
## combat billboards (Unit25D), reusing the same GearPassiveData tier ladder
## the protagonist / lantern use (Section 27.3). Mirrors test_protagonist_gear.

static var _tree: SceneTree = null

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")
const HeroDataClass := preload("res://scripts/systems/hero_data.gd")
const ElementDataClass := preload("res://scripts/systems/element_data.gd")
const HeroCardClass := preload("res://scenes/ui/hero_card.tscn")
const HeroCardViewClass := preload("res://scenes/ui/hero_card_view.tscn")
const Unit25DClass := preload("res://scenes/entities/unit_25d.tscn")

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _init() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	if _ran:
		return
	_ran = true
	_tree = self
	await process_frame
	await test_hero_card_badge()
	await test_hero_card_view_badge()
	await test_unit_gear_visual()
	await test_live_hero_gear_path()
	_print_summary()


# Resolve ProgressionManager through the tree root (the --script harness
# registers autoloads there, as test_protagonist_gear does).
static func _pm() -> Object:
	if _tree == null:
		return null
	var gm = _tree.root.get_node_or_null("GameManager")
	return gm.progression if gm != null and gm.get("progression") != null else null


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		print("  [FAIL] %s" % msg)


func _make_hero(id: String) -> HeroDataClass:
	var hd = HeroDataClass.new()
	hd.id = id
	hd.display_name = "GearTest %s" % id
	hd.primary_element = ElementDataClass.Element.PYRE
	return hd


func test_hero_card_badge() -> void:
	print("=== HeroCard gear badge ===")
	var card = HeroCardClass.instantiate()
	root.add_child(card)
	await process_frame

	# Direct set (no GameManager needed).
	card.set_gear_tier("SSS+")
	await process_frame
	_assert(card.gear_swatch.visible, "HeroCard gear swatch visible at SSS+")
	_assert(card.gear_tier_label.visible, "HeroCard gear label visible at SSS+")
	_assert(card.gear_tier_label.text == "Gear SSS+", "HeroCard label reads 'Gear SSS+'")
	_assert(card.gear_swatch.color.is_equal_approx(GearPassiveDataClass.tier_color("SSS+")),
		"HeroCard swatch colour matches tier ladder")

	card.set_gear_tier("")
	await process_frame
	_assert(not card.gear_swatch.visible, "HeroCard gear swatch hidden when bare")
	_assert(not card.gear_tier_label.visible, "HeroCard gear label hidden when bare")

	card.queue_free()
	await process_frame


func test_hero_card_view_badge() -> void:
	print("=== HeroCardView gear badge ===")
	var view = HeroCardViewClass.instantiate()
	root.add_child(view)
	await process_frame
	await process_frame  # let _ready + shaders settle

	view.set_gear_tier("A")
	await process_frame
	_assert(view.gear_swatch.visible, "HeroCardView gear swatch visible at A")
	_assert(view.gear_tier_label.visible, "HeroCardView gear label visible at A")
	_assert(view.gear_tier_label.text == "Gear A", "HeroCardView label reads 'Gear A'")
	_assert(view.gear_swatch.color.is_equal_approx(GearPassiveDataClass.tier_color("A")),
		"HeroCardView swatch colour matches tier ladder")

	view.set_gear_tier("")
	await process_frame
	_assert(not view.gear_swatch.visible, "HeroCardView gear swatch hidden when bare")

	view.queue_free()
	await process_frame


func test_unit_gear_visual() -> void:
	print("=== Unit25D combat billboard gear visual ===")
	var u = Unit25DClass.instantiate()
	u.gear_tier = "F"
	root.add_child(u)
	await process_frame
	await process_frame
	_assert(u.gear_visual != null, "Unit25D spawns a gear visual node")
	_assert(u.gear_visual.visible, "Unit25D gear visual visible at tier F")
	_assert(u.gear_visual.get_gear_color().is_equal_approx(GearPassiveDataClass.tier_color("F")),
		"Unit25D gear colour matches tier ladder")

	# Bare unit: gear hidden.
	var u2 = Unit25DClass.instantiate()
	u2.gear_tier = ""
	root.add_child(u2)
	await process_frame
	await process_frame
	_assert(u2.gear_visual != null and not u2.gear_visual.visible, "Bare Unit25D hides gear visual")

	u.queue_free()
	u2.queue_free()
	await process_frame


func test_live_hero_gear_path() -> void:
	print("=== Live path: hero equipped gear shows on card ===")
	var pm = _pm()
	if pm == null:
		print("  [SKIP] GameManager/ProgressionManager not available in this harness")
		return
	pm.equip_gear("gear_visual_test_hero", "SS")
	var hd = _make_hero("gear_visual_test_hero")
	var card = HeroCardClass.instantiate()
	root.add_child(card)
	await process_frame
	card.set_hero(hd)
	await process_frame
	await process_frame
	_assert(card.gear_swatch.visible, "Card shows gear badge for hero with equipped SS gear")
	_assert(card.gear_tier_label.text == "Gear SS", "Card badge reads 'Gear SS' from ProgressionManager")
	card.queue_free()
	await process_frame


func _print_summary() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

