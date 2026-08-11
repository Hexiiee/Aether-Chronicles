extends SceneTree

# SECTION 17.4 — Shard & Fusion (initial hero unlock).
# Asserts the 3-shard fusion cost, that fusion grants a NEW hero at ★1,
# that re-fusing an owned hero is rejected, that insufficient shards reject
# with NO partial deduction, and that an unwired callback rejects safely.
# Uses a scripted shard wallet so it does not depend on PlayerWallet's save.

const ProgressionClass = preload("res://scripts/systems/progression_manager.gd")

static var _passed: int = 0
static var _failed: int = 0

# Scripted element-locked shard wallet (mirrors PlayerWallet.hero_shards shape).
class ScriptedShards:
	extends RefCounted
	var shards: Dictionary = {}
	var spent_log: Array = []
	func add(element: int, n: int) -> void:
		shards[element] = int(shards.get(element, 0)) + n
	func spend(element: int, n: int) -> bool:
		if int(shards.get(element, 0)) < n:
			return false
		shards[element] -= n
		spent_log.append({"element": element, "n": n})
		return true
	func count(element: int) -> int:
		return int(shards.get(element, 0))

func _init():
	run_all_tests()
	print()
	print("=== SHARD & FUSION SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE SHARD & FUSION (Section 17.4) ===")
	test_fusion_cost_is_three()
	test_fusion_grants_owned_hero_at_star_one()
	test_refuse_already_owned()
	test_insufficient_shards_no_partial_deduction()
	test_unwired_callback_rejects()

static func _build(element: int) -> Array:
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(elem: int, n: int) -> bool: return wallet.spend(elem, n)
	wallet.add(element, 0)
	return [p, wallet]

static func test_fusion_cost_is_three() -> void:
	print("\n--- Fusion cost is 3 element shards (★1 initial unlock) ---")
	var p := ProgressionClass.new()
	_assert(p.fusion_cost() == 3, "fusion_cost() == 3 (got %d)" % p.fusion_cost())

static func test_fusion_grants_owned_hero_at_star_one() -> void:
	print("\n--- Fusion grants a new hero owned at ★1 ---")
	var elem: int = 0  # PYRE
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend(e, n)
	wallet.add(elem, 3)
	_assert(not p.is_hero_owned("hero_ember"), "hero not owned before fusion")
	var ok := p.fuse_hero("hero_ember", elem)
	_assert(ok, "fusion succeeded with exactly 3 shards")
	_assert(p.is_hero_owned("hero_ember"), "hero marked owned after fusion")
	_assert(p.get_hero_star("hero_ember") == 1, "fused hero starts at ★1")
	_assert(wallet.count(elem) == 0, "exactly 3 shards consumed (got %d)" % wallet.count(elem))
	_assert(p.get_owned_heroes().has("hero_ember"), "owned hero appears in get_owned_heroes()")

static func test_refuse_already_owned() -> void:
	print("\n--- Fusing an already-owned hero is rejected ---")
	var elem: int = 0
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend(e, n)
	wallet.add(elem, 6)
	_assert(p.fuse_hero("hero_ember", elem), "first fusion succeeds")
	wallet.add(elem, 3)
	var again := p.fuse_hero("hero_ember", elem)
	_assert(not again, "second fusion of same hero rejected")
	_assert(wallet.count(elem) == 6, "no shards spent on the rejected re-fusion (got %d)" % wallet.count(elem))

static func test_insufficient_shards_no_partial_deduction() -> void:
	print("\n--- Insufficient shards reject with no partial deduction ---")
	var elem: int = 0
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend(e, n)
	wallet.add(elem, 2)  # only 2, need 3
	var ok := p.fuse_hero("hero_ember", elem)
	_assert(not ok, "fusion rejected with only 2 shards")
	_assert(not p.is_hero_owned("hero_ember"), "hero stays unowned on failure")
	_assert(wallet.count(elem) == 2, "no shards spent on failure (still 2)")
	_assert(wallet.spent_log.is_empty(), "spend callback never fired on failure")

static func test_unwired_callback_rejects() -> void:
	print("\n--- Fusion rejects safely when no shard callback is wired ---")
	var p := ProgressionClass.new()
	# No spend_shards_callback assigned.
	_assert(not p.fuse_hero("hero_ember", 0), "fusion rejected with unwired callback")
	_assert(not p.is_hero_owned("hero_ember"), "hero not owned after rejected fusion")
