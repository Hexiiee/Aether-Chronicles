extends RefCounted
class_name EncounterMeter

## =============================================================================
## ENCOUNTER METER — Aetherial Chronicles §14.7 (Delve traversal danger loop)
## =============================================================================
##
## Ferals hunt by vibration. Every meter delved fills a hidden Encounter Meter;
## when it fills, a monster erupts from the ground and combat begins.
##
##     fill_rate = distance_moved
##               × depth_modifier   (Skim 1.6 / Mid 1.0 / Deep 0.45)
##               × medium_modifier  (per §14.4 terrain table)
##               × stance_modifier  (Delve 1.0 / Brave Walk 2.2)
##               × zone_danger_tier (per region)
##               ÷ stealth_bonus    (items, heroes, nation Boons)
##
## On fill: an eruption encounter fires, then the meter resets with a short
## grace window so players are never chain-ambushed. Deep Delve must NEVER
## reach zero encounter rate — hiding always costs something.

signal meter_filled(fill_rate: float)        ## fired the instant the meter tops out
signal eruption(encounter_data: Dictionary)  ## the monster that erupts
signal meter_changed(ratio: float)           ## 0..1, for UI binding
signal grace_started(duration: float)        ## chain-ambush protection window open
signal grace_ended()                         ## window closed, normal fill resumes

enum Depth { SKIM, MID, DEEP }

const DEPTH_MODIFIER := {
	Depth.SKIM: 1.6,
	Depth.MID: 1.0,
	Depth.DEEP: 0.45,
}

## §14.4 terrain media speed modifiers double as the noise multiplier: faster
## media are louder (sand) and slower media are quieter (root-weave). Water is a
## distinct swim table but uses the same magnitude here.
const MEDIUM_MODIFIER := {
	"loam": 1.0,
	"sand": 1.15,
	"snow": 0.85,
	"ash": 0.85,
	"root_weave": 0.70,
	"stone": 0.45,
	"water": 0.95,
}

const STANCE_MODIFIER_DELVE := 1.0
const STANCE_MODIFIER_BRAVE_WALK := 2.2

const MAX_FILL := 100.0
const DEFAULT_GRACE := 2.5          ## seconds of chain-ambush protection
const MIN_FILL_PER_METER := 0.02   ## Deep Delve floor: hiding must cost something
const DEFAULT_MEDIUM := "loam"     ## baseline terrain medium when no region applies

var fill: float = 0.0
var depth: Depth = Depth.MID
var medium: String = "loam"
var stance_is_brave_walk: bool = false
var zone_danger_tier: float = 1.0
var stealth_bonus: float = 1.0
var grace_duration: float = DEFAULT_GRACE

## §14.6 Burrow Ambush — when set, the next eruption carries a first-strike
## advantage into combat (consumed on eruption). Set via queue_first_strike()
## before forcing the eruption with spike().
var queued_first_strike: bool = false

var _grace_remaining: float = 0.0


## §14.6 Burrow Ambush — arm the next eruption with a first-strike advantage.
## The flag is read by _trigger_eruption and cleared once it fires.
func queue_first_strike() -> void:
	queued_first_strike = true


## §14.6 Hold Breath — a hunting feral slipped by: clear the meter and open the
## chain-ambush grace window WITHOUT spawning combat. Models "freeze in place so
## the feral passes you" — standing still already stops the fill, this converts
## an *imminent* eruption into a clean pass.
func suppress_eruption(grace: float = DEFAULT_GRACE) -> void:
	fill = 0.0
	_grace_remaining = maxf(0.0, grace)
	grace_started.emit(_grace_remaining)
	meter_changed.emit(get_ratio())


func get_ratio() -> float:
	return clampf(fill / MAX_FILL, 0.0, 1.0)


func is_in_grace() -> bool:
	return _grace_remaining > 0.0


func reset() -> void:
	fill = 0.0
	_grace_remaining = 0.0
	meter_changed.emit(get_ratio())


## §14.7 — drive the meter's medium (§14.4 noise) and zone danger tier from the
## active world region. Empty/unknown region_id resets to the baseline defaults
## (DEFAULT_MEDIUM + tier 1) so the meter never keeps a stale region's values.
## This is the world->meter link so the fill-rate model reflects where the
## Aetherling is actually burrowing.
func apply_region_context(region_id: String) -> void:
	if region_id != "" and RegionData.has_region(region_id):
		medium = RegionData.get_medium(region_id)
		zone_danger_tier = float(RegionData.get_danger_tier(region_id))
	else:
		medium = DEFAULT_MEDIUM
		zone_danger_tier = 1.0


## Compute the per-meter fill contribution under the current state. Used both by
## add_distance() and exported for tests/telemetry. Enforces the §14.7 Deep
## Delve floor: even silent deep delving adds at least MIN_FILL_PER_METER per m.
func get_fill_per_meter() -> float:
	var rate := 1.0
	rate *= DEPTH_MODIFIER[depth]
	rate *= MEDIUM_MODIFIER.get(medium, 1.0)
	rate *= STANCE_MODIFIER_BRAVE_WALK if stance_is_brave_walk else STANCE_MODIFIER_DELVE
	rate *= zone_danger_tier
	rate /= maxf(0.01, stealth_bonus)
	return maxf(rate, MIN_FILL_PER_METER)


## Advance the meter by the distance the protagonist moved this frame. While the
## grace window is open, the meter does NOT fill (chain-ambush protection), but
## the grace timer still counts down. Returns true if this call triggered an
## eruption.
func add_distance(distance_moved: float, delta: float) -> bool:
	if _grace_remaining > 0.0:
		_grace_remaining = maxf(0.0, _grace_remaining - delta)
		if _grace_remaining == 0.0:
			grace_ended.emit()
		return false

	if distance_moved <= 0.0:
		return false

	var before := fill
	fill += distance_moved * get_fill_per_meter()
	meter_changed.emit(get_ratio())

	if fill >= MAX_FILL:
		fill = MAX_FILL
		meter_filled.emit(get_fill_per_meter())
		_trigger_eruption(before)
		return true
	return false


## Force the meter to the top and erupt immediately (used by Dive-Dash spikes).
func spike(amount: float) -> bool:
	if is_in_grace():
		return false
	fill = minf(MAX_FILL, fill + amount)
	meter_changed.emit(get_ratio())
	if fill >= MAX_FILL:
		fill = MAX_FILL
		meter_filled.emit(get_fill_per_meter())
		_trigger_eruption(0.0)
		return true
	return false


func _trigger_eruption(_fill_rate_before: float) -> void:
	var encounter := {
		"depth": depth,
		"medium": medium,
		"zone_danger_tier": zone_danger_tier,
		"brave_walk": stance_is_brave_walk,
		# §14.6 Burrow Ambush — consumed here so the hand-off into combat knows
		# the player erupted beneath a detected feral (opening turn + bonus).
		"first_strike": queued_first_strike,
	}
	eruption.emit(encounter)
	fill = 0.0
	queued_first_strike = false
	_grace_remaining = grace_duration
	grace_started.emit(grace_duration)
	meter_changed.emit(get_ratio())
