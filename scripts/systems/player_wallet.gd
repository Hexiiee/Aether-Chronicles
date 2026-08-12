extends RefCounted
class_name PlayerWallet

# =============================================================================
# ITEM 3 (design doc Section 23) — PERSISTED PLAYER ECONOMY
#
# Holds soft currency, per-element crafting materials, per-element hero shards,
# owned cosmetics, and the pity counter. Save format mirrors
# ElementDiscoveryManager (user://*.save via store_var/get_var) so future
# raid/guild reward systems (Phase 6) can REUSE this same wallet for economy
# consistency — no separate shard-currency silo.
#
# apply_drop() performs the cosmetic-already-owned conversion (direct-unlock
# cosmetics that are already owned convert to a +50% currency bonus, so no
# drop is ever dead loot).
# =============================================================================

const SAVE_PATH := "user://player_wallet.save"

## Mirrors RewardManager.COSMETIC_OWNED_CURRENCY_BONUS (kept local so this module
## has no dependency on the global RewardManager class name at parse time).
const COSMETIC_OWNED_CURRENCY_BONUS := 0.5

var soft_currency: int = 0
var materials: Dictionary = {}          # element(int) -> count(int)
var hero_shards: Dictionary = {}        # element(int) -> count(int)
var owned_cosmetics: Dictionary = {}    # cosmetic_id(String) -> true
var owned_titles: Dictionary = {}       # title_id(String) -> title_name(String)
var pity_counter: int = 0
var guild_treasury: int = 0             # Section 21.3 pooled guild currency (separate from per-player soft_currency)
# --- Section 27.2 / 27.5: Umbral Star Shards (+1 star to ANY hero, element-agnostic) ---
var umbral_star_shards: int = 0
# --- Section 27.3: Forge Dust (gear upgrade currency) ---
var forge_dust: int = 0
# --- Section 27.6: Starlight (separate gacha currency, never coins/dust) ---
var starlight: int = 0
# --- Phase 1 resource gathering: Bricks + Floor pieces (dig-for-bricks loop) ---
# Bricks are harvested from a full Dig gauge (delve-distance, §14.7-style). Four
# Bricks auto-combine into one Floor piece (used by GuildBuilder BUILD_PIECES
# "floor"), so these two counters are the player-side build economy — separate
# from the guild-pooled treasury that tree-chopping (GuildResourceNode) feeds.
var bricks: int = 0
var floor_pieces: int = 0


## Apply one RewardManager drop result. Returns a small summary of what changed.
func apply_drop(drop: Dictionary) -> Dictionary:
	var gained: int = drop.get("currency", 0)
	var cid: String = drop.get("cosmetic_id", "")
	var newly_unlocked: bool = false
	if cid != "":
		if owned_cosmetics.get(cid, false):
			# Already owned -> convert to +50% currency (no dead loot).
			gained += int(round(float(gained) * COSMETIC_OWNED_CURRENCY_BONUS))
		else:
			owned_cosmetics[cid] = true
			newly_unlocked = true
	soft_currency += gained

	var m_elem: int = drop.get("material_element", -1)
	var m_count: int = drop.get("material_count", 0)
	if m_count > 0:
		materials[m_elem] = int(materials.get(m_elem, 0)) + m_count

	var s_elem: int = drop.get("shard_element", -1)
	var s_count: int = drop.get("shard_count", 0)
	if s_count > 0:
		hero_shards[s_elem] = int(hero_shards.get(s_elem, 0)) + s_count

	# Section 27.3/27.4 — Forge Dust: unconditional (not pity-gated), so it is
	# added whenever present regardless of material/cosmetic outcome.
	var fd: int = int(drop.get("forge_dust", 0))
	if fd > 0:
		forge_dust += fd

	# Section 27.6 — Starlight: dropped on boss kills only (handled by
	# RewardManager), kept separate from coins/dust. Unconditional when present.
	var sl: int = int(drop.get("starlight", 0))
	if sl > 0:
		starlight += sl

	return {"currency_gained": gained, "cosmetic_newly_unlocked": newly_unlocked}


func get_material(element: int) -> int:
	return int(materials.get(element, 0))


func get_shard(element: int) -> int:
	return int(hero_shards.get(element, 0))


## Section 27.2 — spend `count` hero shards of `element`. Returns false (and
## spends nothing) if underfunded. Used by ProgressionManager.star_up via a
## callback so star-ups draw from the one shared shard pool.
func spend_shard(element: int, count: int) -> bool:
	var have: int = int(hero_shards.get(element, 0))
	if count < 0 or have < count:
		return false
	hero_shards[element] = have - count
	return true


## Section 27.5 — Umbral Star Shards: +1 star to ANY hero, element-agnostic.
func add_umbral_star_shards(count: int) -> void:
	umbral_star_shards = max(0, umbral_star_shards + int(count))


func get_umbral_star_shards() -> int:
	return umbral_star_shards


## Section 27.3 — Forge Dust balance query.
func get_forge_dust() -> int:
	return forge_dust


## Section 27.3 — add Forge Dust to the wallet (grants, not spends).
func add_forge_dust(amount: int) -> void:
	forge_dust = max(0, forge_dust + int(amount))


