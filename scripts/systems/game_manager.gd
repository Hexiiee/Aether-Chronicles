extends Node

signal player_flags_updated
signal combat_state_changed(active: bool)

signal game_saved(path: String)
signal game_loaded(path: String)

# -----------------------------------------------------------------------------
# UNIFIED SAVE/LOAD (Section: everything-synced-with-save-status)
#
# save_game() writes ONE versioned, atomic snapshot: a world-state envelope
# (game_state.dat, temp-file + rename) that holds exactly the state the
# per-subsystem save files do NOT — excavated nodes, protagonist position/region,
# climb progress, and a player-flag snapshot — and then orchestrates the 11
# subsystem save files (wallet, progression, element discovery, guild, bond,
# wardrobe, cosmetic shop, login rewards, accessibility, tutorial, profile) so a
# single call leaves the whole world persisted. load_game() restores everything
# in the same order. See comments on save_game()/load_game().
# -----------------------------------------------------------------------------
const SAVE_VERSION := 1
const WORLD_SAVE_PATH := "user://game_state.dat"
const WORLD_SAVE_TMP := "user://.game_state.tmp"

## Excavated world nodes the world "remembers you mined" (e.g. hub clay patch).
var world_excavated_patches: Dictionary = {}
## Last known protagonist world transform, so a reload drops you where you left.
var world_player_position: Vector3 = Vector3.ZERO
var world_player_facing: float = 0.0
## Region the protagonist was in when saved (WorldManager.current_region_id).
var world_region_id: String = ""
## Transient scene-swap spawn override (Vector3.ZERO = none). A WildsGate (or
## the world-map hunt POI) sets this BEFORE WorldManager.enter_region(); the
## destination scene controller consumes it in _ready to place the protagonist
## at the gate's landing spot (e.g. the fringe on the side they exited from).
## Never persisted — the save envelope keeps using world_player_position.
var world_spawn_override: Vector3 = Vector3.ZERO
## Transient crossing banner text ("" = none). A WildsGate sets this BEFORE
## WorldManager.enter_region(); the destination controller shows it during its
## fade-in so a gate crossing reads as a threshold moment, not just a scene
## swap. Never persisted, same lifecycle as world_spawn_override.
var crossing_banner: String = ""
## Per-zone climb progress: { zone_id: {"grip": int, "finished": bool } }.
var world_climb_progress: Dictionary = {}

## Phase 4 — DIVE-RUN STATE (§14.7 dive gate sync). The DiveGate owns
## run_active; the protagonist mirrors depth + encounter-meter fill in. All
## three ride the world envelope so an in-progress dive run (and its danger
## gauge) survives a reload — see "dive" in _refresh_world_snapshot().
var dive_run_active: bool = false
var dive_depth: int = 0
var encounter_meter_fill: float = 0.0
## Origin scene a dive left from (set by DiveGate before swapping to a delve
## biome); the biome's surface gate returns HERE. Session-only (not saved).
var dive_return_scene: String = ""

var _world_snapshot: Dictionary = {}
var _active_climb_zone: Node = null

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
## §14.2 — Courage pool class, preload-const pattern (fresh-checkout class cache
## doesn't know CourageMeter yet).
const CourageMeterScript := preload("res://scripts/systems/courage_meter.gd")

## Phase 1 — DELVE VIGOR: the SHARED player stamina pool. Burrow-delve, wall-
## delve, glide and sprint all drain this one pool; natural regen is capped at
## a 25% "breath reserve"; an Ember Vent fast-refills it (the only way to clear
## the exhaustion lock). current/max travel in the unified save envelope, and
## max grows later via Shard Beacon offerings (grant_vigor_max_bonus).
var vigor: VigorPool = null
var vigor_max_bonus: float = 0.0
const VIGOR_BASE_MAX := 100.0
## §14.2 — COURAGE: the Brave Walk resource (bravery, not movement). Lives on the
## autoload so the protagonist and the delve demo both resolve the same instance.
var courage: CourageMeterScript = null

# Section 24 — DIFFICULTY TIER. The tier the player has selected for the next
# combat (drives CombatManager._create_unit's enemy-stat scaling). Defaults to
# "Normal" (a 1.0x no-op) so behaviour is unchanged until a selector sets it.
# Tracked on GameManager so any combat host (main_menu, arena) reads the same
# value, and so the last-played tier can drive unlock progression on a clear.
var selected_difficulty: String = "Normal"
var last_played_difficulty: String = "Normal"

