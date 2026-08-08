extends RefCounted
class_name HollowPeddler

# =============================================================================
# SECTION 27.5 — THE HOLLOW PEDDLER (hidden / timed merchant)
#
# A roaming merchant that spawns at a fully-random location inside hostile-land
# zones (any RegionData region OUTSIDE the 6 Nation safe zones) and lives for
# exactly 3.5 REAL-WORLD hours from spawn. The lifespan is measured against a
# real unix timestamp (not game-time), so it expires even while the player is
# offline.
#
# Four stock slots, all coin-priced except the Legendary+ skin slot which is
# REAL-MONEY ONLY (never coins):
#   1. Random gear item (F-SSS+)        : coins, tier-rolled 150-3000; 2nd 50% off
#   2. Forge Dust bundle (150)          : coins 500; 2nd 50% off (250)
#   3. Umbral Star Shard (+1 star, ANY) : coins 800 +150 Forge Dust; 2nd 400 +150
#   4. Legendary+ skin (random)         : REAL MONEY $2.99-$6.99; 1 purchase only
#
# Slots 1-3 cap at 2 purchases per visit; slot 4 caps at 1. Slots lock
# individually when their cap is hit (they do not close the whole Peddler).
#
# The Peddler is a RefCounted (like ForgeManager / PlayerWallet) and is driven
# by an explicit update(now_unix) call from the game loop, so it never depends
# on a running scene to expire correctly. Currency/UMBRAL/forge spends and skin
# grants are delegated to the caller via Callable callbacks, so it touches the
# single PlayerWallet pool and the one cosmetic-ownership store — no silos.
# =============================================================================

const LIFESPAN_SECONDS: int = 3 * 3600 + 30 * 60   # 3.5 real hours = 12600s
const FORGE_DUST_BUNDLE_AMOUNT: int = 150          # specified directly (see MASTER_PROMPT 27.5)
const GEAR_COIN_MIN: int = 150
const GEAR_COIN_MAX: int = 3000
const DUST_BUNDLE_COIN: int = 500
const UMBRAL_COIN: int = 800
const SKIN_PRICE_MIN: float = 2.99
const SKIN_PRICE_MAX: float = 6.99

enum Slot { GEAR = 0, DUST_BUNDLE = 1, UMBRAL = 2, SKIN = 3 }

const SLOT_PURCHASE_CAP: Dictionary = {
	Slot.GEAR: 2,
	Slot.DUST_BUNDLE: 2,
	Slot.UMBRAL: 2,
	Slot.SKIN: 1
}


# --- Callbacks (wired by the host, typically GameManager) -------------------
# func() -> int        : current soft-currency balance
# func(amount) -> bool : spend `amount` coins (false = can't afford, no spend)
var get_coins_callback: Callable = Callable()
var spend_coins_callback: Callable = Callable()
# func(amount) -> bool : add `amount` Forge Dust to the wallet
var add_forge_dust_callback: Callable = Callable()
# func() -> bool       : consume 1 Umbral Star Shard (false = none held)
var add_umbral_callback: Callable = Callable()
# func(skin_id) -> bool: grant a Legendary+ skin by id (false = already owned)
var grant_skin_callback: Callable = Callable()
# Real-money purchase hook. func(price: float, skin_id: String) -> bool.
# The host is responsible for the store transaction; returns true when paid.
var purchase_real_money_callback: Callable = Callable()


# --- Spawn state ------------------------------------------------------------
var spawn_unix: int = 0          # 0 == not spawned
var region_id: String = ""
var rng_seed: int = 0
var purchases: Dictionary = {    # Slot -> count purchased this visit
	Slot.GEAR: 0, Slot.DUST_BUNDLE: 0, Slot.UMBRAL: 0, Slot.SKIN: 0
}
# Resolved per-visit stock (rolled at spawn so it is stable for the visit).
var stock: Dictionary = {}
var skin_price: float = 0.0


