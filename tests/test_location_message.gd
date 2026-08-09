extends SceneTree

# FEATURE 2 — PRESET LOCATION MESSAGES: integration test.
# Verifies (a) ONLY list-selected phrases can be dropped — no free-text field
# is accepted anywhere (invalid/out-of-range preset_id rejected, text_override
# ignored), (b) ratings adjust persistence + prominence, (c) nearby scoping works,
# (d) the Mirrorfen WHISPER type reuses the same preset mechanic but is scoped
# to guild/bond-partner only (2a).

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
	_test_whisper_scoped_to_guild_or_bond()
	_test_whisper_reuses_preset_mechanic()
	_test_whisper_rejects_empty_audience()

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


# =============================================================================
# 2a — MIRRORFEN WHISPER: same preset mechanic, guild/bond-partner scoped only.
# =============================================================================

## A whisper is invisible to the general public and to outsiders, visible only
## to the explicitly allowed guild members / bond-partner.
static func _test_whisper_scoped_to_guild_or_bond() -> void:
	print("T5 whisper scoped to guild/bond-partner only")
	var mm := LocationMessageManager.new()
	# A whisper from player_1, allowed for guildmate_2 and bond-partner_3.
	var w = mm.drop_whisper(0, "mirrorfen", "player_1", ["guildmate_2", "bond_partner_3"])
	_assert(w != null, "whisper created")
	_assert(w["scope"] == LocationMessageManager.SCOPE_WHISPER, "whisper marked whisper scope")
	_assert(w["allowed_ids"].size() == 2, "whisper carries its allowed audience")

	# The PUBLIC feed (anonymous viewer) must NOT contain the whisper.
	var public_feed = mm.get_nearby("mirrorfen", 0, "")
	_assert(public_feed.is_empty(), "whisper hidden from the public feed")
	# An unrelated third party in the same region sees nothing.
	var outsider = mm.get_nearby("mirrorfen", 0, "stranger_9")
	_assert(outsider.is_empty(), "whisper hidden from non-allowed viewer")
	# The guildmate can see it.
	var guildmate = mm.get_nearby("mirrorfen", 0, "guildmate_2")
	_assert(guildmate.size() == 1, "guild member sees the whisper")
	# The bond-partner can see it.
	var partner = mm.get_nearby("mirrorfen", 0, "bond_partner_3")
	_assert(partner.size() == 1, "bond-partner sees the whisper")
	_assert(partner[0]["id"] == w["id"], "the visible whisper is the right one")

	# A public message in the same region is visible to everyone, including the
	# whisper's audience and outsiders — scoping is per-message, not per-viewer.
	mm.drop_message(1, "mirrorfen", "player_4")
	_assert(mm.get_nearby("mirrorfen", 0, "stranger_9").size() == 1, "public msg visible to outsider")
	_assert(mm.get_nearby("mirrorfen", 0, "guildmate_2").size() == 2, "guildmate sees public + whisper")
	_assert(mm.get_nearby("mirrorfen", 0, "bond_partner_3").size() == 2, "partner sees public + whisper")


## A whisper is the SAME preset mechanic — no free text, list-only, override
## ignored — it just adds scope. Confirms 2a reuses the underlying structure.
static func _test_whisper_reuses_preset_mechanic() -> void:
	print("T6 whisper uses curated phrase only (no free text)")
	var mm := LocationMessageManager.new()
	var w = mm.drop_whisper(2, "mirrorfen", "player_1", ["partner"], "FREE TEXT WHISPER INJECTION")
	_assert(w != null, "whisper accepted")
	_assert(w["text"] == LocationMessageManager.PRESET_MESSAGES[2], "whisper text is curated, not the override")
	_assert(w["text"] != "FREE TEXT WHISPER INJECTION", "whisper override ignored")
	_assert(mm.is_valid_preset(2), "whisper still validates the preset id")
	# Invalid preset id -> whisper rejected (same gate as public).
	var bad = mm.drop_whisper(99999, "mirrorfen", "p", ["x"])
	_assert(bad == null, "whisper with invalid preset rejected")


## A whisper with no audience is meaningless and must be rejected (no secret
## nobody can read, and it must never silently become a public message).
static func _test_whisper_rejects_empty_audience() -> void:
	print("T7 whisper with empty audience is rejected")
	var mm := LocationMessageManager.new()
	var none = mm.drop_whisper(0, "mirrorfen", "p", [])
	_assert(none == null, "empty-audience whisper rejected")
	var emptied = mm.drop_whisper(0, "mirrorfen", "p", [])
	_assert(emptied == null, "empty array rejected")
	_assert(mm.get_nearby("mirrorfen", 0, "anyone").is_empty(), "nothing stored from rejected whispers")
