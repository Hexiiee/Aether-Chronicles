extends SceneTree

# SECTION 27.16 — KITEHOLLOW COURIER CACHES.
# Verifies deposits are capped (economy-exploit guard), caches expire on the
# 24-real-hour schedule, finders may take only a portion and only once, and the
# helpful-rating model matches the preset location message system it reuses.

const CourierCacheManager = preload("res://scripts/systems/courier_cache_manager.gd")
const LocationMessageManager = preload("res://scripts/systems/location_message_manager.gd")

static var _passed: int = 0
static var _failed: int = 0

const HOUR_MS := 3600 * 1000
const DAY_MS := 24 * HOUR_MS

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
	print("=== CHECKPOINT 27.16: KITEHOLLOW COURIER CACHES ===")
	print()
	_test_deposit_caps()
	_test_active_cache_limit()
	_test_expiry_schedule()
	_test_discovery()
	_test_partial_take_and_single_claim()
	_test_rating_reuses_message_pattern()

# --- 1. Deposits are capped ---------------------------------------------------
static func _test_deposit_caps() -> void:
	print("T1 deposits are capped low (anti economy-exploit)")
	var m := CourierCacheManager.new()
	# A whale tries to funnel a fortune to an alt.
	var c = m.deposit("whale", "kitehollow", Vector3.ZERO, 999999, {"iron": 9999, "silk": 500}, 1000)
	_assert(c != null, "deposit accepted (clamped, not rejected)")
	_assert(int(c["coins"]) == CourierCacheManager.MAX_COINS_PER_CACHE,
		"coins clamped to MAX_COINS_PER_CACHE (%d)" % CourierCacheManager.MAX_COINS_PER_CACHE)
	_assert(int(c["materials"]["iron"]) == CourierCacheManager.MAX_MATERIALS_PER_CACHE,
		"iron clamped to MAX_MATERIALS_PER_CACHE")
	_assert(int(c["materials"]["silk"]) == CourierCacheManager.MAX_MATERIALS_PER_CACHE,
		"silk clamped to MAX_MATERIALS_PER_CACHE")
	_assert(int(c["coins"]) < 999999, "the fortune did NOT transfer")
	# The cap predicate/clamp are exposed so the UI can warn before committing.
	_assert(not CourierCacheManager.is_within_caps(999999, {}), "over-cap coins reported out of caps")
	_assert(not CourierCacheManager.is_within_caps(0, {"iron": 9999}), "over-cap material reported out of caps")
	_assert(CourierCacheManager.is_within_caps(100, {"iron": 5}), "a modest payload is within caps")
	var clamped := CourierCacheManager.clamp_payload(999999, {"iron": 9999})
	_assert(int(clamped["coins"]) == CourierCacheManager.MAX_COINS_PER_CACHE, "clamp_payload clamps coins")
	_assert(int(clamped["materials"]["iron"]) == CourierCacheManager.MAX_MATERIALS_PER_CACHE, "clamp_payload clamps materials")
	# Caps are actually small — a guard against someone quietly raising them.
	_assert(CourierCacheManager.MAX_COINS_PER_CACHE <= 500, "coin cap stays low")
	_assert(CourierCacheManager.MAX_MATERIALS_PER_CACHE <= 25, "material cap stays low")
	# Degenerate payloads.
	_assert(m.deposit("x", "kitehollow", Vector3.ZERO, 0, {}, 1000) == null, "empty cache rejected")
	_assert(m.deposit("x", "kitehollow", Vector3.ZERO, -50, {}, 1000) == null, "negative-only payload rejected")
	_assert(m.deposit("", "kitehollow", Vector3.ZERO, 10, {}, 1000) == null, "empty owner rejected")

# --- 2. Per-player active cache limit ----------------------------------------
static func _test_active_cache_limit() -> void:
	print("T2 a player may only have a few live caches at once")
	var m := CourierCacheManager.new()
	for i in range(CourierCacheManager.MAX_ACTIVE_CACHES_PER_PLAYER):
		_assert(m.deposit("courier", "kitehollow", Vector3.ZERO, 50, {}, 1000) != null,
			"cache %d accepted" % i)
	_assert(m.deposit("courier", "kitehollow", Vector3.ZERO, 50, {}, 1000) == null,
		"cache beyond the active limit is rejected")
	_assert(m.active_cache_count("courier", 1000) == CourierCacheManager.MAX_ACTIVE_CACHES_PER_PLAYER,
		"active count is at the limit")
	# A different player is unaffected.
	_assert(m.deposit("other_courier", "kitehollow", Vector3.ZERO, 50, {}, 1000) != null,
		"a different player may still deposit")
	# Once the old ones expire, the slot frees up.
	var later := 1000 + DAY_MS + 1
	_assert(m.active_cache_count("courier", later) == 0, "expired caches no longer count as active")
	_assert(m.deposit("courier", "kitehollow", Vector3.ZERO, 50, {}, later) != null,
		"player may deposit again after expiry")

