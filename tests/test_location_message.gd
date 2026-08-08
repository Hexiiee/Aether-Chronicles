extends SceneTree

# FEATURE 2 — PRESET LOCATION MESSAGES: integration test.
# Verifies (a) ONLY list-selected phrases can be dropped — no free-text field
# is accepted anywhere (invalid/out-of-range preset_id rejected, text_override
# ignored), (b) ratings adjust persistence + prominence, (c) nearby scoping works.

const LocationMessageManager = preload("res://scripts/systems/location_message_manager.gd")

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
	print("=== CHECKPOINT — PRESET LOCATION MESSAGES ===")
	_test_preset_only()
	_test_invalid_rejected()
	_test_rating_persistence()
	_test_nearby_scoping()

## Valid preset drops produce exactly the curated phrase text.
static func _test_preset_only() -> void:
	print("T1 valid preset drops curated text only")
	var mm := LocationMessageManager.new()
	var msg = mm.drop_message(0, "emberhold", "player_1")
	_assert(msg != null, "preset 0 accepted")
	_assert(msg["text"] == LocationMessageManager.PRESET_MESSAGES[0], "text equals curated phrase")
	_assert(msg["text"] == "A Hollow Peddler was seen near here.", "exact curated text")
	# A text_override must be ignored — only the list phrase is stored.
	var msg2 = mm.drop_message(2, "emberhold", "player_1", "FREE TEXT INJECTION ATTEMPT")
	_assert(msg2 != null, "preset 2 accepted")
	_assert(msg2["text"] == LocationMessageManager.PRESET_MESSAGES[2], "override ignored, list text used")
	_assert(msg2["text"] != "FREE TEXT INJECTION ATTEMPT", "free-text override NOT stored")

## Out-of-range / negative preset ids are rejected (no free text ever accepted).
static func _test_invalid_rejected() -> void:
	print("T2 invalid / out-of-range presets rejected")
	var mm := LocationMessageManager.new()
	var neg = mm.drop_message(-1, "emberhold", "p")
	_assert(neg == null, "negative preset_id rejected")
	var oob = mm.drop_message(LocationMessageManager.PRESET_MESSAGES.size(), "emberhold", "p")
	_assert(oob == null, "out-of-range preset_id rejected")
	var huge = mm.drop_message(99999, "emberhold", "p")
	_assert(huge == null, "huge preset_id rejected")
	# Confirm NOTHING was stored for the bad attempts.
	_assert(mm.get_nearby("emberhold").size() == 0, "no messages stored from invalid drops")

## Helpful ratings extend persistence + raise prominence; unhelpful does the opposite.
static func _test_rating_persistence() -> void:
	print("T3 rating adjusts persistence + prominence")
	var mm := LocationMessageManager.new()
	var msg = mm.drop_message(0, "emberhold", "p")
	mm.rate_message(msg["id"], true)
	mm.rate_message(msg["id"], true)
	var rated = mm.get_nearby("emberhold")[0]
	_assert(rated["net_helpful"] == 2, "two helpful votes -> net +2")
	_assert(rated["prominence"] > 0.5, "helpful raises prominence above neutral")
	# Recompute expiry should be longer than base for net-positive.
	var life_ms = rated["expires_at_ms"] - rated["created_at_ms"]
	_assert(life_ms > LocationMessageManager.BASE_PERSIST_SEC * 1000.0, "helpful extends persistence")
	# Now unhelpful votes pull prominence down.
	mm.rate_message(msg["id"], false)
	mm.rate_message(msg["id"], false)
	mm.rate_message(msg["id"], false)
	var rated2 = mm.get_nearby("emberhold")[0]
	_assert(rated2["net_helpful"] == -1, "net -1 after 3 unhelpful")
	_assert(rated2["prominence"] < 0.5, "unhelpful lowers prominence")

## Nearby returns only the region's messages, sorted by prominence.
static func _test_nearby_scoping() -> void:
	print("T4 nearby scoping by region + prominence sort")
	var mm := LocationMessageManager.new()
	mm.drop_message(0, "emberhold", "p")      # neutral
	mm.drop_message(1, "frozen_peaks", "p")   # other region
	var ember = mm.get_nearby("emberhold")
	_assert(ember.size() == 1, "only emberhold messages returned")
	_assert(ember[0]["region_id"] == "emberhold", "returned msg is in emberhold")
	var frost = mm.get_nearby("frozen_peaks")
	_assert(frost.size() == 1, "frozen_peaks message scoped separately")
	# Prominence sort: rate emberhold msg helpful -> still first (only one) but prominence up.
	mm.rate_message(ember[0]["id"], true)
	_assert(mm.get_nearby("emberhold")[0]["prominence"] > 0.5, "helpful sort raises prominence")
