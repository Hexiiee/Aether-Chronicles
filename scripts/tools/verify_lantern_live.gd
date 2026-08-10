extends SceneTree

## Live-verification harness for the authired-lantern + weave-multiply swap.
##
## This loads the REAL protagonist showcase scene (the same AetherlingProtagonist25D
## + ReliquaryLantern3D wiring the running game uses) so the lantern's _ready fires
## and builds the authored GLB body. It then equips F / mid / SSS+ skins and prints
## the live material state to prove the weave stays visible under each tint.
##
## Run (headless is fine for structural proof; pixels need a windowed engine):
##   godot --headless --path . --script res://scripts/tools/verify_lantern_live.gd

const Lantern3DClass := preload("res://scripts/entities/reliquary_lantern_3d.gd")
const LanternSkinDataClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_probe_model_textures()
	await _verify_live_demo()
	print("\nLIVE VERIFY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


## Due diligence: confirm the authored Frame actually carries a weave albedo
## texture (otherwise the multiply fix has nothing to preserve).
func _probe_model_textures() -> void:
	print("=== PROBE: authored closed GLB surface maps ===")
	var glb := load("res://assets/lantern/reliquary_lantern_closed.glb") as PackedScene
	assert_true(glb != null, "Closed GLB loads as PackedScene")
	if glb == null:
		return
	var m := glb.instantiate()
	var frame := m.find_child("Frame", true, false)
	var glass := m.find_child("Glass", true, false)
	_inspect("Frame", frame)
	_inspect("Glass", glass)
	m.queue_free()


func _inspect(tag: String, node: Node) -> void:
	if not (node is MeshInstance3D):
		print("  %s: not a MeshInstance3D (found %s)" % [tag, node.get_class() if node != null else "null"])
		return
	var mat: Material = (node as MeshInstance3D).get_active_material(0)
	if mat == null:
		print("  %s: no surface material" % tag)
		return
	var info := "  %s: class=%s" % [tag, mat.get_class()]
	if "albedo_texture" in mat and mat.albedo_texture != null:
		var tex: Texture2D = mat.albedo_texture
		info += " albedo_texture=%dx%d" % [tex.get_width(), tex.get_height()]
	if "normal_enabled" in mat and mat.normal_enabled:
		info += " normal=on"
	print(info)


func _verify_live_demo() -> void:
	print("\n=== LIVE: load protagonist showcase (real game scene graph) ===")
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn") as PackedScene
	assert_true(scene != null, "Protagonist showcase scene loads")
	if scene == null:
		return
	var root := scene.instantiate()
	get_root().add_child(root)
	# Let the protagonist's nested _ready chain build the lantern from the
	# now-wired reliquary_lantern_3d.tscn (closed GLB).
	await create_timer(0.5).timeout

	var lantern := root.find_child("ReliquaryLantern3D", true, false) as ReliquaryLantern3D
	assert_true(lantern != null, "ReliquaryLantern3D present in the live scene")
	if lantern == null:
		root.queue_free()
		return

	# BEFORE/AFTER proof: the authored model is present (named LanternBody),
	# which only the authored-body path creates; the primitive path never does.
	var body := lantern.find_child("LanternBody", true, false)
	assert_true(body != null, "Authored GLB model present (LanternBody node) — primitive placeholder REPLACED")
	assert_true(lantern.body_model_scene != null, "body_model_scene wired to the closed GLB")
	assert_true(lantern._frame_mat != null, "Frame material exists")
	assert_true(lantern._frame_mat.albedo_texture != null,
		"Frame weave texture preserved (albedo_texture bound) — tint multiplies OVER weave")

	# Equip one skin per tier band and prove each shows tint + weave + glass + ember.
	_equip_and_report(lantern, "lantern_f_01_scrap_tin")          # F
	_equip_and_report(lantern, "lantern_a_01_amethyst_reliquary") # mid (A)
	_equip_and_report(lantern, "reliquary_lantern_prismatic_voidbloom") # SSS+

	root.queue_free()


func _equip_and_report(lantern: ReliquaryLantern3D, skin_id: String) -> void:
	lantern.apply_skin_by_id(skin_id)
	var data: LanternSkinDataClass = lantern.current_skin_data
	var label := data.get_tier_label() if data != null else "?"
	print("\n--- Equipped: %s (%s) ---" % [skin_id, label])
	var fc := lantern._frame_mat.albedo_color
	var gc := lantern._glass_mat.albedo_color
	var lc := lantern.light_node.light_color if lantern.light_node != null else Color()
	var ce := lantern._core_mat.emission if lantern._core_mat != null else Color()
	print("  frame albedo_color = %s   weave texture = %s" % [fc, "YES" if lantern._frame_mat.albedo_texture != null else "NONE"])
	print("  glass albedo_color = %s   glass weave texture = %s" % [gc, "YES" if lantern._glass_mat.albedo_texture != null else "NONE"])
	print("  ember/light_color = %s   core emission = %s" % [lc, ce])
	assert_true(lantern._frame_mat.albedo_texture != null,
		"[%s] Frame weave stays visible under tint" % label)
	assert_true(lantern._glass_mat.albedo_texture != null,
		"[%s] Glass weave stays visible under tint" % label)
	assert_true(lantern._frame_mat.albedo_color == data.frame_color,
		"[%s] Frame tint correct (== frame_color)" % label)
	assert_true(lantern._glass_mat.albedo_color == data.glass_tint,
		"[%s] Glass tint correct (== glass_tint)" % label)
	assert_true(lc == data.flame_color,
		"[%s] Ember/light color correct (== flame_color)" % label)
	assert_true(ce == data.flame_color,
		"[%s] Core emission correct (== flame_color)" % label)


func assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: " + msg)
	else:
		_failed += 1
		printerr("  FAIL: " + msg)
