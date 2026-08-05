extends RefCounted
class_name MemeTierManager

# =============================================================================
# ITEM 4 (design doc Section 25) — "???" MEME DIFFICULTY TIER
#
# A SECRET, cosmetic-only tier unlocked after clearing a dungeon on Hard
# (Nightmare deferred per Section 24). Themed as an affectionate, self-aware nod
# to Filipino gamer culture (typhoons, floods, brownouts, traffic) — NOT
# political, NOT referencing real hardship/damage/loss. Purely playful
# atmosphere with ZERO gameplay/stat penalty.
#
# This module is the LOGIC + METADATA layer. The actual visual rendering
# (rain/wind overlay, camera shake, walk-cycle swap, screen flicker, enemy
# "gridlock" freeze, stumble animation) requires shader/animation assets that
# do not exist yet — same deferred-application posture as §14.9 geometry and
# the Section 24 _create_unit hook. get_effects() hands the render layer a
# concrete, stat-free effect list to drive those visuals when they land.
#
# Completion reward: a purely cosmetic title (no power), consistent with the
# cosmetic-only monetization rule. Persisted via PlayerWallet.owned_titles.
# =============================================================================

const TITLE_ID := "bayanihan_spirit"
const TITLE_NAME := "Bayanihan Spirit"

## The five meme effects. Every entry is flagged stat_effect = false — this tier
## never touches combat/balance. `visual` tells the render layer what kind of
## effect to play; parameters are hints for the future UI/animation work.
static var EFFECTS: Array = [
	{
		"id": "bagyo", "name": "Bagyo Mode", "visual": "overlay", "stat_effect": false,
		"desc": "Rain/wind screen overlay, occasional camera shake.",
		"params": {"shake_chance": 0.05}
	},
	{
		"id": "baha", "name": "Baha Pool Party", "visual": "ground", "stat_effect": false,
		"desc": "Shallow-water shimmer on floor tiles; splash/wade animation replaces the normal walk cycle.",
		"params": {}
	},
	{
		"id": "kuryente", "name": "Kuryente Interruption", "visual": "screen", "stat_effect": false,
		"desc": "Brief screen flicker-to-black, then resumes. Cosmetic only — NOT an actual disconnect.",
		"params": {"flicker_seconds": 0.4}
	},
	{
		"id": "edsa", "name": "EDSA Traffic", "visual": "entity", "stat_effect": false,
		"desc": "An enemy occasionally freezes mid-attack for a beat, like gridlock — a tempo joke, not real lag.",
		"params": {"freeze_beats": 1}
	},
	{
		"id": "pothole", "name": "Pothole Stumble", "visual": "entity", "stat_effect": false,
		"desc": "Small cosmetic stumble animation over a ground-crack decal.",
		"params": {}
	}
]


## `flag_source` is any object exposing get_flag/set_flag (e.g. GameManager's
## element_discovery). Duck-typed; null -> locked / no-op.
static func is_unlocked(flag_source) -> bool:
	if flag_source == null:
		return false
	return flag_source.get_flag("meme_tier_unlocked", false)


## Unlock the tier and grant its cosmetic title. `wallet` (optional) receives the
## title via grant_title(); pass null to only set the flag.
static func unlock(flag_source, wallet = null) -> void:
	if flag_source == null:
		return
	flag_source.set_flag("meme_tier_unlocked", true)
	if wallet != null:
		wallet.grant_title(TITLE_ID, TITLE_NAME)


## The stat-free effect list the render layer should apply while this tier is on.
static func get_effects() -> Array:
	return EFFECTS


static func get_completion_title() -> Dictionary:
	return {"id": TITLE_ID, "name": TITLE_NAME}


## Guard assertion helper: this tier must NEVER carry a gameplay/stat effect.
static func has_any_stat_effect() -> bool:
	for e in EFFECTS:
		if e.get("stat_effect", false):
			return true
	return false
