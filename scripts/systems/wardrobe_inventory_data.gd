extends RefCounted
class_name WardrobeInventoryData

## =============================================================================
## WARDROBE INVENTORY DATA
## Tracks all cosmetic ownership for a single player:
##   • Moplet/Aetherling cosmetics   (keyed by cosmetic_id String)
##   • Reliquary Lantern cosmetics   (keyed by cosmetic_id String)
##   • Hero card skins               (hero_id -> Array[skin_id])
##   • Equipped selections           (slot -> cosmetic_id / skin_id)
##   • Equipped hero skin per hero   (hero_id -> skin_id)
##
## ALL cosmetics grant ZERO combat stats. This class stores only visual
## identity data and never interacts with battle calculations.
## =============================================================================

## Owned Moplet / Lantern cosmetics: cosmetic_id -> true
var owned_cosmetics: Dictionary = {}

## Hero skins: hero_id -> Array[skin_id]  (all owned skins for that hero)
var owned_hero_skins: Dictionary = {}

## Equipped Moplet/Lantern slot -> cosmetic_id  (nil-safe: "" = default)
var equipped_cosmetics: Dictionary = {}

## Equipped hero skin: hero_id -> skin_id  ("" = default base appearance)
var equipped_hero_skins: Dictionary = {}

func _init() -> void:
	# Guarantee starter lantern ownership and equip state
	owned_cosmetics["reliquary_lantern_base"] = true
	equipped_cosmetics["lantern"] = "reliquary_lantern_base"
	# Starter Moplet cosmetics: owned but NOT equipped, so the Wardrobe opens
	# with a first option available while the Moplet itself stays bare per
	# §13.3 ("fully nude and unadorned") until the player chooses to equip.
	owned_cosmetics["ember_circlet"] = true
	owned_cosmetics["mud_treader_boots"] = true


# ---------------------------------------------------------------------------
# Cosmetic ownership helpers
# ---------------------------------------------------------------------------

func has_cosmetic(id: String) -> bool:
	return owned_cosmetics.get(id, false)

func grant_cosmetic(id: String) -> bool:
	if has_cosmetic(id):
		return false
	owned_cosmetics[id] = true
	return true

# ---------------------------------------------------------------------------
# Hero skin ownership helpers
# ---------------------------------------------------------------------------

## Returns true if the player owns a specific skin for the given hero.
func has_hero_skin(hero_id: String, skin_id: String) -> bool:
	var skins: Array = owned_hero_skins.get(hero_id, [])
	return skin_id in skins

## Grant a hero skin. Returns false if already owned (no duplicate).
func grant_hero_skin(hero_id: String, skin_id: String) -> bool:
	if has_hero_skin(hero_id, skin_id):
		return false
	if not owned_hero_skins.has(hero_id):
		owned_hero_skins[hero_id] = []
	owned_hero_skins[hero_id].append(skin_id)
	return true

## Returns all owned skin IDs for a given hero (empty array = base only).
func get_owned_skins_for_hero(hero_id: String) -> Array:
	return owned_hero_skins.get(hero_id, [])

# ---------------------------------------------------------------------------
# Equip helpers
# ---------------------------------------------------------------------------

## Equip a Moplet/Lantern cosmetic into a named slot.
func equip_cosmetic(slot: String, cosmetic_id: String) -> void:
	equipped_cosmetics[slot] = cosmetic_id

## Returns the equipped cosmetic_id for a slot, or "" for default.
func get_equipped_cosmetic(slot: String) -> String:
	return equipped_cosmetics.get(slot, "")


## Legacy migration: the customizer used to store ONE global `moplet_color`.
## It is now split into five per-part slots. Carry an old save's single colour
## onto the body part (the part it visually drove) and drop the old key, so a
## returning player keeps their colour instead of silently losing it.
func migrate_legacy_moplet_color() -> bool:
	var legacy: String = str(equipped_cosmetics.get("moplet_color", ""))
	if legacy == "":
		return false
	if get_equipped_cosmetic("moplet_body_color") == "":
		equipped_cosmetics["moplet_body_color"] = legacy
	equipped_cosmetics.erase("moplet_color")
	return true

## Equip a skin for a specific hero. skin_id "" = revert to default.
func equip_hero_skin(hero_id: String, skin_id: String) -> void:
	equipped_hero_skins[hero_id] = skin_id

## Returns the skin_id equipped on a hero, or "" for default.
func get_equipped_hero_skin(hero_id: String) -> String:
	return equipped_hero_skins.get(hero_id, "")

# ---------------------------------------------------------------------------
# Collection progress
# ---------------------------------------------------------------------------

func total_cosmetics_owned() -> int:
	return owned_cosmetics.size()

func total_hero_skins_owned() -> int:
	var count: int = 0
	for hero_id in owned_hero_skins:
		count += (owned_hero_skins[hero_id] as Array).size()
	return count

# ---------------------------------------------------------------------------
# Serialization (mirrors PlayerProfile / PlayerWallet pattern)
# ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"owned_cosmetics": owned_cosmetics.duplicate(),
		"owned_hero_skins": owned_hero_skins.duplicate(true),
		"equipped_cosmetics": equipped_cosmetics.duplicate(),
		"equipped_hero_skins": equipped_hero_skins.duplicate(),
	}

static func from_dict(d: Dictionary):
	var script = load("res://scripts/systems/wardrobe_inventory_data.gd")
	var w = script.new()
	w.owned_cosmetics    = d.get("owned_cosmetics", {})
	w.owned_hero_skins   = d.get("owned_hero_skins", {})
	w.equipped_cosmetics = d.get("equipped_cosmetics", {})
	w.equipped_hero_skins = d.get("equipped_hero_skins", {})
	return w