func _ready() -> void:
	# Phase 1 — Delve Vigor: the shared pool exists before load_game() below so
	# a saved Vigor state restores into the same pool gameplay drains.
	vigor = VigorPool.new()
	vigor.base_max = VIGOR_BASE_MAX
	vigor.set_max_bonus(vigor_max_bonus)
	# §14.2 — Courage pool exists before load_game() so a saved Courage state
	# restores into the same pool the gameplay drains.
	courage = CourageMeterScript.new()
	# Guild tech-tree stamina_regen_stub is now LIVE: the pool asks the guild
	# autoload at each regen tick, so a guild level-up applies with no other
	# wiring (the stub used to be dead data — see GuildData header).
	vigor.regen_bonus_provider = func() -> float:
		var guild := _get_autoload_or_null("GuildManager")
		if guild != null and guild.get("current") is GuildData:
			return guild.current.get_stamina_regen_stub()
		return 0.0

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
	# §16.1 — grant the Freewing Mantle automatically once the Aetherling hits
	# Level 100 (the endgame traversal capstone).
	progression.aetherling_leveled.connect(_on_aetherling_leveled)

	_load_team()

	# If a previous session wrote a unified snapshot, restore the world (the
	# 11 subsystem files are restored by their own load_progress calls below).
	# Guarded so a fresh project (no save) — and any headless test run — never
	# blocks in _ready; explicit save_game()/load_game() calls drive restores.
	if FileAccess.file_exists(WORLD_SAVE_PATH):
		load_game()
	# §16.1 — a returning Lv100+ save should already own the mantle.
	unlock_freewing()

func _on_element_discovered(element: ElementData.Element) -> void:
	player_flags_updated.emit()
	_show_discovery_notification(element)

# -----------------------------------------------------------------------------
# PHASE 4 — WORLD / DUNGEON EVENT FORWARDING
# WorldManager and DungeonManager stay decoupled from progression: GameManager
# forwards their events into QuestProgression, which owns the unlock conditions.
# -----------------------------------------------------------------------------

func _on_region_entered(region_id: String, _previous_region_id: String) -> void:
	# Keep the save envelope's region id current so a save writes the region the
	# player is actually in (Bug A fix: this was never updated at runtime, so a
	# save taken in Ash Reaches reloaded into the default region instead).
	world_region_id = region_id
	if quest_progression and quest_progression.has_method("on_location_visited"):
		quest_progression.on_location_visited(region_id)
	# Region-lore codex tips fire on first entry (region_<id>_entered keys are
	# authored in CodexTips; unknown regions simply match no tip and no-op).
	var tm := get_node_or_null("/root/TutorialManager")
	if tm != null and tm.has_method("notify"):
		tm.notify("region_" + region_id + "_entered")


## §16.1 — when the Aetherling levels up, grant the Freewing Mantle at Level 100.
func _on_aetherling_leveled(new_level: int) -> void:
	if new_level >= FREEWING_UNLOCK_LEVEL:
		unlock_freewing()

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


## Phase 1 — Delve Vigor: the shared player pool (also exposed on the autoload
## as `vigor`).
func get_vigor_pool() -> VigorPool:
	return vigor


## Phase 1 progression hook (canon): max Vigor grows via Shard Beacon offerings
## later. Safe to call now — the bonus persists in the unified save envelope.
func grant_vigor_max_bonus(amount: float) -> void:
	if amount <= 0.0:
		return
	vigor_max_bonus += amount
	if vigor != null:
		vigor.set_max_bonus(vigor_max_bonus)

## Section 22 - MOVEMENT ABILITIES (Glide, Stamina & Fast Travel): toggle the in-combat gate used by FastTravel.
func set_combat_active(value: bool) -> void:
	if combat_active == value:
		return
	combat_active = value
	combat_state_changed.emit(combat_active)


## §16.1 — FREEWING MANTLE (full flight, Level 100). The mantle is the endgame
## traversal capstone granted once the Aetherling reaches FREEWING_UNLOCK_LEVEL.
## Unlike glide, flight is true sustained multi-directional flight.
const FREEWING_UNLOCK_LEVEL := 100

## Runtime override used by the Weekend Feral Siege: while true, flight is
## forbidden everywhere (the tower-defense mode must stay grounded), regardless
## of the player flag or region. The siege scene sets this on enter/exit.
var freewing_restricted: bool = false

