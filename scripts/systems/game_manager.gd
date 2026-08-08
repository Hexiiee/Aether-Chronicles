extends Node

signal player_flags_updated
signal combat_state_changed(active: bool)

var player_flags: Dictionary = {}
var team: Array[HeroData] = []
var equipped_heroes: Array[HeroData] = []

# Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): true while a battle/raid is in progress.
# Fast travel is blocked while this is true. Set via set_combat_active().
var combat_active: bool = false

var element_discovery: ElementDiscoveryManager
var quest_progression: Node
var world_manager: WorldManager
var dungeon_manager: DungeonManager
var wallet: PlayerWallet
var progression: ProgressionManager
const QUEST_PROGRESSION_SCRIPT := preload("res://scripts/systems/quest_progression.gd")
const DifficultyManager := preload("res://scripts/systems/difficulty_manager.gd")

# Section 24 — DIFFICULTY TIER. The tier the player has selected for the next
# combat (drives CombatManager._create_unit's enemy-stat scaling). Defaults to
# "Normal" (a 1.0x no-op) so behaviour is unchanged until a selector sets it.
# Tracked on GameManager so any combat host (main_menu, arena) reads the same
# value, and so the last-played tier can drive unlock progression on a clear.
var selected_difficulty: String = "Normal"
var last_played_difficulty: String = "Normal"

func _ready() -> void:
	element_discovery = ElementDiscoveryManager.new()
	element_discovery.name = "ElementDiscoveryManager"
	add_child(element_discovery)
	element_discovery.element_discovered.connect(_on_element_discovered)
	quest_progression = QUEST_PROGRESSION_SCRIPT.new()
	quest_progression.name = "QuestProgression"
	quest_progression.game_manager_ref = self
	add_child(quest_progression)

	# Phase 4 — World & Dungeon Integration
	world_manager = WorldManager.new()
	world_manager.name = "WorldManager"
	add_child(world_manager)
	world_manager.region_entered.connect(_on_region_entered)

	dungeon_manager = DungeonManager.new()
	dungeon_manager.name = "DungeonManager"
	dungeon_manager.discovery = element_discovery
	add_child(dungeon_manager)
	dungeon_manager.dungeon_cleared.connect(_on_dungeon_cleared)

	# Persisted economy (Item 3 / §23). Loaded once at launch so currency,
	# materials, shards and cosmetics survive across sessions. Other systems
	# (cosmetic shop, guild, login rewards) read this via GameManager.wallet.
	wallet = PlayerWallet.new()
	wallet.load_progress()

	# Section 27.1 / 27.2 — progression (levels / EXP / stars) owns no currency
	# itself; shard spends delegate to the single PlayerWallet shard pool.
	progression = ProgressionManager.new()
	progression.load_progress()
	progression.spend_shards_callback = func(element: int, count: int) -> bool:
		return wallet.spend_shard(element, count)
	progression.spend_umbral_callback = func() -> bool:
		return wallet.spend_umbral_star_shard()

	_load_team()

func _on_element_discovered(element: ElementData.Element) -> void:
	player_flags_updated.emit()
	_show_discovery_notification(element)

# -----------------------------------------------------------------------------
# PHASE 4 — WORLD / DUNGEON EVENT FORWARDING
# WorldManager and DungeonManager stay decoupled from progression: GameManager
# forwards their events into QuestProgression, which owns the unlock conditions.
# -----------------------------------------------------------------------------

func _on_region_entered(region_id: String, _previous_region_id: String) -> void:
	if quest_progression and quest_progression.has_method("on_location_visited"):
		quest_progression.on_location_visited(region_id)

func _on_dungeon_cleared(dungeon_id: String) -> void:
	if quest_progression and quest_progression.has_method("on_dungeon_cleared"):
		quest_progression.on_dungeon_cleared(dungeon_id)
	# Section 24.3 — unlock progression. A Normal (or any) clear unlocks Hard for
	# that dungeon; a Hard clear unlocks Nightmare + Philippines (same gate). The
	# tier the run was actually played on is recorded by the launch site via
	# set_selected_difficulty() before combat started.
	if not DifficultyManager.TIERS.has(last_played_difficulty):
		last_played_difficulty = "Normal"
	DifficultyManager.unlock_hard(dungeon_id, self)
	if last_played_difficulty == "Hard":
		DifficultyManager.unlock_nightmare(dungeon_id, self)


## Section 24 — set the player's selected difficulty tier for the next combat.
## Clamped to the tiers currently unlocked for the dungeon so a UI can never
## request a tier the player hasn't earned. Mirrors selectable_tiers().
func set_selected_difficulty(tier: String, dungeon_id: String = "") -> void:
	var allowed := DifficultyManager.selectable_tiers(dungeon_id, self)
	if allowed.has(tier):
		selected_difficulty = tier
		last_played_difficulty = tier
	else:
		selected_difficulty = "Normal"
		last_played_difficulty = "Normal"


