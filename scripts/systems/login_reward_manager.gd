extends Node

## =============================================================================
## LOGIN REWARD MANAGER  (Autoload singleton registered as LoginRewardManager)
## Tracks monthly login streaks and distributes tiered cosmetic rewards.
##
## Reward schedule per month (calendar month, UTC):
##   Day  1–4  : 50 Courage Tokens
##   Day  5–9  : 100 Courage Tokens + Common hero skin (random)
##   Day 10–14 : 150 Courage Tokens + Rare hero skin (random)
##   Day 15–19 : 200 Courage Tokens + Epic hero skin (random)
##   Day 20–24 : 300 Courage Tokens + Legendary hero skin (random)
##   Day 25–28 : 500 Courage Tokens + Aetherial hero skin (random)
##   Day 29+   : 500 Courage Tokens (bonus overflow days)
##
## Login-reward-exclusive skins (HeroSkinData.login_reward_exclusive = true)
## can ONLY be obtained through this system — they are not purchasable.
##
## ZERO-STAT GUARANTEE: Rewards contain only cosmetics and Courage Tokens.
## No hero shards, materials, stat boosts, or combat shortcuts are granted.
## =============================================================================

signal login_reward_claimed(day: int, reward: Dictionary)
signal login_already_claimed_today

const SAVE_PATH := "user://login_rewards.save"

## Token rewards per streak-day bucket
const TOKEN_REWARDS: Array = [50, 100, 150, 200, 300, 500]
## Minimum streak day to reach each TOKEN_REWARDS bucket
const TOKEN_THRESHOLDS: Array = [1, 5, 10, 15, 20, 25]

## Tier unlocked at each bucket (parallel to TOKEN_THRESHOLDS index)
## Index 0 = no skin, 1 = Common, 2 = Rare, 3 = Epic, 4 = Legendary, 5 = Aetherial
const SKIN_TIERS: Array = [-1, 0, 1, 2, 3, 4]   # -1 = no skin reward

var streak_day: int = 0           ## Current streak day within the month (1-based)
var _last_claim_date: String = "" ## ISO date string "YYYY-MM-DD"
var _current_month: String = ""   ## "YYYY-MM" to reset streak on new month

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	_load_state()

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Call once when the player opens the game / daily login screen.
## Returns the reward dictionary if newly claimed, or empty dict if already claimed.
func try_claim_daily_login() -> Dictionary:
	var today := _today_string()
	if _last_claim_date == today:
		login_already_claimed_today.emit()
		return {}

	var month := today.substr(0, 7)   # "YYYY-MM"
	if month != _current_month:
		## New calendar month — reset streak
		streak_day = 0
		_current_month = month

	streak_day = min(streak_day + 1, 29)
	_last_claim_date = today

	var reward := _build_reward(streak_day)
	_apply_reward(reward)
	_save_state()
	login_reward_claimed.emit(streak_day, reward)
	return reward

## Returns the reward that would be granted at a given streak day (preview).
func preview_reward(day: int) -> Dictionary:
	return _build_reward(clamp(day, 1, 29))

## Returns true if the player already claimed their reward today.
func already_claimed_today() -> bool:
	return _last_claim_date == _today_string()

# ---------------------------------------------------------------------------
# Reward construction
# ---------------------------------------------------------------------------

func _build_reward(day: int) -> Dictionary:
	var bucket := _bucket_for_day(day)
	var tokens: int = TOKEN_REWARDS[bucket]
	var skin_tier: int = SKIN_TIERS[bucket]
	var reward := {
		"day": day,
		"courage_tokens": tokens,
		"skin_tier": skin_tier,   ## -1 = no skin; 0-4 = HeroSkinData.Tier
		"skin_id": "",
	}
	if skin_tier >= 0:
		var skin_id := _pick_random_skin(skin_tier)
		reward["skin_id"] = skin_id
	return reward

func _bucket_for_day(day: int) -> int:
	## Find the highest threshold the current day meets.
	var bucket := 0
	for i in range(TOKEN_THRESHOLDS.size()):
		if day >= TOKEN_THRESHOLDS[i]:
			bucket = i
	return bucket

func _pick_random_skin(tier: int) -> String:
	## Ask CosmeticShopManager for its catalog and pick a random skin of the given tier.
	var shop = _get_shop()
	if shop == null or not ("_skin_catalog" in shop):
		return ""
	var wardrobe = _get_wardrobe()
	## Prefer skins the player does NOT yet own (no duplicate waste).
	var unowned: Array = []
	for skin in shop._skin_catalog:
		if int(skin.tier) == tier:
			var hero_id: String = skin.hero_id
			var skin_id: String = skin.skin_id
			if wardrobe == null or not wardrobe.has_hero_skin(hero_id, skin_id):
				unowned.append(skin_id)
	if unowned.is_empty():
		## All skins of this tier owned — fall back to any skin (returns duplicate token refund)
		for skin in shop._skin_catalog:
			if int(skin.tier) == tier:
				unowned.append(skin.skin_id)
	if unowned.is_empty():
		return ""
	return unowned[randi() % unowned.size()]

# ---------------------------------------------------------------------------
# Reward application
# ---------------------------------------------------------------------------

func _apply_reward(reward: Dictionary) -> void:
	## Grant Courage Tokens
	var tokens: int = int(reward.get("courage_tokens", 0))
	if tokens > 0:
		var wallet: PlayerWallet = _get_wallet()
		if wallet:
			wallet.soft_currency += tokens
			wallet.save_progress()

	## Grant hero skin
	var skin_id: String = reward.get("skin_id", "")
	if skin_id != "":
		var shop = _get_shop()
		var wardrobe = _get_wardrobe()
		if shop and wardrobe:
			var skin = shop._get_skin(skin_id)
			if skin:
				wardrobe.grant_hero_skin(skin.hero_id, skin_id)

# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _today_string() -> String:
	var dt := Time.get_date_dict_from_system(true)   # true = use UTC
	return "%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]]

func _get_shop():
	return get_node_or_null("/root/CosmeticShopManager")

func _get_wardrobe():
	return get_node_or_null("/root/WardrobeManager")

func _get_wallet() -> PlayerWallet:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.get("wallet") != null:
		return gm.wallet
	return null

# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func _save_state() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_var({
			"streak_day": streak_day,
			"last_claim_date": _last_claim_date,
			"current_month": _current_month,
		})
		f.close()

func _load_state() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f:
		var data = f.get_var()
		f.close()
		if data is Dictionary:
			streak_day       = int(data.get("streak_day", 0))
			_last_claim_date = data.get("last_claim_date", "")
			_current_month   = data.get("current_month", "")
