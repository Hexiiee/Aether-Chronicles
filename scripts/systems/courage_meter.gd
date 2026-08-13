extends RefCounted
class_name CourageMeter

## =============================================================================
## §14.2 — COURAGE METER: the Brave Walk resource
##
## The counterpart to Delve Vigor (§14.10). Where Vigor gates *movement* (delving,
## climbing, glide, sprint), Courage gates *bravery*: the player may force upright
## walking outside a safe zone (Brave Walk), but it burns Courage and multiplies
## the Encounter Meter fill rate (×2.2 via EncounterMeter.stance_is_brave_walk).
##
## Literal rules (from the §14.2 brief):
##   * Brave Walk drains Courage continuously while the stance is held.
##   * Courage empties -> the player is FORCED back into Delve Stance with a
##     fear-stagger animation (the pool emits `forced_delve`; the protagonist
##     honours it by standing the Aetherling down + playing "scared").
##   * When NOT brave-walking, Courage regenerates toward full so the next
##     Brave Walk is available again.
##   * Save: to_dict()/from_dict() ride the unified save envelope
##     (GameManager world snapshot) as "courage": { "current": float }.
## =============================================================================

signal changed(current: float, max_value: float)
signal depleted                          ## courage hit 0 while brave-walking
signal refilled                          ## regen returned it to full
signal forced_delve                      ## courage empty -> caller forces Delve Stance + fear-stagger

## Courage units drained per second while Brave Walking.
const BRAVE_DRAIN_PER_SEC := 14.0
## Courage units regenerated per second while NOT brave-walking.
const REGEN_PER_SEC := 10.0
## Base max Courage before any future growth hooks.
const BASE_MAX := 100.0

var base_max: float = BASE_MAX
var current: float = BASE_MAX
var is_brave_walk: bool = false
## §14.6 Hold Breath — a second Courage-draining stance (freeze to let a feral
## pass). Drains at the same rate as Brave Walk; emptying stands the Aetherling
## down via the same forced_delve reaction.
var is_hold_breath: bool = false


func _init() -> void:
	current = effective_max()


func effective_max() -> float:
	return base_max


func is_depleted() -> bool:
	return current <= 0.0


func is_full() -> bool:
	return current >= effective_max()


## Enter Brave Walk. Refused when empty (the caller should surface "no courage").
## Returns true if the stance engaged.
func enter_brave_walk() -> bool:
	if is_depleted():
		return false
	is_brave_walk = true
	changed.emit(current, effective_max())
	return true


## Leave Brave Walk (player toggle off, or forced by depletion). Begins regen.
func exit_brave_walk() -> void:
	if not is_brave_walk:
		return
	is_brave_walk = false
	changed.emit(current, effective_max())


## Central tick. Drains while brave-walking; regenerates (toward full) otherwise.
## On depletion it emits `depleted` + `forced_delve` and drops the stance so the
## caller's forced-delve reaction can stand the Aetherling down.
func tick(delta: float) -> void:
	if is_brave_walk or is_hold_breath:
		var before := current
		current = maxf(0.0, current - BRAVE_DRAIN_PER_SEC * delta)
		if current <= 0.0 and before > 0.0:
			depleted.emit()
			forced_delve.emit()
			is_brave_walk = false
			is_hold_breath = false
		changed.emit(current, effective_max())
		return

	if current >= effective_max():
		return
	var was_below := not is_full()
	current = minf(effective_max(), current + REGEN_PER_SEC * delta)
	if was_below and current >= effective_max():
		refilled.emit()
	changed.emit(current, effective_max())


func set_max(value: float) -> void:
	base_max = maxf(1.0, value)
	current = minf(current, effective_max())
	changed.emit(current, effective_max())


func to_dict() -> Dictionary:
	return {"current": current}


func from_dict(d: Dictionary) -> void:
	current = clampf(float(d.get("current", effective_max())), 0.0, effective_max())
	changed.emit(current, effective_max())
