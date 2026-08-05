extends RefCounted
class_name BondData

# =============================================================================
# SECTION 21.4 — PARTY AFFINITY ("BONDS") — pure data model (mirrors GuildData).
#
# A bond is identified by a DETERMINISTIC id (BondManager.make_bond_id over the
# sorted member ids + type) so all parties converge and merge_from() can reject
# mismatches. Bonds are SHARED state: every member stores the same BondData and
# merge takes the MAX level / union of members / latest activity (idempotent, so
# repeated syncs never double-count — same discipline as GuildData).
#
# This module is pure data: no networking, no autoload, no combat application.
# BondManager owns persistence + the NetworkManager glue + the bounded combat
# resolver.
# =============================================================================

enum Type {
	COUPLE,
	BEST_FRIEND,
	BROS,
	FAMILY,
	MENTOR_DISCIPLE,
	RIVAL,
	COMRADE,
	SOULBOUND,
}

const TYPE_NAMES := {
	Type.COUPLE: "Couple",
	Type.BEST_FRIEND: "Best Friend",
	Type.BROS: "Bros",
	Type.FAMILY: "Family",
	Type.MENTOR_DISCIPLE: "Mentor/Disciple",
	Type.RIVAL: "Rival",
	Type.COMRADE: "Comrade-in-Arms",
	Type.SOULBOUND: "Soulbound",
}

const MAX_LEVEL := 5

# Per-member record is implicit: the bond stores the member id list and shared
# progress. Members are kept sorted so the deterministic id is stable.
var type: int = Type.COUPLE
var members: Array = []            # profile ids (sorted)
var level: int = 1
var xp: int = 0
var initiated_at: int = 0
var last_activity: int = 0
var broken_until: int = 0          # epoch ms; > now means temporarily un-bondable

const _EMPTY := {
	"type": Type.COUPLE, "members": [], "level": 1, "xp": 0,
	"initiated_at": 0, "last_activity": 0, "broken_until": 0,
}


static func create_new(bond_type: int, member_ids: Array, initiated_at_ms: int = 0) -> BondData:
	var b = preload("res://scripts/systems/bond_data.gd").new()
	b.type = bond_type
	b.members = member_ids.duplicate()
	b.members.sort()
	b.initiated_at = initiated_at_ms
	b.last_activity = initiated_at_ms
	b.level = 1
	b.xp = 0
	return b


func is_broken(now_ms: int = 0) -> bool:
	return broken_until > now_ms


func to_dict() -> Dictionary:
	return {
		"type": type,
		"members": members.duplicate(),
		"level": level,
		"xp": xp,
		"initiated_at": initiated_at,
		"last_activity": last_activity,
		"broken_until": broken_until,
	}


func from_dict(d: Dictionary) -> void:
	type = int(d.get("type", Type.COUPLE))
	members = d.get("members", []).duplicate()
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	initiated_at = int(d.get("initiated_at", 0))
	last_activity = int(d.get("last_activity", 0))
	broken_until = int(d.get("broken_until", 0))


# Merge `other` (same id) into this bond. Idempotent: MAX level/xp/activity,
# union of members, earliest initiation kept (both sides created it together),
# latest break timestamp kept. Returns true if anything changed.
func merge_from(other: BondData) -> bool:
	if other == null or other.type != type:
		return false
	var changed := false
	if other.level > level:
		level = other.level
		changed = true
	if other.xp > xp:
		xp = other.xp
		changed = true
	if other.last_activity > last_activity:
		last_activity = other.last_activity
		changed = true
	if other.broken_until > broken_until:
		broken_until = other.broken_until
		changed = true
	if other.initiated_at > 0 and (initiated_at == 0 or other.initiated_at < initiated_at):
		initiated_at = other.initiated_at
		changed = true
	for m in other.members:
		if not members.has(m):
			members.append(m)
			changed = true
	members.sort()
	return changed


func get_level() -> int:
	return clampi(level, 1, MAX_LEVEL)


func digest() -> String:
	return "%s[%s] lvl=%d xp=%d members=%d" % [
		TYPE_NAMES.get(type, "?"), str(members), level, xp, members.size()]
