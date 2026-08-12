extends RefCounted
class_name ProgressionManager

# =============================================================================
# SECTION 27.1 + 27.2 — PROGRESSION & HERO POWER

## Emitted whenever the Aetherling reaches a new level. GameManager listens to
## this to grant the Freewing Mantle at Level 100 (§16.1 Freewing Mantle flight).
signal aetherling_leveled(new_level: int)
#
# Single owner of:
#   - Aetherling EXP / level  (account-wide, gates content + sets hero cap)
#   - Per-hero EXP / level    (only the 3 active battle heroes earn Hero EXP)
#   - Hero star-ups           (consumes element-locked shards)
#
# All currency/material logic stays in PlayerWallet (per MASTER_PROMPT DO list);
# this module only owns LEVELS / STARS / EXP and the cap math. Star-up consumes
# shards already held in PlayerWallet.hero_shards (delegated via callbacks so
# this module has no hard dependency on PlayerWallet at parse time).
#
# All numeric values are named constants (placeholders for playtesting).
# =============================================================================

const SAVE_PATH := "user://progression.save"

# --- Section 27.1 EXP grants (x danger_tier) -------------------------------
const AETHERLING_EXP_MINION := 2
const AETHERLING_EXP_NORMAL := 5
const AETHERLING_EXP_BOSS_MULT := 6
const HERO_EXP_MINION := 10
const HERO_EXP_NORMAL := 15
const HERO_EXP_BOSS_MULT := 8

# --- Hero level cap formula -------------------------------------------------
const HERO_LEVEL_CAP_RATIO := 5   # hero_cap = min(HERO_LEVEL_CAP_MAX, aetherling_level * 5)

# --- Section 27.2 Star-up shard costs (PER-STEP, NOT cumulative) -----------
# Cumulative shards to reach each star: ★1=3 (initial fusion), ★2=9, ★3=27,
# ★4=81, ★5=243. The 3-shard ★1 fusion is a one-time unlock; each STAR-UP
# STEP (going ★N -> ★N+1) costs the DIFFERENCE: ★1->★2 = 6, ★2->★3 = 18,
# ★3->★4 = 54, ★4->★5 = 162. Per the MASTER_PROMPT prose: "going ★1->★2
# costs 6, not 9". So this array is the 4 step costs, indexed by current star.
const STAR_UP_SHARD_COSTS := [6, 18, 54, 162]
const MAX_STAR := 5

# --- Section 17.4 Shard & Fusion: initial unlock -------------------------
# Fusing 3 matching element shards grants a NEW hero card at ★1 (the
# "initial fusion" referenced by the §27.2 star-up cost table, which is a
# one-time unlock distinct from the per-step star-up costs above). This is
# the collection mechanic that turns the element-locked shard pool into an
# owned hero; star_up() then raises that owned hero from ★1 upward.
const FUSION_SHARD_COST := 3

# --- Aetherling content-gate milestones ------------------------------------
const FREEWING_MANTLE_LEVEL := 100   # unchanged (Section 16.1)
# 200 (Section 27.1a) — literal (GDScript forbids cross-script const in a const
# initializer, so the value is mirrored from hero_data.gd's
# PROTAGONIST_LEVEL_FOR_MAX_HERO_CAP, not referenced).
const MAX_HERO_CAP_LEVEL := 200

# --- Per-hero progression record -------------------------------------------
# keyed by hero_id; value = {level, exp, star, equipped_gear}
# `equipped_gear` is a GearItem tier string (e.g. "SSS+") or "" when unequipped.
# Gear stats/passives are merged into combat by CombatManager._create_unit().
var hero_records: Dictionary = {}

# --- Section 17.4 Shard & Fusion: owned-hero collection ------------------
# Heroes are acquired by fusing element shards (see fuse_hero). Keyed by
# hero_id; value = true once fused. Persisted so ownership survives reloads.
# NOTE: this is additive metadata — the full 150-hero roster is still
# loadable/previewable; `owned_heroes` tracks which heroes the player has
# actually collected via fusion.
var owned_heroes: Dictionary = {}

# --- Aetherling (Protagonist) progression -----------------------------------
var aetherling_level: int = 1
var aetherling_exp: int = 0

# --- Aetherling (Protagonist) equipped gear (player-level slot) --------------
# The protagonist is the Aetherling (account-level), NOT a battle hero in
# hero_records, so its gear lives here rather than in hero_records[hero_id].
# Read by the protagonist on _ready to drive the floating gear visual.
var player_gear_tier: String = ""

## Equip the protagonist's gear tier. Returns true on change.
func equip_player_gear(tier: String) -> bool:
	if player_gear_tier == tier:
		return false
	player_gear_tier = tier
	return true

## The protagonist's equipped gear tier, or "" if none.
func get_player_gear() -> String:
	return player_gear_tier

# --- Shard spend callback: set by the owner (e.g. GameManager wires this to
# PlayerWallet.spend_shard). Signature: (element:int, count:int) -> bool.
var spend_shards_callback: Callable = Callable()
# Umbral star shard spend callback: () -> bool (consumes 1 owned_umbral_star_shards).
var spend_umbral_callback: Callable = Callable()


