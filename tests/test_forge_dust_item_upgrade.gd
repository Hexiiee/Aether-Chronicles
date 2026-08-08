extends SceneTree

# SECTION 27.3 (Item Tier Upgrades) + 27.4 (Forge Dust drops).
# Asserts each of the 8 merge steps' dust costs, mismatched-tier rejection,
# insufficient-dust no-consumption, and Forge Dust drop ranges per monster type.

const GearItemClass = preload("res://scripts/systems/gear_item.gd")
const ForgeManagerClass = preload("res://scripts/systems/forge_manager.gd")
const WalletClass = preload("res://scripts/systems/player_wallet.gd")
const RewardManagerClass = preload("res://scripts/systems/reward_manager.gd")
const RegionDataClass = preload("res://scripts/systems/region_data.gd")

static var _passed: int = 0
static var _failed: int = 0

class ScriptedRNG:
	extends RefCounted
	var _queue: Array = []
	func push(values: Array) -> void:
		_queue.append_array(values)
	func randf() -> float:
		if _queue.is_empty():
			return 0.0
		return _queue.pop_front()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

func _init():
	run_all_tests()
	print()
	print("=== FORGE DUST / ITEM UPGRADE SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== LIVE FORGE DUST + ITEM UPGRADE (Section 27.3/27.4) ===")
	test_dust_costs_per_step()
	test_merge_same_tier()
	test_mismatched_tier_rejected()
	test_insufficient_dust_no_consumption()
	test_forge_dust_drop_ranges()

static func _mk(tier: String, atk: int = 10, def: int = 10, hp: int = 10) -> GearItem:
	var g := GearItemClass.new()
	g.item_id = "it_" + tier
	g.display_name = "Gear " + tier
	g.tier = tier
	g.base_atk = atk
	g.base_def = def
	g.base_hp = hp
	return g

static func test_dust_costs_per_step() -> void:
	print("\n--- Dust costs for each of the 8 merge steps (150,300,600,1200,2400,4800,9600,19200) ---")
	var expected := [150, 300, 600, 1200, 2400, 4800, 9600, 19200]
	var tiers := ["F", "E", "D", "C", "B", "A", "S", "SS"]
	for i in range(tiers.size()):
		var cost: int = ForgeManagerClass.dust_cost_for(tiers[i])
		_assert(cost == expected[i], "%s->%s costs %d (got %d)" % [tiers[i], GearItemClass.next_tier(tiers[i]), expected[i], cost])
	_assert(ForgeManagerClass.dust_cost_for("SSS+") == -1, "SSS+ is not mergeable (cost -1)")

static func test_merge_same_tier() -> void:
	print("\n--- Same-tier merge yields one higher tier ---")
	var fm := ForgeManagerClass.new()
	var wallet := WalletClass.new()
	wallet.forge_dust = 1000
	fm.spend_dust_callback = func(amount: int) -> bool: return wallet.spend_forge_dust(amount)
	var merged := fm.upgrade_item(_mk("F"), _mk("F"))
	_assert(merged != null, "F + F merged")
	_assert(merged.tier == "E", "merged item is tier E (got %s)" % merged.tier)
	_assert(wallet.forge_dust == 1000 - 150, "150 dust spent (got %d)" % wallet.forge_dust)
	# Stats come from the NEXT tier's seed table (GearPassiveData), not the max
	# of inputs. B-tier seed: atk=7, def=5, hp=47.
	wallet.forge_dust = 100000
	var a := _mk("C", 20, 5, 10)
	var b := _mk("C", 5, 30, 10)
	var m2 := fm.upgrade_item(a, b)
	_assert(m2 != null and m2.tier == "B", "C + C merged to B")
	_assert(m2.base_atk == 7 and m2.base_def == 5 and m2.base_hp == 47, "merged stats = B-tier seed (atk %d def %d hp %d)" % [m2.base_atk, m2.base_def, m2.base_hp])
	_assert(m2.passive_id == "gear_pass_b", "merged passive = B-tier passive (got %s)" % m2.passive_id)

