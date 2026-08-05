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

# delta: seconds. is_airborne / is_holding: physical button + off-ground state
# driven by the (future) player controller.
func update(delta: float, is_airborne: bool, is_holding: bool) -> void:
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

func is_gliding() -> bool:
	return state == State.GLIDING

func get_fall_speed_multiplier() -> float:
	return FALL_SPEED_MULTIPLIER if state == State.GLIDING else 1.0

func get_horizontal_control() -> float:
	return HORIZONTAL_CONTROL if state == State.GLIDING else 1.0

func can_glide() -> bool:
	return unlocked and not stamina.is_depleted()
