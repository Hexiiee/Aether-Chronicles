extends SceneTree

# SECTION 27.5 — THE HOLLOW PEDDLER (live integration test).
# Mirrors test_movement_abilities.gd: static run_all_tests() + assert helpers,
# driven by the _live_count_runner scene (NOT --script) so project autoloads
# exist. HollowPeddler is pure logic; PlayerWallet persists. No combat code
# is touched.

const HollowPeddler = preload("res://scripts/systems/hollow_peddler.gd")
const PlayerWallet = preload("res://scripts/systems/player_wallet.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")
const GearItem = preload("res://scripts/systems/gear_item.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT 27.5: HOLLOW PEDDLER ===")
	print()
	_test_despawn_at_exactly_3_5h()
	_test_spawn_outside_six_nations()
	_test_gear_slot_caps_and_discount()
	_test_dust_bundle_caps_and_discount()
	_test_umbral_slot_caps_discount_and_dust()
	_test_skin_slot_real_money_only_and_cap()
	_test_slots_lock_independently()

# --- 1. Despawns at exactly 3.5 real hours (12600s) -------------------------
static func _test_despawn_at_exactly_3_5h() -> void:
	print("T1 despawn at exactly 3.5 real hours")
	var p := HollowPeddler.new()
	p.spawn(1_000_000, 7)
	_assert(not p.is_expired(1_000_000 + 12600 - 1), "alive 1s before 3.5h")
	_assert(p.is_expired(1_000_000 + 12600), "expired exactly at 3.5h")
	_assert(p.is_expired(1_000_000 + 12600 + 1), "expired just after 3.5h")
	_assert(p.seconds_remaining(1_000_000 + 12600) == 0, "0s remaining at expiry")
	_assert(p.countdown_text(1_000_000) == "03:30:00", "countdown shows 03:30:00 at spawn")
	_assert(p.life_fraction(1_000_000 + 6300) > 0.49 and p.life_fraction(1_000_000 + 6300) < 0.51, "ring ~half at halfway")

# --- 2. Spawn region is always outside the 6 Nation safe zones -------------
static func _test_spawn_outside_six_nations() -> void:
	print("T2 spawn location always outside the 6 Nation zones")
	var nation_ids: Array = RegionData.get_nation_ids()
	_assert(nation_ids.size() == 6, "exactly 6 nations (got %d)" % nation_ids.size())
	for i in range(200):
		var p := HollowPeddler.new()
		var rid := p.spawn(2_000_000 + i, i * 31 + 1)
		_assert(rid != "", "spawned in some region (iter %d)" % i)
		_assert(not RegionData.is_safe_zone(rid), "spawn '%s' is NOT a safe/nation zone (iter %d)" % [rid, i])
		_assert(not (rid in nation_ids), "spawn '%s' is not one of the 6 nations (iter %d)" % [rid, i])

# --- 3. Gear slot: 2 caps, 50% off on 2nd, coins only -----------------------
static func _test_gear_slot_caps_and_discount() -> void:
	print("T3 gear slot cap + 50% discount math")
	var w := PlayerWallet.new()
	w.soft_currency = 100000
	var p := _wired_peddler(w)
	p.spawn(5_000_000, 3)
	var base: int = p.next_coin_cost(HollowPeddler.Slot.GEAR)
	_assert(base >= 150 and base <= 3000, "gear base cost in [150,3000] (got %d)" % base)
	var half: int = int(round(float(base) * 0.5))
	_assert(p.next_coin_cost(HollowPeddler.Slot.GEAR) == base, "1st purchase uses base cost")

	var r1 := p.purchase_with_coins(HollowPeddler.Slot.GEAR)
	_assert(r1["ok"], "1st gear purchase ok")
	_assert(w.soft_currency == 100000 - base, "coins reduced by base after 1st")
	_assert(p.next_coin_cost(HollowPeddler.Slot.GEAR) == half, "2nd purchase cost is 50%% off (got %d, want %d)" % [p.next_coin_cost(HollowPeddler.Slot.GEAR), half])

	var r2 := p.purchase_with_coins(HollowPeddler.Slot.GEAR)
	_assert(r2["ok"], "2nd gear purchase ok")
	_assert(w.soft_currency == 100000 - base - half, "coins reduced by base+half after 2nd")

	_assert(p.is_slot_locked(HollowPeddler.Slot.GEAR), "gear slot locked after 2 purchases")
	var r3 := p.purchase_with_coins(HollowPeddler.Slot.GEAR)
	_assert(not r3["ok"] and r3["reason"] == "slot_locked", "3rd gear purchase rejected (locked)")

# --- 4. Dust bundle: 2 caps, 500 then 250 -----------------------------------
static func _test_dust_bundle_caps_and_discount() -> void:
	print("T4 dust bundle cap + discount math")
	var w := PlayerWallet.new()
	w.soft_currency = 100000
	var p := _wired_peddler(w)
	p.spawn(6_000_000, 11)
	_assert(p.next_coin_cost(HollowPeddler.Slot.DUST_BUNDLE) == 500, "dust base 500")
	var r1 := p.purchase_with_coins(HollowPeddler.Slot.DUST_BUNDLE)
	_assert(r1["ok"] and r1["forge_dust"] == 150, "1st dust grants 150 (got %s)" % r1.get("forge_dust", "?"))
	_assert(w.get_forge_dust() == 150, "wallet has 150 forge dust")
	_assert(w.soft_currency == 100000 - 500, "coins reduced by 500")
	_assert(p.next_coin_cost(HollowPeddler.Slot.DUST_BUNDLE) == 250, "2nd dust 250 (50%% off)")
	var r2 := p.purchase_with_coins(HollowPeddler.Slot.DUST_BUNDLE)
	_assert(r2["ok"] and w.get_forge_dust() == 300, "2nd dust -> 300 total")
	_assert(p.is_slot_locked(HollowPeddler.Slot.DUST_BUNDLE), "dust slot locked after 2")