func _ready_hero(hero_id: String) -> Dictionary:
	if not hero_records.has(hero_id):
		hero_records[hero_id] = {"level": 1, "exp": 0, "star": 1}
	return hero_records[hero_id]


func get_hero_level(hero_id: String) -> int:
	return int(_ready_hero(hero_id).get("level", 1))


func get_hero_star(hero_id: String) -> int:
	return int(_ready_hero(hero_id).get("star", 1))


## The hard ceiling on any single hero's level, derived from account progress.
func hero_level_cap() -> int:
	return min(HeroData.HERO_LEVEL_CAP_MAX, aetherling_level * HERO_LEVEL_CAP_RATIO)


## Whether the true Lv1000 endgame is unlocked (Protagonist milestone Lv200).
func max_hero_cap_unlocked() -> bool:
	return aetherling_level >= MAX_HERO_CAP_LEVEL


# ---------------------------------------------------------------------------
# EXP GRANTS (Section 27.1)
# ---------------------------------------------------------------------------

## Grant Aetherling EXP (always, regardless of party). Returns new level if a
## level-up occurred, else -1.
func grant_aetherling_exp(amount: int) -> int:
	aetherling_exp += int(amount)
	var leveled_to := -1
	while aetherling_level < HeroData.HERO_LEVEL_CAP_MAX:
		var need := HeroData.exp_required_for_level(aetherling_level)
		if need <= 0 or aetherling_exp < need:
			break
		aetherling_exp -= need
		aetherling_level += 1
		leveled_to = aetherling_level
		aetherling_leveled.emit(aetherling_level)
	return leveled_to


## Grant Hero EXP to one hero. Excess above the current cap is BANKED (not
## lost) so it auto-applies as the cap rises with the Aetherling level.
## Returns true if the hero leveled up.
func grant_hero_exp(hero_id: String, amount: int) -> bool:
	var rec := _ready_hero(hero_id)
	var cap := hero_level_cap()
	var leveled := false
	rec["exp"] = int(rec["exp"]) + int(amount)
	while int(rec["level"]) < cap and int(rec["level"]) < HeroData.HERO_LEVEL_CAP_MAX:
		var need := HeroData.exp_required_for_level(int(rec["level"]))
		if need <= 0 or int(rec["exp"]) < need:
			break
		rec["exp"] -= need
		rec["level"] = int(rec["level"]) + 1
		leveled = true
	# Bank any overflow beyond the current cap (will re-apply on next grant or
	# once the cap rises). Keep exp non-negative.
	rec["exp"] = max(0, int(rec["exp"]))
	return leveled


## Convenience: resolve EXP for a kill. `active_hero_ids` are the 3 battle
## heroes (benched heroes earn nothing). `danger_tier` scales the grant.
## `kill_type` is "minion" | "normal" | "boss". Returns a summary.
func grant_kill_exp(active_hero_ids: Array, danger_tier: int, kill_type: String) -> Dictionary:
	var dt: int = max(1, int(danger_tier))
	var aether_gain: int = 0
	var hero_gain_each: int = 0
	match kill_type:
		"boss":
			aether_gain = AETHERLING_EXP_NORMAL * dt * AETHERLING_EXP_BOSS_MULT
			hero_gain_each = HERO_EXP_NORMAL * dt * HERO_EXP_BOSS_MULT
		"normal":
			aether_gain = AETHERLING_EXP_NORMAL * dt
			hero_gain_each = HERO_EXP_NORMAL * dt
		_:
			aether_gain = AETHERLING_EXP_MINION * dt
			hero_gain_each = HERO_EXP_MINION * dt
	var aether_leveled := grant_aetherling_exp(aether_gain)
	var hero_leveled := false
	for hid in active_hero_ids:
		if grant_hero_exp(hid, hero_gain_each):
			hero_leveled = true
	return {
		"aetherling_exp": aether_gain,
		"aetherling_leveled_to": aether_leveled,
		"hero_exp_each": hero_gain_each,
		"any_hero_leveled": hero_leveled
	}


# ---------------------------------------------------------------------------
# STAR-UP (Section 27.2)
# ---------------------------------------------------------------------------

## Cost in shards to go from `current_star` to `current_star + 1` (next step
## only, e.g. 1->2 costs 6, not 9). Returns -1 if already at MAX_STAR.
func star_up_cost(current_star: int) -> int:
	if current_star < 1 or current_star >= MAX_STAR:
		return -1
	return STAR_UP_SHARD_COSTS[current_star - 1]


## Attempt a star-up. `element` is the hero's primary element (shards are
## element-locked). Consumes shards via spend_shards_callback. Returns true on
## success. No partial deduction on failure (callback only fires on success).
func star_up(hero_id: String, element: int) -> bool:
	var rec := _ready_hero(hero_id)
	var cur := int(rec.get("star", 1))
	if cur >= MAX_STAR:
		return false
	var cost := star_up_cost(cur)
	if cost < 0:
		return false
	if spend_shards_callback.is_valid():
		if not spend_shards_callback.call(element, cost):
			return false
	else:
		return false
	rec["star"] = cur + 1
	return true