## Add soft currency (Arena/Guild rewards, etc.). Kept as a helper so reward
## sources route through one method rather than mutating soft_currency directly.
func add_coins(amount: int) -> void:
	soft_currency = max(0, soft_currency + int(amount))


## Section 27.3 — spend Forge Dust. Returns false (no spend) if underfunded.
func spend_forge_dust(amount: int) -> bool:
	if amount < 0 or forge_dust < amount:
		return false
	forge_dust -= amount
	return true


## Section 27.6 — Starlight balance query.
func get_starlight() -> int:
	return starlight


## Section 27.6 — spend Starlight (a Wish pull). Returns false (no spend) if
## underfunded. Called via StarlightWish's spend callback to the one pool.
func spend_starlight(amount: int) -> bool:
	if amount < 0 or starlight < amount:
		return false
	starlight -= amount
	return true


## Phase 1 resource gathering — add `amount` Bricks and auto-combine every 4
## into a Floor piece. Returns the number actually added (0 if amount <= 0).
func add_bricks(amount: int) -> int:
	var n := int(amount)
	if n <= 0:
		return 0
	bricks = max(0, bricks + n)
	_auto_convert_bricks()
	return n


## 4 Bricks -> 1 Floor piece, repeated while affordable (so e.g. adding 9 bricks
## yields 2 Floor pieces and leaves 1 Brick). Mirrors the SteamWorld "dig
## underground to fuel the surface" loop: the surface (floor) is built from the
## underground (bricks).
func _auto_convert_bricks() -> void:
	while bricks >= 4:
		bricks -= 4
		floor_pieces += 1


## Spend `amount` Bricks (e.g. future brick-denominated costs). Returns false if
## underfunded.
func spend_bricks(amount: int) -> bool:
	if amount < 0 or bricks < amount:
		return false
	bricks -= amount
	return true


## Add Floor pieces directly (grants, not spends).
func add_floor_pieces(amount: int) -> int:
	var n := int(amount)
	if n <= 0:
		return 0
	floor_pieces = max(0, floor_pieces + n)
	return n


## Spend `amount` Floor pieces (consumed when placing a "floor" piece in the
## GuildBuilder freeform builder). Returns false if underfunded.
func spend_floor_pieces(amount: int) -> bool:
	if amount < 0 or floor_pieces < amount:
		return false
	floor_pieces -= amount
	return true


## Consume 1 Umbral Star Shard. Returns false (no spend) if none held.
func spend_umbral_star_shard() -> bool:
	if umbral_star_shards < 1:
		return false
	umbral_star_shards -= 1
	return true


func has_cosmetic(id: String) -> bool:
	return owned_cosmetics.get(id, false)


## Grant a cosmetic title. Returns false if already owned (no dead loot).
func grant_title(id: String, name: String) -> bool:
	if owned_titles.has(id):
		return false
	owned_titles[id] = name
	return true


func has_title(id: String) -> bool:
	return owned_titles.has(id)


## Section 21.3 — pooled guild currency. Separate from per-player soft_currency so
## guild spending never touches a member's personal wallet (competitive-integrity:
## the guild economy is its own pool, no power-creep vector).
func deposit_guild_treasury(amount: int) -> void:
	guild_treasury = max(0, guild_treasury + int(amount))


## Spend from the pooled treasury. Returns false (and spends nothing) if underfunded.
## Officer+ permission is enforced by GuildManager before calling this.
func spend_guild_treasury(amount: int) -> bool:
	if amount < 0 or guild_treasury < amount:
		return false
	guild_treasury -= int(amount)
	return true


func save_progress() -> void:
	var data := {
		"soft_currency": soft_currency,
		"materials": materials,
		"hero_shards": hero_shards,
		"owned_cosmetics": owned_cosmetics,
		"owned_titles": owned_titles,
		"pity_counter": pity_counter,
		"guild_treasury": guild_treasury,
		"umbral_star_shards": umbral_star_shards,
		"forge_dust": forge_dust,
		"starlight": starlight,
		"bricks": bricks,
		"floor_pieces": floor_pieces
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_var(data)
		f.close()


func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f:
		var data = f.get_var()
		f.close()
		if data is Dictionary:
			soft_currency = int(data.get("soft_currency", 0))
			materials = data.get("materials", {})
			hero_shards = data.get("hero_shards", {})
			owned_cosmetics = data.get("owned_cosmetics", {})
			owned_titles = data.get("owned_titles", {})
			pity_counter = int(data.get("pity_counter", 0))
			guild_treasury = int(data.get("guild_treasury", 0))
			umbral_star_shards = int(data.get("umbral_star_shards", 0))
			forge_dust = int(data.get("forge_dust", 0))
			starlight = int(data.get("starlight", 0))
			bricks = int(data.get("bricks", 0))
			floor_pieces = int(data.get("floor_pieces", 0))


func reset_progress() -> void:
	soft_currency = 0
	materials = {}
	hero_shards = {}
	owned_cosmetics = {}
	owned_titles = {}
	pity_counter = 0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
