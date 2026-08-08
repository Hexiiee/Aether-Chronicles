extends Node
class_name SupplyCrateDefense

# =============================================================================
# GUILD SYSTEM — SLICE 4: SOLO SUPPLY CRATE DEFENSE (real-time, single-lane)
#
# A self-contained real-time wave-defense mode. NO networking, NO new scene.
# It runs as a child of the existing Stonewarren hub (the player walks up to the
# Supply Crate prop and presses E). The whole real-time layer (spawner, lane
# pathing, enemy movement, crate HP, wave scheduler) lives HERE — the project
# previously had none of it (CombatManager is turn-based; no NavigationAgent,
# no _process game loop in systems/).
#
# REUSE PHILOSOPHY (mirrors RaidBoss — pure/deterministic, no new combat math):
#   - Enemy stats: FeralData.get_total_stats() * EnemyLevelScaler * DifficultyManager.
#   - Defender stats: the player's deployed team (GameManager.team) via
#     HeroData.get_total_stats(level) + region buff + resonance. We deliberately
#     BYPASS CombatManager (turn-based, MAX_ROUNDS=25 hard-draw cap) the same
#     way RaidBoss already does — this is a real-time loop, so that cap is moot.
#   - Every hit: BattleCalculator.resolve_hit() (static, stateless). Crit is
#     ROLLED per hit (BattleSimulator-style crit_mode) for real-time feel.
#   - Payouts: RewardManager.roll_kill_drop() -> PlayerWallet.apply_drop().
#   - Group scaling (opted-in guild members) reuses RaidBoss.get_group_scaling().
#
# WAVE MODEL (doc §4 / §5): a one-hour weekend window is abstracted to N waves
# with an escalating difficulty curve. We run a fixed wave budget with a ramp,
# breathing room, and a final assault — deterministic given an injected RNG.
# =============================================================================

signal wave_started(wave_index: int, total_waves: int)
signal wave_cleared(wave_index: int)
signal crate_damaged(amount: float, crate_hp: float, crate_max_hp: float)
signal crate_destroyed()
signal defense_ended(victory: bool, waves_survived: int, total_waves: int)
signal enemy_killed(enemy_ref: RefCounted, drop: Dictionary)
signal reward_granted(drop: Dictionary)

const TOTAL_WAVES := 8
const BASE_ENEMY_LEVEL := 12
const WAVE_BREAK_SECONDS := 3.0
const FINAL_ASSAULT_LEVEL_BONUS := 0.25   # last wave enemies are tougher

# --- per-instance state ------------------------------------------------------
var crate_hp: float = 100.0
var crate_max_hp: float = 100.0
var current_wave: int = 0
var enemies_alive: int = 0
var _spawn_queue: Array = []          # queued {feral, level, element} for active wave
var _spawn_timer: float = 0.0
var _spawn_interval: float = 1.2
var _wave_break_timer: float = 0.0
var _in_wave_break: bool = false
var _running: bool = false
var _ended: bool = false
var _opted_in_members: int = 1
var _difficulty_tier: String = "Normal"
var _region_id: String = "stonewarren"
var _defender_stats: Dictionary = {}
var _defender_elements: Array = []
var _rng: RandomNumberGenerator = null
var _pity: Dictionary = {"counter": 0}
var _wallet = null                       # PlayerWallet (duck-typed; may be null in tests)
var _lane_start: Vector3 = Vector3(0, 0, 18)
var _lane_end: Vector3 = Vector3(0, 0, 0)
var _enemy_speed: float = 2.5
var _defender_fire_cd: float = 0.0
const DEFENDER_FIRE_INTERVAL := 0.6
var _live_enemies: Array = []            # spawned enemy instances (RefCounted handles)

# Feral enemy archetypes available for the solo defense (data/ferals/*.tres).
const FERAL_IDS := [
	"feral_stonewarren_crawler", "feral_cinder_scuttler", "feral_gale_wisp",
	"feral_glimmer_moth", "feral_mire_stalker", "feral_spark_beetle",
]


func _ready() -> void:
	pass


# -----------------------------------------------------------------------------
# CONFIG / LIFECYCLE
# -----------------------------------------------------------------------------

