extends RefCounted
class_name WeekendFeralSiegeLogic

# =============================================================================
# SECTION 15 — WEEKEND FERAL SIEGE (Part 1: minimal vertical slice)
#
# The Hollow Gate exhales a Feral Tide on Saturday/Sunday, transforming the open
# world into a tower-defense siege where the player's hero cards become placeable
# "towers". This module is the PURE LOGIC core: wave generation, tower placement,
# per-wave resolution, the siege state machine, and rewards. It holds NO SceneTree
# state, so it is fully unit-testable with mock data (see tests/test_weekend_feral_siege.gd).
#
# DESIGN DECISIONS (Appendix C open questions Q2/Q3, initial slice):
#   - SOLO by default (Q2): a single player defends with hero "towers". Co-op is a
#     later expansion; nothing here assumes multiple human participants.
#   - PLACEMENT ECONOMY (Q3): the player gets a fixed `tower_slots` budget (raised
#     by hidden-element unlocks via DungeonManager intensity). Each deployed tower
#     costs 1 slot and is a snapshot of one owned hero (element + level). Towers
#     persist across waves within a single siege; you pay the budget once, not per
#     wave, so strategic depth lives in *which* heroes you commit, not in a spend
#     cadence we haven't designed yet.
#   - COMBAT REUSE: each wave is resolved through BattleSimulator (the same
#     headless engine PvP Arena / Guild Battle use) — the player's tower element
#     list vs a generated feral element list. No new combat math is invented.
#
# REAL-CALENDAR GATE: a siege may only BEGIN on Sat/Sun (real local time) — this
# is the diegetic "weekends are the Gate's" rule. For development/testing, set
# `force_active = true` to bypass the calendar check (mirrors how other systems
# expose an override for headless verification).
# =============================================================================

signal siege_started(wave_count: int, tower_slots: int)
signal tower_deployed(index: int, element: int, level: int)
signal tower_removed(index: int)
signal wave_started(wave_index: int, feral_elements: Array)
signal wave_resolved(wave_index: int, player_won: bool, ferals_remaining: int)
signal siege_victory(waves_cleared: int, rewards: Dictionary)
signal siege_defeat(wave_reached: int)
## Emitted when the real-time cadence auto-resolves a wave (see advance_time).
signal wave_auto_resolved(wave_index: int, player_won: bool, ferals_remaining: int)

# --- configuration ------------------------------------------------------------

const DEFAULT_TOWER_SLOTS := 3
const BASE_WAVES := 5
const WAVES_PER_INTENSITY := 2   # +2 waves per 0.15 hazard-intensity step-ish
const FERALS_PER_WAVE_BASE := 3
const FERALS_PER_WAVE_PER_WAVE := 1   # each wave adds one feral
const MAX_FERAL_LEVEL := 25

## Reward constants (no power-creep: coins + Forge Dust, matching raids/guild/PvP).
const COIN_REWARD_PER_WAVE := 80
const DUST_REWARD_PER_WAVE := 20
const VICTORY_BONUS_COINS := 150
const VICTORY_BONUS_DUST := 40

## §15.8 — full reward ladder. On victory the siege also yields element-aligned
## hero shards (feeding Shard & Fusion, §17.4) and ONE complete hero card dropped
## by the siege's themed boss (grant_boss_hero_card, the §17.4 boss bypass).
const HERO_SHARDS_PER_WAVE := 3

## Real-calendar event length: the Tide lasts ~25 minutes of real play (§15.1/§15.2).
## Waves auto-resolve on a cadence so the siege spans this window instead of being
## click-through. Overridable (shorter) for tests.
const DEFAULT_SIEGE_DURATION_SECONDS := 1500.0

## §15.2 — entering the Tide takes courage: the player must be in (or have unlocked)
## Brave Walk to deploy into the siege. Set false to bypass (dev/tests).
const REQUIRE_COURAGE := true

## When true, is_siege_active() ignores the real-calendar Saturday/Sunday check.
## Off by default so production behaviour matches the design doc.
var force_active: bool = false

# --- runtime state ------------------------------------------------------------

enum State { IDLE, ACTIVE, VICTORY, DEFEAT }

var state: int = State.IDLE
var _waves_total: int = 0
var _wave_index: int = 0   # 1-based, 0 before start
var _tower_slots: int = DEFAULT_TOWER_SLOTS
## Deployed towers: array of {"element":int, "level":int}. Index = slot.
var _towers: Array = []

## Real-time cadence (§15.1/§15.2): the siege spans ~25 minutes, waves auto-resolving
## on an interval. While ACTIVE, advance_time(delta) accumulates _elapsed and resolves
## the next wave when the interval passes (mirroring resolve_next_wave).
var siege_duration_seconds: float = DEFAULT_SIEGE_DURATION_SECONDS
var _elapsed: float = 0.0
var _wave_interval: float = 0.0
var _next_wave_at: float = 0.0
var _auto_seed: int = 0