# --- 3. THE EXPIRY SCHEDULE (24 real hours) ----------------------------------
static func _test_expiry_schedule() -> void:
	print("T3 unclaimed caches expire on schedule (24 real hours)")
	_assert(CourierCacheManager.CACHE_TTL_SEC == 86400.0, "TTL is 24 real hours")
	var m := CourierCacheManager.new()
	var t0 := 1_000_000
	var c = m.deposit("courier", "kitehollow", Vector3.ZERO, 100, {"iron": 4}, t0)
	_assert(int(c["expires_at_ms"]) == t0 + DAY_MS, "expiry stamped at deposit + 24h")
	# Not expired before the deadline.
	_assert(not CourierCacheManager.is_expired(c, t0), "not expired at deposit time")
	_assert(not CourierCacheManager.is_expired(c, t0 + HOUR_MS), "not expired after 1h")
	_assert(not CourierCacheManager.is_expired(c, t0 + 23 * HOUR_MS), "not expired after 23h")
	_assert(not CourierCacheManager.is_expired(c, t0 + DAY_MS), "not expired exactly AT 24h")
	# Expired after.
	_assert(CourierCacheManager.is_expired(c, t0 + DAY_MS + 1), "expired 1ms past 24h")
	_assert(CourierCacheManager.is_expired(c, t0 + 25 * HOUR_MS), "expired after 25h")
	# No clock supplied -> never expires (matches the message system convention).
	_assert(not CourierCacheManager.is_expired(c, 0), "now_ms=0 means no expiry check")
	# Discovery and taking both respect expiry.
	_assert(m.discover("kitehollow", t0 + HOUR_MS, "finder").size() == 1, "visible before expiry")
	_assert(m.discover("kitehollow", t0 + DAY_MS + 1, "finder").size() == 0, "invisible after expiry")
	var late := m.take(c["id"], "finder", t0 + DAY_MS + 1)
	_assert(late["ok"] == false and late["reason"] == "expired", "cannot take an expired cache")
	# Pruning removes them; contents are NOT refunded (a cache is not free storage).
	_assert(m.prune(t0 + HOUR_MS) == 0, "prune removes nothing before expiry")
	_assert(m.prune(t0 + DAY_MS + 1) == 1, "prune removes the expired cache")
	_assert(m.all_caches().size() == 0, "expired cache is gone")
	_assert(m.get_cache(c["id"]) == null, "expired cache is unrecoverable (no refund path)")

