extends Node

## PHASE 2 — GUILD RESOURCE ZONE (Style A, run via _live_count_runner)
##
## Proves the approved scope end to end:
##   1. GuildData shared resource stockpile: add / spend / serialize round-trip /
##      P2P merge (higher-wins per key, like treasury).
##   2. GuildResourceNode resource_key: Stone/Timber chop into the shared pool;
##      empty key keeps the legacy treasury path (back-compat).
##   3. Protagonist dig-gauge harvest: default -> personal-wallet Brick (regression);
##      with dig_harvest_handler -> Ore into the guild pool (the zone's mechanic).
##   4. GuildBuilder mixed costs: wall->Stone, planter->Timber, lamp->Ore (rejected
##      when the guild pool is short, atomic spend when funded); floor stays the
##      personal-wallet Floor-piece cost.
##   5. GuildPlotExpander: 2 escalating tiers (treasury + resources, strictly more
##      expensive), underfunded rejection, expansion spends + persists + emits,
##      max-tier guard, tier_spec drives ground/builder extents.
##   6. Scene wiring: the Resource Zone scene + portal constants resolve.

const GuildDataScript := preload("res://scripts/systems/guild_data.gd")
const GuildManagerScript := preload("res://scripts/systems/guild_manager.gd")
const GuildResourceNode := preload("res://scripts/world/guild_resource_node.gd")
const GuildBuilderScript := preload("res://scripts/world/guild_builder.gd")
const GuildPlotExpander := preload("res://scripts/world/guild_plot_expander.gd")
const GuildCommissionBoard := preload("res://scripts/world/guild_commission_board.gd")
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
	print("=== CHECKPOINT: PHASE 2 GUILD RESOURCE ZONE (shared pool / mixed costs / plot tiers) ===")
	_cleanup()
	_test_guild_data_resources()
	_test_resource_node_keys()
	await _test_dig_harvest_override()
	_test_builder_mixed_costs()
	_test_plot_expansion_tiers()
	_test_node_respawn()
	_test_commission_board()
	_test_commission_concurrency()
	_test_scene_wiring()
	_cleanup()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


# -----------------------------------------------------------------------------
# 1. GuildData shared resource stockpile
# -----------------------------------------------------------------------------
static func _test_guild_data_resources() -> void:
	print("--- T1 GuildData resources: add/spend/serialize/merge ---")
	var g := GuildDataScript.new()
	_assert(g.get_resource("stone") == 0, "fresh guild has 0 stone")
	_assert(g.add_resource("", 5) == 0, "empty resource key is a no-op")
	_assert(g.add_resource("stone", 4) == 4, "add 4 stone")
	_assert(g.add_resource("stone", 3) == 3, "add 3 more stone")
	_assert(g.get_resource("stone") == 7, "stone stockpile is 7")
	_assert(g.add_resource("ore", 2) == 2, "add 2 ore")
	_assert(not g.spend_resource("stone", 8), "spend 8 stone with 7 fails")
	_assert(g.get_resource("stone") == 7, "failed spend leaves stockpile untouched")
	_assert(g.spend_resource("stone", 5), "spend 5 stone succeeds")
	_assert(g.get_resource("stone") == 2, "stone stockpile is 2 after spend")

	# Serialization round-trip.
	var d := g.to_dict()
	var g2 := GuildDataScript.new()
	g2.from_dict(d)
	_assert(g2.get_resource("stone") == 2 and g2.get_resource("ore") == 2,
		"resources survive to_dict/from_dict")

	# P2P merge: higher wins per key (full-balance semantics, like treasury).
	var other := GuildDataScript.new()
	other.add_resource("stone", 6)
	other.add_resource("timber", 1)
	var changed := g2.merge_from(other)
	_assert(changed, "merge with higher/foreign resources reports changed")
	_assert(g2.get_resource("stone") == 6, "merge takes the higher stone (6 > 2)")
	_assert(g2.get_resource("timber") == 1, "merge folds foreign timber")
	_assert(g2.get_resource("ore") == 2, "merge never lowers ore")


