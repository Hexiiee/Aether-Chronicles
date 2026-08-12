extends RefCounted
class_name GuildData

# =============================================================================
# SECTION 21.3 — GUILD SYSTEM ("Aether Enclaves") — LOCAL + MERGE MODEL
#
# ARCHITECTURAL CONSTRAINT (read this first): Phase 6 is a listen-server / P2P
# model with NO always-on server and NO accounts. A guild therefore CANNOT be
# "always-on" with a single canonical truth — there is no node guaranteed to
# exist when the Leader is offline or when no two members are connected. So this
# module implements Option A: each member keeps their OWN persisted copy under
# user://, and when members happen to connect they exchange deltas and MERGE
# (sum activity counters, union membership, last-write-wins metadata). The guild
# is always meaningful to each member offline; cross-member truth only converges
# while >= 2 members are connected. This is EVENTUAL CONSISTENCY, not a canonical
# server. Option B (a real backend) would be required for always-on guilds and
# is explicitly out of scope for the current P2P foundation.
#
# What this module deliberately reuses (no new economy, no new math):
#   - Activity sources: dungeon clears (GameManager._on_dungeon_cleared) and raid
#     participation (NetworkManager.finish_raid) — the SAME tracking 21.1/21.2
#     already produce. No new activity logging invented.
#   - Guild shop: reuses RaidRewards + PlayerWallet (see GuildManager). No parallel
#     economy. The pooled guild currency lives in PlayerWallet.guild_treasury.
#   - Tech-tree bonuses are CONVENIENCE/ECONOMY ONLY (resource gain %, stamina regen).
#     Stamina does not yet exist in the game, so the stamina node is stored as data
#     and is applied when a stamina system lands — it is NOT faked as a combat stat.
#     Asserted never to touch ATK/DEF/SPD/etc. (competitive-integrity rule).
#
# This is a PURE data model: no networking, no autoload. GuildManager owns
# persistence + the NetworkManager glue.
# =============================================================================

# 3-tier hierarchy (design doc 21.3).
enum Role { LEADER, OFFICER, MEMBER }

const ROLE_NAMES := {Role.LEADER: "Leader", Role.OFFICER: "Officer", Role.MEMBER: "Member"}
# Higher number wins a last-write-wins role conflict on merge.
const ROLE_PRIORITY := {Role.LEADER: 2, Role.OFFICER: 1, Role.MEMBER: 0}

# Tech tree (account-wide, convenience/economy only). Indexed by guild level.
# Each node is a passive bonus. NO combat-power keys are ever present.
const TECH_TREE: Dictionary = {
	1: {"resource_gain_pct": 0.0,  "stamina_regen_stub": 0.0},
	2: {"resource_gain_pct": 0.05, "stamina_regen_stub": 0.0},
	3: {"resource_gain_pct": 0.10, "stamina_regen_stub": 0.5},
	4: {"resource_gain_pct": 0.15, "stamina_regen_stub": 1.0},
	5: {"resource_gain_pct": 0.20, "stamina_regen_stub": 1.5},
}
const MAX_LEVEL := 5

# XP awarded per activity type (aggregate member activity drives leveling).
const XP_PER_DUNGEON_CLEAR := 10
const XP_PER_RAID_PARTICIPATION := 25

# Per-member record.
#   role: int (Role)        | contributions: int (sum of this member's activity XP)
#   dungeons: int           | raids: int      | display_name: String | last_seen: int
const _EMPTY_MEMBER: Dictionary = {
	"role": Role.MEMBER, "contributions": 0, "dungeons": 0, "raids": 0,
	"display_name": "", "last_seen": 0, "defense_vote": "",
}

