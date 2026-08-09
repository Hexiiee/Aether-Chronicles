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
## hidden-element unlocks give dungeons (DungeonManager hazard intensity:
## 1.0 + 0.15 per unlocked hidden element). Pass -1 to let the manager read the
## count from its injected DungeonManager (the in-game path); any explicit value
## is used directly (the test/path).
## Returns false if the calendar gate is closed and force_active is false.
func start_siege(unlocked_hidden_count: int = 0, seed: int = 0) -> bool:
	if not is_siege_active():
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

## Reward = per-wave coins/dust (waves cleared) + victory bonus. The count of
## cleared waves is the number of waves attempted that were won.
func _build_rewards() -> Dictionary:
	# waves cleared before victory == _waves_total
	var cleared := _waves_total
	var coins := cleared * COIN_REWARD_PER_WAVE + VICTORY_BONUS_COINS
	var dust := cleared * DUST_REWARD_PER_WAVE + VICTORY_BONUS_DUST
	return {"waves_cleared": cleared, "coins": coins, "forge_dust": dust}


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

func reset() -> void:
	state = State.IDLE
	_waves_total = 0
	_wave_index = 0
	_towers = []
	_tower_slots = DEFAULT_TOWER_SLOTS
