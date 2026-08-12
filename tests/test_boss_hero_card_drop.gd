extends SceneTree

# SECTION 17.4 — Boss monster -> complete hero card (bypass fusion).
#
# Verifies the final missing piece of Shard & Fusion: a BOSS kill can drop a
# complete hero card directly, without the 3-shard fusion step. Covers:
#   - RewardManager.roll_kill_drop emits hero_card_id/element on a boss roll
#     (chance-gated, deterministic via injected RNG), never on a normal kill.
#   - RewardManager.get_boss_drop resolves a deterministic, element-aligned
#     hero per region (the "targeted hunt" drop table, doc §17.3/§17.4).
#   - ProgressionManager.grant_boss_hero_card grants the hero WITHOUT spending
#     shards (the fusion bypass) and reports a dupe on an already-owned hero.
#   - The combat reward wiring (CombatManager._grant_rewards) grants the dropped
#     card and converts a dupe to shards ("no dead loot").
#
# Pure logic + a scripted shard wallet; no autoloads required.

const RewardManager = preload("res://scripts/systems/reward_manager.gd")
const ProgressionManager = preload("res://scripts/systems/progression_manager.gd")
const PlayerWallet = preload("res://scripts/systems/player_wallet.gd")

static var _passed: int = 0
static var _failed: int = 0

# Deterministic RNG (duck-typed: randf()). roll_kill_drop draws material, then
# cosmetic, then (boss only) the hero-card roll. We script exactly that sequence.
class ScriptedRNG:
	extends RefCounted
	var _queue: Array = []
	func push(values: Array) -> void:
		_queue.append_array(values)
	func randf() -> float:
		if _queue.is_empty():
			return 0.0
		return _queue.pop_front()

func _init():
	run_all_tests()
	print()
	print("=== BOSS HERO-CARD DROP SUMMARY ===")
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
	print("=== LIVE BOSS HERO-CARD DROP (Section 17.4) ===")
	test_boss_drop_includes_hero_card()
	test_normal_kill_never_drops_hero_card()
	test_boss_drop_can_miss_chance()
	test_get_boss_drop_table_is_element_aligned()
	test_grant_bypasses_fusion()
	test_grant_reports_dupe()
	test_wiring_grants_and_dupes_to_shards()

# region -> {hero_id, element} the boss there should drop.
static func _boss_drop(region: String) -> Dictionary:
	return RewardManager.get_boss_drop(region)

static func test_boss_drop_includes_hero_card() -> void:
	print("\n--- Boss kill can drop a complete hero card ---")
	var drop: Dictionary = RewardManager.get_boss_drop("emberhold")
	var rng := ScriptedRNG.new()
	# material miss, cosmetic miss, hero roll succeeds (< BOSS_HERO_DROP_CHANCE 0.25).
	rng.push([0.99, 0.99, 0.05])
	var res: Dictionary = RewardManager.roll_kill_drop(
		"emberhold", true, 1.0, [50], rng, {}, drop["hero_id"], int(drop["element"]))
	_assert(res.get("hero_card_id", "") == "hero_ignis", "boss drop carries hero_card_id (got '%s')" % res.get("hero_card_id", ""))
	_assert(int(res.get("hero_card_element", -2)) == ElementData.Element.PYRE, "hero_card_element is PYRE")

static func test_normal_kill_never_drops_hero_card() -> void:
	print("\n--- Normal kill never drops a hero card ---")
	var drop: Dictionary = RewardManager.get_boss_drop("emberhold")
	var rng := ScriptedRNG.new()
	rng.push([0.99, 0.99, 0.01])  # would succeed if it were a boss
	var res: Dictionary = RewardManager.roll_kill_drop(
		"emberhold", false, 1.0, [50], rng, {}, drop["hero_id"], int(drop["element"]))
	_assert(res.get("hero_card_id", "") == "", "normal kill hero_card_id is empty")

static func test_boss_drop_can_miss_chance() -> void:
	print("\n--- Boss hero-card drop is chance-gated (can miss) ---")
	var drop: Dictionary = RewardManager.get_boss_drop("stonewarren")
	var rng := ScriptedRNG.new()
	rng.push([0.99, 0.99, 0.99])  # hero roll >= 0.25 -> no drop
	var res: Dictionary = RewardManager.roll_kill_drop(
		"stonewarren", true, 1.0, [50], rng, {}, drop["hero_id"], int(drop["element"]))
	_assert(res.get("hero_card_id", "") == "", "boss hero-card roll can miss (no drop this kill)")

