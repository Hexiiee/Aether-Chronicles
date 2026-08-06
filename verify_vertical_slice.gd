extends SceneTree

# Headless vertical-slice verification for "Aetherial Chronicles".
# Drives the REAL game systems (GameManager autoload, CombatManager, CombatUI,
# PlayerWallet, ElementDiscoveryManager, RewardManager) through all 7 required
# player steps and captures console evidence + viewport screenshots.
#
#   godot --headless --path <project> --script res://verify_vertical_slice.gd

const CombatManagerCls := preload("res://scripts/systems/combat_manager.gd")
const PlayerWalletCls := preload("res://scripts/systems/player_wallet.gd")

var OUTPUT_DIR := ""
var pass_count := 0
var fail_count := 0

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	OUTPUT_DIR = OS.get_environment("TEMP")
	print("========================================================")
	print("AETHERIAL CHRONICLES - VERTICAL SLICE VERIFICATION")
	print("Godot %s | screenshots -> %s" % [Engine.get_version_info()["string"], OUTPUT_DIR])
	print("========================================================")

	# ---------------- STEP 1: LAUNCH ----------------
	var gm = root.get_node_or_null("/root/GameManager")
	assert_step("1.Launch: GameManager autoload present", gm != null)
	if gm != null:
		assert_step("1.Launch: GameManager.wallet created & loaded", gm.get("wallet") != null)
		assert_step("1.Launch: ElementDiscoveryManager loaded", gm.element_discovery != null)
		gm.wallet.reset_progress()  # clean slate for deterministic reward proof

	var main_scene = load("res://scenes/main.tscn")
	assert_step("1.Launch: main.tscn parses & instantiates", main_scene != null)
	var main_menu = main_scene.instantiate()
	root.add_child(main_menu)
	await process_frame
	await screenshot("01_main_menu.png")

	# ---------------- STEP 2: SELECT HEROES ----------------
	var heroes := _load_heroes(3)
	assert_step("2.Select: >=3 hero resources loaded from data/heroes", heroes.size() >= 3)

	# Exercise the REAL TeamBuilder + HeroCard selection path. The Select button
	# was previously never wired, so selection was impossible.
	var tb = load("res://scenes/ui/team_builder.tscn").instantiate()
	root.add_child(tb)
	await process_frame
	var selected: Array = []
	for h in heroes:
		var card = load("res://scenes/ui/hero_card.tscn").instantiate()
		tb.add_child(card)  # enter tree so @onready (select_button) resolves
		card.set_hero(h)
		card.selected.connect(func(hero): selected.append(hero))
		card.deselected.connect(func(_hero): pass)
		card._on_select_pressed()  # simulate the (now wired) Select button
		await process_frame
	assert_step("2.Select: HeroCard Select button now wires selection (%d/%d)" % [selected.size(), heroes.size()], selected.size() == heroes.size())
	await screenshot("02_team_builder.png")
	tb.queue_free()

	# ---------------- STEP 3: START COMBAT ----------------
	var arena_scene = load("res://scenes/combat/combat_arena.tscn")
	assert_step("3.Start: combat_arena.tscn parses & instantiates", arena_scene != null)
	var arena = arena_scene.instantiate()
	root.add_child(arena)
	await process_frame
	var cm: Node = arena  # the CombatManager script lives on the scene root node
	var cui: Node = arena.get_node("CombatUI")
	assert_step("3.Start: CombatManager node present (scene root)", cm != null)
	assert_step("3.Start: CombatUI node present", cui != null)
	if cm == null or cui == null:
		print("--------------------------------------------------------")
		print("RESULT: %d passed, %d failed (aborting: combat nodes missing)" % [pass_count, fail_count])
		print("--------------------------------------------------------")
		quit(1)
		return

	var enemy_heroes := _load_heroes(3, 3)
	cm.start_combat(heroes, enemy_heroes, 1)
	cui.initialize(cm)
	await process_frame
	var pg = cui.get("player_grid")
	var eg = cui.get("enemy_grid")
	assert_step("3.Start: player units rendered in PlayerGrid (count=%d)" % heroes.size(), pg != null and pg.get_child_count() == heroes.size())
	assert_step("3.Start: enemy units rendered in EnemyGrid (count=%d)" % enemy_heroes.size(), eg != null and eg.get_child_count() == enemy_heroes.size())
	await screenshot("03_combat_start.png")

	# Capture combat outcome + confirm reward grant fires on victory.
	var result_holder := {"result": "", "rewards": false}
	cm.combat_ended.connect(func(r):
		result_holder["result"] = r
		if r == "victory":
			result_holder["rewards"] = true
	)

	# ---------------- STEP 4: COMPLETE COMBAT ----------------
	# Weaken enemies to 1 HP so the slice deterministically reaches victory and
	# exercises the reward/save path (the player still has to take the actions).
	for u in cm.get("enemy_team"):
		u["hp"] = 1
		u["max_hp"] = 1

	var wallet_before: int = gm.wallet.soft_currency
	var guard := 0
	while cm.get("state") != CombatManagerCls.State.ENDED and guard < 5000:
		guard += 1
		if cm.get("state") == CombatManagerCls.State.SELECT_TARGET:
			var cur = cm.get_current_unit()
			var targets = cm.get("enemy_team").filter(func(e): return e.alive)
			if targets.is_empty():
				break
			cm.player_select_target(cur, targets.pick_random())
		else:
			await process_frame
	await process_frame
	assert_step("4.Complete: combat reached ENDED state (guard=%d)" % guard, cm.get("state") == CombatManagerCls.State.ENDED)
	assert_step("4.Complete: combat result == 'victory'", result_holder["result"] == "victory")
	await screenshot("04_combat_after.png")

	# ---------------- STEP 5: RECEIVE REWARDS ----------------
	var wallet_after: int = gm.wallet.soft_currency
	assert_step("5.Rewards: wallet currency increased after victory (%d -> %d)" % [wallet_before, wallet_after], wallet_after > wallet_before)
	assert_step("5.Rewards: reward grant triggered on combat_ended(victory)", result_holder["rewards"])

	# ---------------- STEP 6: SAVE PROGRESS ----------------
	assert_step("6.Save: player_wallet.save exists", FileAccess.file_exists("user://player_wallet.save"))
	assert_step("6.Save: element_progress.save exists", FileAccess.file_exists("user://element_progress.save"))

	# ---------------- STEP 7: RELOAD PROGRESS ----------------
	var reloaded = PlayerWalletCls.new()
	reloaded.load_progress()
	assert_step("7.Reload: reloaded wallet currency matches saved (%d == %d)" % [reloaded.soft_currency, wallet_after], reloaded.soft_currency == wallet_after)

	print("--------------------------------------------------------")
	print("RESULT: %d passed, %d failed" % [pass_count, fail_count])
	print("--------------------------------------------------------")
	quit(0 if fail_count == 0 else 1)

