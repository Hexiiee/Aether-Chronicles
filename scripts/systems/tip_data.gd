extends Resource
class_name TipData

# =============================================================================
# AETHERWALKER'S CODEX — TipData
#
# One TipData describes ONE player-facing system: what it is, when the game
# should surface it contextually, and which script it documents.
#
# ONBOARDING RULE (deliberate, do not "improve" this):
#   `explanation` is capped at SHORT_EXPLANATION_MAX_CHARS and is meant to be
#   1–2 sentences. Contextual tips are read mid-play, in a small banner, while
#   the player is doing something else. A paragraph is not read — it is
#   dismissed. Depth belongs in the Codex screen's optional detail, not here.
#
# COVERAGE CONTRACT:
#   `covers_system` MUST be the exact `class_name` of the script this tip
#   documents (e.g. "ForgeManager"), or — for the handful of feature scripts
#   that carry no class_name — the exact script filename ("wardrobe_manager.gd").
#   tests/test_codex_coverage.gd scans the manager/feature script directories,
#   collects every class_name it finds, and cross-references this field. A
#   class-named system with no matching tip is reported as a WARNING by name.
#
# ZERO-BALANCE RULE: tips never encode balance numbers that could drift out of
# sync with the systems themselves. They describe intent and interaction.
# =============================================================================

## Category buckets used by the Codex filter row.
enum Category {
	PROGRESSION,  ## Levels, EXP, stars, unlocks, difficulty, world access
	COSMETICS,    ## Wardrobe, skins, lanterns, paperdoll, cosmetic economy
	SOCIAL,       ## Guilds, parties, raids, bonds, messages, async presence
	COMBAT,       ## Damage, elements, reactions, cadence, encounters
	ECONOMY,      ## Currencies, drops, shops, forge, gacha, wallet
}

## Display labels for Category, used by the Codex UI filter buttons.
const CATEGORY_LABELS: Dictionary = {
	Category.PROGRESSION: "Progression",
	Category.COSMETICS: "Cosmetics",
	Category.SOCIAL: "Social",
	Category.COMBAT: "Combat",
	Category.ECONOMY: "Economy",
}

## Onboarding best practice: a contextual tip is 1–2 short sentences. Anything
## longer stops being glanceable. `is_valid()` enforces this so a too-long tip
## is caught by the test suite rather than shipping as a wall of text.
const SHORT_EXPLANATION_MAX_CHARS: int = 240

## Stable unique id, snake_case (e.g. "forge_dust_upgrades"). Used as the save
## key for the unlocked set, so renaming an id resets that tip for all players.
@export var id: String = ""

## Short human-readable title shown on the banner and the Codex list row.
@export var title: String = ""

## 1–2 sentence explanation. See SHORT_EXPLANATION_MAX_CHARS.
@export_multiline var explanation: String = ""

## The player state or action that fires this tip the first time it is met.
## This is a semantic trigger key (see TutorialManager.notify), NOT a timer —
## e.g. "first_forge_screen_opened", "wallet_forge_dust_gained".
@export var trigger_condition: String = ""

## Icon shown on the banner and Codex row. Optional; the UI falls back to a
## category-tinted dot when null so a missing art asset never blocks a tip.
@export var icon: Texture2D = null

## Which Codex filter bucket this tip belongs to.
@export var category: Category = Category.PROGRESSION

## The exact `class_name` (or script filename) this tip documents. Cross-
## referenced by tests/test_codex_coverage.gd. See COVERAGE CONTRACT above.
@export var covers_system: String = ""


## Human-readable category label for this tip.
func category_label() -> String:
	return String(CATEGORY_LABELS.get(category, "Progression"))


## Static form of category_label(), for UI code building the filter row.
static func label_for_category(cat: int) -> String:
	return String(CATEGORY_LABELS.get(cat, "Progression"))


## True when this entry is well-formed enough to ship. The test suite asserts
## this over every authored tip, so a malformed entry fails loudly rather than
## rendering as a blank banner at runtime.
func is_valid() -> bool:
	return validation_errors().is_empty()


## Detailed validation. Returns an array of human-readable problems; empty means
## the tip is valid. Kept separate from is_valid() so tests can report WHY.
func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if id.strip_edges() == "":
		errors.append("id is empty")
	if title.strip_edges() == "":
		errors.append("title is empty")
	if explanation.strip_edges() == "":
		errors.append("explanation is empty")
	elif explanation.length() > SHORT_EXPLANATION_MAX_CHARS:
		errors.append("explanation is %d chars, over the %d-char onboarding cap"
			% [explanation.length(), SHORT_EXPLANATION_MAX_CHARS])
	if trigger_condition.strip_edges() == "":
		errors.append("trigger_condition is empty")
	if covers_system.strip_edges() == "":
		errors.append("covers_system is empty")
	if not CATEGORY_LABELS.has(category):
		errors.append("category %d is not a valid Category" % category)
	return errors


## Serialisable summary (used by the Codex UI and by tests). Excludes the icon
## because a Texture2D is not save-data.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"title": title,
		"explanation": explanation,
		"trigger_condition": trigger_condition,
		"category": int(category),
		"category_label": category_label(),
		"covers_system": covers_system,
	}
