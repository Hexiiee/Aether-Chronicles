extends RefCounted
class_name RewardManager

# =============================================================================
# ITEM 3 (design doc Section 23) — STANDARD (non-raid) DUNGEON KILL/DROP TABLE
#
# Pure logic module. RNG is injected so tests are deterministic. Reuses:
#   - RegionData.get_danger_tier / get_native_element (existing world data)
#   - BattleCalculator.get_luck_reward_multiplier (existing Luck hook, additive,
#     post-battle — the §8.4 combat/balance math is NEVER touched here)
#
# `difficulty_reward_mult` is a parameter (default 1.0) so the Hard tier
# (Item 2) can scale payouts WITHOUT modifying this module.
#
# DESIGN DECISIONS (see GAME_DESIGN_SUMMARY.md Section 23):
#   - Hero shards drop at 100% per kill (Section 17.4 generous pacing preserved).
#   - The pity floor therefore targets the RARE drops: after PITY_THRESHOLD
#     consecutive kills yielding NEITHER a material NOR a cosmetic (shard +
#     currency are always permitted — currency is the unconditional baseline),
#     the next kill is forced to include a material.
# =============================================================================

const PITY_THRESHOLD := 10
const COSMETIC_OWNED_CURRENCY_BONUS := 0.5

## Per-kill baseline soft currency before multipliers: 8 * danger_tier.
const CURRENCY_PER_TIER := 8
const BOSS_CURRENCY_MULT := 6.0

## Drop chances (0.0..1.0).
const MATERIAL_CHANCE_NORMAL := 0.35
const MATERIAL_CHANCE_BOSS := 0.60
const MATERIAL_COUNT_BOSS := 2
const SHARD_CHANCE_NORMAL := 1.0
const SHARD_CHANCE_BOSS := 1.0
const SHARD_BONUS_BOSS := 1
const COSMETIC_CHANCE_NORMAL := 0.015
const COSMETIC_CHANCE_BOSS := 0.04

# --- Section 27.4: Forge Dust (gear-upgrade currency) ----------------------
# Unconditional (NOT pity-gated), rolled per kill and scaled by monster type.
# Values are named consts (placeholders for playtesting).
const FORGE_DUST_MINION_MIN := 10
const FORGE_DUST_MINION_MAX := 20
const FORGE_DUST_NORMAL_MIN := 15
const FORGE_DUST_NORMAL_MAX := 30
const FORGE_DUST_BOSS_MIN := 30
const FORGE_DUST_BOSS_MAX := 50

# --- Section 27.6: Starlight (gacha currency) ------------------------------
# Boss kills ONLY: 50% chance of 15-30. Never minion/normal (secondary path).
const STARLIGHT_BOSS_MIN := 15
const STARLIGHT_BOSS_MAX := 30
const STARLIGHT_BOSS_CHANCE := 0.5

## Element -> crafting material display name. NONE_ELEMENT -> neutral "Wild".
static var MATERIALS: Dictionary = {
	ElementData.Element.PYRE: "Emberdust",
	ElementData.Element.AQUA: "Tidal Salt",
	ElementData.Element.TERRA: "Stoneheart Resin",
	ElementData.Element.VENTUS: "Gale Feather",
	ElementData.Element.FULMEN: "Stormfilament",
	ElementData.Element.LUX: "Sunpetal",
	ElementData.Element.UMBRA: "Umbral Ash",
	ElementData.Element.GLACIES: "Frost Shard",
	ElementData.Element.SONA: "Resonant String",
	ElementData.Element.AETHER: "Voidlight",
	RegionData.NONE_ELEMENT: "Wild Sigil"
}

# --- Section 17.4: Boss monster -> complete hero card (bypass fusion) -------
# A boss kill CAN drop a complete hero card directly (no 3-shard fusion needed).
# The drop is deterministic per region (a "targeted hunt", doc §17.3/§17.4) and
# element-aligned: each region's boss drops a specific hero of that region's
# native element. Chanced so it stays a rare, rewarding event, not a slot machine.
const BOSS_HERO_DROP_CHANCE := 0.25