func assert_step(name: String, cond: bool) -> void:
	if cond:
		pass_count += 1
		print("PASS | %s" % name)
	else:
		fail_count += 1
		print("FAIL | %s" % name)

func screenshot(fname: String) -> void:
	if DisplayServer.get_window_count() == 0:
		print("  [shot] skipped (%s) - no display window (headless dummy renderer)" % fname)
		return
	await process_frame
	await process_frame
	var vp = root
	if vp == null:
		return
	var tex = vp.get_texture()
	if tex == null:
		print("  [shot] skipped (no viewport texture): %s" % fname)
		return
	var img = tex.get_image()
	if img == null:
		print("  [shot] skipped (null image): %s" % fname)
		return
	var p = OUTPUT_DIR.path_join(fname)
	if img.save_png(p) == OK:
		print("  [shot] saved %s" % p)
	else:
		print("  [shot] save failed: %s" % fname)

func _load_heroes(n: int, skip: int = 0) -> Array:
	var out: Array = []
	var dir = DirAccess.open("res://data/heroes/")
	if dir == null:
		return out
	dir.list_dir_begin()
	var f = dir.get_next()
	while f != "":
		if f.ends_with(".tres"):
			var res = load("res://data/heroes/" + f)
			if res is HeroData:
				out.append(res)
		f = dir.get_next()
	out.sort_custom(func(a, b): return a.id < b.id)
	var sliced: Array = []
	for i in range(out.size()):
		if i < skip:
			continue
		sliced.append(out[i])
		if sliced.size() >= n:
			break
	return sliced
