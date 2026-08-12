class_name MirrorfenTrader
extends "res://scripts/entities/npc_25d.gd"

## =============================================================================
## MIRRORFEN TRADER / RILL — the second kin in the Stonewarren hub (The Six
## Kin, Phase 3). Mirrorfen Kin are reed-breathers (gilled, green-tinged, kin
## of the still waters); the Nation Registry (npc_lore_data.gd) carries the
## palette, reed sigil, kin title "Reed-Breather" and role "Trader".
##
## Reuses the Npc25D sprite body: 1.10 m species height, procedural billboard,
## per-part lore colours, sigil colour routed through the AccessibilityManager
## palette (colourblind remaps flow in automatically). Rill is a trader in
## fiction only — the economy stays with the Hollow Peddler (hollow_peddler.gd),
## which arrives on the world map rather than standing in the hub; Rill just
## points at it with a trader's tongue.
##
## Hub wiring: stonewarren_hub.gd poll + dialogue; test_six_kin_npcs.gd.
## =============================================================================

func _ready() -> void:
	nation_id = "mirrorfen"
	npc_name = "Rill"
	super()


## Trader-flavoured greeting: the lore line, then a quip that hooks the
## travelling economy system without duplicating it.
func greeting(index: int = 0) -> String:
	var line := NpcLoreData.get_greeting(nation_id, index)
	return "%s: %s Between trades I mend reeds and watch the road - the Hollow Peddler's carts carry the heavier wares when he visits." % [npc_name, line]