var guild_id: String = ""
var name: String = ""
var founder_id: String = ""
var created_at: int = 0
var members: Dictionary = {}            # profile_id(String) -> member Dictionary
var guild_xp: int = 0
var treasury: int = 0                   # pooled guild currency (PlayerWallet.guild_treasury mirror)
# Resource stockpile (Phase 2 — Guild Resource Zone). Shared guild pool, keyed
# by resource name ("stone", "timber", "ore", ...): gathered by members in the
# Resource Zone / Guild House and spent by the free-form builder's BUILD_PIECES
# costs. Deliberately NOT the personal wallet — building a guild is a guild
# activity, so the pool lives on GuildData and merges across the P2P mesh like
# treasury (higher wins on merge — each peer holds a full balance copy).
var resources: Dictionary = {}
## Commission completion ledger: resource_key -> unix timestamp of the FIRST
## mesh-wide completion. Rides the P2P merge envelope (max per key, like
## treasury) so two members completing the same commission cannot both collect
## the reward — the second sees the ledger entry and skips payment.
var commission_log: Dictionary = {}


# -----------------------------------------------------------------------------
# CONSTRUCTION / SERIALIZATION
# -----------------------------------------------------------------------------

static func create_new(guild_id: String, guild_name: String, founder_id: String, founder_display: String, now_ms: int = 0) -> GuildData:
	var g := GuildData.new()
	g.guild_id = guild_id
	g.name = guild_name
	g.founder_id = founder_id
	g.created_at = now_ms
	g.members[founder_id] = _make_member(founder_id, Role.LEADER, founder_display, now_ms)
	g.recompute_xp()
	return g


static func _make_member(pid: String, role: int, display: String, now_ms: int) -> Dictionary:
	var m := _EMPTY_MEMBER.duplicate()
	m["role"] = role
	m["display_name"] = display
	m["last_seen"] = now_ms
	return m


func to_dict() -> Dictionary:
	var m := {}
	for pid in members.keys():
		m[pid] = members[pid].duplicate()
	return {
		"guild_id": guild_id,
		"name": name,
		"founder_id": founder_id,
		"created_at": created_at,
		"guild_xp": guild_xp,
		"treasury": treasury,
		"resources": resources.duplicate(),
		"commission_log": commission_log.duplicate(),
		"members": m,
	}


func from_dict(d: Dictionary) -> void:
	guild_id = d.get("guild_id", "")
	name = d.get("name", "")
	founder_id = d.get("founder_id", "")
	created_at = int(d.get("created_at", 0))
	guild_xp = int(d.get("guild_xp", 0))
	treasury = int(d.get("treasury", 0))
	resources = {}
	for rkey in d.get("resources", {}).keys():
		resources[rkey] = int(d["resources"][rkey])
	commission_log = {}
	for ckey in d.get("commission_log", {}).keys():
		commission_log[ckey] = float(d["commission_log"][ckey])
	members = {}
	for pid in d.get("members", {}).keys():
		var src: Dictionary = d["members"][pid]
		var m := _EMPTY_MEMBER.duplicate()
		for k in src.keys():
			m[k] = src[k]
		members[pid] = m


# -----------------------------------------------------------------------------
# MEMBERS / TIERS
# -----------------------------------------------------------------------------

func add_member(pid: String, role: int, display: String, now_ms: int = 0) -> bool:
	if members.has(pid):
		return false
	members[pid] = _make_member(pid, role, display, now_ms)
	return true


func set_role(pid: String, role: int) -> void:
	if members.has(pid):
		members[pid]["role"] = role


func get_role(pid: String) -> int:
	if members.has(pid):
		return int(members[pid].get("role", Role.MEMBER))
	return Role.MEMBER


## Permission check (officer+ can invite/promote/spend treasury). Leader implied.
func can_manage(pid: String) -> bool:
	return get_role(pid) <= Role.OFFICER


func is_leader(pid: String) -> bool:
	return get_role(pid) == Role.LEADER


func member_count() -> int:
	return members.size()


# -----------------------------------------------------------------------------
# ACTIVITY -> LEVELING (reuses existing dungeon/raid tracking, no new logging)
# -----------------------------------------------------------------------------