# -----------------------------------------------------------------------------
# 2. GuildResourceNode resource_key (stone/timber -> pool; empty -> treasury)
# -----------------------------------------------------------------------------
static func _test_resource_node_keys() -> void:
	print("--- T2 GuildResourceNode resource_key routing ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	# Use a scratch guild so we never touch the player's real one.
	var gid := make_guild_id("rz_test", "Resource Zone Test")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Resource Zone Test"
	g_mgr.current = g

	var n_stone := GuildResourceNode.new()
	n_stone.name = "StoneTest"
	n_stone.resource_key = "stone"
	n_stone.resource_label = "Stone"
	n_stone.yield_amount = 25
	root.add_child(n_stone)
	n_stone._on_interacted(n_stone)
	_assert(g_mgr.current.get_resource("stone") == 25, "stone chop banks 25 to the pool")
	_assert(not n_stone.is_active(), "stone node depletes after harvest")
	n_stone.queue_free()

	var n_timber := GuildResourceNode.new()
	n_timber.name = "TimberTest"
	n_timber.resource_key = "timber"
	n_timber.resource_label = "Timber"
	n_timber.yield_amount = 20
	root.add_child(n_timber)
	n_timber._on_interacted(n_timber)
	_assert(g_mgr.current.get_resource("timber") == 20, "timber chop banks 20 to the pool")
	n_timber.queue_free()

	# Cloth (ruin salvage): same node pattern, resource_key="cloth".
	var n_cloth := GuildResourceNode.new()
	n_cloth.name = "ClothTest"
	n_cloth.resource_key = "cloth"
	n_cloth.resource_label = "Cloth"
	n_cloth.yield_amount = 15
	root.add_child(n_cloth)
	n_cloth._on_interacted(n_cloth)
	_assert(g_mgr.current.get_resource("cloth") == 15, "ruin salvage banks 15 cloth to the pool")
	n_cloth.queue_free()

	# Legacy: no resource_key -> treasury (back-compat with the shipped nodes).
	var n_legacy := GuildResourceNode.new()
	n_legacy.name = "LegacyTest"
	n_legacy.yield_amount = 50
	root.add_child(n_legacy)
	var treasury_before: int = g_mgr.current.treasury
	n_legacy._on_interacted(n_legacy)
	_assert(g_mgr.current.treasury == treasury_before + 50, "no-key node still feeds treasury")
	n_legacy.queue_free()

	g_mgr.current = null


# -----------------------------------------------------------------------------
# 3. Dig-gauge harvest override (default bricks vs zone handler -> Ore)
# -----------------------------------------------------------------------------
static func _test_dig_harvest_override() -> void:
	print("--- T3 dig harvest: default wallet-brick vs handler -> guild Ore ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(gm != null and gm.wallet != null, "GameManager + wallet reachable")
	if gm == null or gm.wallet == null:
		return
	var bricks_before: int = gm.wallet.bricks

	# Default: full gauge harvests a Brick into the personal wallet (regression).
	var p := ProtagonistScript.new()
	p.is_delving = true
	root.add_child(p)
	p._add_dig_distance(10.0)
	_assert(p.dig_fill >= 1.0, "10m delved fills the gauge")
	_assert(p._try_harvest_brick(), "default harvest succeeds on a full gauge")
	_assert(gm.wallet.bricks == bricks_before + 1, "default harvest banks a personal-wallet Brick")

	# Handler set (the zone wires this): harvest routes to Ore in the guild pool.
	var gid := make_guild_id("rz_test2", "Ore Zone Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Ore Zone Guild"
	g_mgr.current = g
	var handler_called := [false]
	p.dig_harvest_handler = func() -> bool:
		handler_called[0] = true
		g_mgr.add_resource("ore", 1)
		return true
	p._add_dig_distance(10.0)
	var ok := p._try_harvest_brick()
	_assert(ok and handler_called[0], "handler harvest succeeds and is invoked")
	_assert(g.get_resource("ore") == 1, "handler banked 1 Ore to the guild pool")
	_assert(gm.wallet.bricks == bricks_before + 1, "personal-wallet Bricks untouched by handler harvest")

	# Handler returning false = harvest fails, gauge stays full.
	p.dig_harvest_handler = func() -> bool: return false
	p._add_dig_distance(0.0)
	var before_fill: float = p.dig_fill
	# (gauge is 0 after a successful harvest; fill it again to test the refusal)
	p._add_dig_distance(10.0)
	_assert(not p._try_harvest_brick(), "handler refusal fails the harvest")
	_assert(absf(p.dig_fill - 1.0) < 0.001, "gauge stays full after a refused harvest")

	p.queue_free()
	gm.wallet.bricks = bricks_before
	g_mgr.current = null


# -----------------------------------------------------------------------------
# 4. GuildBuilder mixed costs (wall/planter/lamp + floor regression)
# -----------------------------------------------------------------------------
static func _test_builder_mixed_costs() -> void:
	print("--- T4 GuildBuilder mixed BUILD_PIECES costs ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(gm != null and gm.wallet != null, "GameManager + wallet reachable")
	if gm == null or gm.wallet == null:
		return
	var gid := make_guild_id("rz_test3", "Build Cost Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Build Cost Guild"
	g_mgr.current = g

	var b := GuildBuilderScript.new()
	var stage := Node3D.new()
	stage.name = "World3DStage"
	root.add_child(stage)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 10, 20)
	stage.add_child(cam)
	cam.look_at(Vector3(0, 0, 0), Vector3(0, 1, 0))
	var vp := SubViewport.new()
	root.add_child(vp)
	b.bind(stage, cam, vp, "rz_build_costs", [])
	_assert(b.BUILD_PIECES.get("wall", {}).get("costs", {}).get("stone", 0) == 2,
		"wall costs 2 Stone in the shared pool")
	_assert(b.BUILD_PIECES.get("planter", {}).get("costs", {}).get("timber", 0) == 1,
		"planter costs 1 Timber")
	_assert(b.BUILD_PIECES.get("lamp", {}).get("costs", {}).get("ore", 0) == 1,
		"lamp costs 1 Ore")

	# Wall: rejected when the guild pool is short.
	g.add_resource("stone", 1)
	b.enter_build_mode("wall")
	var node_none := b.confirm_placement_at(Vector3(10, 0, 10))
	_assert(node_none == null, "wall rejected with 1 stone (needs 2)")
	_assert(g.get_resource("stone") == 1, "no stone spent on rejected wall")
	# Wall: succeeds when funded, and spends atomically.
	g.add_resource("stone", 1)
	var node_ok := b.confirm_placement_at(Vector3(10, 0, 10))
	_assert(node_ok != null, "wall placed with 2 stone")
	_assert(g.get_resource("stone") == 0, "wall consumed both stone")
	# Planter: timber-gated.
	b.enter_build_mode("planter")
	_assert(b.confirm_placement_at(Vector3(14, 0, 10)) == null, "planter rejected with 0 timber")
	g.add_resource("timber", 1)
	_assert(b.confirm_placement_at(Vector3(14, 0, 10)) != null, "planter placed with 1 timber")
	_assert(g.get_resource("timber") == 0, "planter consumed the timber")
	# Lamp: ore-gated.
	b.enter_build_mode("lamp")
	_assert(b.confirm_placement_at(Vector3(18, 0, 10)) == null, "lamp rejected with 0 ore")
	g.add_resource("ore", 1)
	_assert(b.confirm_placement_at(Vector3(18, 0, 10)) != null, "lamp placed with 1 ore")
	_assert(g.get_resource("ore") == 0, "lamp consumed the ore")
	# Banner: cloth-gated (ruin salvage).
	b.enter_build_mode("banner")
	_assert(b.confirm_placement_at(Vector3(20, 0, 10)) == null, "banner rejected with 0 cloth")
	g.add_resource("cloth", 1)
	_assert(b.confirm_placement_at(Vector3(20, 0, 10)) != null, "banner placed with 1 cloth")
	_assert(g.get_resource("cloth") == 0, "banner consumed the cloth")
	# Floor: still personal-wallet Floor pieces (regression).
	gm.wallet.floor_pieces = 0
	b.enter_build_mode("floor")
	_assert(b.confirm_placement_at(Vector3(22, 0, 10)) == null, "floor rejected with 0 Floor pieces")
	gm.wallet.floor_pieces = 1
	_assert(b.confirm_placement_at(Vector3(22, 0, 10)) != null, "floor placed with 1 Floor piece")
	_assert(gm.wallet.floor_pieces == 0, "floor consumed the Floor piece")

	b.queue_free()
	stage.queue_free()
	vp.queue_free()
	g_mgr.current = null
	var save_path := "user://guild_buildings_%s.save" % "rz_build_costs"
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)


# -----------------------------------------------------------------------------
# 5. GuildPlotExpander: escalating tiers, affordability, spend, persistence
# -----------------------------------------------------------------------------
static func _test_plot_expansion_tiers() -> void:
	print("--- T5 GuildPlotExpander: 2 escalating tiers ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_test4", "Plot Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Plot Guild"
	g_mgr.current = g

	_assert(GuildPlotExpander.load_tier(gid) == 0, "fresh guild starts at tier 0")
	_assert(GuildPlotExpander.MAX_TIER == 2, "first slice ships exactly 2 tiers")
	var t1: Dictionary = GuildPlotExpander.PLOT_TIERS[0]
	var t2: Dictionary = GuildPlotExpander.PLOT_TIERS[1]
	_assert(int(t2["treasury"]) > int(t1["treasury"]), "tier 2 costs strictly more treasury than tier 1")
	_assert(GuildPlotExpander.tier_spec(0)["build_half_x"] == 38.0, "tier 0 build bounds = shipped default")

	var expander := GuildPlotExpander.new()
	root.add_child(expander)
	var emitted: Array = []
	expander.plot_expanded.connect(func(t): emitted.append(t))

	# Tier 0 -> 1: underfunded rejected, nothing spent.
	g.treasury = 100  # needs 150
	g.add_resource("stone", 4)
	expander._on_interacted(expander)
	_assert(emitted.is_empty(), "underfunded expansion emits nothing")
	_assert(g.treasury == 100 and g.get_resource("stone") == 4, "underfunded attempt spends nothing")
	_assert(GuildPlotExpander.load_tier(gid) == 0, "tier unchanged after underfunded attempt")

	# Funded: spends treasury + stone, bumps tier, persists, emits.
	g.treasury = 150
	expander._on_interacted(expander)
	_assert(emitted.size() == 1 and emitted[0] == 1, "expansion emits tier 1")
	_assert(g.treasury == 0, "tier 1 spent the 150 treasury")
	_assert(g.get_resource("stone") == 0, "tier 1 spent the 4 stone")
	_assert(GuildPlotExpander.load_tier(gid) == 1, "tier 1 persisted")
	_assert(GuildPlotExpander.tier_spec(1)["build_half_x"] == 48.0, "tier 1 expands build bounds to 48")

	# Tier 1 -> 2: escalation (350 treasury + 10 stone + 4 ore).
	g.treasury = 350
	g.add_resource("stone", 10)
	g.add_resource("ore", 4)
	expander._on_interacted(expander)
	_assert(emitted.size() == 2 and emitted[2 - 1] == 2, "expansion emits tier 2")
	_assert(g.treasury == 0 and g.get_resource("stone") == 0 and g.get_resource("ore") == 0,
		"tier 2 spent treasury + stone + ore")
	_assert(GuildPlotExpander.load_tier(gid) == 2, "tier 2 persisted")
	_assert(GuildPlotExpander.tier_spec(2)["build_half_x"] == 58.0, "tier 2 expands build bounds to 58")

	# Max tier guard: further expansion is a no-op hint.
	expander._on_interacted(expander)
	_assert(emitted.size() == 2, "no emission past max tier")
	_assert(GuildPlotExpander.load_tier(gid) == 2, "tier stays 2 at max")

	expander.queue_free()
	g_mgr.current = null
	if FileAccess.file_exists("user://guild_plot_%s.save" % gid):
		DirAccess.remove_absolute("user://guild_plot_%s.save" % gid)


# -----------------------------------------------------------------------------
# 6. Scene wiring (zone loads, portal/return constants resolve)
# -----------------------------------------------------------------------------
static func _test_scene_wiring() -> void:
	print("--- T6 Resource Zone scene + portal wiring ---")
	var zone_scene: PackedScene = load("res://scenes/world/guild_resource_zone.tscn")
	_assert(zone_scene != null, "guild_resource_zone.tscn loads")
	_assert(ResourceLoader.exists("res://scenes/world/guild_house.tscn"), "guild_house.tscn exists for the return path")
	var portal_script = load("res://scripts/world/guild_resource_zone_portal.gd")
	_assert(portal_script != null, "resource zone portal script loads")
	_assert(portal_script.RESOURCE_ZONE_SCENE == "res://scenes/world/guild_resource_zone.tscn",
		"portal targets the zone scene")
	var return_script = load("res://scripts/world/guild_zone_return_portal.gd")
	_assert(return_script != null, "zone return portal script loads")
	_assert(return_script.GUILD_HOUSE_SCENE == "res://scenes/world/guild_house.tscn",
		"return portal targets the guild house")


# -----------------------------------------------------------------------------
# 7. Timed respawn (per guild, persisted across sessions)
# -----------------------------------------------------------------------------
static func _test_node_respawn() -> void:
	print("--- T7 GuildResourceNode timed respawn ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_respawn", "Respawn Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Respawn Guild"
	g_mgr.current = g

	# Harvest a node: it depletes AND schedules a respawn in the future.
	var n := GuildResourceNode.new()
	n.name = "RespawnStone"
	n.resource_key = "stone"
	n.resource_label = "Stone"
	n.yield_amount = 25
	n.respawn_minutes = 5.0
	# Set a respawn far in the past BEFORE _ready -> the node restores itself.
	GuildResourceNode.set_respawn_at(gid, "RespawnStone", Time.get_unix_time_from_system() - 60.0)
	root.add_child(n)
	_assert(n.enabled, "expired respawn restores the node on ready")
	GuildResourceNode.clear_respawn_at(gid, "RespawnStone")

	# Fresh node, then harvest: depletes + writes a future respawn timestamp.
	var n2 := GuildResourceNode.new()
	n2.name = "RespawnTimber"
	n2.resource_key = "timber"
	n2.resource_label = "Timber"
	n2.yield_amount = 20
	n2.respawn_minutes = 5.0
	root.add_child(n2)
	n2._on_interacted(n2)
	_assert(not n2.is_active(), "harvest depletes the node")
	var due: float = GuildResourceNode.get_respawn_at(gid, "RespawnTimber")
	_assert(due > Time.get_unix_time_from_system(), "respawn timestamp is in the future")

	# Reload simulation: remove the live instance (a scene reload has no
	# duplicate sibling), then a fresh node with a future timestamp stays
	# depleted until the cooldown passes.
	root.remove_child(n2)
	n2.free()
	var n3 := GuildResourceNode.new()
	n3.name = "RespawnTimber"
	n3.resource_key = "timber"
	n3.resource_label = "Timber"
	n3.yield_amount = 20
	n3.respawn_minutes = 5.0
	root.add_child(n3)
	_assert(not n3.is_active(), "cooling-down node stays depleted across a reload")

	# Expire the cooldown (backdate the save): the node's periodic check flips
	# it back live mid-session.
	root.remove_child(n3)
	n3.free()
	GuildResourceNode.set_respawn_at(gid, "RespawnTimber", Time.get_unix_time_from_system() - 1.0)
	var n4 := GuildResourceNode.new()
	n4.name = "RespawnTimber"
	n4.resource_key = "timber"
	n4.resource_label = "Timber"
	n4.yield_amount = 20
	n4.respawn_minutes = 5.0
	root.add_child(n4)
	# Simulate an in-session respawn: the fresh load kept it depleted while the
	# cooldown ran; the expired save re-enables it on the periodic check.
	n4._apply_respawn_state()
	_assert(n4.is_active(), "expired cooldown restores the node mid-session")
	_assert(GuildResourceNode.get_respawn_at(gid, "RespawnTimber") == 0.0,
		"respawn entry clears after it fires")

	root.remove_child(n)
	n.free()
	root.remove_child(n4)
	n4.free()
	g_mgr.current = null


# -----------------------------------------------------------------------------
# 8. Guild commission board (quest hook)
# -----------------------------------------------------------------------------
static func _test_commission_board() -> void:
	print("--- T8 guild commission board ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_board", "Board Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Board Guild"
	g_mgr.current = g

	# Fresh state: no active commission.
	var active := GuildCommissionBoard.get_active_commission(gid)
	_assert(active.is_empty(), "no commission active for a fresh guild")

	# Interact starts a commission (deterministic cycle from stone).
	var board := GuildCommissionBoard.new()
	board.name = "CommissionBoard"
	root.add_child(board)
	board._on_interacted(board)
	active = GuildCommissionBoard.get_active_commission(gid)
	_assert(not active.is_empty(), "interact starts a commission")
	var key: String = active.get("resource_key", "")
	_assert(key != "", "commission targets a real resource")
	var target: int = active.get("target", 0)
	_assert(target > 0, "commission has a target")

	# Underfunded: still active.
	board._on_interacted(board)
	_assert(not GuildCommissionBoard.get_active_commission(gid).is_empty(),
		"underfunded commission stays active")

	# Fund the stockpile -> the next check completes it and pays the treasury.
	var treasury_before: int = g_mgr.current.treasury
	g_mgr.add_resource(key, target)
	board._on_interacted(board)
	_assert(GuildCommissionBoard.get_active_commission(gid).is_empty(),
		"funded commission completes and clears")
	_assert(g_mgr.current.treasury > treasury_before,
		"completion pays the guild treasury")

	# Completing again starts the NEXT commission in the cycle (timber).
	board._on_interacted(board)
	active = GuildCommissionBoard.get_active_commission(gid)
	_assert(not active.is_empty(), "completing one rolls the next commission")
	_assert(active.get("resource_key", "") != key, "next commission differs from the last")

	# Static complete helper pays + clears (test path).
	var reward := GuildCommissionBoard.complete_commission(gid)
	_assert(reward > 0, "complete_commission pays a reward")
	_assert(GuildCommissionBoard.get_active_commission(gid).is_empty(),
		"complete_commission clears the active state")

	board.queue_free()
	g_mgr.current = null
	# Clean the commission save so later suites start fresh.
	var cpath := "user://guild_commission_%s.save" % gid
	if FileAccess.file_exists(cpath):
		DirAccess.remove_absolute(cpath)


# -----------------------------------------------------------------------------
# 9. Commission board P2P concurrency: two members, one reward
# -----------------------------------------------------------------------------
static func _test_commission_concurrency() -> void:
	print("--- T9 commission board P2P concurrency ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_conc", "Concurrent Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "Concurrent Guild"
	g_mgr.current = g
	var cpath := "user://guild_commission_%s.save" % gid

	# Member A takes the commission, funds the stockpile, completes it.
	var board_a := GuildCommissionBoard.new()
	board_a.name = "BoardA"
	root.add_child(board_a)
	board_a._on_interacted(board_a)
	var active := GuildCommissionBoard.get_active_commission(gid)
	var key: String = active.get("resource_key", "")
	_assert(key != "", "A takes a commission")
	var target: int = active.get("target", 0)
	g_mgr.add_resource(key, target)
	var treasury_before: int = g_mgr.current.treasury
	board_a._on_interacted(board_a)
	_assert(g_mgr.current.treasury == treasury_before + int(GuildCommissionBoard.COMMISSIONS[key]["reward"]),
		"A completes and collects the reward once")
	_assert(g_mgr.is_commission_completed(key), "completion lands in the shared ledger")
	board_a.queue_free()

	# Member B (separate peer view) still has the SAME commission active in
	# their local save — but the ledger has already claimed it.
	var g_peer := GuildDataScript.new()
	g_peer.guild_id = gid
	g_peer.name = "Concurrent Guild"
	g_peer.from_dict(g_mgr.current.to_dict())
	g_mgr.current = g_peer
	var board_b := GuildCommissionBoard.new()
	board_b.name = "BoardB"
	root.add_child(board_b)
	# B's local state is stale-active (as if the merge had not reached B yet).
	GuildCommissionBoard._save_state(gid, {"active": true, "resource_key": key, "target": target, "last_key": key})
	var treasury_b2: int = g_mgr.current.treasury
	board_b._on_interacted(board_b)
	_assert(g_mgr.current.treasury == treasury_b2, "B's duplicate completion pays nothing (ledger claim)")
	_assert(GuildCommissionBoard.get_active_commission(gid).is_empty(),
		"B's stale commission clears without double-paying")
	board_b.queue_free()

	g_mgr.current = null
	if FileAccess.file_exists(cpath):
		DirAccess.remove_absolute(cpath)


# -----------------------------------------------------------------------------
static func _cleanup() -> void:
	var path := "user://player_wallet.save"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	# Any leftover plot/respawn/commission saves from a crashed prior run (the
	# deterministic test guild ids would otherwise reuse stale respawn timers).
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.begins_with("guild_plot_") and fname.ends_with(".save"):
				dir.remove(fname)
			elif fname.begins_with("guild_node_respawn_") and fname.ends_with(".save"):
				dir.remove(fname)
			elif fname.begins_with("guild_commission_") and fname.ends_with(".save"):
				dir.remove(fname)
			fname = dir.get_next()
		dir.list_dir_end()


static func make_guild_id(founder_id: String, guild_name: String) -> String:
	var s := "%s|%s" % [founder_id, guild_name]
	var h := 0x811C9DC5
	for i in s.length():
		h ^= s.unicode_at(i)
		h = (h * 0x01000193) & 0xFFFFFFFF
	return "enc_%08x" % h
