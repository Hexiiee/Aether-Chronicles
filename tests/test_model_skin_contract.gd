extends SceneTree
## =============================================================================
## MODEL SKIN CONTRACT TEST (Style B - run with --script)
##
## Verifies the authored lantern GLBs satisfy the game's skin contract:
##   • node names Frame / Glass / CoreShard / EmberAnchor resolve inside the
##     imported model (ReliquaryLantern3D._build_authored_body)
##   • a skin's frame_color / glass_tint / flame_color reach the model's
##     materials and light
##   • all 70 catalog skins apply to the real model without code changes
##
## The assertions run after the first processed frame so _ready() has fired
## (under --script _init runs before the tree is live).
##
## Run:  godot --headless --path . --script res://tests/test_model_skin_contract.gd
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0
static var _tree: SceneTree = null
var _ran: bool = false

const Lantern3DClass := preload("res://scripts/entities/reliquary_lantern_3d.gd")
const SkinClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")


func _init() -> void:
	_tree = self


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	run_all()
	print("\nMODEL SKIN CONTRACT: %d Passed, %d Failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


static func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)


static func color_eq(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.001 and absf(a.g - b.g) < 0.001 and absf(a.b - b.b) < 0.001


static func run_all() -> void:
	print("=== MODEL SKIN CONTRACT TEST: authored GLBs + 70-skin system ===")
	for glb in ["reliquary_lantern_closed.glb", "reliquary_lantern_bloomed.glb"]:
		test_model(glb)


static func test_model(glb: String) -> void:
	var path := "res://assets/lantern/%s" % glb
	print("\n--- %s ---" % glb)
	var scene := load(path) as PackedScene
	check(scene != null, "%s loads as PackedScene" % glb)
	if scene == null:
		return

	var lantern := Lantern3DClass.new()
	lantern.body_model_scene = scene
	_tree.root.add_child(lantern)

	check(lantern._frame_mat != null, "Frame material slot resolved")
	check(lantern._glass_mat != null, "Glass material slot resolved")
	check(lantern._core_mat != null, "CoreShard material slot resolved")

	var body := lantern.find_child("LanternBody", true, false) as Node
	check(body != null, "LanternBody node present")
	if body == null:
		lantern.queue_free()
		return

	var frame_node := body.find_child("Frame", true, false)
	var glass_node := body.find_child("Glass", true, false)
	var core_node := body.find_child("CoreShard", true, false)
	var anchor_node := body.find_child("EmberAnchor", true, false)
	check(frame_node is MeshInstance3D and (frame_node as MeshInstance3D).material_override == lantern._frame_mat,
		"Frame node found and overridden")
	check(glass_node is MeshInstance3D and (glass_node as MeshInstance3D).material_override == lantern._glass_mat,
		"Glass node found and overridden")
	check(core_node is MeshInstance3D and (core_node as MeshInstance3D).material_override == lantern._core_mat,
		"CoreShard node found and overridden")
	check(anchor_node is Node3D, "EmberAnchor node found (light anchor)")
	check(lantern.light_node != null and lantern.light_node.get_parent() == anchor_node,
		"OmniLight anchored at EmberAnchor")

	# Synthetic skin drives the model materials + light.
	var skin := SkinClass.new()
	skin.skin_id = "contract_test"
	skin.frame_color = Color(1.0, 0.0, 0.0)
	skin.glass_tint = Color(0.0, 1.0, 0.0, 0.5)
	skin.flame_color = Color(0.0, 0.0, 1.0)
	skin.flame_energy = 2.0
	skin.particle_color = Color(1.0, 1.0, 0.0)
	skin.orbit_speed = 1.5
	lantern.apply_skin(skin)
	check(color_eq(lantern._frame_mat.albedo_color, skin.frame_color), "frame_color reached Frame material")
	# Regression guard for the weave-multiply fix: the authored model's weave
	# albedo must stay bound so the skin tint multiplies OVER it (not a flat colour).
	check(lantern._frame_mat.albedo_texture != null, "Frame weave texture preserved under skin tint (albedo texture set)")
	check(color_eq(lantern._glass_mat.albedo_color, skin.glass_tint), "glass_tint reached Glass material")
	check(color_eq(lantern._core_mat.emission, skin.flame_color), "flame_color reached CoreShard emission")
	check(color_eq(lantern.light_node.light_color, skin.flame_color), "flame_color reached OmniLight color")

	# A real catalog skin (Void-Silk, tier A).
	lantern.apply_skin_by_id("lantern_a_04_void_silk")
	var vs: ReliquaryLanternSkinData = lantern.current_skin_data
	check(vs != null and color_eq(lantern._frame_mat.albedo_color, vs.frame_color),
		"Void-Silk frame_color applied to Frame material")

	# All 70 catalog skins must apply to the real model.
	var wardrobe = load("res://scripts/systems/wardrobe_manager.gd").new()
	var catalog: Array = wardrobe.get_all_lantern_skins()
	var applied: int = 0
	for s in catalog:
		lantern.apply_skin(s as ReliquaryLanternSkinData)
		if lantern.current_skin_id == (s as ReliquaryLanternSkinData).skin_id:
			applied += 1
	check(applied == 70, "All 70 catalog skins apply to the authored model (applied %d)" % applied)

	lantern.queue_free()
	wardrobe.queue_free()