## Configure a defense session. `opted_in_members` scales difficulty the same
## way a guild roster's active turnout would (v1: solo-in-a-guild-world, scaled
## by members who opted in for the weekend). `wallet` may be null (tests).
func configure(opted_in_members: int, difficulty_tier: String, region_id: String,
		defender_team: Array, defender_elements: Array, wallet, rng: RandomNumberGenerator) -> void:
	_opted_in_members = max(1, int(opted_in_members))
	_difficulty_tier = difficulty_tier if difficulty_tier != "" else "Normal"
	_region_id = region_id if region_id != "" else "stonewarren"
	_defender_elements = defender_elements if not defender_elements.is_empty() else [ElementData.Element.TERRA]
	_wallet = wallet
	_rng = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		_rng.seed = 0xC0FFEE
	_defender_stats = _build_defender_stats(defender_team)
	_reset_state()


func _reset_state() -> void:
	crate_max_hp = _crate_hp_for(_opted_in_members)
	crate_hp = crate_max_hp
	current_wave = 0
	enemies_alive = 0
	_spawn_queue = []
	_spawn_timer = 0.0
	_defender_fire_cd = 0.0
	_wave_break_timer = 0.0
	_in_wave_break = false
	_running = false
	_ended = false
	_live_enemies = []
	_pity = {"counter": 0}


## Crate HP scales gently UP with turnout so a 1-person session is the easy
## baseline (doc §5: a small guild is not locked out, just smaller scale).
func _crate_hp_for(members: int) -> float:
	return 100.0 * RaidBoss.get_group_scaling(members)


func start_defense() -> void:
	if _running or _ended:
		return
	_running = true
	_begin_next_wave()


func is_running() -> bool:
	return _running


func is_ended() -> bool:
	return _ended


func get_victory() -> bool:
	return _ended and crate_hp > 0.0 and current_wave >= TOTAL_WAVES


func get_opted_in_members() -> int:
	return _opted_in_members


# -----------------------------------------------------------------------------
# STAT ASSEMBLY (reuses existing combat math — bypasses turn-based CombatManager)
# -----------------------------------------------------------------------------

func _build_defender_stats(team: Array) -> Dictionary:
	var stats := {"HP": 0, "ATK": 0, "DEF": 0, "SPD": 0, "EVA": 50, "CRT": 50, "LCK": 50}
	var gm = null
	if is_inside_tree():
		gm = get_node_or_null("/root/GameManager")
	for hero in team:
		if hero == null:
			continue
		var lvl: int = 1
		if gm != null and gm.has_method("get_hero_level"):
			lvl = gm.get_hero_level(hero)
		var hs: Dictionary = hero.get_total_stats(lvl)
		# Region buff (same path CombatManager uses post nation-buff hook).
		if gm != null:
			var m: float = gm.get_region_stat_multiplier(int(hero.primary_element), _region_id)
			for k in hs.keys():
				hs[k] = int(float(hs[k]) * m)
		stats["HP"] += int(hs.get("HP", 0))
		stats["ATK"] += int(hs.get("ATK", 0))
		stats["DEF"] += int(hs.get("DEF", 0))
		stats["SPD"] += int(hs.get("SPD", 0))
		stats["EVA"] = max(stats["EVA"], int(hs.get("EVA", 50)))
		stats["CRT"] = max(stats["CRT"], int(hs.get("CRT", 50)))
		stats["LCK"] = max(stats["LCK"], int(hs.get("LCK", 50)))
	# Squash the shared pool so a single defender "avatar" can take/return hits.
	return stats


func get_defender_stats() -> Dictionary:
	return _defender_stats.duplicate()


func get_defender_elements() -> Array:
	return _defender_elements.duplicate()


# -----------------------------------------------------------------------------
# WAVE SCHEDULER (tick-based, not wall-clock, matching RaidBoss's determinism)
# -----------------------------------------------------------------------------

func _begin_next_wave() -> void:
	if current_wave >= TOTAL_WAVES:
		_end_defense(true)
		return
	current_wave += 1
	_spawn_queue = _build_wave(current_wave)
	enemies_alive = _live_enemies.size()
	_spawn_timer = 0.0
	_in_wave_break = false
	wave_started.emit(current_wave, TOTAL_WAVES)


