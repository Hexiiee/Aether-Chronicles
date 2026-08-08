extends SceneTree

# SECTION 27.2 — Hero Star-Up System.
# Asserts per-step shard costs, the MAX_STAR cap, and that insufficient shards
# reject with NO partial deduction. Uses a scripted shard wallet so it does not
# depend on PlayerWallet's save file.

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
	print("=== STAR-UP SUMMARY ===")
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
	print("=== LIVE STAR-UP (Section 27.2) ===")
	test_per_step_shard_costs()
	test_max_star_cap()
	test_insufficient_shards_no_partial_deduction()
	test_umbral_bypasses_element()

static func _build(element: int) -> Array:
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(elem: int, n: int) -> bool: return wallet.spend(elem, n)
	return [p, wallet]

static func test_per_step_shard_costs() -> void:
	print("\n--- Per-step shard costs (6,18,54,162) ---")
	# ★1->★2 = 6, ★2->★3 = 18, ★3->★4 = 54, ★4->★5 = 162 (the 3-shard
	# ★1 fusion is a separate one-time unlock, not a star-up step).
	var expected := [6, 18, 54, 162]
	for star in range(1, ProgressionClass.MAX_STAR):
		var p := ProgressionClass.new()
		_assert(p.star_up_cost(star) == expected[star - 1],
			"cost %d->%d = %d (got %d)" % [star, star + 1, expected[star - 1], p.star_up_cost(star)])
	# At MAX_STAR, cost is -1 (cannot go higher)
	var pm := ProgressionClass.new()
	_assert(pm.star_up_cost(ProgressionClass.MAX_STAR) == -1, "cost at MAX_STAR is -1")

static func test_max_star_cap() -> void:
	print("\n--- Cannot exceed MAX_STAR (5) ---")
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(elem: int, n: int) -> bool: return wallet.spend(elem, n)
	wallet.add(ElementData_sentinel(), 9999)
	# From ★1, exactly 4 star-ups reach ★5 (★1->★2, ★2->★3, ★3->★4, ★4->★5).
	for i in range(4):
		_assert(p.star_up("hero_x", ElementData_sentinel()), "star-up %d succeeded" % (i + 1))
	_assert(p.get_hero_star("hero_x") == ProgressionClass.MAX_STAR, "hero reached MAX_STAR 5")
	_assert(not p.star_up("hero_x", ElementData_sentinel()), "star-up beyond MAX_STAR rejected")

static func test_insufficient_shards_no_partial_deduction() -> void:
	print("\n--- Insufficient shards reject with no partial deduction ---")
	var p := ProgressionClass.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(elem: int, n: int) -> bool: return wallet.spend(elem, n)
	# Only 3 shards: enough for 1->2? No — 1->2 costs 6. So star-up must fail.
	wallet.add(ElementData_sentinel(), 3)
	var ok := p.star_up("hero_y", ElementData_sentinel())
	_assert(not ok, "star-up rejected with insufficient shards")
	_assert(p.get_hero_star("hero_y") == 1, "hero stayed at star 1")
	_assert(wallet.count(ElementData_sentinel()) == 3, "no shards spent on failure (still 3)")
	_assert(wallet.spent_log.is_empty(), "spend callback never fired on failure")

static func test_umbral_bypasses_element() -> void:
	print("\n--- Umbral Star Shard bypasses element match ---")
	var p := ProgressionClass.new()
	var umbral := ScriptedShards.new()
	p.spend_umbral_callback = func() -> bool: return umbral.spend(0, 1)
	umbral.add(0, 1)
	# Hero primary element is PYRE (0), but we only have enough PYRE shards? We
	# use umbral which ignores element: should succeed without element shards.
	_assert(p.star_up_with_umbral("hero_z"), "umbral star-up succeeded")
	_assert(p.get_hero_star("hero_z") == 2, "hero went to star 2 via umbral")
	_assert(umbral.count(0) == 0, "umbral shard consumed")

# Local element sentinel (PYRE = 0) without depending on ElementData globals.
static func ElementData_sentinel() -> int:
	return 0