## Grant the Freewing Mantle if the Aetherling has reached the unlock level.
## Returns true only on the call that actually flips the flag on; false if it
## was already granted or the level requirement is unmet. Safe to call whenever
## the Aetherling levels up (e.g. after grant_aetherling_exp).
func unlock_freewing() -> bool:
	if get_player_flag("unlocked_freewing", false):
		return false
	if progression == null or progression.aetherling_level < FREEWING_UNLOCK_LEVEL:
		return false
	set_player_flag("unlocked_freewing", true)
	set_player_flag("first_freewing_unlocked", true)
	return true

## Whether the player currently owns the mantle (regardless of where they are).
func has_freewing() -> bool:
	return get_player_flag("unlocked_freewing", false)

## Whether the player may fly RIGHT NOW in `region_id`. Combines the mantle
## ownership flag, the runtime siege restriction, and the per-region flight
## rule (RegionData.get_flight_restricted — siege zones are all-or-nothing).
func can_freewing_in(region_id: String) -> bool:
	if not has_freewing():
		return false
	if freewing_restricted:
		return false
	if RegionData.get_flight_restricted(region_id):
		return false
	return true

## Toggle the runtime siege flight restriction (set by the Weekend Feral Siege
## scene on enter/exit). Cleared on false so leaving the siege restores flight.
func set_freewing_restricted(value: bool) -> void:
	freewing_restricted = value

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


# =============================================================================
# UNIFIED SAVE/LOAD — coordinator + world envelope
# =============================================================================
#
# Two layers, called together:
#
#   1. WORLD ENVELOPE (game_state.dat). The state the 11 per-subsystem save
#      files do NOT capture: excavated nodes, protagonist position/region,
#      climb progress, and a player-flag snapshot. Written versioned and
#      atomically (temp-file + rename) so a crash mid-write can never leave a
#      corrupt save behind.
#
#   2. SUBSYSTEM ORCHESTRATION. Each of the 11 autoload subsystems already
#      persists itself to its own user://*.save (also atomic). save_game()
#      calls each one's existing save path; load_game() calls each one's
#      existing load path. This is duck-typed so adding a new subsystem later
#      is a one-line addition to the SYSTEMS list.
#
# A single GameManager.save_game() therefore leaves the ENTIRE world — every
# subsystem and the world state — synchronized with save status.

## The autoload subsystems, with the save/load entry points they already expose.
## Duck-typed: only the methods that exist on each node are called, so this
## list is safe to extend.
const _SAVE_METHOD := "save_game"
const _LOAD_METHOD := "load_game"
const _SAVE_PROGRESS_METHOD := "save_progress"
const _LOAD_PROGRESS_METHOD := "load_progress"
const _SAVE_WARDROBE_METHOD := "save_wardrobe"
const _LOAD_WARDROBE_METHOD := "load_wardrobe"

func _subsystem_registry() -> Array:
	return [
		wallet, progression, element_discovery, quest_progression,
		world_manager, dungeon_manager,
		_get_autoload_or_null("GuildManager"),
		_get_autoload_or_null("BondManager"),
		_get_autoload_or_null("WardrobeManager"),
		_get_autoload_or_null("CosmeticShopManager"),
		_get_autoload_or_null("LoginRewardManager"),
		_get_autoload_or_null("AccessibilityManager"),
		_get_autoload_or_null("TutorialManager"),
	]


func _get_autoload_or_null(name: String) -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.root.get_node_or_null(name)


## Persist the whole world in one call. Returns the snapshot path on success,
## or "" if nothing could be written.
func save_game() -> String:
	_refresh_world_snapshot()

	# 1. World envelope — atomic temp-file + rename.
	if not _write_world_snapshot(WORLD_SAVE_PATH, WORLD_SAVE_TMP):
		return ""

	# 2. The 11 subsystem save files.
	for sys in _subsystem_registry():
		if sys == null:
			continue
		if sys.has_method(_SAVE_METHOD):
			sys.call(_SAVE_METHOD)
		elif sys.has_method(_SAVE_PROGRESS_METHOD):
			sys.call(_SAVE_PROGRESS_METHOD)
		elif sys.has_method(_SAVE_WARDROBE_METHOD):
			sys.call(_SAVE_WARDROBE_METHOD)

	game_saved.emit(WORLD_SAVE_PATH)
	return WORLD_SAVE_PATH


