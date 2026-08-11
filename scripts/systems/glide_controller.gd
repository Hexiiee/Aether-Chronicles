extends RefCounted
class_name GlideController

# Glide / hover (stamina-gated flight). This is the LOGIC module only: it models
# the stamina state machine and produces a fall-speed / horizontal-control
# multiplier. The actual "hold a button on a falling body" glue attaches in the
# §13/§14 protagonist (currently DESIGN ONLY — NOT SCHEDULED). The future player
# controller calls update() each physics frame and reads get_fall_speed_multiplier()
# to scale gravity; it sets `unlocked` from the `unlocked_glide` player flag.

enum State { GROUNDED, AIRBORNE, GLIDING }

const FALL_SPEED_MULTIPLIER := 0.35   # gliding = 65% fall-speed reduction
const HORIZONTAL_CONTROL := 0.5       # reduced steering authority while gliding
const DRAIN_PER_SEC := 18.0           # ~5.56s of glide from a full meter
const REGEN_PER_SEC := 25.0           # ~4s to refill when grounded

var unlocked: bool = false
var state: int = State.GROUNDED
var stamina := StaminaMeter.new()

# Phase 1 — Delve Vigor: when a shared VigorPool is attached (the protagonist's
# player pool), update() drains/regens the SHARED pool instead of the local
# meter, so glide, burrow-delve, wall-delve and sprint all draw from one bar.
# Standalone controllers (vigor == null) keep the original local-meter path.
var vigor: VigorPool = null

# delta: seconds. is_airborne / is_holding: physical button + off-ground state
# driven by the (future) player controller.
func update(delta: float, is_airborne: bool, is_holding: bool) -> void:
	if vigor != null:
		_update_shared(delta, is_airborne, is_holding)
		return
	if not is_airborne:
		state = State.GROUNDED
		stamina.regen(REGEN_PER_SEC * delta)
		return
	if unlocked and is_holding and not stamina.is_depleted():
		state = State.GLIDING
		stamina.drain(DRAIN_PER_SEC * delta)
		if stamina.is_depleted():
			state = State.AIRBORNE   # cutoff: ran out mid-glide
	else:
		state = State.AIRBORNE


## Shared Vigor pool path (Phase 1). Regen follows the pool's breath-reserve
## cap; mid-glide depletion cuts the glide off exactly like the local meter.
func _update_shared(delta: float, is_airborne: bool, is_holding: bool) -> void:
	if not is_airborne:
		state = State.GROUNDED
		vigor.tick(delta, [], true)
		return
	if unlocked and is_holding and vigor.can_glide():
		state = State.GLIDING
		vigor.tick(delta, ["glide"])
		if vigor.is_exhausted():
			state = State.AIRBORNE   # cutoff: ran out mid-glide
	else:
		state = State.AIRBORNE


func is_gliding() -> bool:
	return state == State.GLIDING

func get_fall_speed_multiplier() -> float:
	return FALL_SPEED_MULTIPLIER if state == State.GLIDING else 1.0

func get_horizontal_control() -> float:
	return HORIZONTAL_CONTROL if state == State.GLIDING else 1.0

func can_glide() -> bool:
	if vigor != null:
		return unlocked and vigor.can_glide()
	return unlocked and not stamina.is_depleted()
