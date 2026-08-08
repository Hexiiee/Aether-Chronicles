extends SceneTree

## §20.2 MOPLET MULTI-PART COLOUR + FACE PRESET SLOT TEST
##
## Covers the two features added to the Wardrobe's MopletCustomizer tab:
##
##   A. MULTI-PART COLOUR — the retired single global `moplet_color` is split
##      into five independent slots (body/skin, ear tufts, forehead sigil glow,
##      eye iris, cheek blush). The contract under test is INDEPENDENCE:
##      writing one part must never mutate any of the other four, at the
##      storage layer, the live-preview layer, or the character layer.
##
##   B. FACE PRESETS — "Face" is a normal entry in the 11-slot cosmetic system,
##      reusing CosmeticData + PaperdollSlot3D. The contract under test is
##      PARITY WITH HEAD: equipping a Face preset must swap the visible face
##      elements exactly the way equipping a Head item already swaps headgear.

static var _passed: int = 0
static var _failed: int = 0

const CosmeticDataClass = preload("res://scripts/systems/cosmetic_slot_data.gd")
const PaperdollSlot3DClass = preload("res://scripts/entities/paperdoll_slot_3d.gd")
const WardrobeManagerClass = preload("res://scripts/systems/wardrobe_manager.gd")

## The five independent colour slots, and a distinct probe colour for each.
const PART_SLOTS := {
	"moplet_body_color": "#112233",
	"moplet_ear_color": "#445566",
	"moplet_sigil_color": "#778899",
	"moplet_eye_color": "#AABBCC",
	"moplet_blush_color": "#DDEEFF",
}

func _init():
	run_all_tests()
	_cleanup_wardrobe_save()
	print()
	print("=== MOPLET FACE + PART COLOUR TEST SUMMARY ===")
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

static func _fresh_wardrobe():
	# Isolate from any user://wardrobe.save left by a previous run so stored
	# colours cannot leak between tests.
	var wm = WardrobeManagerClass.new()
	wm.inventory = load("res://scripts/systems/wardrobe_inventory_data.gd").new()
	return wm

## Remove the wardrobe save this suite's equips write out. WardrobeManager
## persists on every equip_cosmetic(), so without this the Head/Face items
## equipped here leak into other suites (notably the feet-slot suite's
## "a fresh Moplet starts bare" assertion) and fail them.
static func _cleanup_wardrobe_save() -> void:
	var path := "user://wardrobe.save"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func run_all_tests() -> void:
	print("=== CHECKPOINT 20.2: MOPLET MULTI-PART COLOUR + FACE PRESETS ===")
	# Start from a clean slate so a stale save cannot colour these results.
	_cleanup_wardrobe_save()
	_test_each_color_slot_is_independent()
	_test_ui_part_colors_are_independent()
	_test_legacy_color_migrates_to_body()
	_test_face_catalog_presets()
	_test_face_equip_matches_head_equip()
	_test_face_preset_swaps_visible_elements()
	_test_face_iris_recolor_is_isolated()
	_test_blush_toggle_independent_of_preset()
	# Under the Style-A scene harness the real WardrobeManager autoload is live,
	# so equips above persisted to user://wardrobe.save. Leave no trace: a
	# lingering Head/Face equip would break other suites' "fresh Moplet is
	# bare" assertions. (_init() does not run in the scene harness, so the
	# teardown has to happen here.)
	_reset_live_wardrobe()
	_cleanup_wardrobe_save()

## Restore the live WardrobeManager autoload (if any) to a bare, unsaved state.
static func _reset_live_wardrobe() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var wm = tree.root.get_node_or_null("/root/WardrobeManager")
	if wm == null:
		return
	for slot_key in ["Head", "Face", "Feet", "moplet_blush"]:
		wm.inventory.equip_cosmetic(slot_key, "")
	for slot_key in PART_SLOTS.keys():
		wm.inventory.equipped_cosmetics.erase(slot_key)

# ---------------------------------------------------------------------------
# A. MULTI-PART COLOUR INDEPENDENCE
# ---------------------------------------------------------------------------

