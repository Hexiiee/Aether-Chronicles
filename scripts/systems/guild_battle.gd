extends RefCounted
class_name GuildBattle

const PvpArena := preload("res://scripts/systems/pvp_arena.gd")

# =============================================================================
# SECTION 27.9 — GUILD BATTLE ("Enclave War")
#
# Reuses the §27.8 Arena async battle engine (PvpArena.resolve_battle ->
# BattleSimulator) rather than inventing a second one — ZERO new netcode. Each
# guild member submits their existing §27.8 Defense Team as the guild's entry.
#
# Format (per spec): weekly event (mirrors the Weekend Feral Siege real-calendar
# gating from §26). Members of Guild A are paired against members of Guild B,
# matched by protagonist level where possible, and every pair resolves async
# through the same BattleSimulator path (defender can be offline).
#
# Scoring: aggregate WIN RATE across PARTICIPATING members (a percentage of
# participating members' wins, not a flat headcount) — an individual member
# sitting out does NOT tank the whole guild's result (§21.3 spirit). Odd
# participant counts produce bye rounds; a guild with 0 opted-in members is
# handled gracefully (auto-loss, no crashes).
#
# Rewards feed the existing Guild Tech Tree pooled currency (§21.3) via
# PlayerWallet.deposit_guild_treasury — convenience/economy bonuses only, same
# no-power-creep rule as the guild shop. No new currency is created.
#
# This module is logic-only (UI/network deferred, same as the other sections).
# The host supplies each guild's roster as a Dictionary of member entries.
# =============================================================================

const BYE := "__bye__"
const PARTICIPATION_REWARD_PER_WIN := 25   # guild treasury per participating win


# A guild roster entry shape: {member_id, level, elements:[int,...]}.
# Resolve a Guild A vs Guild B battle. `guild_a` / `guild_b` are
# Dict member_id -> roster entry. Returns a full result dict including the
# pairings, per-pair outcomes, and the participation-adjusted scores.
func resolve(guild_a: Dictionary, guild_b: Dictionary, seed: int) -> Dictionary:
	var a_members: Array = guild_a.keys()
	var b_members: Array = guild_b.keys()

	# Graceful handling: a guild with 0 opted-in members.
	if a_members.is_empty() or b_members.is_empty():
		return {
			"resolved": false,
			"reason": "no_opted_in_members",
			"guild_a_score": 0.0,
			"guild_b_score": 0.0,
			"pairs": [],
			"guild_a_wins": 0,
			"guild_b_wins": 0,
			"guild_a_participating": a_members.size(),
			"guild_b_participating": b_members.size()
		}

	var pairs := _pair_rosters(guild_a, guild_b, seed)
	var a_wins := 0
	var b_wins := 0
	var a_part := 0
	var b_part := 0
	var pair_results: Array = []

	for p in pairs:
		var a_id: String = p["a"]
		var b_id: String = p["b"]
		# Bye round: the paired member wins automatically (counts as a
		# participating win for the side that had a member; the bye side
		# simply doesn't participate this round).
		if a_id == BYE and b_id == BYE:
			continue
		if a_id == BYE:
			# B has a member with no A opponent: rested (bye). They neither
			# help nor hurt the guild score (a sitter must not tank/inflation).
			pair_results.append({"a": a_id, "b": b_id, "winner": "bye", "bye": true})
			continue
		if b_id == BYE:
			pair_results.append({"a": a_id, "b": b_id, "winner": "bye", "bye": true})
			continue

		a_part += 1
		b_part += 1
		var ea: Array = guild_a[a_id].get("elements", [])
		var eb: Array = guild_b[b_id].get("elements", [])
		var la: int = int(guild_a[a_id].get("level", 1))
		var lb: int = int(guild_b[b_id].get("level", 1))
		# Same seed component per pair, offset by index, so each pair is
		# deterministic but distinct.
		var pair_seed: int = (int(seed) * 2654435761 + a_id.hash() + b_id.hash()) & 0x7FFFFFFF
		var res = PvpArena.new().resolve_battle(ea, eb, pair_seed, la, lb)
		var a_won: bool = res["attacker_won"]
		if a_won:
			a_wins += 1
			pair_results.append({"a": a_id, "b": b_id, "winner": "a", "attacker_won": true})
		else:
			b_wins += 1
			pair_results.append({"a": a_id, "b": b_id, "winner": "b", "attacker_won": false})

	# Participation-adjusted scores (percentage of participating members' wins,
	# not flat headcount — a sitting-out member cannot tank the guild).
	var a_score: float = float(a_wins) / float(max(1, a_part))
	var b_score: float = float(b_wins) / float(max(1, b_part))
	var winning_guild: String = "draw"
	if a_score > b_score:
		winning_guild = "a"
	elif b_score > a_score:
		winning_guild = "b"

	return {
		"resolved": true,
		"guild_a_score": a_score,
		"guild_b_score": b_score,
		"guild_a_wins": a_wins,
		"guild_b_wins": b_wins,
		"guild_a_participating": a_part,
		"guild_b_participating": b_part,
		"winning_guild": winning_guild,
		"pairs": pair_results
	}


# Pair Guild A and Guild B members, matching by level where possible. Odd
# participant counts yield bye rounds (the unpaired member gets a bye).
func _pair_rosters(guild_a: Dictionary, guild_b: Dictionary, seed: int) -> Array:
	var a_sorted: Array = _sort_by_level(guild_a, seed)
	var b_sorted: Array = _sort_by_level(guild_b, seed)
	var pairs: Array = []
	var i := 0
	var j := 0
	# Greedy level-proximity pairing: walk both sorted lists, pairing the
	# closest unpaired levels first (standard tournament bracket approach).
	var a_used: Dictionary = {}
	var b_used: Dictionary = {}
	while i < a_sorted.size() or j < b_sorted.size():
		if i >= a_sorted.size():
			pairs.append({"a": BYE, "b": b_sorted[j].id})
			j += 1
		elif j >= b_sorted.size():
			pairs.append({"a": a_sorted[i].id, "b": BYE})
			i += 1
		else:
			pairs.append({"a": a_sorted[i].id, "b": b_sorted[j].id})
			i += 1
			j += 1
	return pairs


# Return [{id, level}] sorted by level then a stable seed-based tiebreak.
static func _sort_by_level(guild: Dictionary, seed: int) -> Array:
	var arr: Array = []
	for mid in guild.keys():
		arr.append({"id": mid, "level": int(guild[mid].get("level", 1))})
	arr.sort_custom(func(x, y):
		if x.level == y.level:
			return (x.id.hash() ^ int(seed)) > (y.id.hash() ^ int(seed))
		return x.level < y.level
	)
	return arr


## Award the guild pooled-currency reward to the winning guild's treasury.
## `wallet` is the host's PlayerWallet (single pooled-currency path, §21.3).
## Reward scales with the winning guild's participating-win count (no new
## currency, no power-creep). Returns the deposited amount.
func award_guild_reward(wallet: RefCounted, result: Dictionary) -> int:
	if not result.get("resolved", false):
		return 0
	var wins: int = 0
	if result.get("winning_guild", "") == "a":
		wins = int(result.get("guild_a_wins", 0))
	elif result.get("winning_guild", "") == "b":
		wins = int(result.get("guild_b_wins", 0))
	else:
		# Draw: both guilds get a small participation stipend (a flat one-win
		# worth, not a halved 0 from integer division).
		wins = 1
	var amount: int = wins * PARTICIPATION_REWARD_PER_WIN
	if amount > 0 and wallet.has_method("deposit_guild_treasury"):
		wallet.deposit_guild_treasury(amount)
	return amount
