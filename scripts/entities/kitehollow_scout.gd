class_name KitehollowScout
extends "res://scripts/entities/npc_25d.gd"

## =============================================================================
## KITEHOLLOW SCOUT / WISP — the third kin in the Stonewarren hub (The Six
## Kin, Phase 3). Kitehollow Kin are plume-hoppers (light as down, wind-fast,
## kin of the updrafts); the Nation Registry (npc_lore_data.gd) carries the
## palette, plume sigil, kin title "Plume-Hopper" and role "Scout".
##
## Reuses the Npc25D sprite body: 1.10 m species height, procedural billboard,
## per-part lore colours, sigil colour routed through the AccessibilityManager
## palette. Wisp is stationed as the warren's lookout — a scout's greeting
## lands hooks about the Hollow Wilds and the north gate, tying into the
## "First Roamer" quest the Warden offers without owning any quest state.
##
## Hub wiring: stonewarren_hub.gd poll + dialogue; test_six_kin_npcs.gd.
## =============================================================================

func _ready() -> void:
	nation_id = "kitehollow"
	npc_name = "Wisp"
	super()


## Scout-flavoured greeting: the lore line, then news from the updrafts that
## hooks the Hollow Wilds (safe to say before and after the Warden's quest).
func greeting(index: int = 0) -> String:
	var line := NpcLoreData.get_greeting(nation_id, index)
	return "%s: %s And news rides the high air today - the north gate stirs, and the wilds beyond it have teeth. Best one roamer and the Warden pays." % [npc_name, line]