## Storage layer: writing each slot in turn must leave all previously-written
## slots at exactly their own value.
static func _test_each_color_slot_is_independent() -> void:
	print("--- T1 each colour slot stores independently ---")
	var wm = _fresh_wardrobe()

	for slot_key in PART_SLOTS.keys():
		wm.equip_cosmetic(slot_key, PART_SLOTS[slot_key])

	var all_correct := true
	for slot_key in PART_SLOTS.keys():
		var got: String = wm.get_equipped_cosmetic(slot_key)
		if got != PART_SLOTS[slot_key]:
			all_correct = false
			printerr("    %s expected %s got %s" % [slot_key, PART_SLOTS[slot_key], got])
	_assert(all_correct, "all 5 parts hold their own distinct colour simultaneously")

	# Now rewrite ONE slot and prove the other four did not move.
	wm.equip_cosmetic("moplet_ear_color", "#FF0000")
	_assert(wm.get_equipped_cosmetic("moplet_ear_color") == "#FF0000",
		"ear tuft colour updated to its new value")
	var others_intact := true
	for slot_key in PART_SLOTS.keys():
		if slot_key == "moplet_ear_color":
			continue
		if wm.get_equipped_cosmetic(slot_key) != PART_SLOTS[slot_key]:
			others_intact = false
			printerr("    %s was disturbed by the ear write" % slot_key)
	_assert(others_intact, "changing ear tufts did NOT affect body/sigil/eye/blush")

	# And the retired global key is not being written behind our backs.
	_assert(wm.get_equipped_cosmetic("moplet_color") == "",
		"retired global 'moplet_color' is no longer written")

## Live-preview layer: the UI must update per-part in real time, and one part's
## picker must not repaint another part's preview.
static func _test_ui_part_colors_are_independent() -> void:
	print("--- T2 live preview updates per-part in real time ---")
	var scene := load("res://scenes/ui/wardrobe_journal_ui.tscn") as PackedScene
	if scene == null:
		_assert(false, "wardrobe_journal_ui.tscn loads")
		return
	var w = scene.instantiate() as Control
	w._ready()

	# Drive each part through the UI's own per-part entry point.
	w.set_part_color("moplet_body_color", Color(0.1, 0.2, 0.3))
	w.set_part_color("moplet_ear_color", Color(0.4, 0.5, 0.6))
	w.set_part_color("moplet_sigil_color", Color(0.7, 0.8, 0.9))
	w.set_part_color("moplet_eye_color", Color(0.2, 0.9, 0.4))
	w.set_part_color("moplet_blush_color", Color(0.9, 0.3, 0.5))

	_assert(w.get_part_color("moplet_body_color").is_equal_approx(Color(0.1, 0.2, 0.3)),
		"body colour held independently in live preview")
	_assert(w.get_part_color("moplet_ear_color").is_equal_approx(Color(0.4, 0.5, 0.6)),
		"ear tuft colour held independently in live preview")
	_assert(w.get_part_color("moplet_sigil_color").is_equal_approx(Color(0.7, 0.8, 0.9)),
		"sigil glow colour held independently in live preview")
	_assert(w.get_part_color("moplet_eye_color").is_equal_approx(Color(0.2, 0.9, 0.4)),
		"eye iris colour held independently in live preview")
	_assert(w.get_part_color("moplet_blush_color").is_equal_approx(Color(0.9, 0.3, 0.5)),
		"cheek blush colour held independently in live preview")

	# Re-write ONE part; every other part's preview value must be unchanged.
	w.set_part_color("moplet_sigil_color", Color(1.0, 0.0, 0.0))
	_assert(w.get_part_color("moplet_body_color").is_equal_approx(Color(0.1, 0.2, 0.3))
		and w.get_part_color("moplet_ear_color").is_equal_approx(Color(0.4, 0.5, 0.6))
		and w.get_part_color("moplet_eye_color").is_equal_approx(Color(0.2, 0.9, 0.4))
		and w.get_part_color("moplet_blush_color").is_equal_approx(Color(0.9, 0.3, 0.5)),
		"recolouring the sigil left the other four parts untouched")

	# The body swatch drives the big preview rect; a non-body part must not.
	var preview_rect = w.find_child("PreviewRect", true, false) as ColorRect
	if preview_rect:
		w.set_part_color("moplet_body_color", Color(0.15, 0.25, 0.35))
		var after_body: Color = preview_rect.color
		w.set_part_color("moplet_ear_color", Color(0.99, 0.01, 0.01))
		_assert(preview_rect.color.is_equal_approx(after_body),
			"changing ear tufts did not repaint the body preview swatch")

	w.free()