func get_selected_difficulty() -> String:
	return selected_difficulty

## Travel to a region. Returns false for an unknown region id.
func travel_to(region_id: String) -> bool:
	if not world_manager:
		return false
	return world_manager.enter_region(region_id)

func get_current_region_id() -> String:
	return world_manager.current_region_id if world_manager else ""

## Stat multiplier an element receives in the current region (1.10 or 1.0).
func get_region_stat_multiplier(element: int, region_id: String = "") -> float:
	if not world_manager:
		return RegionData.NEUTRAL_MULTIPLIER
	return world_manager.get_stat_multiplier(element, region_id)

func get_region_buff_summary(region_id: String = "") -> Dictionary:
	if not world_manager:
		return {}
	return world_manager.get_buff_summary(region_id)

func _show_discovery_notification(element: ElementData.Element) -> void:
	var notif_node = preload("res://scenes/ui/element_discovery_notification.tscn").instantiate()
	var tree := get_tree()
	if tree.current_scene != null:
		tree.current_scene.add_child(notif_node)
	else:
		tree.root.add_child(notif_node)
	if notif_node.has_method("show_notification"):
		notif_node.show_notification(element)

func add_to_team(hero: HeroData) -> void:
	if team.size() < 7:
		team.append(hero)
		_save_team()

func remove_from_team(hero: HeroData) -> void:
	team.erase(hero)
	_save_team()

func get_team_elements() -> Array[ElementData.Element]:
	var elements: Array[ElementData.Element] = []
	for hero in team:
		elements.append(hero.primary_element)
	return elements

func _save_team() -> void:
	var save_data = {
		"team_ids": team.map(func(h): return h.id)
	}
	var file = FileAccess.open("user://team.save", FileAccess.WRITE)
	if file:
		file.store_var(save_data)
		file.close()

func _load_team() -> void:
	if not FileAccess.file_exists("user://team.save"):
		return
	var file = FileAccess.open("user://team.save", FileAccess.READ)
	if file:
		var save_data = file.get_var()
		file.close()
		if save_data is Dictionary:
			var ids = save_data.get("team_ids", [])
			if ids.is_empty():
				return
			var by_id := _load_hero_lookup_by_id(ids)
			team.clear()
			for id in ids:
				if by_id.has(id):
					team.append(by_id[id])

# Scans data/heroes/ once and returns only the heroes whose id is in
# wanted_ids, keyed by id. Used by _load_team() to reconstruct the saved
# roster from persisted hero IDs (see _save_team()).
func _load_hero_lookup_by_id(wanted_ids: Array) -> Dictionary:
	var result: Dictionary = {}
	var dir := DirAccess.open("res://data/heroes/")
	if not dir:
		return result
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.ends_with(".tres"):
			var resource = load("res://data/heroes/" + file_name)
			if resource is HeroData and wanted_ids.has(resource.id):
				result[resource.id] = resource
		file_name = dir.get_next()
	return result

func get_player_flag(flag_name: String, default: bool = false) -> bool:
	if element_discovery:
		return element_discovery.get_flag(flag_name, default)
	return player_flags.get(flag_name, default)

func set_player_flag(flag_name: String, value: bool) -> void:
	if element_discovery:
		element_discovery.set_flag(flag_name, value)
	else:
		player_flags[flag_name] = value
	player_flags_updated.emit()

# DifficultyManager (Section 24) duck-types its flag_source as get_flag/set_flag.
# Alias the existing player-flag API so GameManager plugs in directly.
func get_flag(flag_name: String, default: bool = false) -> bool:
	return get_player_flag(flag_name, default)

func set_flag(flag_name: String, value: bool) -> void:
	set_player_flag(flag_name, value)

## Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): toggle the in-combat gate used by FastTravel.
func set_combat_active(value: bool) -> void:
	if combat_active == value:
		return
	combat_active = value
	combat_state_changed.emit(combat_active)

## Section 27.1 — a hero's current level (delegates to ProgressionManager;
## defaults to 1 before progression exists so old callers are unaffected).
func get_hero_level(hero: HeroData) -> int:
	if progression != null and hero != null:
		return progression.get_hero_level(hero.id)
	return 1

## Section 27.1 — resolve the effective enemy level for an encounter against
## `team` in `region_id`, using the deployed squad's average level clamped to
## the region's danger_tier band (EnemyLevelScaler). Returns 1 with no squad.
func resolve_enemy_level(team: Array, region_id: String) -> int:
	if progression == null:
		return 1
	var levels: Array = []
	for h in team:
		if h is HeroData:
			levels.append(get_hero_level(h))
	return EnemyLevelScaler.compute_enemy_level(levels, region_id)