## Restore the whole world in one call. Returns true if a snapshot was found
## and applied (subsystems that have no save file simply keep their defaults).
func load_game() -> bool:
	if not FileAccess.file_exists(WORLD_SAVE_PATH):
		return false

	var snap: Dictionary = _read_world_snapshot(WORLD_SAVE_PATH)
	if snap.is_empty():
		return false
	_world_snapshot = snap

	var ws: Dictionary = snap.get("world", {})
	world_excavated_patches = ws.get("excavated_patches", {})
	world_player_position = _vec3_from_array(ws.get("player_position", [0.0, 0.0, 0.0]))
	world_player_facing = float(ws.get("player_facing", 0.0))
	world_region_id = ws.get("region_id", "")
	world_climb_progress = ws.get("climb_progress", {})

	# Phase 1 — Delve Vigor rides the envelope: current + max bonus restore
	# into the shared pool (a save written at 0 restores the exhaustion lock).
	var vigor_save: Dictionary = ws.get("vigor", {})
	if vigor != null:
		vigor.from_dict(vigor_save)
		vigor_max_bonus = vigor.max_bonus

	# §14.2 — Courage rides the envelope: a save written at 0 restores an empty
	# (forced-delve) character, exactly like Vigor's exhaustion lock.
	var courage_save: Dictionary = ws.get("courage", {})
	if courage != null:
		courage.from_dict(courage_save)

	# Phase 4 — dive-run state restores (defaults keep old saves safe: no dive
	# fields = no dive run). The DiveGate re-opens in-progress from
	# dive_run_active; the protagonist resumes depth + fill from the rest.
	var dive_save: Dictionary = ws.get("dive", {})
	dive_run_active = bool(dive_save.get("run_active", false))
	dive_depth = int(dive_save.get("depth", 0))
	encounter_meter_fill = float(dive_save.get("encounter_fill", 0.0))

	# 2. Subsystems.
	for sys in _subsystem_registry():
		if sys == null:
			continue
		if sys.has_method(_LOAD_METHOD):
			sys.call(_LOAD_METHOD)
		elif sys.has_method(_LOAD_PROGRESS_METHOD):
			sys.call(_LOAD_PROGRESS_METHOD)
		elif sys.has_method(_LOAD_WARDROBE_METHOD):
			sys.call(_LOAD_WARDROBE_METHOD)

	# Region is world state too — drop the player back into the right place.
	if not world_region_id.is_empty() and world_manager != null \
			and world_manager.has_method("enter_region"):
		world_manager.enter_region(world_region_id)

	game_loaded.emit(WORLD_SAVE_PATH)
	return true


func _refresh_world_snapshot() -> void:
	_world_snapshot = {
		"version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"world": {
			"excavated_patches": world_excavated_patches.duplicate(),
			"player_position": [world_player_position.x, world_player_position.y, world_player_position.z],
			"player_facing": world_player_facing,
			"region_id": world_region_id,
			"climb_progress": world_climb_progress.duplicate(),
			"vigor": {
				"current": vigor.current if vigor != null else 0.0,
				"max_bonus": vigor.max_bonus if vigor != null else vigor_max_bonus,
			},
			"courage": {
				"current": courage.current if courage != null else 0.0,
			},
			# Phase 4 — dive-run state rides the envelope so a save mid-run
			# restores the gate, depth and danger gauge on reload.
			"dive": {
				"run_active": dive_run_active,
				"depth": dive_depth,
				"encounter_fill": encounter_meter_fill,
			},
		},
		# A flat snapshot of player flags so a non-ElementDiscovery consumer
		# (or a future single-file consolidation) can read them directly.
		"player_flags": _read_player_flags_snapshot(),
	}


func _read_player_flags_snapshot() -> Dictionary:
	# ElementDiscoveryManager owns the canonical flag set; fall back to the
	# local player_flags dict if it is unavailable (e.g. unit tests). The
	# subsystem's own load_progress() restores the authoritative flags, so this
	# snapshot is a read-only mirror included for transparency/consolidation.
	if element_discovery != null:
		return element_discovery.player_flags.duplicate()
	return player_flags.duplicate()