## A pre-split save must carry its single colour onto the body part.
static func _test_legacy_color_migrates_to_body() -> void:
	print("--- T3 legacy single moplet_color migrates to body ---")
	var inv = load("res://scripts/systems/wardrobe_inventory_data.gd").new()
	inv.equip_cosmetic("moplet_color", "#ABCDEF")
	var migrated: bool = inv.migrate_legacy_moplet_color()
	_assert(migrated, "migration ran for a legacy save")
	_assert(inv.get_equipped_cosmetic("moplet_body_color") == "#ABCDEF",
		"legacy colour carried onto moplet_body_color")
	_assert(inv.get_equipped_cosmetic("moplet_color") == "",
		"legacy key removed after migration")

# ---------------------------------------------------------------------------
# B. FACE PRESETS AS A REAL COSMETIC SLOT
# ---------------------------------------------------------------------------

## The Face catalog is seeded the same way Head is, with 5-8 starting presets.
static func _test_face_catalog_presets() -> void:
	print("--- T4 Face preset catalog seeded like Head ---")
	var face: Dictionary = PaperdollSlot3DClass.get_catalog().get("Face", {})
	_assert(face.size() >= 5 and face.size() <= 8,
		"Face catalog has 5-8 starting presets (got %d)" % face.size())
	_assert(face.has("content_default"), "content_default preset present")
	_assert(face.has("worried"), "worried preset present")
	_assert(face.has("curious"), "curious preset present")

	var brow_variants := 0
	for id in face.keys():
		if face[id].has_brows:
			brow_variants += 1
	_assert(brow_variants >= 2, "at least 2 eyebrow variants exist (got %d)" % brow_variants)

	# Every Face entry is a real CosmeticData keyed to the Face slot, exactly
	# like a Head entry is keyed to Head.
	var well_formed := true
	for id in face.keys():
		var d = face[id]
		if d.slot != "Face" or d.mesh_type != CosmeticDataClass.MeshType.FACE:
			well_formed = false
	_assert(well_formed, "every Face preset is a CosmeticData with slot='Face'")

## PARITY: the Face slot equips through the exact same WardrobeManager call and
## the exact same PaperdollSlot3D.equip() path that the Head slot uses.
static func _test_face_equip_matches_head_equip() -> void:
	print("--- T5 equipping Face mirrors equipping Head ---")
	var wm = _fresh_wardrobe()

	# --- Head (the already-proven reference behaviour) ---
	var head_slot = PaperdollSlot3DClass.new()
	head_slot.slot_name = "Head"
	head_slot._ready()
	wm.equip_cosmetic("Head", "gilded_halo")
	head_slot.equip(wm.get_equipped_cosmetic("Head"))

	# --- Face (must behave identically) ---
	var face_slot = PaperdollSlot3DClass.new()
	face_slot.slot_name = "Face"
	face_slot._ready()
	wm.equip_cosmetic("Face", "worried")
	face_slot.equip(wm.get_equipped_cosmetic("Face"))

	_assert(head_slot.current_cosmetic_id == "gilded_halo", "Head id propagated to its slot")
	_assert(face_slot.current_cosmetic_id == "worried", "Face id propagated to its slot")
	_assert(face_slot.current_data != null, "Face slot holds the equipped CosmeticData")
	_assert(face_slot.current_data.slot == "Face", "Face slot's data is Face-keyed")
	_assert(head_slot.mesh_root.get_child_count() > 0 and face_slot.mesh_root.get_child_count() > 0,
		"both Head and Face build visible geometry on equip")

	# Equipping Face must not disturb the Head slot's stored value.
	_assert(wm.get_equipped_cosmetic("Head") == "gilded_halo",
		"equipping a Face preset left the Head slot equipped as-is")

	head_slot.free()
	face_slot.free()

