extends Node
class_name Party

## The shared substrate Section 21 (parties / raids / guilds / bonds) builds on.
## Host-authoritative: the host owns the canonical state and replicates it to
## clients via NetworkManager RPCs. This node holds only data + sync helpers.
##
## SOCIAL CONSTRAINT (Phase 6 decision Q7 — firm, not a default):
## there is NO free-text method anywhere here. Players communicate ONLY through
## preset phrases and emotes. Party/guild UI in Section 21 must use send_preset_phrase()
## / send_emote() and never expose an open text box.
##
## SECTION 21.2 — RESONANCE SQUADS:
## - Up to 4 players, each bringing their OWN 3-hero active party (per-player,
##   not shared) from their unlocked collection.
## - Aggregation helpers feed the combined element list into the EXISTING
##   BattleCalculator resonance (no new math). Cross-player reactions need no
##   ReactionSystem change: once all members' heroes share one authoritative
##   combat target's status dict, the existing check_reaction fires.

const MAX_MEMBERS := 4

var members: Dictionary = {}        # peer_id: int -> PlayerProfile
var state_bag: Dictionary = {}       # generic host-authoritative shared state
                                     # (acceptance test uses "member_count";
                                     #  Section 21 adds raid/shared flags here)

## Preset phrases only (Q7). Index into this from send_preset_phrase().
const PRESET_PHRASES := [
	"Nice!", "Thanks!", "Follow me", "Help!",
	"Wait", "Good job", "Sorry", "Ready?",
]
## Emote ids only (Q7).
const EMOTES := ["wave", "cheer", "laugh", "sad", "surprised"]


func add_member(peer_id: int, profile: PlayerProfile) -> bool:
	if members.has(peer_id):
		return false
	if members.size() >= MAX_MEMBERS:
		return false
	members[peer_id] = profile
	state_bag["member_count"] = members.size()
	return true


func remove_member(peer_id: int) -> void:
	members.erase(peer_id)
	state_bag["member_count"] = members.size()


func set_ready(peer_id: int, is_ready: bool) -> void:
	if members.has(peer_id):
		members[peer_id].ready = is_ready


func add_preset_phrase(peer_id: int, phrase_id: int) -> void:
	if not members.has(peer_id):
		return
	if not state_bag.has("phrases"):
		state_bag["phrases"] = []
	(state_bag["phrases"] as Array).append({"peer": peer_id, "phrase": phrase_id})


func add_emote(peer_id: int, emote_id: int) -> void:
	if not members.has(peer_id):
		return
	if not state_bag.has("emotes"):
		state_bag["emotes"] = []
	(state_bag["emotes"] as Array).append({"peer": peer_id, "emote": emote_id})


# --- Section 21.2 aggregation helpers ---------------------------------------

## A single player's selected 3 heroes.
func get_member_active_party(peer_id: int) -> Array[HeroData]:
	if members.has(peer_id):
		return members[peer_id].active_party
	return []


## Every member's active-party heroes flattened (up to 12 across 4 players).
func get_all_active_heroes() -> Array[HeroData]:
	var all: Array[HeroData] = []
	for pid in members.keys():
		for h in members[pid].active_party:
			all.append(h)
	return all


## Primary elements of every active hero across all members. Feeds the existing
## BattleCalculator.get_team_resonance() so resonance counts across players.
func get_combined_elements() -> Array:
	var elems := []
	for pid in members.keys():
		for h in members[pid].active_party:
			elems.append(int(h.primary_element))
	return elems


## Ready-check gate (Section 21.2 requirement 4): all current members ready.
func is_all_ready() -> bool:
	if members.is_empty():
		return false
	for pid in members.keys():
		if not members[pid].ready:
			return false
	return true


func to_dict() -> Dictionary:
	var m := {}
	for pid in members.keys():
		m[pid] = (members[pid] as PlayerProfile).to_dict()
	return {"members": m, "state_bag": state_bag}


func from_dict(d: Dictionary) -> void:
	members.clear()
	var md: Dictionary = d.get("members", {})
	for pid_str in md.keys():
		var pid := int(pid_str)
		members[pid] = PlayerProfile.from_dict(md[pid_str])
	state_bag = d.get("state_bag", {})