## Record one member's activity. `kind` is "dungeon" or "raid". Returns the XP
## actually added (also folded into the member's contribution total).
func apply_activity(pid: String, kind: String, amount: int = 1, now_ms: int = 0) -> int:
	if not members.has(pid):
		return 0
	var xp := 0
	if kind == "dungeon":
		xp = XP_PER_DUNGEON_CLEAR * amount
		members[pid]["dungeons"] = int(members[pid].get("dungeons", 0)) + amount
	elif kind == "raid":
		xp = XP_PER_RAID_PARTICIPATION * amount
		members[pid]["raids"] = int(members[pid].get("raids", 0)) + amount
	else:
		return 0
	if now_ms > 0:
		members[pid]["last_seen"] = now_ms
	members[pid]["contributions"] = int(members[pid].get("contributions", 0)) + xp
	guild_xp += xp
	return xp


## Recompute guild_xp from member contributions (used after from_dict / merge).
func recompute_xp() -> void:
	var total := 0
	for pid in members.keys():
		total += int(members[pid].get("contributions", 0))
	guild_xp = total


func get_level() -> int:
	# Simple monotone curve: level = clamp(floor(guild_xp / 100) + 1, 1, MAX_LEVEL).
	var lvl := int(floor(float(guild_xp) / 100.0)) + 1
	return clampi(lvl, 1, MAX_LEVEL)


# -----------------------------------------------------------------------------
# TECH TREE (convenience/economy ONLY — never combat stats)
# -----------------------------------------------------------------------------

# --- GUILD RESOURCE STOCKPILE (Phase 2 — Resource Zone) ----------------------
# Shared guild pool keyed by resource name. Mirrors treasury's merge semantics
# (higher wins on merge) so member gathers never double-count across the mesh.

## Current stockpile of a resource (0 if never gathered).
func get_resource(key: String) -> int:
	return int(resources.get(key, 0))


## Add gathered resources to the shared stockpile. Returns the amount actually
## added (0 for <= 0 or an empty key).
func add_resource(key: String, amount: int) -> int:
	var n := int(amount)
	if key == "" or n <= 0:
		return 0
	resources[key] = get_resource(key) + n
	return n


## Spend `amount` of a resource from the shared stockpile. Returns false (and
## spends nothing) if underfunded.
func spend_resource(key: String, amount: int) -> bool:
	if key == "" or amount < 0 or get_resource(key) < amount:
		return false
	resources[key] = get_resource(key) - amount
	return true


func get_tech_bonus() -> Dictionary:
	var lvl := get_level()
	return TECH_TREE.get(lvl, TECH_TREE[1]).duplicate()


## Resource-gain multiplier from the tech tree. Applied to economy gains only.
func get_resource_gain_multiplier() -> float:
	return 1.0 + get_tech_bonus().get("resource_gain_pct", 0.0)


## Stamina regen is stored as data; the stamina system does not exist yet, so this
## is a STUB (returned, never silently applied as a combat effect). Documented.
func get_stamina_regen_stub() -> float:
	return float(get_tech_bonus().get("stamina_regen_stub", 0.0))


# -----------------------------------------------------------------------------
# MERGE (eventual consistency across the P2P mesh)
# -----------------------------------------------------------------------------

