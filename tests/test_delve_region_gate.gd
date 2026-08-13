extends Node

## DELVE REGION GATE (Style A — runs via _live_count_runner with autoloads)
##
## Delving is only allowed in the Guild world (guild_house / guild_resource_zone
## / guild_district_world / the delve demo scene) and the three hostile wilds
## (hollow_wilds / ash_reaches / root_fen). Safe nations refuse: toggle_delve is
## a no-op that emits delve_region_denied.
##
## The gate reads GameManager.world_manager.current_region_id, so this suite
## flips the region and drives the protagonist through the public API. Fully
## synchronous (no await inside a static func — that hangs the live runner).

const ProtagonistScript := preload("res://scripts/entities/aetherling_protagonist_25d.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


static func run_all_tests() -> void:
	print("=== CHECKPOINT: DELVE REGION GATE (safe nations refuse, wilds/guild allow) ===")
	_region_gate()
	_scene_path_allow()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


static func _region_gate() -> void:
	print("--- T1 region-based gate ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	_assert(gm != null and gm.world_manager != null, "GameManager + WorldManager autoloads present")
	if gm == null or gm.world_manager == null:
		return

	# Keep the probe hero isolated so the rig's own deferred setup cannot race.
	var hero: Node = ProtagonistScript.new()
	hero.set_physics_process(false)
	root.add_child(hero)

	# Safe nation: delve refused + denied signal fires. (GDScript lambdas capture
	# locals by VALUE, so count through a reference container.)
	gm.world_manager.current_region_id = "stonewarren"
	var denied: Array[int] = [0]
	hero.connect("delve_region_denied", func(): denied[0] += 1)
	hero.toggle_delve()
	_assert(not hero.is_delving, "safe nation (stonewarren) refuses delve")
	_assert(denied[0] == 1, "safe nation emits delve_region_denied once")

	# Wilds: allowed.
	gm.world_manager.current_region_id = "hollow_wilds"
	hero.toggle_delve()
	_assert(hero.is_delving, "hollow_wilds allows delve")
	hero.toggle_delve()
	_assert(not hero.is_delving, "toggle off still works in a wilds region")

	# The remaining wilds all allow (ash, fen, and the Aetherfall Valley).
	for r in ["ash_reaches", "root_fen", "aetherfall"]:
		gm.world_manager.current_region_id = r
		hero.toggle_delve()
		_assert(hero.is_delving, "%s allows delve" % r)
		hero.toggle_delve()

	# Another safe nation refuses again.
	gm.world_manager.current_region_id = "emberhold"
	var denied_before: int = denied[0]
	hero.toggle_delve()
	_assert(not hero.is_delving, "emberhold refuses delve")
	_assert(denied[0] == denied_before + 1, "second safe nation emits deny again")

	root.remove_child(hero)
	hero.free()


static func _scene_path_allow() -> void:
	print("--- T2 scene-path allow (guild + demo scenes) ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	if gm == null or gm.world_manager == null:
		_passed += 1  # skip gracefully if autoloads absent
		return
	for path in [
		"res://scenes/world/guild_house.tscn",
		"res://scenes/world/guild_resource_zone.tscn",
		"res://scenes/world/guild_district_world.tscn",
		"res://scenes/world/aetherling_delve_demo.tscn",
		"res://scenes/world/delve_grassland.tscn",
		"res://scenes/world/delve_snow.tscn",
		"res://scenes/world/delve_aetherfall.tscn",
	]:
		var dummy := Node.new()
		dummy.name = "SceneProbe"
		dummy.scene_file_path = path
		root.add_child(dummy)
		var prev: Node = root.get_tree().current_scene
		root.get_tree().current_scene = dummy
		var hero: Node = ProtagonistScript.new()
		hero.set_physics_process(false)
		root.add_child(hero)
		gm.world_manager.current_region_id = "stonewarren"  # safe — but scene overrides
		hero.toggle_delve()
		_assert(hero.is_delving, "scene path %s allows delve even in a safe region" % path)
		hero.toggle_delve()
		root.remove_child(hero)
		hero.free()
		root.get_tree().current_scene = prev
		root.remove_child(dummy)
		dummy.free()
