extends RefCounted
class_name LocationMessageManager

# =============================================================================
# FEATURE 2 — PRESET LOCATION MESSAGES (Dark Souls-style)
#
# Players drop a curated, list-selected phrase at their current location. This
# is DELIBERATELY not free-text chat: there is no text input field anywhere,
# so a small team never has to build moderation / abuse-reporting infrastructure.
# Nearby players see messages and can rate them helpful / unhelpful, which
# adjusts how long the message persists and how prominently it shows.
#
# Async + no-live-connection: messages are stored locally (and would sync via
# the §27.10 backend snapshot pattern in a full build); this module is the
# logic layer that enforces the preset-only contract and the rating model.
# =============================================================================

# The ONLY phrases a player may drop. Anything not in this list is rejected.
# Curated ~18 entries. Calamity names use a [X] token the UI fills from the
# active region's danger table (still list-selected, never free text).
const PRESET_MESSAGES: Array[String] = [
	"A Hollow Peddler was seen near here.",
	"Watch for a [X] Calamity.",
	"Good burrow spot.",
	"Avoid the open basin at night.",
	"Ferals nest past this ridge.",
	"Safe glade — sleep here.",
	"Supply crate respawned upstream.",
	"Guild defense holding strong.",
	"Lost traveler heading to Stonewarren.",
	"Rift shimmer — don't linger.",
	"Fresh foraging nodes east.",
	"Beware the tide on weekends.",
	"Quiet zone, good for crafting.",
	"Echo of a wanderer passed by.",
	"Hidden path behind the falls.",
	"Wardrobe merchant in town.",
	"Tutorial shrine restored.",
	"Claim your login streak here.",
]

# How long (seconds) a message persists at neutral rating, and the swing.
const BASE_PERSIST_SEC := 86400.0      # 24h baseline
const HELPFUL_BONUS_SEC := 43200.0     # +12h per net helpful rating
const UNHELPFUL_PENALTY_SEC := 21600.0 # -6h per net unhelpful rating
const MIN_PERSIST_SEC := 3600.0        # floor 1h
const MAX_PERSIST_SEC := 259200.0      # cap 3d

# Prominence weighting: helpful pushes up, unhelpful pushes down (0.0..1.0).
const HELPFUL_PROMINENCE := 0.15
const UNHELPFUL_PROMINENCE := -0.2

var _messages: Array[Dictionary] = []
var _seq: int = 0


## True iff `preset_id` is a valid, list-selected phrase index. Free-text or
## out-of-range ids are NEVER accepted.
func is_valid_preset(preset_id: int) -> bool:
	return preset_id >= 0 and preset_id < PRESET_MESSAGES.size()


## Drop a preset message at a location. Returns the created message dict, or
## null if the preset is invalid. `text_override` is intentionally IGNORED —
## the only accepted content is PRESET_MESSAGES[preset_id].
func drop_message(preset_id: int, region_id: String, player_id: String, text_override: String = "") -> Variant:
	if not is_valid_preset(preset_id):
		return null
	_seq += 1
	var msg := {
		"id": "lm_%d" % _seq,
		"preset_id": preset_id,
		"text": PRESET_MESSAGES[preset_id],   # authoritative, list-derived only
		"region_id": region_id,
		"author_id": player_id,
		"net_helpful": 0,
		"prominence": 0.5,
		"created_at_ms": 0,
		"expires_at_ms": 0,
	}
	_messages.append(msg)
	return msg


## Rate a message helpful (true) or unhelpful (false). Adjusts persistence and
## prominence. Returns the updated message, or null if not found.
func rate_message(message_id: String, helpful: bool) -> Variant:
	for m in _messages:
		if m["id"] == message_id:
			m["net_helpful"] += 1 if helpful else -1
			var delta := HELPFUL_PROMINENCE if helpful else UNHELPFUL_PROMINENCE
			m["prominence"] = clampf(m["prominence"] + delta, 0.0, 1.0)
			_recompute_expiry(m)
			return m
	return null


func _recompute_expiry(m: Dictionary) -> void:
	var swing := float(m["net_helpful"]) * (HELPFUL_BONUS_SEC if m["net_helpful"] >= 0 else UNHELPFUL_PENALTY_SEC)
	var life := BASE_PERSIST_SEC + swing
	life = clampf(life, MIN_PERSIST_SEC, MAX_PERSIST_SEC)
	m["expires_at_ms"] = m["created_at_ms"] + int(life * 1000.0)


## Messages visible near a region. `now_ms` prunes expired ones. Sorted by
## prominence (helpful first).
func get_nearby(region_id: String, now_ms: int = 0) -> Array:
	var out: Array = []
	for m in _messages:
		if m["region_id"] != region_id:
			continue
		if now_ms > 0 and m["expires_at_ms"] > 0 and now_ms > m["expires_at_ms"]:
			continue
		out.append(m)
	out.sort_custom(func(a, b): return float(a["prominence"]) > float(b["prominence"]))
	return out


func clear_all() -> void:
	_messages.clear()
