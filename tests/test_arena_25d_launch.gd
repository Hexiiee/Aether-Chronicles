extends SceneTree

## Verifies the 2.5D arena's configured-battle path: when a host scene (the main
## menu / team builder) sets `configured_team` / `configured_enemy` before adding
## the arena to the tree, the arena starts a REAL battle from those rosters
## instead of the built-in demo. This is the wiring that makes
## `combat_arena_25d.tscn` reachable through normal game flow.
##
## Style B: self-running via --script (no autoloads required; the arena guards
## its GameManager lookups). Mirrors test_combat_arena_smoke.gd.

const ARENA_SCENE := "res://scenes/combat/combat_arena_25d.tscn"

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== CHECKPOINT: ARENA 2.5D CONFIGURED LAUNCH ===")

	var scene = load(ARENA_SCENE)
	assert_not_null(scene, "combat_arena_25d.tscn loads without error")

	var arena = scene.instantiate() as Node
	var heroes := _load_first("res://data/heroes/", false, 3)
	var ferals := _load_first("res://data/ferals/", true, 3)
	assert_true(heroes.size() > 0, "loaded a hero roster from data/heroes/")
	assert_true(ferals.size() > 0, "loaded a feral roster from data/ferals/")

	# Drive the configured path the way main_menu._start_combat does.
	arena.configured_team = heroes
	arena.configured_enemy = ferals
	arena.configured_difficulty = "Normal"
	arena.configured_enemy_lvl = 1
	get_root().add_child(arena)
	await create_timer(0.2).timeout

	var cm = arena.get("combat_manager")
	assert_not_null(cm, "CombatManager child present")
	assert_eq(cm.get("player_team").size(), heroes.size(), "player team populated from configured roster")
	assert_eq(cm.get("enemy_team").size(), ferals.size(), "enemy team populated from configured roster")

	# The configured path must use the REAL rosters, not the demo's hardcoded
	# "Ignis/Kaito/Gaia" specs. Confirm a configured HeroData is in the battle.
	var used_real := false
	for u in cm.get("player_team"):
		if u.get("hero_data") != null and heroes.has(u.get("hero_data")):
			used_real = true
			break
	assert_true(used_real, "battle uses the configured HeroData, not the demo specs")

	# Billboards were spawned for the configured rosters.
	var spawned: Dictionary = arena.get("spawned_units")
	assert_true(spawned.size() >= heroes.size() + ferals.size(), "2.5D billboards spawned for both teams")

	# The battle awaits player input on the player's turn (state SELECT_TARGET),
	# so it does not auto-resolve headlessly. Confirm it started live with both
	# teams present and alive (the configured-roster wiring is proven above).
	var player_alive := false
	var enemy_alive := false
	for u in cm.get("player_team"):
		if u.get("alive"):
			player_alive = true
	for u in cm.get("enemy_team"):
		if u.get("alive"):
			enemy_alive = true
	assert_true(player_alive and enemy_alive, "both teams have living units at battle start")
	assert_true(cm.get("state") != cm.State.ENDED, "battle is live (not already ended)")

	arena.queue_free()
	_finish()


func _load_first(dir_path: String, is_feral: bool, count: int) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".tres"):
			var res = load(dir_path + file)
			if (is_feral and res is FeralData) or (not is_feral and res is HeroData):
				out.append(res)
				if out.size() >= count:
					break
		file = dir.get_next()
	return out


func assert_true(value: bool, message: String) -> void:
	_record(value, message)


func assert_not_null(value, message: String) -> void:
	_record(value != null, message)


func assert_eq(a, b, message: String) -> void:
	_record(a == b, "%s (got %s, expected %s)" % [message, str(a), str(b)])


func _record(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("ASSERT FAILED: " + message)


func _finish() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		call_deferred("quit", 1)
	else:
		call_deferred("quit")
