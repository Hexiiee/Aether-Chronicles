extends SceneTree
## =============================================================================
## STONEWARREN KIT IMPORT TEST (Style B - run with --script)
##
## Loads every GLB in assets/stonewarren_kit/, instantiates it, and verifies
## it has meshes, sane scale (glTF Y-up = Godot -Z-up handled by importer),
## and no missing resources.
##
## Run:  godot --headless --path . --script res://tests/test_stonewarren_kit.gd
## =============================================================================

static var _passed: int = 0
static var _failed: int = 0

const KIT := {
	"sw_terrain_loam_6x6.glb": "loam tile (6x6, tileable)",
	"sw_rock_shale_cluster_a.glb": "shale cluster A",
	"sw_rock_shale_cluster_b.glb": "shale cluster B (has step rock)",
	"sw_vertical_cliff_climbable.glb": "climbable cliff (9m, 4 ledges)",
	"sw_vertical_root_wall.glb": "climbable root wall",
	"sw_root_weave_arch.glb": "root-weave arch",
	"sw_root_weave_cluster.glb": "root-weave cluster",
	"sw_burrow_door_arch.glb": "burrow door arch (1.35m opening)",
	"sw_burrow_door_plank.glb": "burrow door plank",
	"sw_ember_vent.glb": "ember vent (Vigor recharge ring)",
	"sw_tunnel_straight.glb": "tunnel straight segment",
	"sw_tunnel_corner.glb": "tunnel corner segment",
	"sw_warren_hut.glb": "warren communal hut",
	"sw_warren_hall.glb": "warren great hall landmark (dome, root ribs, grand door)",
	"sw_lamp_post.glb": "stone lamp post w/ lantern",
	"sw_flora_grass_tuft.glb": "giant grass tuft (2.6m)",
	"sw_flora_mushroom_cluster.glb": "giant mushroom cluster",
	"sw_flora_fallen_leaf.glb": "giant fallen leaf",
	"feral_roamer.glb": "feral roamer creature (12-bone rig, 6 clips)",
}


func _init() -> void:
	run()


func _check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("PASS: " + what)
	else:
		_failed += 1
		print("FAIL: " + what)


func run() -> void:
	print("=== STONEWARREN KIT IMPORT TEST ===")
	for fname in KIT:
		var path: String = "res://assets/stonewarren_kit/" + fname
		var scene: PackedScene = load(path)
		if scene == null:
			_check(false, fname + " loads")
			continue
		_check(true, fname + " loads (" + KIT[fname] + ")")
		var inst := scene.instantiate()
		if inst == null:
			_check(false, fname + " instantiates")
			continue
		_check(true, fname + " instantiates")
		var result: Array = _scan(inst)
		var meshes: int = result[0]
		var aabb: AABB = result[1]
		_check(meshes > 0, fname + " has meshes (" + str(meshes) + ")")
		_check(aabb.size.y > 0.01 and aabb.size.y < 50.0,
			"%s scale sane (Y %.2f m)" % [fname, aabb.size.y])
		inst.free()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _scan(node: Node) -> Array:
	var meshes: int = 0
	var aabb := AABB()
	if node is MeshInstance3D:
		meshes += 1
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			aabb = aabb.merge(mi.get_aabb())
	for child in node.get_children():
		var r: Array = _scan(child)
		meshes += r[0]
		aabb = aabb.merge(r[1])
	return [meshes, aabb]
