extends RefCounted
class_name CourierCacheManager

# =============================================================================
# SECTION 27.16 — KITEHOLLOW COURIER CACHES (async supply sharing)
#
# Kitehollow lore: "The continent's courier network... delivery relays... treats
# burrowing as a trampoline." Death Stranding-style asynchronous generosity: you
# leave a small bundle of supplies somewhere useful, log off, and some stranger
# finds it hours later and is glad you existed. No live connection, ever.
#
# REUSED, NOT REBUILT:
#   - The helpful/unhelpful RATING model is the same one the preset location
#     messages use (LocationMessageManager.rate_message): a single net_helpful
#     integer plus a clamped `prominence` float driven by the SAME
#     HELPFUL_PROMINENCE / UNHELPFUL_PROMINENCE deltas, so a cache and a message
#     sort against each other consistently. Constants are referenced from that
#     module rather than re-declared, so the two can never drift apart.
#   - Persistence/expiry mirrors the message TTL shape (created_at_ms +
#     lifetime), but caches use a FIXED 24-real-hour window (placeholder) rather
#     than a rating-extended one — see EXPIRY below.
#   - The §27.10 account backend carries caches between players, host-injected.
#
# ECONOMY SAFETY — why the caps are low and non-negotiable:
#   An uncapped player-to-player drop point is a gold-transfer channel: it
#   enables account-to-account funnelling, RMT laundering and mule farming. So
#   every cache is capped hard (MAX_*_PER_CACHE), a finder can only take a
#   PORTION per visit (MAX_TAKE_FRACTION) rather than vacuuming the whole thing,
#   each finder may claim a given cache once, and a player may only have
#   MAX_ACTIVE_CACHES_PER_PLAYER live at a time. Unclaimed caches expire and the
#   contents are simply GONE — they are never refunded to the depositor, because
#   a refund would make a cache a free zero-risk storage box.
# =============================================================================

const LocationMessageManager := preload("res://scripts/systems/location_message_manager.gd")

# --- Deposit caps (anti-exploit; deliberately small) --------------------------
const MAX_COINS_PER_CACHE := 250
const MAX_MATERIALS_PER_CACHE := 10
const MAX_ACTIVE_CACHES_PER_PLAYER := 3

# A finder may take at most this fraction of what remains, so one cache can
# help several couriers instead of being emptied by whoever arrives first.
const MAX_TAKE_FRACTION := 0.5

# --- Expiry -------------------------------------------------------------------
# Placeholder: 24 real hours from deposit. Unlike location messages, a cache's
# lifetime is FIXED and is NOT extended by ratings — otherwise a popular cache
# would become a permanent free-supply fixture, which is the economy problem
# again. Ratings affect visibility/prominence only.
const CACHE_TTL_SEC := 86400.0
const CACHE_TTL_MS := int(CACHE_TTL_SEC * 1000.0)

# Rating deltas reused verbatim from the message system (single source of truth).
const HELPFUL_PROMINENCE := LocationMessageManager.HELPFUL_PROMINENCE
const UNHELPFUL_PROMINENCE := LocationMessageManager.UNHELPFUL_PROMINENCE

var _caches: Array[Dictionary] = []
var _seq: int = 0


# -----------------------------------------------------------------------------
# DEPOSIT
# -----------------------------------------------------------------------------

## Clamp a requested payload to the per-cache caps. Public + static so the UI can
## show the user the real number BEFORE they commit, instead of silently eating
## the excess.
static func clamp_payload(coins: int, materials: Dictionary) -> Dictionary:
	var out_mats: Dictionary = {}
	for k in materials.keys():
		var v := int(materials[k])
		if v <= 0:
			continue
		out_mats[k] = mini(v, MAX_MATERIALS_PER_CACHE)
	return {
		"coins": clampi(int(coins), 0, MAX_COINS_PER_CACHE),
		"materials": out_mats,
	}


## True when a payload is entirely within caps (nothing would be clamped).
static func is_within_caps(coins: int, materials: Dictionary) -> bool:
	if int(coins) < 0 or int(coins) > MAX_COINS_PER_CACHE:
		return false
	for k in materials.keys():
		var v := int(materials[k])
		if v < 0 or v > MAX_MATERIALS_PER_CACHE:
			return false
	return true


## Number of the player's caches that are still live at `now_ms`.
func active_cache_count(owner_id: String, now_ms: int) -> int:
	var n := 0
	for c in _caches:
		if c["owner_id"] == owner_id and not is_expired(c, now_ms) and not c["depleted"]:
			n += 1
	return n


## Leave a supply cache at a location. The payload is CLAMPED to the caps rather
## than rejected, so a fat-fingered deposit still works and the UI reports what
## was actually left. Returns the cache dict, or null if the drop is not allowed
## (empty payload, or the player is already at their active-cache limit).
func deposit(
	owner_id: String,
	region_id: String,
	position: Vector3,
	coins: int = 0,
	materials: Dictionary = {},
	now_ms: int = 0
) -> Variant:
	if owner_id == "" or region_id == "":
		return null
	if active_cache_count(owner_id, now_ms) >= MAX_ACTIVE_CACHES_PER_PLAYER:
		return null
	var payload := clamp_payload(coins, materials)
	if int(payload["coins"]) <= 0 and (payload["materials"] as Dictionary).is_empty():
		return null   # an empty cache is litter, not generosity
	_seq += 1
	var cache := {
		"id": "cache_%d" % _seq,
		"owner_id": owner_id,
		"region_id": region_id,
		"position": position,
		"coins": int(payload["coins"]),
		"materials": (payload["materials"] as Dictionary).duplicate(),
		"deposited_coins": int(payload["coins"]),
		"deposited_materials": (payload["materials"] as Dictionary).duplicate(),
		"created_at_ms": int(now_ms),
		"expires_at_ms": int(now_ms) + CACHE_TTL_MS,
		"net_helpful": 0,
		"prominence": 0.5,
		"claimed_by": [],   # one claim per finder
		"depleted": false,
	}
	_caches.append(cache)
	return cache


