extends RefCounted
class_name FreewingFlight

# §16.1 — Freewing Mantle flight (full flight, Level 100).
#
# The Freewing Mantle is the endgame traversal capstone: a mantle woven from
# ten shard-lights, one per element. It is granted at Aetherling Level 100 and
# is the *only* movement ability that is true, sustained, multi-directional
# FLIGHT — distinct from the GlideController hover (§14.9 / §22.1), which is a
# stamina-gated descending drift, not ascent.
#
# Design constraints (GAME_DESIGN_SUMMARY.md §16.1):
#   - Flight is an ENDGAME reward, not a mid-game convenience.
#   - Settlement ceilings are kept LOW so major town layouts are preserved.
#   - Siege zones are FLIGHT-RESTRICTED so the tower-defense mode stays grounded.
#
# This is the LOGIC module only: it models the player-flag gate, the flight
# state machine, the Vigor draw for sustained flight, and the region
# restriction rules. The actual body-glue (rising against gravity, steering,
# ceiling clamp) attaches in the §13/§14 protagonist controller, which calls
# update() each physics frame and reads the multipliers below. `unlocked` is
# set from the `unlocked_freewing` player flag (GameManager).

enum State { GROUNDED, AIRBORNE, GLIDING, FLYING }

# Flight draws Vigor slower than a glide descent because it is the reward for
# reaching Level 100 — it should feel generous but not infinite.
const VIGOR_DRAIN_PER_SEC := 10.0
# Horizontal steering authority while flying (full control — flight, not drift).
const HORIZONTAL_CONTROL := 1.0
# Upward velocity multiplier relative to the player's ground run speed. Flight
# is slower than a sprint on the flat but free in all directions.
const ASCEND_SPEED_MULTIPLIER := 0.6
# Maximum altitude above the takeoff point while flying (world units). Settled
# low so settlements cannot be over-flown — overridden by region rules below.
const DEFAULT_CEILING := 14.0
# Settlement safe-zones keep a deliberately LOW ceiling.
const SETTLEMENT_CEILING := 6.0
# Siege zones forbid flight entirely (tower-defense must stay grounded).

var unlocked: bool = false
var state: int = State.GROUNDED

# Phase 1 — Delve Vigor: flight always draws from the shared VigorPool (the
# protagonist's player pool). There is no standalone flight meter — flight
# requires the shared pool to exist.
var vigor: VigorPool = null

# Vertical offset of the body from its takeoff point, driven by the (future)
# player controller. The controller clamps it against the active ceiling and
# passes it back in via `altitude` so the controller can cut flight off when
# the ceiling is hit.
var altitude: float = 0.0


func update(delta: float, is_airborne: bool, is_holding: bool, region_id: String = "") -> void:
	if not unlocked or vigor == null:
		state = State.GROUNDED if not is_airborne else State.AIRBORNE
		return
	if not is_airborne:
		state = State.GROUNDED
		# Landed: natural Vigor regen (breath reserve) via the shared pool.
		vigor.tick(delta, [], true)
		return
	# Airborne. Flight is permitted only where the region allows it.
	if not can_fly_in_region(region_id):
		state = State.AIRBORNE
		return
	if is_holding and vigor.can_fly():
		state = State.FLYING
		vigor.tick(delta, ["flight"])
		if vigor.is_exhausted():
			state = State.AIRBORNE  # ran out of Vigor mid-flight
	else:
		state = State.AIRBORNE


## Whether flight is physically permitted in a region. Siege zones are fully
## restricted; safe-zone settlements allow only a low ceiling (checked by the
## controller via get_ceiling); everything else is open sky.
func can_fly_in_region(region_id: String) -> bool:
	if RegionData.get_flight_restricted(region_id):
		return false
	return true


## The maximum altitude above the takeoff point for the active region. Returns
## 0.0 where flight is forbidden (the controller should treat that as grounded).
func get_ceiling(region_id: String = "") -> float:
	if RegionData.get_flight_restricted(region_id):
		return 0.0
	if RegionData.is_safe_zone(region_id):
		return SETTLEMENT_CEILING
	return DEFAULT_CEILING


func is_flying() -> bool:
	return state == State.FLYING


func get_horizontal_control() -> float:
	return HORIZONTAL_CONTROL if state == State.FLYING else 1.0


func get_ascend_multiplier() -> float:
	return ASCEND_SPEED_MULTIPLIER if state == State.FLYING else 0.0


func can_fly() -> bool:
	if vigor != null:
		return unlocked and vigor.can_fly()
	return unlocked
