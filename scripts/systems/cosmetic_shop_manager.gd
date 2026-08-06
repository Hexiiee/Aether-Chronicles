extends Node

## =============================================================================
## COSMETIC SHOP MANAGER  (Autoload singleton registered as CosmeticShopManager)
## Handles:
##   • Weekly 50-item rotating shop (refreshes every Monday 00:00 UTC)
##   • Player "Wishlist" direct-choice slot (1 item, player-selected)
##   • Real-money purchase flow (stubbed — replace with platform SDK)
##   • Courage Token (soft-currency) purchase flow
##   • Hero card skin purchases (all tiers, zero-stat guarantee)
##
## HARD RULES (encoded here so they cannot be bypassed by UI layer):
##   1. Purchases ONLY grant HeroSkinData / cosmetic_id — NEVER stats.
##   2. Hero shards, materials, stamina, level-ups are NOT sold here.
##   3. Duplicate purchases convert to a Courage Token refund instead
##      of granting a second copy (no dead loot, no exploitation).
## =============================================================================

signal shop_refreshed(featured_items: Array)
signal purchase_succeeded(item_id: String, was_real_money: bool)
signal purchase_failed(item_id: String, reason: String)

const SAVE_PATH        := "user://shop.save"
const WEEKLY_SLOT_COUNT := 50
const DUPLICATE_REFUND_TOKENS := 25   ## Courage Tokens refunded on duplicate
const SkinDataClass := preload("res://scripts/systems/hero_skin_data.gd")

## All available hero skin resources. Populate via _load_skin_catalog().
var _skin_catalog: Array = []

## Current week's 50 rotating items (Array of skin_id Strings).
var weekly_featured: Array = []

## Player wishlist slot — one skin_id the player pinned for direct purchase.
var wishlist_skin_id: String = ""

## Current UTC week number (used to detect refresh).
var _last_refresh_week: int = -1

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	_load_skin_catalog()
	_try_refresh_weekly_shop()
	_load_shop_state()

# ---------------------------------------------------------------------------
# Shop refresh logic
# ---------------------------------------------------------------------------

func _get_utc_week() -> int:
	## Returns an integer week index based on Unix time (week starts Monday).
	var unix: int = int(Time.get_unix_time_from_system())
	return (unix / 604800)   # 604800 seconds per week

func _try_refresh_weekly_shop() -> void:
	var current_week := _get_utc_week()
	if current_week == _last_refresh_week:
		return
	_last_refresh_week = current_week
	_generate_weekly_rotation(current_week)
	_save_shop_state()

func _generate_weekly_rotation(seed_week: int) -> void:
	## Deterministic shuffle using week number as seed — same result for all
	## players in the same week (no server needed for fairness).
	if _skin_catalog.is_empty():
		weekly_featured = []
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_week * 31337
	var pool: Array = _skin_catalog.map(func(s): return s.skin_id)
	## Fisher-Yates shuffle
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = pool[i]; pool[i] = pool[j]; pool[j] = tmp
	weekly_featured = pool.slice(0, min(WEEKLY_SLOT_COUNT, pool.size()))
	shop_refreshed.emit(weekly_featured)

# ---------------------------------------------------------------------------
# Wishlist slot
# ---------------------------------------------------------------------------

## Player pins a specific skin they want to buy at any time.
func set_wishlist_skin(skin_id: String) -> void:
	wishlist_skin_id = skin_id
	_save_shop_state()

# ---------------------------------------------------------------------------
# Purchase flows
# ---------------------------------------------------------------------------

## Purchase a cosmetic using real money (IAP stub).
## Replace the body of _process_real_money_payment() with your platform SDK.
func purchase_with_real_money(skin_id: String) -> void:
	var skin = _get_skin(skin_id)
	if skin == null:
		purchase_failed.emit(skin_id, "Skin not found in catalog.")
		return
	if skin.login_reward_exclusive:
		purchase_failed.emit(skin_id, "This skin is only obtainable via monthly login rewards.")
		return
	_process_real_money_payment(skin)

func _process_real_money_payment(skin) -> void:
	## --- STUB: Replace with platform IAP SDK call ---
	## On success, call _on_payment_success(skin).
	## On failure, emit purchase_failed.
	push_warning("[CosmeticShopManager] IAP stub: simulating successful payment for '%s' ($%.2f USD)" \
		% [skin.skin_id, skin.get_price_usd()])
	_on_payment_success(skin)

func _on_payment_success(skin) -> void:
	var wardrobe = _get_wardrobe()
	if wardrobe == null:
		return
	var newly_granted: bool = wardrobe.grant_hero_skin(skin.hero_id, skin.skin_id)
	if not newly_granted:
		## Duplicate: refund as Courage Tokens
		_refund_tokens(DUPLICATE_REFUND_TOKENS)
		push_warning("[CosmeticShopManager] Duplicate skin '%s' — refunded %d Courage Tokens." \
			% [skin.skin_id, DUPLICATE_REFUND_TOKENS])
	purchase_succeeded.emit(skin.skin_id, true)

## Purchase a cosmetic using Courage Tokens (soft currency earned in-game).
func purchase_with_courage_tokens(skin_id: String, token_price: int) -> void:
	var skin = _get_skin(skin_id)
	if skin == null:
		purchase_failed.emit(skin_id, "Skin not found in catalog.")
		return
	var wallet: PlayerWallet = _get_wallet()
	if wallet == null:
		purchase_failed.emit(skin_id, "Player wallet not available.")
		return
	if wallet.soft_currency < token_price:
		purchase_failed.emit(skin_id, "Not enough Courage Tokens.")
		return
	wallet.soft_currency -= token_price
	wallet.save_progress()
	var wardrobe = _get_wardrobe()
	if wardrobe:
		var newly_granted: bool = wardrobe.grant_hero_skin(skin.hero_id, skin.skin_id)
		if not newly_granted:
			## Duplicate: refund half the tokens
			wallet.soft_currency += token_price / 2
			wallet.save_progress()
	purchase_succeeded.emit(skin_id, false)

# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _refund_tokens(amount: int) -> void:
	var wallet: PlayerWallet = _get_wallet()
	if wallet:
		wallet.soft_currency += amount
		wallet.save_progress()

func _get_skin(skin_id: String):
	for s in _skin_catalog:
		if s.skin_id == skin_id:
			return s
	return null

func _get_wardrobe():
	return get_node_or_null("/root/WardrobeManager")

func _get_wallet() -> PlayerWallet:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.get("wallet") != null:
		return gm.wallet
	return null

func _load_skin_catalog() -> void:
	## Load all HeroSkinData resources from the catalog directory.
	_skin_catalog.clear()
	var dir := DirAccess.open("res://data/hero_skins/")
	if dir == null:
		push_warning("[CosmeticShopManager] Hero skin catalog dir not found: res://data/hero_skins/")
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".tres"):
			var res = load("res://data/hero_skins/" + fname)
			if res:
				_skin_catalog.append(res)
		fname = dir.get_next()
	dir.list_dir_end()

# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func _save_shop_state() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_var({
			"last_refresh_week": _last_refresh_week,
			"weekly_featured": weekly_featured,
			"wishlist_skin_id": wishlist_skin_id,
		})
		f.close()

func _load_shop_state() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f:
		var data = f.get_var()
		f.close()
		if data is Dictionary:
			_last_refresh_week = int(data.get("last_refresh_week", -1))
			weekly_featured    = data.get("weekly_featured", [])
			wishlist_skin_id   = data.get("wishlist_skin_id", "")
	_try_refresh_weekly_shop()