static func test_get_boss_drop_table_is_element_aligned() -> void:
	print("\n--- Boss drop table is deterministic + element-aligned ---")
	var cases: Array = [
		["emberhold", "hero_ignis", ElementData.Element.PYRE],
		["mirrorfen", "hero_marina", ElementData.Element.AQUA],
		["stonewarren", "hero_stone", ElementData.Element.TERRA],
		["kitehollow", "hero_zephyr", ElementData.Element.VENTUS],
		["voltspire", "hero_volt", ElementData.Element.FULMEN],
		["dawnvault", "hero_dawn", ElementData.Element.LUX],
		["shadow_abyss", "hero_shade", ElementData.Element.UMBRA],
		["frozen_peaks", "hero_frost", ElementData.Element.GLACIES],
		["sona_valley", "hero_harmonist", ElementData.Element.SONA],
		["aether_gateway", "hero_void", ElementData.Element.AETHER]
	]
	for c in cases:
		var region: String = c[0]
		var expected_hero: String = c[1]
		var expected_elem: int = c[2]
		var d: Dictionary = _boss_drop(region)
		_assert(d.get("hero_id", "") == expected_hero, "%s boss hero = %s" % [region, expected_hero])
		_assert(int(d.get("element", -1)) == expected_elem, "%s boss element aligned" % region)
	# Element-less region still resolves via the explicit table.
	var wilds: Dictionary = _boss_drop("hollow_wilds")
	_assert(wilds.get("hero_id", "") == "hero_boulderheart", "hollow_wilds resolves a themed hero")

static func test_grant_bypasses_fusion() -> void:
	print("\n--- Boss hero grant bypasses fusion (no shards spent) ---")
	var p := ProgressionManager.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend(e, n)
	_assert(not p.is_hero_owned("hero_ignis"), "hero not owned before boss grant")
	var res: Dictionary = p.grant_boss_hero_card("hero_ignis", ElementData.Element.PYRE)
	_assert(res.get("newly_owned", false), "grant reports newly_owned")
	_assert(p.is_hero_owned("hero_ignis"), "hero marked owned after boss grant")
	_assert(p.get_hero_star("hero_ignis") == 1, "boss-granted hero starts at ★1")
	_assert(wallet.spent_log.is_empty(), "boss grant spent NO shards (fusion bypass)")

static func test_grant_reports_dupe() -> void:
	print("\n--- Boss hero grant reports a dupe on already-owned hero ---")
	var p := ProgressionManager.new()
	var wallet := ScriptedShards.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend(e, n)
	p.grant_boss_hero_card("hero_ignis", ElementData.Element.PYRE)
	var res: Dictionary = p.grant_boss_hero_card("hero_ignis", ElementData.Element.PYRE)
	_assert(not res.get("newly_owned", true), "second grant reports NOT newly_owned (dupe)")
	_assert(p.is_hero_owned("hero_ignis"), "hero still owned after dupe attempt")

static func test_wiring_grants_and_dupes_to_shards() -> void:
	print("\n--- Combat reward wiring: grant card, dupe converts to shards ---")
	var wallet := PlayerWallet.new()
	var p := ProgressionManager.new()
	p.spend_shards_callback = func(e: int, n: int) -> bool: return wallet.spend_shard(e, n)
	var region: String = "emberhold"
	var boss: Dictionary = _boss_drop(region)
	# First boss kill: hero drop succeeds.
	var rng := ScriptedRNG.new()
	rng.push([0.99, 0.99, 0.05])
	var drop: Dictionary = RewardManager.roll_kill_drop(
		region, true, 1.0, [50], rng, {}, boss["hero_id"], int(boss["element"]))
	wallet.apply_drop(drop)
	_assert(drop.get("hero_card_id", "") != "", "boss drop produced a hero card")
	if not drop.get("hero_card_id", "").is_empty():
		var res: Dictionary = p.grant_boss_hero_card(drop["hero_card_id"], int(drop.get("hero_card_element", -1)))
		if not res.get("newly_owned", false):
			var elem: int = int(drop.get("hero_card_element", -1))
			if elem >= 0:
				wallet.apply_drop({"shard_element": elem, "shard_count": p.fusion_cost()})
	_assert(p.is_hero_owned("hero_ignis"), "first boss kill grants the hero")
	# A boss kill also drops its normal 2-element shard bonus, so a fresh grant
	# adds 2 shards (NOT the fusion cost — the grant itself spends nothing).
	var shards_after_first: int = wallet.get_shard(ElementData.Element.PYRE)
	_assert(shards_after_first == 2, "fresh grant adds only the boss shard bonus, not fusion shards (got %d)" % shards_after_first)
	# Second boss kill of the SAME hero: dupe -> converted to 3 shards.
	var rng2 := ScriptedRNG.new()
	rng2.push([0.99, 0.99, 0.05])
	var drop2: Dictionary = RewardManager.roll_kill_drop(
		region, true, 1.0, [50], rng2, {}, boss["hero_id"], int(boss["element"]))
	wallet.apply_drop(drop2)
	var res2: Dictionary = p.grant_boss_hero_card(drop2["hero_card_id"], int(drop2.get("hero_card_element", -1)))
	if not res2.get("newly_owned", false):
		var elem2: int = int(drop2.get("hero_card_element", -1))
		if elem2 >= 0:
			wallet.apply_drop({"shard_element": elem2, "shard_count": p.fusion_cost()})
	_assert(not res2.get("newly_owned", true), "duplicate boss card detected")
	# Delta from the dupe kill = 2 (boss shard bonus) + 3 (dupe->shard conversion).
	var delta: int = wallet.get_shard(ElementData.Element.PYRE) - shards_after_first
	_assert(delta == 5, "dupe kill adds 2 boss-bonus + 3 conversion = 5 shards (got %d)" % delta)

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
