extends Node3D
class_name Interactable

# =============================================================================
# REUSABLE INTERACTABLE (Section 21 — Guild slice, v1)
#
# A small, scene-agnostic trigger volume. Drop it under a World3DStage (or any
# Node3D that has a `global_position`) and a host world polls all nodes in the
# "interactable" group each frame, picks the nearest one within `interact_radius`
# of the player, shows its `prompt_text`, and emits `interacted` when the player
# presses the interact action. This replaces the previous hardcoded
# `_check_interactions()` elif-chain in stonewarren_hub.gd so every new object
# (Guild Portal, resource nodes, build pads) is just a placed Interactable
# rather than another branch in world code.
#
# Optional `condition` Callable lets an interactable gate itself (e.g. the
# Guild Portal only fires when the player is actually in a guild). When the
# condition returns false the prompt is suppressed and interaction is ignored.
# =============================================================================

signal interacted(interactable: Interactable)

@export var interact_radius: float = 3.2
@export var prompt_text: String = "[E] Interact"
## When set, polled but never shown/triggered unless this returns true.
## Signature: () -> bool. If null, always active.
@export var condition: Callable = Callable()
## When false the interactable is skipped entirely (e.g. a depleted node).
@export var enabled: bool = true

## Set by the host world each frame: is this the closest valid interactable?
var _is_active_prompt: bool = false

func is_active() -> bool:
	if not enabled:
		return false
	if condition != null and condition.is_valid():
		return bool(condition.call())
	return true

## Distance from this interactable to a world position (player). Returns INF if
## the node has no usable global transform.
func distance_to(pos: Vector3) -> float:
	return global_position.distance_to(pos)

## Host worlds call this when the player presses interact while this is the
## active prompt. Returns true if the interaction was accepted.
func try_interact() -> bool:
	if not is_active():
		return false
	interacted.emit(self)
	return true
