extends RefCounted
class_name SiegeField

# =============================================================================
# SECTION 15 — WEEKEND FERAL SIEGE (Part 2: live field simulation)
#
# The minimal vertical slice (weekend_siege_manager.gd) resolved waves through an
# abstract BattleSimulator heft. This module is the LIVE, spatial layer that makes
# the Tide feel alive: a 3D lane the ferals march down, hero "towers" placed at
# real world positions (click-to-place, MOBA-legible), towers that actually fire
# at enemies in range, Elemental Orbs that drop on kills and feed same-element
# towers XP -> level-up -> an Upgrade Choice (§15.4/15.5/15.7).
#
# It is PURE LOGIC (no SceneTree) so every behaviour below is unit-testable from a
# --script harness. The scene (weekend_feral_siege.gd) renders it: it raycasts the
# ground to place towers, mirrors each tower/enemy/orb as a MeshInstance3D, and
# steps this field every frame from _process.
#
# Determinism: all randomness flows through a seeded RandomNumberGenerator so a
# run is reproducible (mirrors the manager's seeded wave generation).
# =============================================================================

# --- tuning constants ---------------------------------------------------------

## §15.7 — base tower throughput. Scales with in-siege level and chosen upgrades.
const TOWER_BASE_DPS := 40.0
const TOWER_BASE_ATK_SPEED := 1.0      # attacks / second
const TOWER_BASE_RANGE := 9.0          # world units
const TOWER_AURA_RADIUS := 7.0

## Feral enemies.
const ENEMY_BASE_HP := 70.0
const ENEMY_SPEED := 2.0               # units / second along the lane
const ENEMY_DAMAGE := 8.0              # per attack on structure / blocker
const ENEMY_ATK_INTERVAL := 1.0

## The defended structure (the guild house at the lane end, §15.5).
const STRUCTURE_HP := 100.0

## §15.7 — orbs. Same-element feed gives full XP; mismatched is heavily reduced,
## which rewards reading the wave preview and building to the incoming element.
const ORB_XP_SAME := 100.0
const ORB_XP_MISMATCH := 12.0
const XP_PER_LEVEL := 200.0

## Barracks (§15.5) spawn friendly blockers that walk out and body-block lanes.
const BARRACKS_SPAWN_INTERVAL := 4.0
const BARRACKS_MAX_UNITS := 3
const FRIENDLY_HP := 90.0
const FRIENDLY_DPS := 7.0
const FRIENDLY_SPEED := 2.5

enum Upgrade {
	DAMAGE,                ## raw output
	ATTACK_SPEED,          ## DPS + proc frequency
	RANGE,                ## coverage + safety
	TRAIT_AMPLIFICATION,  ## strengthens the element's signature trait
	SUPPORT_CONVERSION,   ## trades damage for an aura (hybrid buff node)
}

enum BarracksKind {
	NONE,
	BARRACKS,             ## spawns blockers
	HEALING,              ## aura: regen nearby towers/units
	BUFF,                 ## aura: ATK/SPD/range boost
	DEBUFF,              ## aura: slow + DEF-shred on enemies
}

signal tower_placed(slot: int, element: int, level: int, pos: Vector3)
signal tower_removed(slot: int)
signal enemy_spawned(id: int, element: int, lane: int)
signal enemy_killed(id: int, element: int, pos: Vector3)
signal orb_dropped(id: int, element: int, pos: Vector3)
signal orb_collected(orb_id: int, tower_slot: int, xp_gained: float)
signal tower_leveled_up(slot: int, new_level: int)
signal upgrade_offered(slot: int, level: int)
signal upgrade_applied(slot: int, path: int)
signal structure_hit(amount: float, remaining: float)
signal barracks_placed(slot: int, kind: int, pos: Vector3, lane: int)
signal wave_resolved(wave_index: int, player_won: bool, leaked: int)

var _rng := RandomNumberGenerator.new()

# --- field state --------------------------------------------------------------

var lanes: Array = []            # [{start:Vector3, end:Vector3}]
var structure_hp: float = STRUCTURE_HP
var structure_max: float = STRUCTURE_HP
var towers: Array = []           # see _new_tower()
var enemies: Array = []          # see _new_enemy()
var orbs: Array = []             # see _new_orb()
var barracks: Array = []         # see _new_barracks()