## Element -> the themed "lord" hero a boss of that element drops. These are the
## named, non-numbered hero cards (hero_ignis, hero_marina, ...) — the collectible
## champions of each element, the natural boss prizes.
static var ELEMENT_BOSS_HERO: Dictionary = {
	ElementData.Element.PYRE: "hero_ignis",
	ElementData.Element.AQUA: "hero_marina",
	ElementData.Element.TERRA: "hero_stone",
	ElementData.Element.VENTUS: "hero_zephyr",
	ElementData.Element.FULMEN: "hero_volt",
	ElementData.Element.LUX: "hero_dawn",
	ElementData.Element.UMBRA: "hero_shade",
	ElementData.Element.GLACIES: "hero_frost",
	ElementData.Element.SONA: "hero_harmonist",
	ElementData.Element.AETHER: "hero_void"
}

## Per-region boss drop table (region_id -> {hero_id, element}). Element-less
## regions (wilds/dungeons with NONE_ELEMENT) map to a thematic hero so the hunt
## still resolves. This is the explicit "targeted hunt" drop table the doc calls
## for — overriding ELEMENT_BOSS_HERO where a region wants a specific prize.
static var BOSS_HERO_DROPS: Dictionary = {
	# Nations (native-element lords).
	"emberhold": {"hero_id": "hero_ignis", "element": ElementData.Element.PYRE},
	"mirrorfen": {"hero_id": "hero_marina", "element": ElementData.Element.AQUA},
	"stonewarren": {"hero_id": "hero_stone", "element": ElementData.Element.TERRA},
	"kitehollow": {"hero_id": "hero_zephyr", "element": ElementData.Element.VENTUS},
	"voltspire": {"hero_id": "hero_volt", "element": ElementData.Element.FULMEN},
	"dawnvault": {"hero_id": "hero_dawn", "element": ElementData.Element.LUX},
	# Wilds (themed lords).
	"shadow_abyss": {"hero_id": "hero_shade", "element": ElementData.Element.UMBRA},
	"frozen_peaks": {"hero_id": "hero_frost", "element": ElementData.Element.GLACIES},
	"sona_valley": {"hero_id": "hero_harmonist", "element": ElementData.Element.SONA},
	"aether_gateway": {"hero_id": "hero_void", "element": ElementData.Element.AETHER},
	"hollow_wilds": {"hero_id": "hero_boulderheart", "element": ElementData.Element.TERRA},
	"ash_reaches": {"hero_id": "hero_ember", "element": ElementData.Element.PYRE},
	"root_fen": {"hero_id": "hero_coral", "element": ElementData.Element.AQUA},
	"gate_verge_warrens": {"hero_id": "hero_gale", "element": ElementData.Element.VENTUS},
	# Dungeons (thematic to their sealed element).
	"whispering_catacombs": {"hero_id": "hero_shade", "element": ElementData.Element.UMBRA},
	"frozen_summit": {"hero_id": "hero_frost", "element": ElementData.Element.GLACIES},
	"symphony_of_spires": {"hero_id": "hero_harmonist", "element": ElementData.Element.SONA},
	"aether_rift": {"hero_id": "hero_void", "element": ElementData.Element.AETHER},
	"philippines_typhoon": {"hero_id": "hero_marina", "element": ElementData.Element.AQUA}
}

## Resolve the boss hero-card drop for a region. Returns {hero_id, element}, or
## {} when the region has no known boss prize. Prefers the explicit per-region
## table, then falls back to the element-aligned lord for the region's element.
static func get_boss_drop(region_id: String) -> Dictionary:
	if BOSS_HERO_DROPS.has(region_id):
		return BOSS_HERO_DROPS[region_id]
	var elem: int = RegionData.get_native_element(region_id)
	if ELEMENT_BOSS_HERO.has(elem):
		return {"hero_id": ELEMENT_BOSS_HERO[elem], "element": elem}
	return {}

## Convenience: just the hero_id, or "" when none.
static func get_boss_drop_hero(region_id: String) -> String:
	var d: Dictionary = get_boss_drop(region_id)
	return d.get("hero_id", "")

## Convenience: just the element, or -1 when none.
static func get_boss_drop_element(region_id: String) -> int:
	var d: Dictionary = get_boss_drop(region_id)
	return int(d.get("element", -1))