# -----------------------------------------------------------------------------
# EXPIRY
# -----------------------------------------------------------------------------

## A cache is expired once `now_ms` passes its fixed 24h window. `now_ms <= 0`
## means "no clock supplied" and never expires anything, matching the message
## system's convention.
static func is_expired(cache: Dictionary, now_ms: int) -> bool:
	if now_ms <= 0:
		return false
	return now_ms > int(cache.get("expires_at_ms", 0))


## Drop expired/emptied caches. Contents of an expired cache are NOT refunded to
## the depositor (see the header). Returns how many were removed.
func prune(now_ms: int) -> int:
	var before := _caches.size()
	var kept: Array[Dictionary] = []
	for c in _caches:
		if is_expired(c, now_ms):
			continue
		kept.append(c)
	_caches = kept
	return before - _caches.size()


# -----------------------------------------------------------------------------
# DISCOVERY + CLAIM
# -----------------------------------------------------------------------------

## Caches a finder can see in a region: live, not depleted, and not their own
## (you do not "discover" your own drop). Sorted by prominence, same as messages.
func discover(region_id: String, now_ms: int = 0, finder_id: String = "") -> Array:
	var out: Array = []
	for c in _caches:
		if c["region_id"] != region_id:
			continue
		if is_expired(c, now_ms):
			continue
		if c["depleted"]:
			continue
		if finder_id != "" and c["owner_id"] == finder_id:
			continue
		out.append(c)
	out.sort_custom(func(a, b): return float(a["prominence"]) > float(b["prominence"]))
	return out


## How much of the remaining stack a single visit may take.
static func take_allowance(remaining: int) -> int:
	if remaining <= 0:
		return 0
	# At least 1 so a 1-unit remainder is still claimable rather than stranded.
	return maxi(1, int(floor(float(remaining) * MAX_TAKE_FRACTION)))


## Take a portion of a cache. Returns what was actually received:
##   {"ok": bool, "coins": int, "materials": Dictionary, "reason": String}
## A finder may claim a given cache only ONCE, and only a portion per the
## allowance, so caches stay useful to more than one passer-by.
func take(cache_id: String, finder_id: String, now_ms: int = 0) -> Dictionary:
	var cache: Variant = _find(cache_id)
	if cache == null:
		return {"ok": false, "coins": 0, "materials": {}, "reason": "not_found"}
	if is_expired(cache, now_ms):
		return {"ok": false, "coins": 0, "materials": {}, "reason": "expired"}
	if cache["depleted"]:
		return {"ok": false, "coins": 0, "materials": {}, "reason": "depleted"}
	if finder_id == "" or finder_id == cache["owner_id"]:
		return {"ok": false, "coins": 0, "materials": {}, "reason": "invalid_finder"}
	if finder_id in cache["claimed_by"]:
		return {"ok": false, "coins": 0, "materials": {}, "reason": "already_claimed"}

	var got_coins := take_allowance(int(cache["coins"]))
	cache["coins"] = int(cache["coins"]) - got_coins
	var got_mats: Dictionary = {}
	for k in (cache["materials"] as Dictionary).keys():
		var avail := int(cache["materials"][k])
		var got := take_allowance(avail)
		if got > 0:
			got_mats[k] = got
			cache["materials"][k] = avail - got
	cache["claimed_by"].append(finder_id)
	if int(cache["coins"]) <= 0 and _materials_empty(cache["materials"]):
		cache["depleted"] = true
	return {"ok": true, "coins": got_coins, "materials": got_mats, "reason": ""}


static func _materials_empty(materials: Dictionary) -> bool:
	for k in materials.keys():
		if int(materials[k]) > 0:
			return false
	return true


# -----------------------------------------------------------------------------
# RATING — same model as preset location messages
# -----------------------------------------------------------------------------

## Rate a cache helpful (true) / unhelpful (false). Identical aggregation to
## LocationMessageManager.rate_message: one net_helpful counter plus a clamped
## prominence used for sort order. Ratings do NOT extend cache lifetime (see the
## header) — only visibility. Returns the updated cache, or null if not found.
func rate_cache(cache_id: String, helpful: bool) -> Variant:
	var cache: Variant = _find(cache_id)
	if cache == null:
		return null
	cache["net_helpful"] += 1 if helpful else -1
	var delta := HELPFUL_PROMINENCE if helpful else UNHELPFUL_PROMINENCE
	cache["prominence"] = clampf(float(cache["prominence"]) + delta, 0.0, 1.0)
	return cache


func _find(cache_id: String) -> Variant:
	for c in _caches:
		if c["id"] == cache_id:
			return c
	return null


func get_cache(cache_id: String) -> Variant:
	return _find(cache_id)


func all_caches() -> Array:
	return _caches.duplicate()


func clear_all() -> void:
	_caches.clear()
	_seq = 0
