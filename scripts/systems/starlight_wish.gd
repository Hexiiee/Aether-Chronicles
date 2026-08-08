extends RefCounted
class_name StarlightWish

# =============================================================================
# SECTION 27.6 — STARLIGHT WISH SYSTEM (standalone gacha pull)
#
# A separate gacha from the Hollow Peddler. Runs on its own currency `starlight`
# (held in PlayerWallet, never coins/dust). The player picks ONE of 3 pools;
# each pool contains Legendary-tier-or-higher skins only. Pity mirrors
# RewardManager's per-call counter pattern but is TRACKED PER POOL (3
# independent counters, not 1 shared): force a hit on the 80th pull since the
# last, then reset that pool's counter.
#
# Like ForgeManager / HollowPeddler, this is a RefCounted logic module; the
# wallet interactions are delegated to the caller via Callable callbacks so
# Starlight stays in the single PlayerWallet pool (no silo).
# =============================================================================

const WISH_COST := 160
const PITY_THRESHOLD := 80

enum Pool { PROTAGONIST = 0, LANTERN = 1, HERO_CARD = 2 }

const POOL_NAMES := {
	Pool.PROTAGONIST: "Protagonist Skins",
	Pool.LANTERN: "Lantern Skins",
	Pool.HERO_CARD: "Hero Card Skins"
}

# Legendary+-only skin pools (placeholder catalog; each entry a skin id).
const POOL_CATALOG: Dictionary = {
	Pool.PROTAGONIST: ["protagonist_skin_legend_01", "protagonist_skin_legend_02", "protagonist_skin_sss_01"],
	Pool.LANTERN: ["lantern_skin_legend_01", "lantern_skin_legend_02", "lantern_skin_sss_01"],
	Pool.HERO_CARD: ["hero_card_skin_legend_01", "hero_card_skin_legend_02", "hero_card_skin_sss_01"]
}


# --- Callbacks (wired by the host, typically GameManager) -------------------
# func() -> int        : current starlight balance
# func(amount) -> bool : spend `amount` starlight (false = can't afford)
var get_starlight_callback: Callable = Callable()
var spend_starlight_callback: Callable = Callable()
# func(pool, skin_id) -> bool : grant the pulled skin; false = already owned
var grant_skin_callback: Callable = Callable()

# Per-pool pity counters (persisted by the host alongside the wallet).
var pity_counters: Dictionary = {Pool.PROTAGONIST: 0, Pool.LANTERN: 0, Pool.HERO_CARD: 0}


## Per-pull cost (placeholder 160; kept as a const for easy retuning).
func pull_cost() -> int:
	return WISH_COST


## Attempt a Wish pull from `pool`. Returns a result Dictionary.
func wish(pool: int) -> Dictionary:
	if not POOL_CATALOG.has(pool):
		return {"ok": false, "reason": "unknown_pool"}
	if not _can_afford(WISH_COST):
		return {"ok": false, "reason": "insufficient_starlight"}

	# Spend first; on failure spend nothing (mirrors ForgeManager pattern).
	if spend_starlight_callback.is_valid():
		if not spend_starlight_callback.call(WISH_COST):
			return {"ok": false, "reason": "insufficient_starlight"}

	var catalog: Array = POOL_CATALOG[pool]
	var pitied: bool = false
	var counter: int = int(pity_counters.get(pool, 0)) + 1
	if counter >= PITY_THRESHOLD:
		pitied = true
		pity_counters[pool] = 0
	else:
		pity_counters[pool] = counter

	# Pity FORCES a hit; a normal pull is still a guaranteed skin from the
	# selected pool (every pull yields a skin — this is a wish, not a miss).
	# Seeded by pool + counter so a replay is reproducible but varied.
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(pool) * 2654435761 + counter * 40503 + (1 if pitied else 0)) & 0x7FFFFFFF
	var skin_id: String = catalog[rng.randi_range(0, catalog.size() - 1)]

	if grant_skin_callback.is_valid():
		if not grant_skin_callback.call(pool, skin_id):
			# Already owned is still a valid pull outcome (no dead loot here is
			# out of scope for the wish; we surface it rather than re-roll).
			return {"ok": true, "pool": pool, "skin_id": skin_id, "pity": pitied,
					"already_owned": true}
	return {"ok": true, "pool": pool, "skin_id": skin_id, "pity": pitied, "already_owned": false}


func _can_afford(cost: int) -> bool:
	if not get_starlight_callback.is_valid():
		return false
	return int(get_starlight_callback.call()) >= cost