## Spawn the Peddler now at a random hostile-land region. Returns the chosen
## region id. `now_unix` should be Time.get_unix_time_from_system(). The spawn
## REROLLS region/stock each call (per spec).
func spawn(now_unix: int, seed: int = 0) -> String:
	spawn_unix = int(now_unix)
	rng_seed = int(seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(now_unix) ^ (seed * 2654435761)) & 0x7FFFFFFF
	region_id = _roll_hostile_region(rng)
	_roll_stock(rng)
	purchases = {Slot.GEAR: 0, Slot.DUST_BUNDLE: 0, Slot.UMBRAL: 0, Slot.SKIN: 0}
	return region_id


## True when the 3.5h real-time window has elapsed (expires offline too).
func is_expired(now_unix: int) -> bool:
	if spawn_unix <= 0:
		return true
	return int(now_unix) >= spawn_unix + LIFESPAN_SECONDS


## Seconds remaining in the visit (clamped at 0). Real-time based.
func seconds_remaining(now_unix: int) -> int:
	if spawn_unix <= 0:
		return 0
	return max(0, spawn_unix + LIFESPAN_SECONDS - int(now_unix))


## HH:MM:SS countdown string for the on-screen timer.
func countdown_text(now_unix: int) -> String:
	var s := seconds_remaining(now_unix)
	var hh := int(s / 3600)
	var mm := int((s % 3600) / 60)
	var ss := int(s % 60)
	return "%02d:%02d:%02d" % [hh, mm, ss]


## The fraction of the lifespan elapsed, for the draining map ring [1.0->0.0].
func life_fraction(now_unix: int) -> float:
	if spawn_unix <= 0:
		return 0.0
	return clamp(float(seconds_remaining(now_unix)) / float(LIFESPAN_SECONDS), 0.0, 1.0)


func is_slot_locked(slot: int) -> bool:
	var cap: int = int(SLOT_PURCHASE_CAP.get(slot, 0))
	return int(purchases.get(slot, 0)) >= cap


## Coin cost for a slot's NEXT purchase (applies the 50% off on the 2nd buy of
## slots 1-3; slot 4 is real-money so this returns -1 for it).
func next_coin_cost(slot: int) -> int:
	if slot == Slot.SKIN:
		return -1
	var base: int = _base_coin_cost(slot)
	if int(purchases.get(slot, 0)) >= 1:
		return int(round(float(base) * 0.5))
	return base


func _base_coin_cost(slot: int) -> int:
	match slot:
		Slot.GEAR:
			return int(stock.get("gear_coin", 0))
		Slot.DUST_BUNDLE:
			return DUST_BUNDLE_COIN
		Slot.UMBRAL:
			return UMBRAL_COIN
		_:
			return -1


## Attempt to buy a slot with COINS. Real-money slot (SKIN) is rejected here;
## use purchase_skin() instead. Returns a result Dictionary.
func purchase_with_coins(slot: int) -> Dictionary:
	if slot == Slot.SKIN:
		return {"ok": false, "reason": "real_money_only"}
	if is_slot_locked(slot):
		return {"ok": false, "reason": "slot_locked"}
	var cost: int = next_coin_cost(slot)
	if not _can_afford(cost):
		return {"ok": false, "reason": "insufficient_coins"}

	var res := _apply_slot(slot, cost)
	if not res["ok"]:
		return res
	purchases[slot] = int(purchases.get(slot, 0)) + 1
	return res


## Attempt to buy the Legendary+ skin with REAL MONEY. Rejects any coin attempt.
## Delegates the store transaction to purchase_real_money_callback; on success
## grants the resolved skin id. Caps at 1 purchase (no repeatable).
func purchase_skin() -> Dictionary:
	if is_slot_locked(Slot.SKIN):
		return {"ok": false, "reason": "slot_locked"}
	if not purchase_real_money_callback.is_valid():
		return {"ok": false, "reason": "no_store"}
	var skin_id: String = String(stock.get("skin_id", ""))
	if not purchase_real_money_callback.call(skin_price, skin_id):
		return {"ok": false, "reason": "payment_failed"}
	if grant_skin_callback.is_valid():
		if not grant_skin_callback.call(skin_id):
			return {"ok": false, "reason": "already_owned"}
	purchases[Slot.SKIN] = int(purchases.get(Slot.SKIN, 0)) + 1
	return {"ok": true, "slot": Slot.SKIN, "skin_id": skin_id, "price": skin_price}


