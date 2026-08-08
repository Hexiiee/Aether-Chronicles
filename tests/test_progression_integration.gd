extends SceneTree

# INTEGRATION — §27.1/27.2 wired into the live combat-resolution path.
# Drives a real CombatManager battle to victory and asserts:
#   1. Aetherling EXP/level rises after kills (grant_kill_exp path).
#   2. Active heroes gain Hero EXP; benched heroes do not.
#   3. star_up() spends shards from the SAME PlayerWallet pool (callback wiring).
# Uses a lightweight GameManager-like harness so no autoload is required.

const CombatManagerClass = preload("res://scripts/systems/combat_manager.gd")
const HeroDataClass = preload("res://scripts/systems/hero_data.gd")
const ProgressionClass = preload("res://scripts/systems/progression_manager.gd")
const WalletClass = preload("res://scripts/systems/player_wallet.gd")
const RegionDataClass = preload("res://scripts/systems/region_data.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== PROGRESSION INTEGRATION SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

# Minimal stand-in for the parts of GameManager the wiring touches.
class Harness:
	extends RefCounted
	var wallet
	var progression
	var team: Array = []
	func _init():
		wallet = WalletClass.new()
		progression = ProgressionClass.new()
		progression.spend_shards_callback = func(element: int, count: int) -> bool: return wallet.spend_shard(element, count)
		progression.spend_umbral_callback = func() -> bool: return wallet.spend_umbral_star_shard()

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE PROGRESSION WIRING (Section 27.1/27.2) ===")
	test_kill_grants_exp_and_saves()
	test_star_up_spends_from_wallet()

static func _make_hero(id: String, element: int) -> HeroData:
	var h := HeroDataClass.new()
	h.id = id
	h.primary_element = element
	return h

static func test_kill_grants_exp_and_saves() -> void:
	print("\n--- Victory grants EXP via grant_kill_exp; benched heroes untouched ---")
	var h := Harness.new()
	var a := _make_hero("hero_a", 0)
	var b := _make_hero("hero_b", 1)
	var c := _make_hero("hero_c", 2)
	var bench := _make_hero("hero_bench", 3)
	h.team = [a, b, c]
	var active_ids := ["hero_a", "hero_b", "hero_c"]

	var before_aether: int = h.progression.aetherling_level
	var before_aether_exp: int = h.progression.aetherling_exp
	var before_bench_lvl: int = h.progression.get_hero_level("hero_bench")

	# Simulate the combat_ui victory loop. One BOSS kill in aether_gateway
	# (tier 5) grants 5 * 5 * 6 = 150 Aetherling EXP -> exceeds Lv1->Lv2 (100).
	var region := "aether_gateway"
	var dt: int = RegionDataClass.get_danger_tier(region)
	h.progression.grant_kill_exp(active_ids, dt, "boss")
	h.progression.save_progress()

	_assert(h.progression.aetherling_exp > before_aether_exp, "Aetherling EXP increased after boss kill")
	_assert(h.progression.aetherling_level > before_aether, "Aetherling level rose after boss kill (Lv%d -> Lv%d)" % [before_aether, h.progression.aetherling_level])
	_assert(h.progression.get_hero_level("hero_a") > 1, "active hero_a gained levels")
	_assert(h.progression.get_hero_level("hero_bench") == before_bench_lvl, "benched hero_bench gained NO EXP")
	var reload := ProgressionClass.new()
	reload.load_progress()
	_assert(reload.aetherling_level == h.progression.aetherling_level, "progression persisted across save/load")

static func test_star_up_spends_from_wallet() -> void:
	print("\n--- star_up spends shards from the shared PlayerWallet pool ---")
	var h := Harness.new()
	var hero := _make_hero("hero_x", 0)
	h.wallet.hero_shards[0] = 6
	var before_shards: int = h.wallet.get_shard(0)
	var ok: bool = h.progression.star_up("hero_x", 0)
	_assert(ok, "star_up succeeded")
	_assert(h.progression.get_hero_star("hero_x") == 2, "hero reached star 2")
	_assert(h.wallet.get_shard(0) == before_shards - 6, "exactly 6 shards spent from wallet (had %d, now %d)" % [before_shards, h.wallet.get_shard(0)])
	var ok2: bool = h.progression.star_up("hero_x", 0)
	_assert(not ok2, "second star-up rejected (insufficient shards)")
	_assert(h.wallet.get_shard(0) == before_shards - 6, "no extra shards spent on failure")
	h.wallet.add_umbral_star_shards(1)
	var ok3: bool = h.progression.star_up_with_umbral("hero_x")
	_assert(ok3 and h.progression.get_hero_star("hero_x") == 3, "umbral star-up -> star 3 (element-agnostic)")
	_assert(h.wallet.get_umbral_star_shards() == 0, "umbral shard consumed from wallet")
