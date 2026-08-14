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

	# --- VISIBILITY GUARD (catches "can't see anything" regressions) ----------
	# Combat renders inside a SubViewport -> World3DStage. The most common ways
	# combat shows "nothing" are: (a) billboard units never parented into the
	# stage, or (b) the stage camera framed off the y=0 battlefield. Guard both.
	# (Note: SubViewport.render_target_update_mode is intentionally NOT asserted
	# here — Godot 4.7 ignores that property's scene value and keeps its engine
	# default, so it is not a controllable source of blank-viewport regressions.)
	var stage = arena.get_node_or_null("SubViewportContainer/SubViewport/World3DStage")
	assert_not_null(stage, "World3DStage present under the SubViewport")

	# 1) Billboard units must be parented into the 3D stage (World3DStage), not
	#    left orphaned, or they never render on the battlefield. Unit25D extends
	#    CharacterBody3D; the floor (StaticBody3D) and scenery (MeshInstance3D)
	#    are not, so this cleanly counts the combatants.
	var stage_unit_count := 0
	if stage != null:
		for child in stage.get_children():
			if child is CharacterBody3D:
				stage_unit_count += 1
	assert_true(stage_unit_count >= heroes.size() + ferals.size(),
		"billboards parented into World3DStage (count %d)" % stage_unit_count)

	# 2) The stage camera must actually FRAME a spawned unit (in front of the
	#    lens and inside the FOV). A bad camera tilt would make every
	#    combatant invisible even with rendering on.
	if stage != null and stage.has_node("Camera3D") and stage_unit_count > 0:
		var cam: Camera3D = stage.get_node("Camera3D")
		var cam_fwd := -cam.global_transform.basis.z
		var framed := false
		for child in stage.get_children():
			if child is CharacterBody3D:
				var to_unit: Vector3 = (child.global_position - cam.global_position).normalized()
				var dot: float = cam_fwd.dot(to_unit)
				if dot > 0.0 and rad_to_deg(acos(clampf(dot, -1.0, 1.0))) < (cam.fov * 0.5):
					framed = true
					break
		assert_true(framed, "stage camera frames at least one combatant")

	# Catch regressions where combat looks frozen because nothing tells the
	# player it is their turn, and where the turn-order strip never renders.
	# 1) The "YOUR TURN" banner node must exist in the HUD.
	var banner = arena.get_node_or_null("HUD/TurnBanner")
	assert_not_null(banner, "TurnBanner node present in HUD (player-turn prompt)")

	# 2) The turn-order strip must render one icon per living unit, and exactly
	#    one icon must be flagged active (gold border via set_active), so the
	#    player sees whose turn is pending at a glance.
	var toc = arena.get_node_or_null("HUD/TopPanel/TurnOrderContainer")
	assert_not_null(toc, "TurnOrderContainer present")
	var expected_icons: int = cm.get("player_team").size() + cm.get("enemy_team").size()
	assert_true(toc != null and toc.get_child_count() >= expected_icons,
		"turn-order strip rendered icons for every unit (got %d, expected >= %d)" % [
			toc.get_child_count() if toc != null else -1, expected_icons])
	if toc != null:
		var active_count := 0
		for icon in toc.get_children():
			var hl = icon.get_node_or_null("Highlight")
			if hl != null and hl.visible:
				active_count += 1
		assert_true(active_count == 1,
			"exactly one turn-order icon flagged active (got %d)" % active_count)
		# The banner only shows on the player's opening turn; the wiring must
		# not error either way. Assert the prompt node carries a label child.
		assert_true(banner != null and banner.has_node("BannerLabel"),
			"TurnBanner carries a BannerLabel child")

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