## Escalating difficulty curve (doc §4): gentle ramp w1-3, escalation w4-7,
## final assault w8. Wave size and enemy level both climb; the final wave gets
## a level bonus so it reads as the "everything at once" climax.
func _build_wave(wave: int) -> Array:
	var size: int = clampi(2 + int(wave * 1.5), 2, 24)
	# Opted-in turnout makes a BIGGER, harder assault (doc §4: more defenders =
	# bigger pressure), but solo (1) is the easy baseline.
	size = int(round(float(size) * RaidBoss.get_group_scaling(_opted_in_members)))
	var level_mult: float = 1.0 + 0.12 * float(wave - 1)
	if wave >= TOTAL_WAVES:
		level_mult += FINAL_ASSAULT_LEVEL_BONUS
	var queue: Array = []
	for i in size:
		var feral_id: String = FERAL_IDS[_rng.randi() % FERAL_IDS.size()]
		queue.append({"feral_id": feral_id, "level_mult": level_mult})
	return queue


# -----------------------------------------------------------------------------
# REAL-TIME TICK — the new game loop this slice introduces
# -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _running or _ended:
		return

	if _in_wave_break:
		_wave_break_timer -= delta
		if _wave_break_timer <= 0.0:
			_begin_next_wave()
		return

	# Spawn from the queue on an interval.
	if not _spawn_queue.is_empty():
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = _spawn_interval
			var spec: Dictionary = _spawn_queue.pop_front()
			_spawn_enemy(spec)

	# Advance live enemies along the single lane toward the crate.
	for e in _live_enemies:
		_step_enemy(e, delta)

	# Defender fires on a cadence at the nearest enemy (continuous DPS, not a
	# single hit on spawn — the crate is defended, not just greeted).
	_defender_fire_cd -= delta
	if _defender_fire_cd <= 0.0:
		_defender_fire_cd = DEFENDER_FIRE_INTERVAL
		var target = _nearest_enemy()
		if target != null:
			_fire_defender(target)


# --- enemy instance (lightweight, self-contained) ----------------------------
func _spawn_enemy(spec: Dictionary) -> void:
	var feral: FeralData = load("res://data/ferals/%s.tres" % spec["feral_id"]) if ResourceLoader.exists("res://data/ferals/%s.tres" % spec["feral_id"]) else null
	if feral == null:
		feral = FeralData.new()
		feral.primary_element = _defender_elements[0]
		feral.base_hp = 80
		feral.base_atk = 15
		feral.base_def = 8
		feral.base_spd = 12
		feral.base_eva = 50
		feral.base_crt = 50
		feral.base_lck = 50
	var lvl: int = int(max(1, float(BASE_ENEMY_LEVEL) * float(spec.get("level_mult", 1.0))))
	var estats: Dictionary = feral.get_total_stats(lvl)
	estats = DifficultyManager.apply_enemy_stat_multiplier(estats, _difficulty_tier)
	var enemy := {
		"feral": feral,
		"element": int(feral.primary_element),
		"stats": estats,
		"hp": float(estats.get("HP", 100)),
		"max_hp": float(estats.get("HP", 100)),
		"pos": _lane_start + Vector3(_rng.randf_range(-3.0, 3.0), 0, 0),
		"dead": false,
	}
	_live_enemies.append(enemy)


func _step_enemy(e: Dictionary, delta: float) -> void:
	if e["dead"]:
		return
	var to_crate: Vector3 = _lane_end - e["pos"]
	var dist: float = to_crate.length()
	if dist <= 0.6:
		_enemy_reaches_crate(e)
		return
	var step: float = _enemy_speed * delta
	e["pos"] = e["pos"] + to_crate.normalized() * min(step, dist)


func _nearest_enemy() -> Variant:
	var best: Dictionary = {}
	var best_dist := INF
	for e in _live_enemies:
		if e["dead"]:
			continue
		var d: float = e["pos"].distance_to(_lane_end)
		if d < best_dist:
			best_dist = d
			best = e
	if best.is_empty():
		return null
	return best


## Defender (player's team) attacks an enemy via BattleCalculator — rolled crit
## for real-time feel, element matrix folded through the defender elements.
func _fire_defender(enemy) -> void:
	if enemy == null or enemy is not Dictionary or enemy.is_empty():
		return
	if enemy.get("dead", false):
		return
	var atk_elem: int = _defender_elements[0]
	var synergy: float = BattleCalculator.get_total_synergy_bonus(_defender_elements)
	var res := BattleCalculator.resolve_hit(
		_defender_stats, enemy["stats"], 1.0,
		atk_elem, enemy["element"],
		BattleCalculator.get_crit_chance(int(_defender_stats.get("CRT", 50))),
		BattleCalculator.get_crit_damage(int(_defender_stats.get("CRT", 50))),
		synergy,
		int(enemy["stats"].get("EVA", 50)),
		_rng
	)
	if res["dodged"]:
		return
	var dmg: float = float(res["damage"])
	enemy["hp"] -= dmg
	if enemy["hp"] <= 0.0:
		_kill_enemy(enemy)