static func test_mismatched_tier_rejected() -> void:
	print("\n--- Mismatched-tier inputs rejected ---")
	var fm := ForgeManagerClass.new()
	var wallet := WalletClass.new()
	wallet.forge_dust = 1000
	fm.spend_dust_callback = func(amount: int) -> bool: return wallet.spend_forge_dust(amount)
	var bad := fm.upgrade_item(_mk("F"), _mk("E"))
	_assert(bad == null, "F + E rejected")
	_assert(wallet.forge_dust == 1000, "no dust spent on mismatched merge")

static func test_insufficient_dust_no_consumption() -> void:
	print("\n--- Insufficient dust rejects with no consumption ---")
	var fm := ForgeManagerClass.new()
	var wallet := WalletClass.new()
	wallet.forge_dust = 100  # less than 150 needed for F->E
	fm.spend_dust_callback = func(amount: int) -> bool: return wallet.spend_forge_dust(amount)
	var res := fm.upgrade_item(_mk("F"), _mk("F"))
	_assert(res == null, "merge rejected (insufficient dust)")
	_assert(wallet.forge_dust == 100, "dust untouched on failure (got %d)" % wallet.forge_dust)

static func test_forge_dust_drop_ranges() -> void:
	print("\n--- Forge Dust drop ranges per monster type (sampled) ---")
	var rng := ScriptedRNG.new()
	# Sample many kills in a mid-tier zone; assert minion/normal/boss land in range.
	# Use a deterministic RNG at 0.0 (-> min) and 0.999 (-> max).
	var minion_zone := "emberhold"   # danger_tier 1 -> minion bucket
	var normal_zone := "gate_verge_warrens"  # danger_tier 2 -> normal bucket
	var boss_min: int = RewardManagerClass.FORGE_DUST_BOSS_MIN
	var boss_max: int = RewardManagerClass.FORGE_DUST_BOSS_MAX
	# Minion (danger_tier 1), rng=0 -> min; rng=~1 -> max
	rng.push([0.0])
	var d_min := RewardManagerClass.roll_kill_drop(minion_zone, false, 1.0, [], rng, {})
	_assert(d_min["forge_dust"] >= RewardManagerClass.FORGE_DUST_MINION_MIN, "minion dust >= min (got %d)" % d_min["forge_dust"])
	rng.push([0.999])
	var d_minhi := RewardManagerClass.roll_kill_drop(minion_zone, false, 1.0, [], rng, {})
	_assert(d_minhi["forge_dust"] <= RewardManagerClass.FORGE_DUST_MINION_MAX, "minion dust <= max (got %d)" % d_minhi["forge_dust"])
	# Normal (danger_tier 2)
	rng.push([0.0])
	var d_norm := RewardManagerClass.roll_kill_drop(normal_zone, false, 1.0, [], rng, {})
	_assert(d_norm["forge_dust"] >= RewardManagerClass.FORGE_DUST_NORMAL_MIN and d_norm["forge_dust"] <= RewardManagerClass.FORGE_DUST_NORMAL_MAX, "normal dust in range (got %d)" % d_norm["forge_dust"])
	# Boss
	rng.push([0.0])
	var d_boss := RewardManagerClass.roll_kill_drop(normal_zone, true, 1.0, [], rng, {})
	_assert(d_boss["forge_dust"] >= boss_min and d_boss["forge_dust"] <= boss_max, "boss dust in range (got %d)" % d_boss["forge_dust"])
	# Forge Dust is unconditional: assert it is present on a kill that yields no
	# material/cosmetic (pity-irrelevant — dust must still drop).
	var empty_pity := {"counter": 0}
	rng.push([0.999, 0.999, 0.5])  # material miss, cosmetic miss, dust roll
	var d_any := RewardManagerClass.roll_kill_drop(normal_zone, false, 1.0, [], rng, empty_pity)
	_assert(d_any["forge_dust"] > 0, "Forge Dust drops unconditionally (got %d)" % d_any["forge_dust"])