## Element -> direct-unlock cosmetic (predetermined by theme, NOT gacha).
static var COSMETICS: Dictionary = {
	ElementData.Element.PYRE: {"id": "ember_circlet", "name": "Emberforge Circlet", "slot": "Head"},
	ElementData.Element.AQUA: {"id": "tideglass_pendant", "name": "Tideglass Pendant", "slot": "Neck"},
	ElementData.Element.TERRA: {"id": "rootwood_satchel", "name": "Rootwood Satchel", "slot": "Waist"},
	ElementData.Element.VENTUS: {"id": "galewing_cape", "name": "Galewing Cape", "slot": "Back"},
	ElementData.Element.FULMEN: {"id": "stormfilament_charm", "name": "Stormfilament Charm", "slot": "Ears/Tufts"},
	ElementData.Element.LUX: {"id": "gilded_halo", "name": "Gilded Halo", "slot": "Head"},
	ElementData.Element.UMBRA: {"id": "umbral_veil", "name": "Umbral Veil", "slot": "Face"},
	ElementData.Element.GLACIES: {"id": "frostbloom_corsage", "name": "Frostbloom Corsage", "slot": "Body"},
	ElementData.Element.SONA: {"id": "resonant_bell", "name": "Resonant Bell", "slot": "Hands"},
	ElementData.Element.AETHER: {"id": "voidlight_diadem", "name": "Voidlight Diadem", "slot": "Head"},
	RegionData.NONE_ELEMENT: {"id": "wanderer_charm", "name": "Wanderer's Charm", "slot": "Neck"}
}


static func get_material_name(element: int) -> String:
	return MATERIALS.get(element, "Wild Sigil")


static func get_shard_name(element: int) -> String:
	if element == RegionData.NONE_ELEMENT:
		return "Wild Shard"
	return ElementData.get_element_name(element) + " Shard"


## Returns the predetermined cosmetic dict for an element, or the neutral one.
static func get_cosmetic_for_element(element: int) -> Dictionary:
	return COSMETICS.get(element, COSMETICS.get(RegionData.NONE_ELEMENT, {}))


# -----------------------------------------------------------------------------
# CORE ROLL
#
# `rng` is any object exposing randf() -> float (duck-typed so tests can inject
# a scripted RNG). `pity_state` is a Dictionary owned by the caller and mutated
# here: {"counter": int}. It is the only cross-call state (so a real game can
# persist it via PlayerWallet).
# -----------------------------------------------------------------------------