## Merge `other`'s state INTO this guild. Used when two members happen to connect.
## Rules:
##   - guild_id / founder_id / created_at MUST match, else the merge is rejected
##     (different guilds must never fuse). Returns true if anything changed.
##   - metadata (name, treasury, created_at): last-write-wins by created_at tiebreak
##     is unsafe across clocks, so we take the HIGHER treasury and the non-empty
##     name; this is a deliberate, simple rule, not a general CRDT.
##   - members: union by profile id; per member we SUM dungeons/raids/contributions
##     (each peer's local activity is real and additive) and take the MAX last_seen;
##     role resolves last-write-wins by ROLE_PRIORITY.
func merge_from(other: GuildData) -> bool:
	if other == null or other.guild_id != guild_id or other.founder_id != founder_id:
		return false
	var changed := false

	if other.treasury > treasury:
		treasury = other.treasury
		changed = true
	# Resources: higher wins per key (full-balance semantics, same as treasury).
	for rkey in other.resources.keys():
		var oc: int = int(other.resources[rkey])
		if oc > get_resource(rkey):
			resources[rkey] = oc
			changed = true
	# Commission ledger: first-completion wins — keep the EARLIEST timestamp per
	# key so a later peer's duplicate completion cannot overwrite the claim.
	for ckey in other.commission_log.keys():
		var ot: float = float(other.commission_log[ckey])
		if not commission_log.has(ckey) or ot < float(commission_log[ckey]):
			commission_log[ckey] = ot
			changed = true
	if name.is_empty() and not other.name.is_empty():
		name = other.name
		changed = true

	for pid in other.members.keys():
		if not members.has(pid):
			members[pid] = other.members[pid].duplicate()
			changed = true
			continue
		var a: Dictionary = members[pid]
		var b: Dictionary = other.members[pid]
		var sum_d := int(a.get("dungeons", 0)) + int(b.get("dungeons", 0))
		var sum_r := int(a.get("raids", 0)) + int(b.get("raids", 0))
		var sum_c := int(a.get("contributions", 0)) + int(b.get("contributions", 0))
		if sum_d != int(a.get("dungeons", 0)) or sum_r != int(a.get("raids", 0)) or sum_c != int(a.get("contributions", 0)):
			changed = true
		a["dungeons"] = sum_d
		a["raids"] = sum_r
		a["contributions"] = sum_c
		a["last_seen"] = max(int(a.get("last_seen", 0)), int(b.get("last_seen", 0)))
		# Per-member defense vote: last-write-wins by non-empty incoming value.
		var av: String = a.get("defense_vote", "")
		var bv: String = b.get("defense_vote", "")
		if bv != "":
			a["defense_vote"] = bv
		elif av == "":
			a["defense_vote"] = ""
		var pa: int = ROLE_PRIORITY.get(int(a.get("role", Role.MEMBER)), 0)
		var pb: int = ROLE_PRIORITY.get(int(b.get("role", Role.MEMBER)), 0)
		if pb > pa:
			a["role"] = int(b.get("role", Role.MEMBER))
			changed = true

	recompute_xp()
	return changed



# --- GUILD DEFENSE WEEKEND SCHEDULING (v1: async vote, no live session) --------
# Each member records a preferred time slot for the weekend defense. The slot set
# is fixed ("sat_morning"/"sat_evening"/"sun_morning"/"sun_evening"). Votes are
# per-member data that merge independently across the P2P mesh (see merge_from),
# exactly like contributions/treasury � no real-time session required. The guild's
# final time is the PLURALITY slot across all members' votes.

const DEFENSE_SLOTS := ["sat_morning", "sat_evening", "sun_morning", "sun_evening"]

func cast_defense_vote(pid: String, slot: String) -> bool:
	if not members.has(pid):
		return false
	if slot != "" and not DEFENSE_SLOTS.has(slot):
		return false
	members[pid]["defense_vote"] = slot
	recompute_xp()
	return true

func tally_defense_time() -> String:
	var counts := {}
	for pid in members.keys():
		var v: String = members[pid].get("defense_vote", "")
		if v == "":
			continue
		counts[v] = int(counts.get(v, 0)) + 1
	var best := ""
	var best_n := 0
	for slot in DEFENSE_SLOTS:
		var n: int = int(counts.get(slot, 0))
		if n > best_n:
			best_n = n
			best = slot
	return best

func digest() -> String:
	return "id=%s name=%s lvl=%d xp=%d treasury=%d members=%d" % [
		guild_id, name, get_level(), guild_xp, treasury, member_count()]
