extends RefCounted
class_name VigorPool

## =============================================================================
## PHASE 1 — DELVE VIGOR: shared player stamina pool
##
## The StaminaMeter's successor for the PLAYER. Every stamina-drawing traversal
## — burrow-delve, wall-delve, glide, sprint — drains from this ONE pool, so
## there is exactly one "Vigor" bar on the player, not one meter per ability.
##
## Literal rules (from the Phase 1 brief):
##   * Drain rates: burrow-delve ~6/s, wall-delve ~12/s, glide 18/s (existing),
##     sprint 8/s (new).
##   * EXHAUSTION LOCK: the instant the pool empties mid-drain it LOCKS —
##     the Aetherling can no longer delve. Natural regen still exists but is
##     capped at a small "breath reserve" (25% of max), and it cannot clear the
##     lock. To delve again the player must step into an Ember Vent, whose fast
##     refill clears the lock and returns the pool to full.
##   * Hooks: max Vigor can grow (later via Shard Beacon offerings —
##     grant_max_bonus / GameManager.grant_vigor_max_bonus) and natural regen
##     can be boosted by the guild tech-tree's stamina_regen_stub
##     (set_regen_bonus / regen_bonus_provider), which makes the shipped data
##     stub LIVE instead of dead data.
##   * Save: to_dict()/from_dict() ride the unified save envelope
##     (GameManager world snapshot) as "vigor": {current, max_bonus}.
## =============================================================================

signal changed(current: float, max_value: float)
signal exhausted                              ## pool hit 0 mid-drain -> lock set
signal refilled                                ## vent refill brought it back to full
signal lock_cleared                            ## exhaustion lock released (vent only)

## Per-source drain rates (Vigor units per second).
const DRAIN_RATES := {
	"delve": 6.0,      ## burrow-delve (underground swimming, moving)
	"wall": 12.0,      ## wall-delve (actively climbing a face; grip pauses rest)
	"glide": 18.0,     ## glide (Section 22 — unchanged from GlideController)
	"sprint": 8.0,     ## surface sprint (char_sprint)
	"flight": 10.0,    ## §16.1 Freewing Mantle full flight (Level 100 reward)
}

## Natural regen while NOT draining (Vigor units per second). Capped at the
## breath reserve — it can never refill past 25% on its own.
const REGEN_PER_SEC := 5.0
## Natural regen never exceeds BREATH_RESERVE_FRACTION of max ("breath reserve").
const BREATH_RESERVE_FRACTION := 0.25
## Ember Vent fast-refill rate (Vigor units per second while standing in one).
const VENT_REFILL_PER_SEC := 50.0
## Base max Vigor before any Shard Beacon offering bonuses.
const BASE_MAX := 100.0

var base_max: float = BASE_MAX
var max_bonus: float = 0.0          ## grows via Shard Beacon offerings (Phase 1 hook)
var current: float = BASE_MAX
var exhausted_lock: bool = false    ## set at 0; cleared ONLY by vent refill
var regen_bonus_per_sec: float = 0.0
## Optional () -> float callable that overrides regen_bonus_per_sec at regen time
## (wired by GameManager to the guild tech-tree stamina_regen_stub).
var regen_bonus_provider: Callable = Callable()
var vent_refill_per_sec: float = VENT_REFILL_PER_SEC


func _init() -> void:
	current = effective_max()


func effective_max() -> float:
	return base_max + max_bonus


func breath_reserve() -> float:
	return effective_max() * BREATH_RESERVE_FRACTION


func is_depleted() -> bool:
	return current <= 0.0


func is_full() -> bool:
	return current >= effective_max()


## The exhaustion lock gates DELVING only (per the Phase 1 rule). Sprint and
## glide may still draw from whatever the breath reserve has recovered.
func is_exhausted() -> bool:
	return exhausted_lock


func can_delve() -> bool:
	return not exhausted_lock


func can_sprint() -> bool:
	return not is_depleted()


