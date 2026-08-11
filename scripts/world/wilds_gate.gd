extends Interactable
class_name WildsGate

## =============================================================================
## WILDS GATE — Stonewarren ↔ Hollow Wilds region boundary (open-world exit)
##
## The natural edge of "safe" Stonewarren is the north root wall (RootWallN —
## already a climb boundary in the hub layout). This Interactable sits at that
## wall's base in the hub and swaps the player into the Hollow Wilds region
## (danger_tier 2, the first real walkable Hunting Ground) via the existing
## WorldManager.enter_region path — which updates region state AND loads the
## registered scene. The wilds side carries a matching gate back to Stonewarren.
##
## No new travel infrastructure: enter_region already handles scene swapping
## (guarded against test harnesses) and the world-map hunt POI is a second,
## independent entry point.
## =============================================================================

## Which region this gate opens into. "hollow_wilds" (hub side) or "stonewarren"
## (wilds side). Set in the .tscn.
@export var target_region: String = "hollow_wilds"
## Landing spot in the destination region. Handed to the destination scene via
## GameManager.world_spawn_override so each boundary has its own fringe entry /
## return point (e.g. exiting east lands in the wilds' east fringe). ZERO = the
## destination's default spawn.
@export var spawn_point: Vector3 = Vector3.ZERO


## Entry prompts per wilds region (the return gates — target "stonewarren" —
## always say "Return to Stonewarren"; a zone's own return gate says "Cross
## into the Hollow Wilds").
const ENTRY_PROMPTS: Dictionary = {
	"hollow_wilds": "[E] Cross into the Hollow Wilds",
	"ash_reaches": "[E] Step into the scar's eye — The Ash Reaches",
	"root_fen": "[E] Descend into the Root Fen",
}


func _ready() -> void:
	add_to_group("interactable")
	if target_region == "stonewarren":
		prompt_text = "[E] Return to Stonewarren"
	else:
		prompt_text = ENTRY_PROMPTS.get(target_region, "[E] Enter %s" % target_region)
	interacted.connect(_on_interacted)


func _on_interacted(_interactable: Interactable) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.world_manager == null:
		return
	# Persist game state before leaving the current scene (mirrors GuildPortal).
	if gm.wallet != null and gm.wallet.has_method("save_progress"):
		gm.wallet.save_progress()
	# Hand the landing position to the destination scene, then swap. If the swap
	# is refused (unknown/glide-gated region) the override must not linger.
	if spawn_point != Vector3.ZERO and gm.has_method("consume_world_spawn_override"):
		gm.world_spawn_override = spawn_point
	if not gm.world_manager.enter_region(target_region):
		gm.world_spawn_override = Vector3.ZERO
