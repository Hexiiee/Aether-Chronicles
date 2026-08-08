extends Node

# TEMPORARY harness — live assertion re-count.
#
# Runs as a real SCENE (not --script), so project.godot autoloads (GameManager)
# are instantiated exactly as in a normal game launch. Reports the RUNTIME
# assertion count, which differs from a static grep of `assert_` lines whenever
# assertions sit inside for-loops.
#
# Target selected via the LIVE_TARGET env var, e.g. "test_world_dungeon_integration".
# No game or test code is modified by this file.
#
# =============================================================================
# TEST HARNESS REFERENCE  (read this before running any suite)
# =============================================================================
# There are TWO styles of test suite in tests/*.gd. Mixing them up produces a
# misleading "SCRIPT ERROR: Nonexistent function 'run_all_tests'" that looks like
# a real bug but is only a harness mismatch.
#
# STYLE A — run_all_tests() suites (RUNNABLE VIA THIS RUNNER):
#   These expose a `static func run_all_tests()`, which this runner calls via
#   `S.run_all_tests()`. Run them as a SCENE with the LIVE_TARGET env var:
#     $env:LIVE_TARGET="<name>"; & <godot> --headless --path . "res://_live_count_runner.tscn"
#   Suites in this group (22):
#     test_balance_simulation, test_battle_calculator, test_damage_formula,
#     test_dead_stat_remediation, test_difficulty_tiers, test_discovery_event_flow,
#     test_discovery_progression, test_kill_drop_rewards, test_memtier,
#     test_movement_abilities, test_raw_hero_combat, test_reaction_integration,
#     test_reaction_system, test_ui_gating, test_world_dungeon_integration,
#     test_wardrobe_shop_integration, test_hollow_peddler, test_starlight_wish_system,
#     test_map_system, test_account_login, test_pvp_arena, test_guild_battle
#
# STYLE B — _init / _run_tests SceneTree suites (DO NOT USE THIS RUNNER):
#   These extend SceneTree and self-run from `_init()` -> `_run_tests()`; they do
#   NOT have a `run_all_tests()` method, so running them through this runner fails.
#   Run them directly with --script:
#     & <godot> --headless --path . --script "res://tests/test_save_load_roundtrip.gd"
#   Suites in this group (1):
#     test_save_load_roundtrip
#
# RULE OF THUMB: if a suite lacks `func run_all_tests`, it is Style B — use
# --script, never _live_count_runner.
# =============================================================================

func _ready() -> void:
	# Watchdog: never let an error inside the target test hang the process.
	# Force-exits no matter what, so `quit()` being skipped by an exception
	# (e.g. a null reference) cannot leave a zombie Godot process behind.
	var watchdog := get_tree().create_timer(45.0)
	watchdog.timeout.connect(func():
		printerr("LIVECOUNT WATCHDOG: forced quit after 45s (test likely errored before quit())")
		get_tree().quit(3)
	)

	var root_node := get_tree().root
	print("=== LIVE ASSERTION COUNT RUN ===")
	print("autoload GameManager present: %s" % (root_node.get_node_or_null("GameManager") != null))
	await get_tree().process_frame

	var target := OS.get_environment("LIVE_TARGET")
	var path := "res://tests/%s.gd" % target
	if not ResourceLoader.exists(path):
		print("LIVECOUNT %s ERROR missing %s" % [target, path])
		get_tree().quit(2)
		return

	var S = load(path)
	var res = S.run_all_tests()
	# Await if the suite's run_all_tests is a coroutine (e.g. uses `await` internally).
	if res is Signal:
		await res
	await get_tree().process_frame
	print("LIVECOUNT %s passed=%d failed=%d total=%d" % [target, S._passed, S._failed, S._passed + S._failed])

	get_tree().quit()
