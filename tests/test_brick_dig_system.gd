extends Node

## PHASE 1 — DIG-FOR-BRICKS RESOURCE GATHERING (Style A, run via _live_count_runner)
##
## Proves:
##   1. PlayerWallet brick/floor math: add_bricks accumulates, 4 Bricks auto-combine
##      into 1 Floor piece, spenders gate correctly, and both persist through save/load.
##   2. Protagonist Dig gauge: fills by delved distance (caps at 1.0) and a full gauge
##      harvests into 1 Brick via the PlayerWallet, then resets.
##   3. GuildBuilder "floor" piece: placed from the BUILD_PIECES registry and pays its
##      Floor-piece cost from the wallet; placement is rejected when underfunded.
##
## Tree-chopping / GuildResourceNode (Timber -> guild treasury) is intentionally NOT
## touched here — it is a separate economy by design (see phase report).

const PlayerWalletScript := preload("res://scripts/systems/player_wallet.gd")
const GuildBuilderScript := preload("res://scripts/world/guild_builder.gd")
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
	print("=== CHECKPOINT: PHASE 1 DIG-FOR-BRICKS (wallet / dig gauge / floor piece) ===")
	_test_wallet_bricks_and_floor()
	_test_wallet_save_load()
	await _test_dig_gauge_fill_and_harvest()
	_test_guild_floor_cost()
	_cleanup()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


# -----------------------------------------------------------------------------
# 1. Wallet brick/floor math
# -----------------------------------------------------------------------------
static func _test_wallet_bricks_and_floor() -> void:
	print("--- T1 PlayerWallet bricks + floor auto-combine ---")
	var w: RefCounted = PlayerWalletScript.new()

	# add_bricks accumulates and auto-combines 4 -> 1 Floor.
	w.add_bricks(3)
	_assert(w.bricks == 3 and w.floor_pieces == 0, "3 bricks, no floor yet")
	w.add_bricks(1)  # 4 total -> 1 floor, 0 bricks left
	_assert(w.bricks == 0, "bricks wrap to 0 at 4")
	_assert(w.floor_pieces == 1, "4 bricks auto-combined into 1 floor")
	# Adding 9 -> +2 floors (8) leaving 1 brick.
	w.add_bricks(9)
	_assert(w.floor_pieces == 3, "9 more bricks -> 2 more floors (total 3)")
	_assert(w.bricks == 1, "1 brick remainder after 9 added")

	# Spenders gate correctly.
	_assert(w.spend_bricks(1), "spend 1 brick succeeds")
	_assert(w.bricks == 0, "brick spent to 0")
	_assert(not w.spend_bricks(1), "spend 1 brick when empty fails")
	_assert(w.spend_floor_pieces(3), "spend 3 floors succeeds")
	_assert(w.floor_pieces == 0, "floors spent to 0")
	_assert(not w.spend_floor_pieces(1), "spend 1 floor when empty fails")

	# add_bricks(<=0) is a no-op (does not go negative / does not convert).
	var before: int = w.bricks
	w.add_bricks(0)
	w.add_bricks(-5)
	_assert(w.bricks == before, "add_bricks <= 0 is a no-op")


# -----------------------------------------------------------------------------
# 2. Persist bricks + floor_pieces through save/load
# -----------------------------------------------------------------------------
static func _test_wallet_save_load() -> void:
	print("--- T2 PlayerWallet save/load round-trips bricks + floor_pieces ---")
	var path := "user://player_wallet.save"
	# Start from a clean slate so the round-trip is deterministic.
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var w: RefCounted = PlayerWalletScript.new()
	w.add_bricks(11)          # -> 2 floors, 3 bricks
	_assert(w.floor_pieces == 2 and w.bricks == 3, "pre-save state: 2 floors / 3 bricks")
	w.save_progress()

	var w2: RefCounted = PlayerWalletScript.new()
	w2.load_progress()
	_assert(w2.bricks == 3, "bricks restored after load (got %d)" % w2.bricks)
	_assert(w2.floor_pieces == 2, "floor_pieces restored after load (got %d)" % w2.floor_pieces)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# -----------------------------------------------------------------------------