## Region the siege is fought in (drives the themed boss hero-card drop, §17.4).
var _siege_region: String = "emberhold"
var _siege_element: int = -1

## Injected by GameManager. Falls back to a fresh DungeonManager for headless tests.
var dungeon_manager: DungeonManager = null


# -----------------------------------------------------------------------------
# SCHEDULING — real-calendar gate
# -----------------------------------------------------------------------------

## True when a siege may be entered: Saturday (6) or Sunday (7) in local time,
## OR force_active is set (development/testing bypass).
func is_siege_active(now: Dictionary = {}) -> bool:
	if force_active:
		return true
	var day: int
	if not now.is_empty() and now.has("weekday"):
		day = int(now["weekday"])
	else:
		day = int(Time.get_datetime_dict_from_system()["weekday"])
	# Godot/OS weekday: 1=Monday ... 7=Sunday.
	return day == 6 or day == 7


# -----------------------------------------------------------------------------
# SETUP
# -----------------------------------------------------------------------------

## Begin a siege. Builds the wave plan and tower budget. Does NOT resolve combat.
## `unlocked_hidden_count` scales the tower budget via the same escalation
## hidden-element unlocks give dungeons (DungeonManager hazard intensity):
## 1.0 + 0.15 per unlocked hidden element. Pass -1 to let the manager read the
## count from its injected DungeonManager (the in-game path); any explicit value
## is used directly (the test/path). `region_id` themed the boss hero-card drop
## (Section 17.4) and the reward shards (the region's native element).
## `courage_ready` gates entry on Brave Walk (Section 15.2) when REQUIRE_COURAGE.
## Returns false if the calendar gate is closed and force_active is false, or the
## courage gate is unmet.
func start_siege(unlocked_hidden_count: int = 0, seed: int = 0, region_id: String = "emberhold", courage_ready: bool = true) -> bool:
	if not is_siege_active():
		return false
	if REQUIRE_COURAGE and not courage_ready:
		return false
	if unlocked_hidden_count < 0:
		if dungeon_manager == null:
			dungeon_manager = DungeonManager.new()
		unlocked_hidden_count = dungeon_manager.get_unlocked_hidden_count()
	var intensity := 1.0 + 0.15 * maxi(0, unlocked_hidden_count)
	_tower_slots = DEFAULT_TOWER_SLOTS + int(floor((intensity - 1.0) / 0.15))
	# Clamp to a sane band so a new save and a maxed save both stay playable.
	_tower_slots = clampi(_tower_slots, DEFAULT_TOWER_SLOTS, DEFAULT_TOWER_SLOTS + 4)
	_waves_total = BASE_WAVES + int((intensity - 1.0) / 0.15) * WAVES_PER_INTENSITY
	_waves_total = maxi(BASE_WAVES, _waves_total)
	_wave_index = 0
	_towers = []
	_auto_seed = seed
	_siege_region = region_id
	_siege_element = RegionData.get_native_element(region_id)
	# Real-time cadence: spread the waves across the full event window.
	_elapsed = 0.0
	_wave_interval = siege_duration_seconds / maxi(1, _waves_total)
	_next_wave_at = _wave_interval
	state = State.ACTIVE
	siege_started.emit(_waves_total, _tower_slots)
	return true


func get_tower_slots() -> int:
	return _tower_slots


func get_waves_total() -> int:
	return _waves_total


func get_state() -> int:
	return state


func get_deployed_towers() -> Array:
	return _towers.duplicate()


# -----------------------------------------------------------------------------
# TOWER PLACEMENT (the placement economy — Appendix C Q3)
# -----------------------------------------------------------------------------

## Deploy a hero "tower" into the first free slot. `element` is an
## ElementData.Element; `level` is the hero's level. Returns the slot index, or
## -1 if no slot is free or a siege isn't active.
func deploy_tower(element: int, level: int) -> int:
	if state != State.ACTIVE:
		return -1
	if _towers.size() >= _tower_slots:
		return -1
	_towers.append({"element": int(element), "level": maxi(1, int(level))})
	var idx := _towers.size() - 1
	tower_deployed.emit(idx, int(element), _towers[idx]["level"])
	return idx


## Remove the tower in `slot`. Returns true if a tower was removed.
func remove_tower(slot: int) -> bool:
	if state != State.ACTIVE:
		return false
	if slot < 0 or slot >= _towers.size():
		return false
	_towers.remove_at(slot)
	tower_removed.emit(slot)
	return true


func towers_deployed_count() -> int:
	return _towers.size()