func _enemy_reaches_crate(e: Dictionary) -> void:
	if e["dead"]:
		return
	e["dead"] = true
	_remove_enemy(e)
	enemies_alive = _live_enemies.size()
	# Enemy hits the crate (rolled crit for consistency with defender).
	var res := BattleCalculator.resolve_hit(
		e["stats"], _defender_stats, 1.0,
		e["element"], _defender_elements[0],
		BattleCalculator.get_crit_chance(int(e["stats"].get("CRT", 50))),
		BattleCalculator.get_crit_damage(int(e["stats"].get("CRT", 50))),
		0.0,
		int(_defender_stats.get("EVA", 50)),
		_rng
	)
	var dmg: float = float(res["damage"])
	crate_hp = max(0.0, crate_hp - dmg)
	crate_damaged.emit(dmg, crate_hp, crate_max_hp)
	if crate_hp <= 0.0:
		_end_defense(false)
		return
	# An enemy that reached the crate is gone — the wave can still clear.
	if _spawn_queue.is_empty() and enemies_alive <= 0 and not _ended:
		_wave_cleared()


func _kill_enemy(e: Dictionary) -> void:
	if e["dead"]:
		return
	e["dead"] = true
	_remove_enemy(e)
	enemies_alive = _live_enemies.size()
	var drop: Dictionary = RewardManager.roll_kill_drop(_region_id, false,
		DifficultyManager.get_reward_multiplier(_difficulty_tier),
		[_defender_stats.get("LCK", 50)], _rng, _pity)
	if _wallet != null and _wallet.has_method("apply_drop"):
		_wallet.apply_drop(drop)
	enemy_killed.emit(_enemy_to_ref(e), drop)
	reward_granted.emit(drop)
	# Wave cleared when queue empty AND nothing alive.
	if _spawn_queue.is_empty() and enemies_alive <= 0 and not _ended:
		_wave_cleared()


func _enemy_to_ref(e: Dictionary) -> RefCounted:
	var r := RefCounted.new()
	r.set_meta("element", e["element"])
	r.set_meta("hp", e["max_hp"])
	return r


func _remove_enemy(e: Dictionary) -> void:
	var idx: int = _live_enemies.find(e)
	if idx >= 0:
		_live_enemies.remove_at(idx)


func _wave_cleared() -> void:
	wave_cleared.emit(current_wave)
	if current_wave >= TOTAL_WAVES:
		_end_defense(true)
		return
	_in_wave_break = true
	_wave_break_timer = WAVE_BREAK_SECONDS


func _end_defense(victory: bool) -> void:
	if _ended:
		return
	_ended = true
	_running = false
	if not victory:
		crate_destroyed.emit()
	defense_ended.emit(victory, current_wave, TOTAL_WAVES)


# --- accessors for HUD / tests ------------------------------------------------
func get_wave() -> int:
	return current_wave


func get_total_waves() -> int:
	return TOTAL_WAVES


func get_crate_hp() -> float:
	return crate_hp


func get_crate_max_hp() -> float:
	return crate_max_hp


func get_live_enemy_count() -> int:
	return _live_enemies.size()


func get_lane_end() -> Vector3:
	return _lane_end


func get_lane_start() -> Vector3:
	return _lane_start


## Snapshot of live enemies for the visual layer (pos in world space, element
## int for colouring). Returns an Array of Dictionaries {ref, pos, element}.
func get_enemy_snapshot() -> Array:
	var out: Array = []
	for e in _live_enemies:
		if e["dead"]:
			continue
		out.append({"ref": e, "pos": e["pos"], "element": int(e["element"])})
	return out


func get_crate_world_pos() -> Vector3:
	return _lane_end


## Force-end early (doc §8: voluntary quit keeps what was earned, forfeits floor).
func quit_defense() -> void:
	if _ended:
		return
	_end_defense(false)