# --- 4. Discovery -------------------------------------------------------------
static func _test_discovery() -> void:
	print("T4 other players discover caches; you do not discover your own")
	var m := CourierCacheManager.new()
	var mine = m.deposit("me", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	m.deposit("them", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	m.deposit("them", "emberhold", Vector3.ZERO, 100, {}, 1000)
	var seen := m.discover("kitehollow", 2000, "me")
	_assert(seen.size() == 1, "I see one cache in this region")
	_assert(seen[0]["owner_id"] == "them", "and it is not my own")
	_assert(m.discover("emberhold", 2000, "me").size() == 1, "region filtering works")
	_assert(m.discover("dawnvault", 2000, "me").size() == 0, "empty region yields nothing")
	_assert(m.discover("kitehollow", 2000, "them").size() == 1, "they see mine but not theirs")
	_assert(mine["owner_id"] == "me", "ownership recorded")

# --- 5. Portion-only, once-per-finder ----------------------------------------
static func _test_partial_take_and_single_claim() -> void:
	print("T5 a finder takes only a PORTION, and only once per cache")
	var m := CourierCacheManager.new()
	var c = m.deposit("courier", "kitehollow", Vector3.ZERO, 200, {"iron": 8}, 1000)
	var got := m.take(c["id"], "finder_a", 2000)
	_assert(got["ok"] == true, "first finder claims successfully")
	_assert(int(got["coins"]) == 100, "took half the coins (200 -> 100)")
	_assert(int(got["materials"]["iron"]) == 4, "took half the iron (8 -> 4)")
	_assert(int(c["coins"]) == 100, "half the coins remain for the next courier")
	_assert(int(c["materials"]["iron"]) == 4, "half the iron remains")
	# Same finder cannot double-dip.
	var again := m.take(c["id"], "finder_a", 2000)
	_assert(again["ok"] == false and again["reason"] == "already_claimed", "same finder cannot re-claim")
	_assert(int(c["coins"]) == 100, "the failed re-claim took nothing")
	# A second finder still benefits.
	var got_b := m.take(c["id"], "finder_b", 2000)
	_assert(got_b["ok"] == true, "second finder also benefits")
	_assert(int(got_b["coins"]) == 50, "second finder takes half of what is left")
	# Owner cannot loot their own drop back.
	var self_take := m.take(c["id"], "courier", 2000)
	_assert(self_take["ok"] == false and self_take["reason"] == "invalid_finder", "owner cannot take their own cache")
	# Allowance never strands a remainder.
	_assert(CourierCacheManager.take_allowance(1) == 1, "a 1-unit remainder is still claimable")
	_assert(CourierCacheManager.take_allowance(0) == 0, "nothing to take from an empty stack")
	_assert(CourierCacheManager.take_allowance(10) == 5, "half of 10 is 5")
	# Depletion.
	var m2 := CourierCacheManager.new()
	var small = m2.deposit("c", "kitehollow", Vector3.ZERO, 1, {}, 1000)
	var t := m2.take(small["id"], "f1", 2000)
	_assert(t["ok"] == true and int(t["coins"]) == 1, "final coin claimable")
	_assert(small["depleted"] == true, "cache marked depleted when emptied")
	_assert(m2.discover("kitehollow", 2000, "f2").size() == 0, "depleted cache no longer discoverable")
	_assert(m2.take(small["id"], "f2", 2000)["reason"] == "depleted", "depleted cache cannot be taken")
	_assert(m2.take("cache_nope", "f2", 2000)["reason"] == "not_found", "unknown cache id handled gracefully")

# --- 6. Rating reuses the location-message pattern ---------------------------
static func _test_rating_reuses_message_pattern() -> void:
	print("T6 helpful-rating reuses the preset-message rating model")
	# The deltas are literally the message system's constants, not copies.
	_assert(CourierCacheManager.HELPFUL_PROMINENCE == LocationMessageManager.HELPFUL_PROMINENCE,
		"helpful delta shared with LocationMessageManager")
	_assert(CourierCacheManager.UNHELPFUL_PROMINENCE == LocationMessageManager.UNHELPFUL_PROMINENCE,
		"unhelpful delta shared with LocationMessageManager")
	var m := CourierCacheManager.new()
	var c = m.deposit("courier", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	_assert(int(c["net_helpful"]) == 0, "starts at net_helpful 0, same as a message")
	_assert(abs(float(c["prominence"]) - 0.5) < 0.0001, "starts at prominence 0.5, same as a message")
	# Rate helpful.
	var r = m.rate_cache(c["id"], true)
	_assert(r != null, "rate_cache returns the updated cache")
	_assert(int(r["net_helpful"]) == 1, "net_helpful increments")
	_assert(abs(float(r["prominence"]) - (0.5 + LocationMessageManager.HELPFUL_PROMINENCE)) < 0.0001,
		"prominence rises by the shared helpful delta")
	# Rate unhelpful.
	m.rate_cache(c["id"], false)
	_assert(int(c["net_helpful"]) == 0, "net_helpful decrements back")
	# Cross-check the aggregation against the real message manager.
	var lm := LocationMessageManager.new()
	var msg = lm.drop_message(0, "kitehollow", "author")
	lm.rate_message(msg["id"], true)
	var c2 = m.deposit("courier2", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	m.rate_cache(c2["id"], true)
	_assert(abs(float(c2["prominence"]) - float(msg["prominence"])) < 0.0001,
		"one helpful rating moves a cache exactly as it moves a message")
	_assert(int(c2["net_helpful"]) == int(msg["net_helpful"]), "net_helpful aggregation matches")
	# Prominence clamps to [0,1] like the message model.
	for i in range(20):
		m.rate_cache(c2["id"], true)
	_assert(float(c2["prominence"]) <= 1.0, "prominence clamped at 1.0")
	for i in range(40):
		m.rate_cache(c2["id"], false)
	_assert(float(c2["prominence"]) >= 0.0, "prominence clamped at 0.0")
	# Discovery sorts by prominence, same as get_nearby.
	var m3 := CourierCacheManager.new()
	var low = m3.deposit("a", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	var high = m3.deposit("b", "kitehollow", Vector3.ZERO, 100, {}, 1000)
	m3.rate_cache(high["id"], true)
	m3.rate_cache(low["id"], false)
	var listed := m3.discover("kitehollow", 2000, "finder")
	_assert(listed.size() == 2, "both caches listed")
	_assert(listed[0]["id"] == high["id"], "helpful cache sorts first")
	_assert(m3.rate_cache("cache_nope", true) == null, "rating an unknown cache is a graceful null")
	# CRITICAL: ratings must NOT extend cache lifetime (that would recreate the
	# permanent free-supply-fixture economy problem).
	var before_expiry := int(high["expires_at_ms"])
	for i in range(10):
		m3.rate_cache(high["id"], true)
	_assert(int(high["expires_at_ms"]) == before_expiry, "ratings do NOT extend the 24h expiry")
