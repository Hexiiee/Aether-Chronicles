extends Node

## =============================================================================
## WARDROBE MANAGER  (Autoload singleton registered as WardrobeManager)
## Central manager for all cosmetic ownership, equipping, and the Wardrobe
## Journal UI. Integrates with PlayerWallet (Courage Tokens) and
## CosmeticShopManager (purchases / login rewards).
##
## ZERO-STAT GUARANTEE: This manager never reads or writes any combat
## stat fields. HeroData.get_total_stats() is the exclusive stat source.
## =============================================================================

signal equipment_changed(slot: String, cosmetic_id: String)
signal hero_skin_changed(hero_id: String, skin_id: String)
signal inventory_updated

const SAVE_PATH := "user://wardrobe.save"
const InventoryClass := preload("res://scripts/systems/wardrobe_inventory_data.gd")

var inventory: RefCounted

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	inventory = InventoryClass.new()
	load_wardrobe()

# ---------------------------------------------------------------------------
# Grant helpers (called by CosmeticShopManager & LoginRewardManager)
# ---------------------------------------------------------------------------

## Grant a Moplet/Lantern cosmetic by ID. Returns true if newly acquired.
func grant_cosmetic(cosmetic_id: String) -> bool:
	var newly_acquired: bool = inventory.grant_cosmetic(cosmetic_id)
	if newly_acquired:
		save_wardrobe()
		inventory_updated.emit()
	return newly_acquired

## Grant a hero skin. Returns true if newly acquired.
func grant_hero_skin(hero_id: String, skin_id: String) -> bool:
	var newly_acquired: bool = inventory.grant_hero_skin(hero_id, skin_id)
	if newly_acquired:
		save_wardrobe()
		inventory_updated.emit()
	return newly_acquired

# ---------------------------------------------------------------------------
# Equip helpers
# ---------------------------------------------------------------------------

func equip_cosmetic(slot: String, cosmetic_id: String) -> void:
	inventory.equip_cosmetic(slot, cosmetic_id)
	save_wardrobe()
	equipment_changed.emit(slot, cosmetic_id)

func equip_hero_skin(hero_id: String, skin_id: String) -> void:
	inventory.equip_hero_skin(hero_id, skin_id)
	save_wardrobe()
	hero_skin_changed.emit(hero_id, skin_id)

# ---------------------------------------------------------------------------
# Query helpers
# ---------------------------------------------------------------------------

func has_cosmetic(cosmetic_id: String) -> bool:
	return inventory != null and inventory.has_cosmetic(cosmetic_id)

func has_hero_skin(hero_id: String, skin_id: String) -> bool:
	return inventory != null and inventory.has_hero_skin(hero_id, skin_id)

func get_equipped_cosmetic(slot: String) -> String:
	return inventory.get_equipped_cosmetic(slot) if inventory != null else ""

func get_equipped_hero_skin(hero_id: String) -> String:
	return inventory.get_equipped_hero_skin(hero_id) if inventory != null else ""

func get_owned_skins_for_hero(hero_id: String) -> Array:
	return inventory.get_owned_skins_for_hero(hero_id) if inventory != null else []

## Returns Array of all ReliquaryLanternSkinData resources loaded from res://data/lantern_skins/
func get_all_lantern_skins() -> Array:
	var catalog: Array = []
	var dir := DirAccess.open("res://data/lantern_skins/")
	if dir == null:
		return catalog
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".tres"):
			var res = load("res://data/lantern_skins/" + fname)
			if res:
				catalog.append(res)
		fname = dir.get_next()
	dir.list_dir_end()
	return catalog


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func save_wardrobe() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_var(inventory.to_dict())
		f.close()

func load_wardrobe() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		pass  # Fresh install — inventory already initialised; still run grants below.
	else:
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var data = f.get_var()
			f.close()
			if data is Dictionary:
				inventory = InventoryClass.from_dict(data)
	if inventory:
		inventory.grant_cosmetic("reliquary_lantern_base")
		if inventory.get_equipped_cosmetic("lantern") == "":
			inventory.equip_cosmetic("lantern", "reliquary_lantern_base")
		# Ensure returning players (pre-starter-cosmetic saves) still receive
		# the starter Head/Feet basics as owned-but-unequipped. Mirrors the
		# _init grants in WardrobeInventoryData (§13.3: bare by default).
		inventory.grant_cosmetic("ember_circlet")
		inventory.grant_cosmetic("mud_treader_boots")
		# Split the retired single `moplet_color` into the per-part slots.
		inventory.migrate_legacy_moplet_color()
		# Grant every hero's free base (tier-0) skin so it shows in the card
		# collection immediately — no purchase required. This is idempotent:
		# re-running on an existing save has zero side-effects (grant_hero_skin
		# returns false for already-owned skins without overwriting anything).
		_ensure_default_hero_skins()


# ---------------------------------------------------------------------------
# Default skin bootstrap
# ---------------------------------------------------------------------------

## Scans res://data/hero_skins/ for all tier-0 (Common) skins and ensures
## every hero owns their base skin and has it equipped by default.
## This runs at every launch but is a no-op for any skin already granted.
func _ensure_default_hero_skins() -> void:
	var dir := DirAccess.open("res://data/hero_skins/")
	if dir == null:
		push_warning("[WardrobeManager] hero_skins dir not found — default skins skipped.")
		return
	var needs_save := false
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".tres"):
			var skin = load("res://data/hero_skins/" + fname)
			if skin and skin is HeroSkinData and skin.tier == HeroSkinData.Tier.COMMON:
				# Base skins are free — never sell them in the shop.
				skin.shop_eligible = false
				var hero_id: String = skin.hero_id
				var skin_id: String = skin.skin_id
				if hero_id == "" or skin_id == "":
					fname = dir.get_next()
					continue
				var newly_granted: bool = inventory.grant_hero_skin(hero_id, skin_id)
				if newly_granted:
					needs_save = true
				# Auto-equip if the hero has no skin equipped yet.
				var equipped_skin: String = inventory.get_equipped_hero_skin(hero_id)
				if equipped_skin == "":
					inventory.equip_hero_skin(hero_id, skin_id)
					needs_save = true
		fname = dir.get_next()
	dir.list_dir_end()
	if needs_save:
		save_wardrobe()
		inventory_updated.emit()
