extends Node3D
class_name StonewarrenElder

## =============================================================================
## STONEWARREN ELDER / WARDEN — dialogue NPC (opening region flavour) +
## "First Roamer" quest-giver (2026-08-11, L2 quest slice).
##
## PHASE 3 RESTYLE (The Six Kin): the placeholder capsule-and-sphere body is
## replaced by a Npc25D sprite — Warden Cinder is a STONEWARREN KIN
## (root-caller, moss-touched, earthen sigil; lore in npc_lore_data.gd).
## Since the 2026-08 NPC-animation slice (task 3) Npc25D defaults to the true-3D
## Kin body (sw_kin_npc.glb); this wrapper forwards the animation verbs
## (speak/emote_happy/wave/face_direction) to the child so the interior scene
## talks to the Elder, not its internals. The species height contract (1.10 m)
## is enforced by Npc25D.
##
## The hub surfaces one greeting line when the player walks up and presses
## interact — and the greeting is STATE-AWARE: it hooks the player toward the
## Hollow Wilds and offers the "First Roamer" quest, tracks progress once
## accepted, and on report-back names the reward and foreshadows the
## Stonewarding questline (the design doc's planned §14.8 traversal gate).
##
## Quest state lives in GameManager.player_flags (three booleans, see consts
## below) so it rides the unified save envelope exactly like every other flag.
## The accept choice and the reward grant live in the hub (stonewarren_hub.gd);
## the victory listener lives in feral_roamer.gd. The Elder only owns its
## dialogue and the flag names — one source of truth.
##
## Reusable shape: the other five nations drop in their own Warden variant
## (same script, different `elder_name` + greeting) — or a generic NPC script.
## =============================================================================

@export var elder_name: String = "Warden Cinder"

## Npc25D is referenced by preload (not class_name) so the Elder compiles in
## headless --script runs even before the editor has rescanned the global class
## cache. The class_name stays for editor tooling; this is a cache-free path.
const Npc25D := preload("res://scripts/entities/npc_25d.gd")

## "First Roamer" quest state flags (persisted via GameManager.player_flags).
const QUEST_FLAG_ACCEPTED := "quest_first_roamer_accepted"
const QUEST_FLAG_DONE := "quest_first_roamer_done"
const QUEST_FLAG_REWARDED := "quest_first_roamer_rewarded"


func _ready() -> void:
	_build()


func _build() -> void:
	# Stonewarren Kin sprite body (Npc25D, Character25D-based 2.5D billboard).
	# nation_id = "stonewarren" -> Root-Caller palette + earthen sigil, with
	# the sigil colour routed through the AccessibilityManager palette.
	var npc := Npc25D.new()
	npc.name = "Npc25D"
	npc.nation_id = "stonewarren"
	npc.npc_name = elder_name
	add_child(npc)


## Greeting shown when the player interacts. State-aware "First Roamer" quest:
## pre-accept it hooks the player toward the Hollow Wilds; once accepted it
## tracks progress; once a wilds roamer has been bested it names the reward
## and foreshadows the Stonewarding questline (design doc §14.8).
func greeting() -> String:
	var gm := _get_gm()
	var accepted: bool = gm != null and gm.get_player_flag(QUEST_FLAG_ACCEPTED, false)
	if not accepted:
		return "%s: Welcome, little burrower. The Hollow Wilds stir past the north wall - the Gate's breath made them hungry. Best one of their feral roamers and the warren's hoard will remember you. Will you face them?" % elder_name
	var done: bool = gm != null and gm.get_player_flag(QUEST_FLAG_DONE, false)
	if not done:
		return "%s: The north gate stands open, little burrower. Find the feral prowling the wilds, best it, and bring the tale back to me." % elder_name
	return "%s: You bested one of the Gate's feral! The loam hums with your first hunt. Take the warren's hoard - and when you are ready, the Stonewarding way waits beyond the cliffs." % elder_name


func _get_gm() -> Node:
	return get_node_or_null("/root/GameManager")


## --- NPC animation verb forwarders (2026-08 slice: true-3D Kin body) ---

func _npc() -> Npc25D:
	var child := get_node_or_null(^"Npc25D") as Npc25D
	return child


## Start the talk clip while dialogue is open (see wardens_hold_interior.gd).
func speak() -> bool:
	var npc := _npc()
	return npc != null and npc.speak()


## Settle back to idle when the dialogue panel closes.
func stop_speaking() -> void:
	var npc := _npc()
	if npc != null:
		npc.stop_speaking()


## Quest accept/reward bounce (happy one-shot).
func emote_happy() -> bool:
	var npc := _npc()
	return npc != null and npc.emote_happy()


func wave() -> bool:
	var npc := _npc()
	return npc != null and npc.wave()


## Turn the Elder's model toward the player (rotation yaw, never negative scale).
func face_direction(dir_x: float) -> void:
	var npc := _npc()
	if npc != null:
		npc.face_direction(dir_x)
