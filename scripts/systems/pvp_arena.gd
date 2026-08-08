extends RefCounted
class_name PvpArena

# =============================================================================
# SECTION 27.8 — PvP ARENA (asynchronous "ghost battle" arena)
#
# Reuses the already-validated single-player combat math via BattleSimulator
# (headless, deterministic) — ZERO new netcode. You fight a SAVED SNAPSHOT of
# an opponent's defense team; the defender can be offline. Matchmaking is
# SAME-LEVEL-ONLY (exact Aetherling level, per the strict spec), with the
# spec's recommended widen-to-a-bracket fallback left as an OPT-IN flag for
# launch-time empty-queue risk (off by default so behaviour matches spec).
#
# Responsibilities of THIS module (logic only — UI/network deferred):
#   - store/retrieve defense teams (a snapshot of a player's 3-hero team)
#   - matchmaking: exact-level, optional ±N bracket fallback
#   - battle resolution: attacker live team vs defender snapshot, via
#     BattleSimulator, deterministic given a seed
#   - rewards: coins + small Forge Dust, scaled by win/loss (no new currency,
#     no power-creep — same rule as raids/guilds)
#
# The set of OTHER players' defense teams comes from the host (which queries
# the §27.10 account backend). This module takes a plain Dictionary of
# {account_id: {level, elements:[...]}} so it is fully testable with mock data
# and never reaches across the network itself.
# =============================================================================

const WIN_COIN_REWARD := 300
const LOSS_COIN_REWARD := 80
const WIN_DUST_REWARD := 60
const LOSS_DUST_REWARD := 15

# Matchmaking: exact level by default; widen only when enabled AND no exact
# match found after a (host-supplied) wait — the spec's launch-risk mitigation.
var bracket_fallback_enabled: bool = false
var bracket_half_width: int = 5


# Defense team snapshot shape: {"account_id", "level", "elements":[int,...]}
# Stored server-side in reality; here the host passes the pool to match().

## Pick an opponent for `self_level` from `pool` (Dict account_id -> snapshot).
## Returns the chosen account_id, or "" if none qualifies. Exact-level first;
## if bracket fallback is enabled and no exact match, widens to ±bracket.
func match(self_level: int, pool: Dictionary) -> String:
	var exact: Array[String] = []
	var bracketed: Array[String] = []
	for acc in pool.keys():
		var snap: Dictionary = pool[acc]
		var lvl: int = int(snap.get("level", 0))
		if lvl == self_level:
			exact.append(acc)
		elif bracket_fallback_enabled:
			if abs(lvl - self_level) <= bracket_half_width:
				bracketed.append(acc)
	if not exact.is_empty():
		return exact[0]
	if not bracketed.is_empty():
		return bracketed[0]
	return ""


## True if `opponent_level` is an allowed match for `self_level` under the
## current matchmaking rules (used by the test to assert rejection).
func is_valid_match(self_level: int, opponent_level: int) -> bool:
	if opponent_level == self_level:
		return true
	if bracket_fallback_enabled and abs(opponent_level - self_level) <= bracket_half_width:
		return true
	return false


## Resolve an async ghost battle: attacker elements (live team) vs defender
## snapshot elements, through BattleSimulator. `seed` makes the result
## deterministic. Returns the full result dict.
##
## `attacker_elements` / `defender_elements` are arrays of ElementData.Element.
## `attacker_level` / `defender_level` seed the simulator level (mirrors the
## same-level match, so both teams simulate at the matched level).
func resolve_battle(
	attacker_elements: Array,
	defender_elements: Array,
	seed: int,
	attacker_level: int = 1,
	defender_level: int = 1
) -> Dictionary:
	var sim := BattleSimulator.new()
	sim.level = max(1, int(attacker_level))
	sim.rng.seed = int(seed)
	# One decisive battle (deterministic given the seed; the arena is a single
	# ghost fight, not a series). We run a 1-battle series and read the winner.
	var agg := sim.run_series(attacker_elements, defender_elements, 1)
	var winner: int = -1   # -1 draw, 0 attacker wins, 1 defender wins
	if agg["a_wins"] > agg["b_wins"]:
		winner = 0
	elif agg["b_wins"] > agg["a_wins"]:
		winner = 1
	# attacker victory when winner == 0
	var attacker_won: bool = (winner == 0)
	var reward := _rewards(attacker_won)
	return {
		"attacker_won": attacker_won,
		"draw": winner == -1,
		"winner": winner,
		"coins": reward["coins"],
		"forge_dust": reward["forge_dust"],
		"combat_log": agg   # stored for both players to review per spec
	}


## Build the reward dict for a win/loss (no power-creep: coins + forge dust).
func _rewards(attacker_won: bool) -> Dictionary:
	if attacker_won:
		return {"coins": WIN_COIN_REWARD, "forge_dust": WIN_DUST_REWARD}
	return {"coins": LOSS_COIN_REWARD, "forge_dust": LOSS_DUST_REWARD}


## Apply rewards to the wallet via callbacks (single PlayerWallet pool).
func apply_rewards(wallet: RefCounted, result: Dictionary) -> Dictionary:
	var coins: int = int(result.get("coins", 0))
	var dust: int = int(result.get("forge_dust", 0))
	var spent_coins := 0
	var spent_dust := 0
	if wallet.has_method("add_coins"):
		wallet.add_coins(coins)
		spent_coins = coins
	if wallet.has_method("add_forge_dust"):
		wallet.add_forge_dust(dust)
		spent_dust = dust
	return {"coins": spent_coins, "forge_dust": spent_dust}
