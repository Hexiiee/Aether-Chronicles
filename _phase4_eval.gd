extends SceneTree

# Instrumented re-run of test_world_dungeon_integration.gd to localize the Nil.
# Hardened vs the first bootstrap: GameManager._ready is forced (no await, no
# separate Controller node), and manager state is logged before/after every
# test so we can see precisely when (if ever) world_manager/dungeon_manager
# become Nil. No game or test code is modified.

func _init() -> void:
	var gm_script = load("res://scripts/systems/game_manager.gd")
	var gm = gm_script.new()
	gm.name = "GameManager"
	Engine.register_singleton("GameManager", gm)

	var main := Node.new()
	main.name = "Main"
	root.add_child(main)
	current_scene = main
	root.add_child(gm)
	if gm.world_manager == null or gm.dungeon_manager == null:
		gm._ready()

	var S = load("res://tests/test_world_dungeon_integration.gd")
	var tests := [
		"test_region_registry_integrity",
		"test_nation_buff_multipliers",
		"test_stat_block_buff_math",
		"test_world_manager_travel",
		"test_combat_region_buff",
		"test_hazard_scaling_with_unlocks",
		"test_ordinary_dungeon_does_not_scale",
		"test_philippines_calamity_selection",
		"test_game_manager_wiring",
	]
	print("PRE:     world=%s dungeon=%s" % [gm.world_manager != null, gm.dungeon_manager != null])
	for t in tests:
		print("BEFORE %s: world=%s dungeon=%s" % [t, gm.world_manager != null, gm.dungeon_manager != null])
		S.call(t)
		print("AFTER  %s: world=%s dungeon=%s" % [t, gm.world_manager != null, gm.dungeon_manager != null])

	print()
	print("=== BOOTSTRAP RESULT ===")
	print("Passed: %d | Failed: %d" % [S._passed, S._failed])
	if S._failed > 0:
		quit(1)
	else:
		quit()