func has_towers() -> bool:
	return not _towers.is_empty()


# -----------------------------------------------------------------------------
# WAVE GENERATION
# -----------------------------------------------------------------------------

## Deterministic feral team for wave `wave_index` (1-based). Size grows gently
## with the wave number (capped so it stays contestable against the tower budget);
## difficulty ramps primarily via level scaling. Elements are drawn from the
## 10-element set by `seed` so a run is reproducible.
const MAX_FERAL_COUNT := 9
func generate_feral_wave(wave_index: int, seed: int = 0) -> Dictionary:
	var count := mini(MAX_FERAL_COUNT, FERALS_PER_WAVE_BASE + (wave_index - 1) * FERALS_PER_WAVE_PER_WAVE)
	var level := mini(MAX_FERAL_LEVEL, 5 + (wave_index - 1) * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed) + wave_index * 1013
	var elements: Array = []
	var all := ElementData.get_all()
	for i in count:
		elements.append(all[rng.randi_range(0, all.size() - 1)])
	return {"count": count, "level": level, "elements": elements}


# -----------------------------------------------------------------------------
# WAVE RESOLUTION
# -----------------------------------------------------------------------------

## Resolve the next wave (if any remain) using BattleSimulator with the player's
## deployed tower element list vs the generated feral wave. Advances the state
## machine: on a loss the siege ends in DEFEAT; on clearing the final wave it
## ends in VICTORY (and pays rewards). Returns a result dict, or {} if there is
## no active wave to run (siege not active, or already over).
func resolve_next_wave(seed: int = 0) -> Dictionary:
	if state != State.ACTIVE:
		return {}
	if _wave_index >= _waves_total:
		return {}
	if not has_towers():
		return {}

	_wave_index += 1
	var wave := generate_feral_wave(_wave_index, seed)
	var player_elements: Array = []
	for t in _towers:
		player_elements.append(int(t["element"]))
	var player_level := 0
	for t in _towers:
		player_level += int(t["level"])
	player_level = int(round(float(player_level) / float(player_elements.size())))

	wave_started.emit(_wave_index, wave["elements"])

	var sim := BattleSimulator.new()
	# BattleSimulator simulates BOTH teams at a single `level`, so we anchor the
	# BattleSimulator simulates BOTH teams at a single shared level and its
	# per-team stat multipliers (star_mult_a/b) overflow at the level ratios a real
	# siege produces, so it cannot directly express a player-vs-feral level gap.
	# We therefore resolve each wave in two parts:
	#   1. ELEMENT MATCHUP — run both teams at a shared reference level through the
	#      real combat math (BattleCalculator/ElementMatrix/ReactionSystem) for a
	#      best-of-5 series. This captures how the two element compositions fare.
	#   2. LEVEL ADVANTAGE — a clearly higher-level tower lineup is decisive. We
	#      fold the (robust, overflow-free) level ratio in as the final arbiter:
	#      the player wins if they take the matchup OR out-level the wave enough.
	var feral_level := maxi(1, int(wave["level"]))
	var ref_level := maxi(player_level, feral_level)
	sim.level = ref_level
	sim.rng.seed = int(seed) + _wave_index * 7919
	var agg := sim.run_series(player_elements, wave["elements"], 5)
	var matchup_win: bool = agg["a_wins"] > agg["b_wins"]
	var level_ratio := float(player_level) / float(feral_level)
	# Outnumbering still matters: a small level edge does not auto-win a 7v8.
	var player_won: bool = matchup_win or level_ratio >= 1.5
	# ferals_remaining is modelled as the losing side's surviving count; with a
	# series we approximate: 0 if won, wave count if lost.
	var ferals_remaining: int = 0 if player_won else int(wave["count"])

	wave_resolved.emit(_wave_index, player_won, ferals_remaining)

	if not player_won:
		state = State.DEFEAT
		siege_defeat.emit(_wave_index)
		return {"wave": _wave_index, "player_won": false, "ferals_remaining": ferals_remaining}

	if _wave_index >= _waves_total:
		state = State.VICTORY
		var rewards := _build_rewards()
		siege_victory.emit(_waves_total, rewards)
		return {"wave": _wave_index, "player_won": true, "ferals_remaining": ferals_remaining, "rewards": rewards}

	return {"wave": _wave_index, "player_won": true, "ferals_remaining": ferals_remaining}


## Run the entire siege to completion (for headless verification). Resolves every
## wave in order. Returns the final result dict from the last wave.
func run_full_siege(seed: int = 0) -> Dictionary:
	var last: Dictionary = {}
	while state == State.ACTIVE:
		last = resolve_next_wave(seed)
		if last.is_empty():
			break
	return last