var _next_id := 1
var wave_index := 0
var _wave_plan: Array = []       # [{spawn_at:float, lane:int, element:int, level:int}]
var _spawn_cursor := 0
var _wave_time := 0.0
var _wave_active := false
var _wave_resolved := false
var _total_spawned := 0
var _total_killed := 0
var _leaked := 0

# Cache of lane lengths so enemy t-speed is constant regardless of lane geometry.
var _lane_lengths: Array = []


func configure(seed_value: int = 0) -> void:
	_rng.seed = seed_value if seed_value != 0 else 20260813
	# Safety: never leave the RNG at the Godot default seed across runs.
	if _rng.seed == 0:
		_rng.seed = 20260813


# -----------------------------------------------------------------------------
# LANES (§15.5)
# -----------------------------------------------------------------------------

## Add a lane from `start` (feral spawn) to `end` (the defended structure).
## Returns the lane index. The structure sits at the END of every lane.
func add_lane(start: Vector3, end: Vector3) -> int:
	var idx := lanes.size()
	lanes.append({"start": start, "end": end})
	_lane_lengths.append(start.distance_to(end))
	return idx


func lane_count() -> int:
	return lanes.size()


func _lane_point(lane: int, t: float) -> Vector3:
	if lane < 0 or lane >= lanes.size():
		return Vector3.ZERO
	var L: Dictionary = lanes[lane]
	return L["start"].lerp(L["end"], clampf(t, 0.0, 1.0))


func _lane_len(lane: int) -> float:
	if lane < 0 or lane >= _lane_lengths.size():
		return 1.0
	return maxf(0.001, float(_lane_lengths[lane]))


# -----------------------------------------------------------------------------
# TOWERS (§15.4 — hero cards as placeable towers)
# -----------------------------------------------------------------------------

func _new_tower(element: int, base_level: int, pos: Vector3, lane: int) -> Dictionary:
	return {
		"slot": towers.size(),
		"element": int(element),
		"base_level": maxi(1, int(base_level)),
		"level": maxi(1, int(base_level)),
		"xp": 0.0,
		"pos": pos,
		"lane": int(lane),
		"dmg_mult": 1.0,
		"as_mult": 1.0,
		"range_mult": 1.0,
		"trait_mult": 1.0,
		"support": false,
		"cooldown": 0.0,
		"upgrades": [],          # chosen Upgrade paths this siege
		"pending_upgrade": -1,   # Upgrade path offered on last level-up, awaiting choice
	}


## Place a hero tower at a world position. `base_level` is the hero's level when
## deployed; in-siege leveling (via orbs) raises `level` on top of it. Returns the
## slot index, or -1 if the field is at its tower cap.
const MAX_TOWERS := 12
func place_tower(element: int, base_level: int, pos: Vector3, lane: int = 0) -> int:
	if towers.size() >= MAX_TOWERS:
		return -1
	var t := _new_tower(element, base_level, pos, lane)
	towers.append(t)
	var slot: int = t["slot"]
	tower_placed.emit(slot, int(element), t["level"], pos)
	return slot


func remove_tower(slot: int) -> bool:
	if slot < 0 or slot >= towers.size():
		return false
	towers.remove_at(slot)
	# Re-index downstream slots so signals stay consistent.
	for i in towers.size():
		towers[i]["slot"] = i
	tower_removed.emit(slot)
	return true


func tower_count() -> int:
	return towers.size()


## Effective DPS after in-siege leveling + upgrades. Support Conversion trades half
## the damage for an aura (it still deals some damage, so the tower is not useless).
func tower_dps(t: Dictionary) -> float:
	var lvl_scaling := 1.0 + 0.10 * (float(t["level"]) - 1.0)
	var base := TOWER_BASE_DPS * lvl_scaling * float(t["dmg_mult"])
	if t["support"]:
		base *= 0.5
	return base


func tower_atk_speed(t: Dictionary) -> float:
	return TOWER_BASE_ATK_SPEED * float(t["as_mult"])


func tower_range(t: Dictionary) -> float:
	return TOWER_BASE_RANGE * float(t["range_mult"])


# -----------------------------------------------------------------------------
# BARRACKS (§15.5 — spawn blockers / auras)
# -----------------------------------------------------------------------------

func _new_barracks(kind: int, pos: Vector3, lane: int) -> Dictionary:
	return {
		"slot": barracks.size(),
		"kind": int(kind),
		"pos": pos,
		"lane": int(lane),
		"spawn_cd": 0.0,
		"units": [],    # friendly blockers: [{hp, max_hp, lane, t, atk_cd}]
	}


