extends SceneTree

## §20.2 PAPERDOLL — HEAD SLOT END-TO-END TEMPLATE TEST
##
## Verifies the first implemented paperdoll slot ("Head") across all three
## required layers:
##   1. DATA FIELD  — a Head cosmetic is a real CosmeticData with a slot + mesh.
##   2. EQUIP LOGIC — equipping it through WardrobeManager updates the slot.
##   3. VISIBLE RENDER — the PaperdollSlot3D builds a visible mesh, and adopts a
##      different (buried, §20.3) pose in Delve vs Upright stance.
##
## This is the template pattern; later slots (Face, Neck, ...) reuse the same
## resource + PaperdollSlot3D class and mirror these assertions.

static var _passed: int = 0
static var _failed: int = 0

const CosmeticDataClass = preload("res://scripts/systems/cosmetic_slot_data.gd")
const PaperdollSlot3DClass = preload("res://scripts/entities/paperdoll_slot_3d.gd")

func _init():
	run_all_tests()
	print()
	print("=== PAPERDOLL HEAD SLOT TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT 20.2: PAPERDOLL HEAD SLOT ===")
	_test_data_field()
	_test_catalog_has_head_cosmetics()
	_test_equip_logic_updates_slot()
	_test_visible_mesh_built()
	_test_renders_both_stances()

# 1. DATA FIELD: a Head cosmetic carries the slot + a buildable mesh type.
static func _test_data_field() -> void:
	print("--- T1 Head cosmetic is a real CosmeticData ---")
	var d := CosmeticDataClass.new()
	d.cosmetic_id = "ember_circlet"
	d.slot = "Head"
	d.display_name = "Emberforge Circlet"
	d.mesh_type = CosmeticDataClass.MeshType.CIRCLET
	d.color = Color(0.9, 0.45, 0.15)
	_assert(d is Resource, "CosmeticData is a Resource (serializable slot data field)")
	_assert(d.slot == "Head", "Head cosmetic declares its slot = 'Head'")
	_assert(d.mesh_type != CosmeticDataClass.MeshType.NONE, "Head cosmetic has a visible mesh type")

# 2. CATALOG: the earnable Head cosmetics from RewardManager's theme table exist.
static func _test_catalog_has_head_cosmetics() -> void:
	print("--- T2 Head catalog seeded from earnable cosmetics ---")
	var head: Dictionary = PaperdollSlot3DClass.get_catalog().get("Head", {})
	_assert(head.has("ember_circlet"), "ember_circlet (Pyre) present in Head catalog")
	_assert(head.has("gilded_halo"), "gilded_halo (Lux) present in Head catalog")
	_assert(head.has("voidlight_diadem"), "voidlight_diadem (Aether) present in Head catalog")
	_assert(head["ember_circlet"].slot == "Head", "catalog entry is correctly keyed to Head slot")

# 3. EQUIP LOGIC: equipping through WardrobeManager flows into the slot node.
static func _test_equip_logic_updates_slot() -> void:
	print("--- T3 equipping Head updates the slot via WardrobeManager ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Head"
	slot._ready()  # build catalog mesh + apply default
	var wm = load("res://scripts/systems/wardrobe_manager.gd").new()
	wm._ready()  # initialize inventory (equip_cosmetic depends on it)
	wm.equip_cosmetic("Head", "gilded_halo")
	# Simulate the protagonist's equipment_changed handler.
	slot.equip(wm.get_equipped_cosmetic("Head"))
	_assert(slot.current_cosmetic_id == "gilded_halo", "equipped Head cosmetic_id propagated to slot")
	slot.free()

# 4. VISIBLE RENDER: equipping builds an actual mesh child under MeshRoot.
static func _test_visible_mesh_built() -> void:
	print("--- T4 equipped Head renders a visible mesh ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Head"
	slot._ready()
	slot.equip("voidlight_diadem")
	_assert(slot.mesh_root != null, "MeshRoot exists")
	_assert(slot.mesh_root.get_child_count() > 0, "Diadem built at least one visible mesh")
	_assert(slot.current_data != null, "slot holds the equipped CosmeticData")
	slot.free()

# 5. BOTH STANCES: Upright vs Delve pose differ (§20.3 no ground clipping).
static func _test_renders_both_stances() -> void:
	print("--- T5 Head cosmetic poses correctly in Upright AND Delve ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Head"
	slot._ready()
	slot.equip("ember_circlet")

	slot.is_delving = false
	slot._apply_pose()
	var upright_y: float = slot.mesh_root.position.y
	var upright_rot: float = slot.mesh_root.rotation.x

	slot.is_delving = true
	slot._apply_pose()
	var delve_y: float = slot.mesh_root.position.y
	var delve_rot: float = slot.mesh_root.rotation.x

	_assert(abs(upright_y - 1.02) < 0.001, "Upright head sits at full height (~1.02), got %.3f" % upright_y)
	_assert(abs(delve_y - 0.78) < 0.001, "Delve head rides lower (~0.78), got %.3f" % delve_y)
	_assert(delve_y < upright_y, "Delve pose is lower than Upright (avoids ground clip)")
	_assert(delve_rot > upright_rot, "Delve tilts the headgear back (lily-pad ride), got %.3f vs %.3f" % [delve_rot, upright_rot])
	slot.free()