func _write_world_snapshot(final_path: String, tmp_path: String) -> bool:
	var snap := _world_snapshot.duplicate(true)
	snap["version"] = SAVE_VERSION
	snap["saved_at"] = Time.get_unix_time_from_system()

	var tmp := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp == null:
		return false
	tmp.store_var(snap)
	tmp.close()

	# Atomic publish: only swap the real file in once the temp write succeeded.
	if not DirAccess.rename_absolute(tmp_path, final_path) == OK:
		# Fall back to a copy if rename across the user:// boundary misbehaves.
		var src := FileAccess.open(tmp_path, FileAccess.READ)
		var dst := FileAccess.open(final_path, FileAccess.WRITE)
		if src == null or dst == null:
			return false
		dst.store_buffer(src.get_buffer(src.get_length()))
		src.close()
		dst.close()
		DirAccess.remove_absolute(tmp_path)
	return true


func _read_world_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var data = f.get_var()
	f.close()
	if data is Dictionary:
		return data
	return {}


func _vec3_from_array(a: Array) -> Vector3:
	if a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


# -----------------------------------------------------------------------------
# WORLD-STATE INGEST — called by the live hub / protagonist so the snapshot
# always reflects what the player actually did in the world.
# -----------------------------------------------------------------------------

## A 3D hub registers its protagonist here; GameManager then tracks the climb
## progress signals so it is part of the save. Safe to call with any node.
## Return the pending scene-swap spawn override and clear it (ZERO when none).
## Destination scene controllers call this once in _ready.
func consume_world_spawn_override() -> Vector3:
	var spawn := world_spawn_override
	world_spawn_override = Vector3.ZERO
	return spawn


func register_world_state_node(node: Node) -> void:
	if node == null:
		return
	# Persist the protagonist's last-known transform every physics tick the hub
	# reports movement, but we only need it on save — store via a deferred poll.
	if node.has_signal("climb_started") and not node.is_connected("climb_started", _on_protagonist_climb_started):
		node.climb_started.connect(_on_protagonist_climb_started)
	if node.has_signal("grip_reached") and not node.is_connected("grip_reached", _on_protagonist_grip_reached):
		node.grip_reached.connect(_on_protagonist_grip_reached)
	if node.has_signal("climb_finished") and not node.is_connected("climb_finished", _on_protagonist_climb_finished):
		node.climb_finished.connect(_on_protagonist_climb_finished)
	if node.has_signal("climb_aborted") and not node.is_connected("climb_aborted", _on_protagonist_climb_aborted):
		node.climb_aborted.connect(_on_protagonist_climb_aborted)


## Record that a world node (e.g. hub clay patch) has been excavated so the
## world remembers it was mined after a reload. patch_id is a stable string.
func set_excavated_patch(patch_id: String, mined: bool = true) -> void:
	if mined:
		world_excavated_patches[patch_id] = true
	else:
		world_excavated_patches.erase(patch_id)


func is_excavated_patch(patch_id: String) -> bool:
	return world_excavated_patches.get(patch_id, false)


func _on_protagonist_climb_started(zone: Node) -> void:
	_active_climb_zone = zone
	var zone_id := _climb_zone_id(zone)
	if not world_climb_progress.has(zone_id):
		world_climb_progress[zone_id] = {"grip": -1, "finished": false}


func _on_protagonist_grip_reached(index: int, _y: float) -> void:
	var zone_id := _climb_zone_id(_active_climb_zone)
	world_climb_progress[zone_id] = {
		"grip": int(index),
		"finished": world_climb_progress.get(zone_id, {}).get("finished", false),
	}


func _on_protagonist_climb_finished(_zone: Node) -> void:
	var zone_id := _climb_zone_id(_active_climb_zone)
	world_climb_progress[zone_id] = {
		"grip": world_climb_progress.get(zone_id, {}).get("grip", -1),
		"finished": true,
	}
	_active_climb_zone = null


func _on_protagonist_climb_aborted() -> void:
	_active_climb_zone = null


## Climb zones are placed statically in the world; key progress by an stable id.
## Use the node's name if set, else a hash of its world position.
func _climb_zone_id(zone: Node) -> String:
	if zone == null:
		return "unknown"
	if not str(zone.name).is_empty() and str(zone.name) != "ClimbZone" and str(zone.name) != "":
		return str(zone.name)
	var gp: Vector3 = zone.global_position if zone.has_method("get_global_position") else Vector3.ZERO
	return "zone@%.2f,%.2f,%.2f" % [gp.x, gp.y, gp.z]