func place_barracks(kind: int, pos: Vector3, lane: int = 0) -> int:
	var b := _new_barracks(kind, pos, lane)
	barracks.append(b)
	var slot: int = b["slot"]
	barracks_placed.emit(slot, int(kind), pos, lane)
	return slot


func barracks_count() -> int:
	return barracks.size()


# -----------------------------------------------------------------------------
# WAVE LIFECYCLE
# -----------------------------------------------------------------------------

## Begin a wave: build a staggered spawn schedule from `feral_elements` at
## `feral_level`. Enemies trickle in along the lanes so the lane reads as a march,
## not a teleport. `spawn_interval` spaces spawns; `lane_count` cycles enemies
## across available lanes.
func begin_wave(feral_elements: Array, feral_level: int, spawn_interval: float = 1.2, lane_count: int = 1) -> void:
	wave_index += 1
	_wave_plan = []
	_total_spawned = 0
	_total_killed = 0
	_leaked = 0
	_wave_time = 0.0
	_spawn_cursor = 0
	var n := feral_elements.size()
	for i in n:
		var lane := i % maxi(1, lane_count)
		_wave_plan.append({
			"spawn_at": float(i) * spawn_interval,
			"lane": lane,
			"element": int(feral_elements[i]),
			"level": maxi(1, int(feral_level)),
		})
	_wave_active = true


func is_wave_active() -> bool:
	return _wave_active


## True once the wave has fully resolved (every planned enemy spawned and the field
## cleared). Use wave_won() to read the outcome.
func is_wave_complete() -> bool:
	return _wave_resolved


## A wave is won when the structure survives AND no feral breaches it (the Tide
## "broke through" on any leak). structure_hp reaching 0 also fails this.
func wave_won() -> bool:
	return _wave_resolved and structure_hp > 0.0 and _leaked == 0


func leaked_count() -> int:
	return _leaked


# -----------------------------------------------------------------------------
# ORBS (§15.7) — drop on kill, feed same-element tower XP -> level-up
# -----------------------------------------------------------------------------

func _new_orb(element: int, pos: Vector3) -> Dictionary:
	return {"id": _next_id, "element": int(element), "pos": pos, "amount": ORB_XP_SAME, "collected": false}


## Feed an orb into a tower. Same element -> full XP; mismatch -> heavily reduced.
## Returns the XP actually granted. Triggers a level-up + an Upgrade Choice when
## the XP threshold is crossed.
func collect_orb(orb_id: int, tower_slot: int) -> float:
	var oi := _find_orb(orb_id)
	if oi < 0:
		return 0.0
	if tower_slot < 0 or tower_slot >= towers.size():
		return 0.0
	var orb: Dictionary = orbs[oi]
	if orb["collected"]:
		return 0.0
	var tower: Dictionary = towers[tower_slot]
	var xp: float = ORB_XP_MISMATCH
	if int(orb["element"]) == int(tower["element"]):
		xp = float(orb["amount"])
	orb["collected"] = true
	orbs.remove_at(oi)
	tower["xp"] += xp
	orb_collected.emit(orb_id, tower_slot, xp)
	_try_level_up(tower_slot)
	return xp


func _try_level_up(slot: int) -> void:
	var tower: Dictionary = towers[slot]
	while tower["xp"] >= XP_PER_LEVEL:
		tower["xp"] -= XP_PER_LEVEL
		tower["level"] += 1
		# Offer an Upgrade Choice (player picks one path via choose_upgrade).
		tower["pending_upgrade"] = _roll_upgrade()
		tower_leveled_up.emit(slot, tower["level"])
		upgrade_offered.emit(slot, tower["level"])


func _roll_upgrade() -> int:
	# Upgrade has exactly 5 paths (DAMAGE .. SUPPORT_CONVERSION).
	return _rng.randi_range(0, 4)


## The path awaiting the player's choice for `slot`, or -1 if none pending.
func pending_upgrade(slot: int) -> int:
	if slot < 0 or slot >= towers.size():
		return -1
	return int(towers[slot]["pending_upgrade"])