# 3. Protagonist Dig gauge: fills by distance, harvests into a Brick
# -----------------------------------------------------------------------------
static func _test_dig_gauge_fill_and_harvest() -> void:
	print("--- T3 Protagonist Dig gauge fill + harvest ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	_assert(gm != null and gm.wallet != null, "GameManager + wallet reachable for harvest test")
	if gm == null or gm.wallet == null:
		return

	# Snapshot wallet so this suite does not pollute other suites' counts.
	var bricks_before: int = gm.wallet.bricks
	var floors_before: int = gm.wallet.floor_pieces

	var p := ProtagonistScript.new()
	p.is_delving = true
	root.add_child(p)
	# _ready runs synchronously on add_child; no await needed for the gauge math.

	# Fill by distance: DIG_FILL_PER_METER = 0.1 -> 5m = 0.5, +5m = 1.0 (cap), +5m no-op.
	p._add_dig_distance(5.0)
	_assert(absf(p.dig_fill - 0.5) < 0.001, "5m delved -> 0.5 gauge (got %.2f)" % p.dig_fill)
	p._add_dig_distance(5.0)
	_assert(absf(p.dig_fill - 1.0) < 0.001, "another 5m -> full gauge (got %.2f)" % p.dig_fill)
	p._add_dig_distance(5.0)
	_assert(absf(p.dig_fill - 1.0) < 0.001, "gauge caps at 1.0 (got %.2f)" % p.dig_fill)

	# Harvest a full gauge -> +1 Brick via the wallet, gauge resets.
	var harvested := p._try_harvest_brick()
	_assert(harvested, "harvest succeeds on a full gauge")
	_assert(absf(p.dig_fill) < 0.001, "gauge resets to 0 after harvest")
	_assert(gm.wallet.bricks == bricks_before + 1, "wallet gained exactly 1 brick")

	# A second harvest with an empty (reset) gauge must fail.
	var harvested_again := p._try_harvest_brick()
	_assert(not harvested_again, "harvest fails on a non-full gauge")
	_assert(gm.wallet.bricks == bricks_before + 1, "no extra brick from empty-gauge harvest")

	# Restore wallet snapshot.
	gm.wallet.bricks = bricks_before
	gm.wallet.floor_pieces = floors_before
	p.queue_free()


# -----------------------------------------------------------------------------
# 4. GuildBuilder "floor" piece pays its Floor-piece cost
# -----------------------------------------------------------------------------
static func _test_guild_floor_cost() -> void:
	print("--- T4 GuildBuilder 'floor' piece cost-gated by Floor pieces ---")
	var root: Node = Engine.get_main_loop().root
	var gm: Node = root.get_node_or_null("GameManager")
	_assert(gm != null and gm.wallet != null, "GameManager + wallet reachable for cost test")
	if gm == null or gm.wallet == null:
		return

	var floors_before: int = gm.wallet.floor_pieces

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
	b.bind(stage, cam, vp, "tg_brick_floor", [])
	_assert(b.get_piece_ids().has("floor"), "'floor' is a registered BUILD_PIECES entry")

	# No Floor pieces -> placement rejected.
	gm.wallet.floor_pieces = 0
	b.enter_build_mode("floor")
	var node_none := b.confirm_placement_at(Vector3(10, 0, 10))
	_assert(node_none == null, "floor placement rejected when 0 Floor pieces")
	_assert(gm.wallet.floor_pieces == 0, "no Floor piece spent on rejected placement")

	# 1 Floor piece -> placement succeeds and consumes it.
	gm.wallet.floor_pieces = 1
	var node_ok := b.confirm_placement_at(Vector3(10, 0, 10))
	_assert(node_ok != null, "floor placement succeeds with 1 Floor piece")
	_assert(gm.wallet.floor_pieces == 0, "1 Floor piece consumed on placement")

	# Existing free pieces (no cost) are unaffected. ('wall' and 'banner' are NO
	# LONGER free — Phase 2 gave wall {stone: 2} and banner {cloth: 1} guild-pool
	# costs — so bench, a true no-cost piece, stands in for the "free pieces stay
	# free" assertion.)
	b.enter_build_mode("bench")
	var node_wall := b.confirm_placement_at(Vector3(-12, 0, 5))
	_assert(node_wall != null, "cost-free 'bench' placement still succeeds")
	_assert(gm.wallet.floor_pieces == 0, "bench placement does not touch Floor pieces")

	gm.wallet.floor_pieces = floors_before
	b.queue_free()
	stage.queue_free()
	vp.queue_free()
	# Cleanup the per-guild save so the test is deterministic across runs.
	var save_path := "user://guild_buildings_%s.save" % "tg_brick_floor"
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)


static func _cleanup() -> void:
	var path := "user://player_wallet.save"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