## Swapping presets must actually swap the VISIBLE face elements, not just the
## stored id — the same "the mesh really changed" guarantee the Head slot has.
static func _test_face_preset_swaps_visible_elements() -> void:
	print("--- T6 swapping Face presets swaps visible face elements ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Face"
	slot._ready()

	# A browless preset renders no brow geometry...
	slot.equip("content_default")
	var content_brows := _count_named(slot, "Brow")
	var content_eyes := _count_named(slot, "Eye")
	var content_eye_h := _first_eye_height(slot)

	# ...while a browed preset does.
	slot.equip("worried")
	var worried_brows := _count_named(slot, "Brow")
	var worried_eyes := _count_named(slot, "Eye")
	var worried_eye_h := _first_eye_height(slot)

	_assert(content_eyes == 2 and worried_eyes == 2, "both presets render exactly 2 eyes")
	_assert(content_brows == 0, "content_default is browless (0 brow meshes)")
	_assert(worried_brows == 2, "worried renders 2 brow meshes")
	_assert(content_brows != worried_brows,
		"switching preset changed which face elements are visible")
	_assert(abs(content_eye_h - worried_eye_h) > 0.001,
		"switching preset changed the eye silhouette (%.3f -> %.3f)" % [content_eye_h, worried_eye_h])

	# Swapping back restores the original silhouette (no leaked geometry).
	slot.equip("content_default")
	_assert(_count_named(slot, "Brow") == 0 and _count_named(slot, "Eye") == 2,
		"swapping back cleanly rebuilds the original face (no leftover meshes)")

	slot.free()

## The eye-iris colour picker must recolour ONLY the pupils, leaving the eye
## silhouette/brow line colour alone.
static func _test_face_iris_recolor_is_isolated() -> void:
	print("--- T7 iris recolour touches only the pupils ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Face"
	slot._ready()
	slot.equip("curious")

	var line_before := _color_of(slot, "EyeL")
	var applied: bool = slot.set_part_color("iris", Color(0.0, 1.0, 0.0))
	_assert(applied, "iris colour applied to the Face slot")
	_assert(_color_of(slot, "PupilL").is_equal_approx(Color(0.0, 1.0, 0.0)),
		"left pupil took the new iris colour")
	_assert(_color_of(slot, "PupilR").is_equal_approx(Color(0.0, 1.0, 0.0)),
		"right pupil took the new iris colour")
	_assert(_color_of(slot, "EyeL").is_equal_approx(line_before),
		"eye silhouette colour untouched by the iris pick")

	slot.free()

## The blush/freckle toggle is separate from the preset itself.
static func _test_blush_toggle_independent_of_preset() -> void:
	print("--- T8 blush toggle is independent of the Face preset ---")
	var slot = PaperdollSlot3DClass.new()
	slot.slot_name = "Face"
	slot._ready()
	slot.equip("content_default")

	_assert(_count_named(slot, "Blush") == 0, "blush off by default")

	slot.blush_enabled = true
	_assert(_count_named(slot, "Blush") == 2, "enabling blush adds 2 cheek spots")
	_assert(slot.current_cosmetic_id == "content_default",
		"toggling blush did NOT change the equipped preset")

	# Preset swaps preserve the blush toggle state.
	slot.equip("worried")
	_assert(_count_named(slot, "Blush") == 2, "blush persists across a preset swap")

	slot.blush_enabled = false
	_assert(_count_named(slot, "Blush") == 0, "disabling blush removes the cheek spots")
	_assert(slot.current_cosmetic_id == "worried",
		"turning blush off did NOT change the equipped preset")

	slot.free()

# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------

static func _count_named(slot, prefix: String) -> int:
	if slot.mesh_root == null:
		return 0
	var n := 0
	for c in slot.mesh_root.get_children():
		# queue_free()'d nodes stay parented until the frame ends, so skip them.
		if c.is_queued_for_deletion():
			continue
		if str(c.name).begins_with(prefix):
			n += 1
	return n

static func _color_of(slot, node_name: String) -> Color:
	if slot.mesh_root == null:
		return Color.BLACK
	for c in slot.mesh_root.get_children():
		if str(c.name) == node_name and c is MeshInstance3D and c.material_override != null:
			return c.material_override.albedo_color
	return Color.BLACK

## Vertical extent of the eye silhouette. The shape comes from non-uniform node
## scale on a unit sphere (SphereMesh clamps height to 2*radius), so read scale.
static func _first_eye_height(slot) -> float:
	if slot.mesh_root == null:
		return 0.0
	for c in slot.mesh_root.get_children():
		if str(c.name).begins_with("Eye") and c is MeshInstance3D:
			return c.scale.y
	return 0.0
