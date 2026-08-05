extends Resource
class_name PlayerProfile

## Local player identity for co-op. No accounts (Phase 6 decision Q1/Q2):
## the id is a locally generated UUID persisted in user://, never a login.
## Resources cannot cross the network wire, so sync goes through to_dict()/
## from_dict() which carry only primitive data.
##
## ACTIVE PARTY (Section 21.2): each player brings their OWN 3-hero active
## party from their unlocked collection. This is the co-op source of truth
## (GameManager.team stays single-player-only). `loadout` remains the full
## unlocked collection; `active_party` is the 3 selected for a run.

const MAX_PARTY_SIZE := 3

var id: String = ""
var display_name: String = ""
var ready: bool = false
## Full unlocked collection (synced for roster display).
var loadout: Array[HeroData] = []
## The 3 heroes this player brings to a co-op run. Reuses HeroData.
var active_party: Array[HeroData] = []


func to_dict() -> Dictionary:
	var hero_ids: PackedStringArray = []
	for h in loadout:
		hero_ids.append(h.id if h != null else "")
	var party_arr := []
	for h in active_party:
		party_arr.append({
			"id": h.id if h != null else "",
			"display_name": h.display_name if h != null else "",
			"primary_element": int(h.primary_element) if h != null else 0,
			"secondary_element": int(h.secondary_element) if h != null else -1,
		})
	return {
		"id": id,
		"display_name": display_name,
		"ready": ready,
		"hero_ids": hero_ids,
		"active_party": party_arr,
	}


static func from_dict(d: Dictionary) -> PlayerProfile:
	var p := PlayerProfile.new()
	p.id = d.get("id", "")
	p.display_name = d.get("display_name", "")
	p.ready = d.get("ready", false)
	var hero_ids: PackedStringArray = d.get("hero_ids", [])
	for hid in hero_ids:
		var h := HeroData.new()
		h.id = hid
		p.loadout.append(h)
	var party_arr: Array = d.get("active_party", [])
	for hd in party_arr:
		var h := HeroData.new()
		h.id = hd.get("id", "")
		h.display_name = hd.get("display_name", "")
		h.primary_element = hd.get("primary_element", 0)
		h.secondary_element = hd.get("secondary_element", -1)
		p.active_party.append(h)
	return p