# -----------------------------------------------------------------------------
# REWARDS
# -----------------------------------------------------------------------------

## Reward = per-wave coins/dust (waves cleared) + victory bonus, PLUS the
## Section 15.8 full ladder: element-aligned hero shards and ONE complete hero
## card from the siege's themed boss (Section 17.4 boss bypass). The count of
## cleared waves is the number of waves attempted that were won.
func _build_rewards() -> Dictionary:
	# waves cleared before victory == _waves_total
	var cleared := _waves_total
	var coins := cleared * COIN_REWARD_PER_WAVE + VICTORY_BONUS_COINS
	var dust := cleared * DUST_REWARD_PER_WAVE + VICTORY_BONUS_DUST
	var hero_shards: Dictionary = {}
	if _siege_element >= 0:
		hero_shards[_siege_element] = cleared * HERO_SHARDS_PER_WAVE
	var boss: Dictionary = RewardManager.get_boss_drop(_siege_region)
	return {
		"waves_cleared": cleared,
		"coins": coins,
		"forge_dust": dust,
		"hero_shards": hero_shards,
		"boss_hero_id": boss.get("hero_id", ""),
		"boss_hero_element": int(boss.get("element", -1))
	}


## Apply siege rewards to a PlayerWallet (coins + forge dust only — no
## power-creep items, matching raids/guild/PvP policy). Returns what was added.
func apply_rewards(wallet: RefCounted, rewards: Dictionary) -> Dictionary:
	var coins := int(rewards.get("coins", 0))
	var dust := int(rewards.get("forge_dust", 0))
	var spent_coins := 0
	var spent_dust := 0
	if wallet != null and wallet.has_method("add_coins"):
		wallet.add_coins(coins)
		spent_coins = coins
	if wallet != null and wallet.has_method("add_forge_dust"):
		wallet.add_forge_dust(dust)
		spent_dust = dust
	return {"coins": spent_coins, "forge_dust": spent_dust}


# -----------------------------------------------------------------------------
# RESET
# -----------------------------------------------------------------------------

## Apply the Section 15.8 FULL reward ladder to a wallet + progression:
## coins + Forge Dust (via apply_rewards) + element-aligned hero shards, and the
## siege boss's complete hero card (Section 17.4 boss bypass, dupe -> shards).
## Returns a summary of what was applied. `progression` may be null (shards only).
func apply_rewards_full(wallet: RefCounted, progression: RefCounted, rewards: Dictionary) -> Dictionary:
	var applied := apply_rewards(wallet, rewards)
	var shards_total := 0
	var hero_shards: Dictionary = rewards.get("hero_shards", {})
	for elem in hero_shards.keys():
		var n: int = int(hero_shards[elem])
		if wallet != null and wallet.has_method("apply_drop"):
			wallet.apply_drop({"shard_element": int(elem), "shard_count": n})
		shards_total += n
	applied["hero_shards"] = shards_total
	var boss_id: String = rewards.get("boss_hero_id", "")
	if boss_id != "" and progression != null and progression.has_method("grant_boss_hero_card"):
		var boss_elem: int = int(rewards.get("boss_hero_element", -1))
		var res: Dictionary = progression.grant_boss_hero_card(boss_id, boss_elem)
		applied["boss_hero_granted"] = res.get("newly_owned", false)
		if not res.get("newly_owned", false):
			if boss_elem >= 0 and progression.has_method("fusion_cost"):
				var dc: int = int(progression.fusion_cost())
				if wallet != null and wallet.has_method("apply_drop"):
					wallet.apply_drop({"shard_element": boss_elem, "shard_count": dc})
				applied["boss_hero_dupe_shards"] = dc
	return applied


## Real-time cadence driver (Section 15.1/15.2): accumulate `delta` seconds while
## ACTIVE and auto-resolve the next wave whenever the interval elapses. Mirrors
## resolve_next_wave exactly; emits the same signals. Returns the resolved wave's
## result dict (or {} if no wave resolved this tick / siege not active). The siege
## scene calls this from _process(delta) so the Tide plays out over ~25 minutes.
func advance_time(delta: float) -> Dictionary:
	if state != State.ACTIVE:
		return {}
	_elapsed += delta
	if _elapsed < _next_wave_at:
		return {}
	_next_wave_at += _wave_interval
	if _wave_index >= _waves_total:
		return {}
	var res := resolve_next_wave(_auto_seed)
	if not res.is_empty() and res.has("wave"):
		wave_auto_resolved.emit(int(res["wave"]), bool(res.get("player_won", false)), int(res.get("ferals_remaining", 0)))
	return res


func reset() -> void:
	state = State.IDLE
	_waves_total = 0
	_wave_index = 0
	_towers = []
	_tower_slots = DEFAULT_TOWER_SLOTS