## Apply the pending Upgrade Choice for a tower. Returns true if applied.
func choose_upgrade(slot: int, path: int) -> bool:
	if slot < 0 or slot >= towers.size():
		return false
	var tower: Dictionary = towers[slot]
	if int(tower["pending_upgrade"]) < 0:
		return false
	tower["pending_upgrade"] = -1
	tower["upgrades"].append(int(path))
	match int(path):
		Upgrade.DAMAGE:
			tower["dmg_mult"] *= 1.25
		Upgrade.ATTACK_SPEED:
			tower["as_mult"] *= 1.2
		Upgrade.RANGE:
			tower["range_mult"] *= 1.2
		Upgrade.TRAIT_AMPLIFICATION:
			tower["trait_mult"] *= 1.3
		Upgrade.SUPPORT_CONVERSION:
			tower["support"] = true
	upgrade_applied.emit(slot, int(path))
	return true


# -----------------------------------------------------------------------------
# STEP — the live simulation tick
# -----------------------------------------------------------------------------

func step(dt: float) -> void:
	if not _wave_active:
		return
	_wave_time += dt
	_spawn_due()
	_step_enemies(dt)
	_step_towers(dt)
	_step_barracks(dt)
	if _spawn_cursor >= _wave_plan.size() and enemies.is_empty() and _wave_active:
		_wave_active = false
		_wave_resolved = true
		var won := structure_hp > 0.0 and _leaked == 0
		wave_resolved.emit(wave_index, won, _leaked)


func _spawn_due() -> void:
	while _spawn_cursor < _wave_plan.size():
		var p: Dictionary = _wave_plan[_spawn_cursor]
		if _wave_time < float(p["spawn_at"]):
			break
		_spawn_cursor += 1
		_spawn_enemy(int(p["lane"]), int(p["element"]), int(p["level"]))


func _spawn_enemy(lane: int, element: int, level: int) -> void:
	var max_hp := ENEMY_BASE_HP * (1.0 + 0.08 * (float(level) - 1.0))
	var e := {
		"id": _next_id,
		"element": element,
		"level": level,
		"lane": lane,
		"t": 0.0,
		"hp": max_hp,
		"max_hp": max_hp,
		"atk_cd": 0.0,
	}
	enemies.append(e)
	_total_spawned += 1
	enemy_spawned.emit(e["id"], element, lane)