static func roll_kill_drop(
	dungeon_id: String,
	is_boss: bool,
	difficulty_reward_mult: float,
	party_lck: Array,
	rng,
	pity_state: Dictionary,
	boss_drop_hero_id: String = "",
	boss_drop_element: int = -1
) -> Dictionary:
	var danger_tier: int = RegionData.get_danger_tier(dungeon_id)
	var element: int = RegionData.get_native_element(dungeon_id)
	var luck_mult: float = BattleCalculator.get_luck_reward_multiplier(party_lck)
	var base_currency: float = float(CURRENCY_PER_TIER) * float(danger_tier)
	if is_boss:
		base_currency *= BOSS_CURRENCY_MULT
	var currency: int = int(round(base_currency * difficulty_reward_mult * luck_mult))

	var result := {
		"currency": currency,
		"material_element": -1,
		"material_name": "",
		"material_count": 0,
		"shard_element": -1,
		"shard_name": "",
		"shard_count": 0,
		"cosmetic_id": "",
		"cosmetic_name": "",
		"cosmetic_slot": "",
		"forge_dust": 0,
		"starlight": 0,
		"pity_triggered": false,
		# Section 17.4 — boss monsters CAN drop a complete hero card (bypass fusion).
		"hero_card_id": "",
		"hero_card_element": -1
	}

	# Hero shard — 100% (Section 17.4 generous pacing preserved).
	result["shard_element"] = element
	result["shard_name"] = get_shard_name(element)
	result["shard_count"] = 1
	if is_boss:
		result["shard_count"] = 2

	# Section 27.4 — Forge Dust: UNCONDITIONAL (not pity-gated), rolled every
	# kill and scaled by monster type only. Uses an INDEPENDENT internal RNG so
	# it never consumes a value from the caller's `rng` (material/cosmetic/pity
	# sequence stays exactly as designed). Seeded deterministically per kill.
	var fd_min: int = FORGE_DUST_NORMAL_MIN
	var fd_max: int = FORGE_DUST_NORMAL_MAX
	if is_boss:
		fd_min = FORGE_DUST_BOSS_MIN
		fd_max = FORGE_DUST_BOSS_MAX
	elif danger_tier <= 1:
		# The doc's "minion/creep" bucket: low-tier zones (danger_tier 1) are
		# treated as minion-level encounters; higher tiers use the normal range.
		fd_min = FORGE_DUST_MINION_MIN
		fd_max = FORGE_DUST_MINION_MAX
	# Local RNG, reseeded deterministically per kill from dungeon/boss/tier so
	# results are reproducible. Kept local (not a member) because it carries no
	# state between calls and never consumes a value from the caller's `rng`
	# (material/cosmetic/pity sequence stays exactly as designed).
	var forge_rng := RandomNumberGenerator.new()
	forge_rng.seed = (dungeon_id.hash() ^ (int(is_boss) * 7919) ^ (danger_tier * 104729)) & 0x7FFFFFFF
	result["forge_dust"] = int(round(fd_min + (fd_max - fd_min) * forge_rng.randf()))

	# Section 27.6 — Starlight: on BOSS kills only, 50% chance of 15-30. Uses
	# the same independent per-kill RNG (seeded from dungeon/boss/tier) so it
	# never consumes a value from the caller's `rng`. Never drops on minion/
	# normal kills, keeping it a secondary path (per spec).
	if is_boss:
		var sl_rng := RandomNumberGenerator.new()
		sl_rng.seed = (dungeon_id.hash() ^ (int(is_boss) * 7919) ^ (danger_tier * 104729) ^ 0x5B5) & 0x7FFFFFFF
		if sl_rng.randf() < 0.5:
			result["starlight"] = int(round(STARLIGHT_BOSS_MIN + (STARLIGHT_BOSS_MAX - STARLIGHT_BOSS_MIN) * sl_rng.randf()))

	# Element-aligned crafting material.
	var mat_chance: float = MATERIAL_CHANCE_NORMAL
	if is_boss:
		mat_chance = MATERIAL_CHANCE_BOSS
	if rng.randf() < mat_chance:
		result["material_element"] = element
		result["material_name"] = get_material_name(element)
		result["material_count"] = 1
		if is_boss:
			result["material_count"] = MATERIAL_COUNT_BOSS

	# Cosmetic — direct unlock, predetermined by theme (NOT gacha).
	var cos_chance: float = COSMETIC_CHANCE_NORMAL
	if is_boss:
		cos_chance = COSMETIC_CHANCE_BOSS
	if rng.randf() < cos_chance:
		var cos := get_cosmetic_for_element(element)
		if not cos.is_empty():
			result["cosmetic_id"] = cos["id"]
			result["cosmetic_name"] = cos["name"]
			result["cosmetic_slot"] = cos["slot"]

	# Pity floor: force a material if PITY_THRESHOLD consecutive kills yielded
	# NEITHER a material NOR a cosmetic (shard + currency always permitted;
	# currency is the unconditional baseline, so it does not count).
	var got_meaningful: bool = (result["material_count"] > 0) or (result["cosmetic_id"] != "")
	if got_meaningful:
		pity_state["counter"] = 0
	else:
		var counter: int = pity_state.get("counter", 0)
		counter += 1
		if counter >= PITY_THRESHOLD:
			pity_state["counter"] = 0
			result["material_element"] = element
			result["material_name"] = get_material_name(element)
			result["material_count"] = 1
			result["pity_triggered"] = true
		else:
			pity_state["counter"] = counter

	# Section 17.4 — boss monster CAN drop a complete hero card, bypassing the
	# 3-shard fusion. Deterministic per region (the boss hero is resolved by the
	# caller from RewardManager.get_boss_drop and passed in). Same caller `rng` so
	# tests can force the roll deterministically.
	if is_boss and boss_drop_hero_id != "" and rng.randf() < BOSS_HERO_DROP_CHANCE:
		result["hero_card_id"] = boss_drop_hero_id
		result["hero_card_element"] = boss_drop_element

	return result
