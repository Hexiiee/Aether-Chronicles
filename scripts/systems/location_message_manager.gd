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

# Visibility scope for a message. PUBLIC is the general feed anyone in the
# region can see. WHISPER (Mirrorfen lore: "secret-keeping, gossip chains") is
# the SAME preset-phrase mechanic but visible ONLY to the player's guild or a
# named bond-partner. The whisper adds `scope` + `allowed_ids` to the shared
# message record; nothing else changes (no free text, no new content path).
const SCOPE_PUBLIC := "public"
const SCOPE_WHISPER := "whisper"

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
	var msg = _make_message(preset_id, region_id, player_id, SCOPE_PUBLIC, [], text_override)
	if msg == null:
		return null
	_messages.append(msg)
	return msg


## Drop a WHISPER — the same curated-phrase mechanic as a public message, but
## scoped to a guild and/or a single bond-partner (Mirrorfen "gossip chain").
## `allowed_ids` is the set of viewer ids (guild member ids + the bond-partner
## id) permitted to see it. A whisper with no allowed ids is rejected: a secret
## nobody can read is not a secret worth storing.
func drop_whisper(preset_id: int, region_id: String, player_id: String, allowed_ids: Array, text_override: String = "") -> Variant:
	if allowed_ids == null or allowed_ids.is_empty():
		return null
	var msg = _make_message(preset_id, region_id, player_id, SCOPE_WHISPER, allowed_ids, text_override)
	if msg == null:
		return null
	_messages.append(msg)
	return msg


## Build a message record. Shared by public + whisper so the preset-only
## contract is enforced in exactly ONE place.
func _make_message(preset_id: int, region_id: String, player_id: String, scope: String, allowed_ids: Array, text_override: String) -> Variant:
	if not is_valid_preset(preset_id):
		return null
	_seq += 1
	return {
		"id": "lm_%d" % _seq,
		"preset_id": preset_id,
		"text": PRESET_MESSAGES[preset_id],   # authoritative, list-derived only
		"region_id": region_id,
		"author_id": player_id,
		"scope": scope,
		"allowed_ids": allowed_ids.duplicate(),
		"net_helpful": 0,
		"prominence": 0.5,
		"created_at_ms": 0,
		"expires_at_ms": 0,
	}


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


## Messages visible near a region to `viewer_id`. Public messages are visible
## to ANY viewer in the region; whispers are visible ONLY to viewers whose id
## is in the whisper's `allowed_ids` (the author's guild members + bond-partner).
## `now_ms` prunes expired ones. Sorted by prominence (helpful first).
## A whisper leaked to the wrong viewer NEVER appears, even in the same region.
func get_nearby(region_id: String, now_ms: int = 0, viewer_id: String = "") -> Array:
	var out: Array = []
	for m in _messages:
		if m["region_id"] != region_id:
			continue
		if now_ms > 0 and m["expires_at_ms"] > 0 and now_ms > m["expires_at_ms"]:
			continue
		if m["scope"] == SCOPE_WHISPER and not _can_see_whisper(m, viewer_id):
			continue
		out.append(m)
	out.sort_custom(func(a, b): return float(a["prominence"]) > float(b["prominence"]))
	return out


## Whisper visibility: the viewer must be explicitly allowed (guild member or
## bond-partner), and the empty-viewer case (anonymously browsing the public
## feed) must never reveal a whisper.
func _can_see_whisper(m: Dictionary, viewer_id: String) -> bool:
	if viewer_id == "":
		return false
	return str(viewer_id) in m.get("allowed_ids", [])


func clear_all() -> void:
	_messages.clear()