func _step_enemies(dt: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		# March toward the structure.
		var speed := ENEMY_SPEED
		# Debuff-barracks aura slows nearby enemies.
		speed *= _enemy_slow_factor(e)
		e["t"] += speed * dt / _lane_len(int(e["lane"]))
		e["atk_cd"] = maxf(0.0, float(e["atk_cd"]) - dt)

		var pos := _lane_point(int(e["lane"]), float(e["t"]))
		# Attack a friendly blocker if one is overlapping this stretch of lane.
		var blocked := _blocker_in_front(e)
		if blocked >= 0:
			if float(e["atk_cd"]) <= 0.0:
				_damage_friendly(blocked, ENEMY_DAMAGE)
				e["atk_cd"] = ENEMY_ATK_INTERVAL
			continue
		# Reached the structure -> breach.
		if float(e["t"]) >= 1.0:
			_leak(e)
			enemies.remove_at(i)


func _step_towers(dt: float) -> void:
	for t in towers:
		t["cooldown"] = maxf(0.0, float(t["cooldown"]) - dt)
		if float(t["cooldown"]) > 0.0:
			continue
		var target := _acquire_target(t)
		if target < 0:
			continue
		var e: Dictionary = enemies[target]
		var dmg := tower_dps(t) / maxf(0.1, tower_atk_speed(t))
		# Trait Amplification strengthens the element's signature a touch.
		dmg *= float(t["trait_mult"])
		e["hp"] -= dmg
		t["cooldown"] = 1.0 / maxf(0.1, tower_atk_speed(t))
		if float(e["hp"]) <= 0.0:
			_kill_enemy(enemies.find(e))


func _step_barracks(dt: float) -> void:
	for b in barracks:
		if int(b["kind"]) == BarracksKind.BARRACKS:
			b["spawn_cd"] = maxf(0.0, float(b["spawn_cd"]) - dt)
			if b["units"].size() < BARRACKS_MAX_UNITS and float(b["spawn_cd"]) <= 0.0:
				_spawn_blocker(b)
				b["spawn_cd"] = BARRACKS_SPAWN_INTERVAL
		for u in b["units"]:
			# Blockers advance from the structure end toward the lane start to meet
			# the incoming ferals (so they body-block before the structure).
			var start_t := 1.0
			var goal_t := 0.4
			var cur := float(u["t"])
			if cur > goal_t:
				cur -= FRIENDLY_SPEED * dt / _lane_len(int(u["lane"]))
				u["t"] = cur
			u["atk_cd"] = maxf(0.0, float(u["atk_cd"]) - dt)
			_attack_from_blocker(u)


func _spawn_blocker(b: Dictionary) -> void:
	var u := {
		"hp": FRIENDLY_HP,
		"max_hp": FRIENDLY_HP,
		"lane": int(b["lane"]),
		"t": 1.0,
		"atk_cd": 0.0,
	}
	b["units"].append(u)


# -----------------------------------------------------------------------------
# TARGETING / AURAS / DEATH
# -----------------------------------------------------------------------------

func _acquire_target(t: Dictionary) -> int:
	var best := -1
	var best_d := tower_range(t)
	var tpos: Vector3 = t["pos"]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var d := tpos.distance_to(_lane_point(int(e["lane"]), float(e["t"])))
		if d <= best_d:
			best_d = d
			best = i
	return best


func _enemy_slow_factor(e: Dictionary) -> float:
	var factor := 1.0
	var epos := _lane_point(int(e["lane"]), float(e["t"]))
	for b in barracks:
		if int(b["kind"]) != BarracksKind.DEBUFF:
			continue
		if epos.distance_to(b["pos"]) <= TOWER_AURA_RADIUS:
			factor = 0.6
	return factor


func _blocker_in_front(e: Dictionary) -> int:
	var epos := _lane_point(int(e["lane"]), float(e["t"]))
	for b in barracks:
		for u in b["units"]:
			var upos := _lane_point(int(u["lane"]), float(u["t"]))
			if epos.distance_to(upos) <= 2.0:
				var idx := 0
				for x in b["units"]:
					if x == u:
						return idx
					idx += 1
	return -1


func _damage_friendly(unit_index: int, amount: float) -> void:
	# Map a global blocker index back to its barracks/unit (units are per-barracks).
	var seen := 0
	for b in barracks:
		for u in b["units"]:
			if seen == unit_index:
				u["hp"] -= amount
				if u["hp"] <= 0.0:
					b["units"].erase(u)
				return
			seen += 1


func _attack_from_blocker(u: Dictionary) -> void:
	if float(u["atk_cd"]) > 0.0:
		return
	# Find the nearest enemy on the same lane within melee range and hit it.
	var upos := _lane_point(int(u["lane"]), float(u["t"]))
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		if int(e["lane"]) != int(u["lane"]):
			continue
		if upos.distance_to(_lane_point(int(e["lane"]), float(e["t"]))) <= 2.0:
			e["hp"] -= FRIENDLY_DPS
			u["atk_cd"] = ENEMY_ATK_INTERVAL
			if float(e["hp"]) <= 0.0:
				_kill_enemy(i)
			return


func _kill_enemy(index: int) -> void:
	if index < 0 or index >= enemies.size():
		return
	var e: Dictionary = enemies[index]
	var pos := _lane_point(int(e["lane"]), float(e["t"]))
	var elem: int = int(e["element"])
	enemies.remove_at(index)
	_total_killed += 1
	enemy_killed.emit(e["id"], elem, pos)
	# §15.7 — drop an Elemental Orb at the death site.
	var orb := _new_orb(elem, pos)
	orbs.append(orb)
	orb_dropped.emit(orb["id"], elem, pos)


func _leak(e: Dictionary) -> void:
	_leaked += 1
	var dmg := ENEMY_DAMAGE * (1.0 + 0.08 * (float(e["level"]) - 1.0))
	structure_hp = maxf(0.0, structure_hp - dmg)
	structure_hit.emit(dmg, structure_hp)


func _find_orb(orb_id: int) -> int:
	for i in orbs.size():
		if int(orbs[i]["id"]) == int(orb_id):
			return i
	return -1


# -----------------------------------------------------------------------------
# QUERIES (for the scene to render / for tests)
# -----------------------------------------------------------------------------

func enemy_world_pos(e: Dictionary) -> Vector3:
	return _lane_point(int(e["lane"]), float(e["t"]))


func orb_count() -> int:
	return orbs.size()


func enemy_count() -> int:
	return enemies.size()


func spawned_count() -> int:
	return _total_spawned


func killed_count() -> int:
	return _total_killed


func alive_towers() -> Array:
	return towers.duplicate()


func alive_enemies() -> Array:
	return enemies.duplicate()


func alive_orbs() -> Array:
	return orbs.duplicate()