func can_glide() -> bool:
	return not is_depleted()


## §16.1 Freewing Mantle flight: sustained flight is permitted whenever the
## pool is not fully depleted (flight draws from the same shared Vigor as
## glide/sprint). Unlike delving, flight is NOT blocked by the exhaustion lock
## — an out-of-Vigor flyer simply descends, they are not grounded/locked.
func can_fly() -> bool:
	return not is_depleted()


## Central tick. active_sources are keys of DRAIN_RATES; when non-empty the
## pool drains (no regen), else `natural_regen` regenerates toward the breath
## reserve cap.
func tick(delta: float, active_sources: Array = [], natural_regen: bool = false) -> void:
	var drain_rate := 0.0
	for src in active_sources:
		drain_rate += DRAIN_RATES.get(src, 0.0)
	if drain_rate > 0.0:
		current = maxf(0.0, current - drain_rate * delta)
		if current <= 0.0 and not exhausted_lock:
			exhausted_lock = true
			exhausted.emit()
		changed.emit(current, effective_max())
		return
	if natural_regen:
		_apply_natural_regen(delta)


## Drain a single named source (convenience wrapper for one-shot callers).
func drain_source(source: String, delta: float) -> void:
	tick(delta, [source])


func _apply_natural_regen(delta: float) -> void:
	var cap := breath_reserve()
	if current >= cap:
		return
	var bonus := regen_bonus_per_sec
	if regen_bonus_provider.is_valid():
		bonus = maxf(0.0, float(regen_bonus_provider.call()))
	current = minf(cap, current + (REGEN_PER_SEC + bonus) * delta)
	changed.emit(current, effective_max())


## Standing inside an Ember Vent: fast refill. Clearing the exhaustion lock is
## vent-only (natural regen may never unlock delving).
func vent_refill(delta: float) -> void:
	var target := effective_max()
	if current >= target:
		return
	current = minf(target, current + vent_refill_per_sec * delta)
	var was_locked := exhausted_lock
	if current >= target:
		if was_locked:
			exhausted_lock = false
			lock_cleared.emit()
		refilled.emit()
	changed.emit(current, target)


## One-shot Vigor spend (e.g. a Dive-Dash burst). Emits changed; locks the pool
## at 0 the same way a mid-drain empty would, so delving stays gated until a vent.
func spend(amount: float) -> void:
	if amount <= 0.0:
		return
	current = maxf(0.0, current - amount)
	if current <= 0.0 and not exhausted_lock:
		exhausted_lock = true
		exhausted.emit()
	changed.emit(current, effective_max())


## Instant full refill (debug / test / future rest-objects).
func refill_full() -> void:
	var was_locked := exhausted_lock
	current = effective_max()
	if was_locked:
		exhausted_lock = false
		lock_cleared.emit()
	refilled.emit()
	changed.emit(current, effective_max())


func set_regen_bonus(value: float) -> void:
	regen_bonus_per_sec = maxf(0.0, value)


func set_max_bonus(value: float) -> void:
	max_bonus = maxf(0.0, value)
	current = minf(current, effective_max())
	changed.emit(current, effective_max())


## Phase 1 progression hook (canon): max Vigor grows via Shard Beacon offerings
## later. This is the live API the offering code will call.
func grant_max_bonus(amount: float) -> void:
	if amount <= 0.0:
		return
	set_max_bonus(max_bonus + amount)


func to_dict() -> Dictionary:
	return {"current": current, "max_bonus": max_bonus}


func from_dict(d: Dictionary) -> void:
	max_bonus = maxf(0.0, float(d.get("max_bonus", 0.0)))
	var m := effective_max()
	current = clampf(float(d.get("current", m)), 0.0, m)
	# A save written at 0 IS an exhausted character: restore the lock so the
	# rule "drop to 0 -> can't delve anymore" holds across sessions.
	exhausted_lock = current <= 0.0
	changed.emit(current, m)