## Star-up via an Umbral Star Shard: same path but bypasses the element-match
## check. Consumes 1 umbral via spend_umbral_callback.
func star_up_with_umbral(hero_id: String) -> bool:
	var rec := _ready_hero(hero_id)
	var cur := int(rec.get("star", 1))
	if cur >= MAX_STAR:
		return false
	if spend_umbral_callback.is_valid():
		if not spend_umbral_callback.call():
			return false
	else:
		return false
	rec["star"] = cur + 1
	return true


# ---------------------------------------------------------------------------
# SHARD & FUSION (Section 17.4)
#
# The collection mechanic: 3 matching element shards -> 1 new hero card at
# ★1. Distinct from star_up() (which only raises an ALREADY-OWNED hero).
# Consumes shards through the same spend_shards_callback used by star_up, so
# GameManager's wiring to PlayerWallet applies here too. No partial deduction
# on failure (the callback only fires on success).
# ---------------------------------------------------------------------------

## Shards required to fuse one new hero of an element.
func fusion_cost() -> int:
	return FUSION_SHARD_COST


## Whether `hero_id` has been acquired via fusion.
func is_hero_owned(hero_id: String) -> bool:
	return owned_heroes.get(hero_id, false)


## All hero_ids the player has fused/collected.
func get_owned_heroes() -> Array:
	var out: Array = []
	for hid in owned_heroes.keys():
		if owned_heroes[hid]:
			out.append(hid)
	return out


## SECTION 17.4 — BOSS → COMPLETE HERO CARD (bypass fusion).
## A boss kill can drop a complete hero card directly (see RewardManager
## get_boss_drop / roll_kill_drop boss fields). This grants that hero WITHOUT
## consuming shards — it is the fusion bypass the doc's drop table promises.
## Returns a summary: {newly_owned, element, hero_id}. On a dupe (hero already
## owned) `newly_owned` is false so the caller can convert the drop to shards
## ("no dead loot", matching the cosmetic-already-owned policy).
func grant_boss_hero_card(hero_id: String, element: int) -> Dictionary:
	if owned_heroes.get(hero_id, false):
		return {"newly_owned": false, "element": element, "hero_id": hero_id}
	owned_heroes[hero_id] = true
	_ready_hero(hero_id)  # creates the ★1 record if absent
	return {"newly_owned": true, "element": element, "hero_id": hero_id}


## Attempt to fuse a new hero card.
## `element` is the hero's primary element (shards are element-locked).
## Requires: hero not already owned, a valid spend callback, and >=
## FUSION_SHARD_COST element shards. On success marks the hero owned,
## ensures a ★1 progression record exists, and consumes the shards.
## Returns true on success; false if already owned, underfunded, or the
## callback is unwired.
func fuse_hero(hero_id: String, element: int) -> bool:
	if owned_heroes.get(hero_id, false):
		return false
	if not spend_shards_callback.is_valid():
		return false
	if not spend_shards_callback.call(element, FUSION_SHARD_COST):
		return false
	owned_heroes[hero_id] = true
	_ready_hero(hero_id)  # creates the ★1 record if absent
	return true


## ---------------------------------------------------------------------------
## GEAR EQUIPMENT (Section 27.3) — one stat-bearing gear slot per hero.
## `tier` is a GearItem tier string ("F".."SSS+") or "" for none. Stored in
## the per-hero record so it persists with the rest of progression and is
## read by CombatManager at unit creation.
## ---------------------------------------------------------------------------

## Equip a gear tier to a hero. Returns true on change.
func equip_gear(hero_id: String, tier: String) -> bool:
	var rec := _ready_hero(hero_id)
	if rec.get("equipped_gear", "") == tier:
		return false
	rec["equipped_gear"] = tier
	return true


## Unequip a hero's gear (sets tier to ""). Returns true on change.
func unequip_gear(hero_id: String) -> bool:
	var rec := _ready_hero(hero_id)
	if rec.get("equipped_gear", "") == "":
		return false
	rec["equipped_gear"] = ""
	return true


## The equipped gear tier for a hero, or "" if none.
func get_equipped_gear(hero_id: String) -> String:
	if not hero_records.has(hero_id):
		return ""
	return hero_records[hero_id].get("equipped_gear", "")


# ---------------------------------------------------------------------------
# PERSISTENCE
# ---------------------------------------------------------------------------

func save_progress() -> void:
	var data := {
		"aetherling_level": aetherling_level,
		"aetherling_exp": aetherling_exp,
		"player_gear_tier": player_gear_tier,
		"hero_records": hero_records,
		"owned_heroes": owned_heroes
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
			aetherling_level = int(data.get("aetherling_level", 1))
			aetherling_exp = int(data.get("aetherling_exp", 0))
			player_gear_tier = str(data.get("player_gear_tier", ""))
			hero_records = data.get("hero_records", {})
			owned_heroes = data.get("owned_heroes", {})


func reset_progress() -> void:
	aetherling_level = 1
	aetherling_exp = 0
	hero_records = {}
	owned_heroes = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
