extends Interactable
class_name AetherfallShrine

## =============================================================================
## AETHERFALL — AETHER SHRINE (observation ridge)
##
## The shrine on the ridge above the valley. Offering a moment's rest grows
## the shared Vigor pool's max by VIGOR_OFFERING — once per save, exactly like
## the ShardBeacon's vigor offering (same flag + grant_vigor_max_bonus path,
## so the bonus is as durable as the pool itself). The env places the rock +
## root visuals; this node is the meaningful interaction at the top of the
## climb (why the ridge exists).
## =============================================================================

const OFFERING := 25.0
const FLAG := "aetherfall_shrine_offering"

func _ready() -> void:
	add_to_group("interactable")
	interact_radius = 2.8
	prompt_text = "[E] Offer a moment's rest"
	if _offered():
		prompt_text = "The Aether's quiet lingers here."


func _offered() -> bool:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null or not gm.has_method("get_player_flag"):
		return false
	return bool(gm.get_player_flag(FLAG, false))


func try_interact() -> bool:
	if not super.try_interact():
		return false
	if _offered():
		return true
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return true
	if gm.has_method("set_player_flag"):
		gm.set_player_flag(FLAG, true)
	if gm.has_method("grant_vigor_max_bonus"):
		gm.grant_vigor_max_bonus(OFFERING)
	prompt_text = "The Aether accepts your offering."
	return true
