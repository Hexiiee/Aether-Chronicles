extends Interactable
class_name AetherfallTreasure

## =============================================================================
## AETHERFALL — HIDDEN CAVE TREASURE
##
## The buried cache inside the hidden cave west of the Aetherfall. Interacting
## grants the guild a small hoard of build resources (stone + timber) ONCE —
## the grant rides the player-flag save envelope, so a reload can never re-open
## a spent cache. No new save logic: set_player_flag/get_player_flag are the
## existing unified envelope (same pattern as ShardBeacon offerings and the
## region-visit flags).
## =============================================================================

const FLAG := "aetherfall_cave_treasure"
const REWARD := {"stone": 2, "timber": 2}

func _ready() -> void:
	add_to_group("interactable")
	interact_radius = 2.6
	prompt_text = "[E] Search the buried cache"
	if _taken():
		enabled = false
		prompt_text = "An empty cache, picked clean."


func _taken() -> bool:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null or not gm.has_method("get_player_flag"):
		return false
	return bool(gm.get_player_flag(FLAG, false))


func try_interact() -> bool:
	if not super.try_interact():
		return false
	if _taken():
		return true
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return true
	if gm.has_method("set_player_flag"):
		gm.set_player_flag(FLAG, true)
	# Grant the hoard to the guild pool (existing resource economy — same keys
	# the GuildBuilder BUILD_PIECES spend).
	for rkey in REWARD:
		var guild := get_node_or_null("/root/GuildManager")
		if guild != null and guild.has_method("add_resource"):
			guild.add_resource(rkey, REWARD[rkey])
	enabled = false
	prompt_text = "A cache of stone and timber — claimed."
	return true