# -----------------------------------------------------------------------------
# INTERNAL
# -----------------------------------------------------------------------------

func _can_afford(cost: int) -> bool:
	if not get_coins_callback.is_valid():
		return false
	return int(get_coins_callback.call()) >= cost


func _apply_slot(slot: int, cost: int) -> Dictionary:
	# Spend coins first (so a downstream failure spends nothing).
	if spend_coins_callback.is_valid():
		if not spend_coins_callback.call(cost):
			return {"ok": false, "reason": "insufficient_coins"}
	match slot:
		Slot.GEAR:
			return {"ok": true, "slot": Slot.GEAR, "coin_cost": cost,
					"item_id": stock.get("gear_item_id", ""), "tier": stock.get("gear_tier", "")}
		Slot.DUST_BUNDLE:
			if add_forge_dust_callback.is_valid():
				add_forge_dust_callback.call(FORGE_DUST_BUNDLE_AMOUNT)
			return {"ok": true, "slot": Slot.DUST_BUNDLE, "coin_cost": cost,
					"forge_dust": FORGE_DUST_BUNDLE_AMOUNT}
		Slot.UMBRAL:
			if add_forge_dust_callback.is_valid():
				add_forge_dust_callback.call(FORGE_DUST_BUNDLE_AMOUNT)
			if add_umbral_callback.is_valid():
				add_umbral_callback.call()
			return {"ok": true, "slot": Slot.UMBRAL, "coin_cost": cost,
					"forge_dust": FORGE_DUST_BUNDLE_AMOUNT, "umbral_granted": true}
		_:
			return {"ok": false, "reason": "unknown_slot"}


func _roll_hostile_region(rng: RandomNumberGenerator) -> String:
	var candidates: Array[String] = []
	for id in RegionData.get_all_region_ids():
		if not RegionData.is_safe_zone(id):
			candidates.append(id)
	if candidates.is_empty():
		return ""
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _roll_stock(rng: RandomNumberGenerator) -> void:
	# Slot 1 — random gear tier F..SSS+, coin cost 150-3000 by tier (rolled).
	var tier_idx: int = rng.randi_range(0, GearItem.TIER_ORDER.size() - 1)
	var tier: String = GearItem.TIER_ORDER[tier_idx]
	var gear_id: String = "peddler_gear_%d" % rng.randi_range(1000, 9999)
	var gear_coin: int = rng.randi_range(GEAR_COIN_MIN, GEAR_COIN_MAX)
	stock["gear_tier"] = tier
	stock["gear_item_id"] = gear_id
	stock["gear_coin"] = gear_coin
	# Generate the actual seeded GearItem so the rolled tier carries its stat seed
	# and passive (GearPassiveData.TIER_STAT_SEED / TIER_PASSIVE_ID). The
	# purchase still returns the lightweight id/tier dict for the caller, but the
	# resolved item is available here for inventory wiring.
	stock["gear_item"] = GearItem.from_tier(tier, gear_id)
	# Slot 4 — random Legendary+ skin id + real-money price $2.99-$6.99.
	var skin_pool: Array[String] = [
		"protagonist_skin_legend", "lantern_skin_legend", "hero_card_skin_legend"
	]
	stock["skin_id"] = skin_pool[rng.randi_range(0, skin_pool.size() - 1)]
	skin_price = snapped((SKIN_PRICE_MIN
			+ rng.randf() * (SKIN_PRICE_MAX - SKIN_PRICE_MIN)), 0.01)