# --- 5. Umbral slot: 2 caps, 800/400 coins +150 dust each, +1 umbral --------
static func _test_umbral_slot_caps_discount_and_dust() -> void:
	print("T5 umbral slot cap + discount + 150 dust each")
	var w := PlayerWallet.new()
	w.soft_currency = 100000
	var p := _wired_peddler(w)
	p.spawn(7_000_000, 19)
	_assert(p.next_coin_cost(HollowPeddler.Slot.UMBRAL) == 800, "umbral base 800")
	var r1 := p.purchase_with_coins(HollowPeddler.Slot.UMBRAL)
	_assert(r1["ok"] and r1["umbral_granted"] == true, "1st umbral grants umbral")
	_assert(w.get_umbral_star_shards() == 1, "wallet has 1 umbral shard")
	_assert(w.get_forge_dust() == 150, "wallet has 150 forge dust from umbral")
	_assert(p.next_coin_cost(HollowPeddler.Slot.UMBRAL) == 400, "2nd umbral 400 (50%% off)")
	var r2 := p.purchase_with_coins(HollowPeddler.Slot.UMBRAL)
	_assert(r2["ok"] and w.get_umbral_star_shards() == 2, "2nd umbral -> 2 umbral")
	_assert(w.get_forge_dust() == 300, "forge dust 300 after 2 umbral")
	_assert(p.is_slot_locked(HollowPeddler.Slot.UMBRAL), "umbral locked after 2")

# --- 6. Skin slot: real-money only, rejects coins, caps at 1 ---------------
static func _test_skin_slot_real_money_only_and_cap() -> void:
	print("T6 skin slot real-money only + cap 1")
	var w := PlayerWallet.new()
	w.soft_currency = 100000
	var paid_flag := [false]   # array captures by-reference reliably in lambdas
	var p := _wired_peddler(w)
	p.purchase_real_money_callback = func(price: float, skin_id: String) -> bool:
		paid_flag[0] = true
		return true
	p.grant_skin_callback = func(skin_id: String) -> bool:
		return true
	p.spawn(8_000_000, 23)
	# Coin attempt must be rejected outright (never coins for the skin).
	var coin_attempt := p.purchase_with_coins(HollowPeddler.Slot.SKIN)
	_assert(not coin_attempt["ok"] and coin_attempt["reason"] == "real_money_only", "skin rejects coin payment")
	_assert(not paid_flag[0], "no real-money charged on coin attempt")
	_assert(w.soft_currency == 100000, "coins untouched on rejected coin attempt")
	_assert(p.next_coin_cost(HollowPeddler.Slot.SKIN) == -1, "skin has no coin cost")
	# Real-money purchase succeeds and caps at 1.
	var r1 := p.purchase_skin()
	_assert(r1["ok"] and paid_flag[0], "skin purchase via real money ok (reason=%s)" % r1.get("reason", "?"))
	_assert(p.is_slot_locked(HollowPeddler.Slot.SKIN), "skin locked after 1")
	var r2 := p.purchase_skin()
	_assert(not r2["ok"] and r2["reason"] == "slot_locked", "2nd skin purchase rejected (cap 1)")

# --- 7. Slots lock independently (one full doesn't close others) -----------
static func _test_slots_lock_independently() -> void:
	print("T7 slots lock independently")
	var w := PlayerWallet.new()
	w.soft_currency = 100000
	var p := _wired_peddler(w)
	p.spawn(9_000_000, 29)
	p.purchase_with_coins(HollowPeddler.Slot.GEAR)
	p.purchase_with_coins(HollowPeddler.Slot.GEAR)
	p.purchase_with_coins(HollowPeddler.Slot.DUST_BUNDLE)
	p.purchase_with_coins(HollowPeddler.Slot.DUST_BUNDLE)
	_assert(p.is_slot_locked(HollowPeddler.Slot.GEAR), "gear locked")
	_assert(p.is_slot_locked(HollowPeddler.Slot.DUST_BUNDLE), "dust locked")
	_assert(not p.is_slot_locked(HollowPeddler.Slot.UMBRAL), "umbral still open")
	_assert(not p.is_slot_locked(HollowPeddler.Slot.SKIN), "skin still open")
	var r := p.purchase_with_coins(HollowPeddler.Slot.UMBRAL)
	_assert(r["ok"], "umbral still purchasable after gear+dust full")

# --- helper: wire a peddler to a wallet via callbacks ------------------------
static func _wired_peddler(w: PlayerWallet) -> HollowPeddler:
	var p := HollowPeddler.new()
	p.get_coins_callback = func() -> int: return w.soft_currency
	p.spend_coins_callback = func(amount: int) -> bool:
		if w.soft_currency < amount:
			return false
		w.soft_currency -= amount
		return true
	p.add_forge_dust_callback = func(amount: int) -> void: w.forge_dust += int(amount)
	p.add_umbral_callback = func() -> void: w.add_umbral_star_shards(1)
	return p
