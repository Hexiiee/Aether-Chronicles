extends SceneTree

# SECTION 27.9 — GUILD BATTLE / "Enclave War" (live integration test).
# Mirrors the other _live_count_runner suites: static run_all_tests() + assert
# helpers, driven by the scene harness. Reuses the §27.8 PvpArena engine. No
# real network needed — two locally-constructed guild rosters.

const GuildBattle = preload("res://scripts/systems/guild_battle.gd")
const PvpArena = preload("res://scripts/systems/pvp_arena.gd")
const PlayerWallet = preload("res://scripts/systems/player_wallet.gd")
const ElementData = preload("res://scripts/systems/element_data.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT 27.9: GUILD BATTLE ===")
	print()
	_test_odd_participants_bye_rounds()
	_test_zero_opted_in_members_graceful()
	_test_scoring_participation_adjusted()
	_test_reward_feeds_pooled_currency()

# --- 1. Odd participant count -> bye rounds, no crash ----------------------
static func _test_odd_participants_bye_rounds() -> void:
	print("T1 odd participant count produces bye rounds")
	# Guild A has 3 members, Guild B has 2 -> one bye round.
	var a := _roster({"m1": 50, "m2": 50, "m3": 50})
	var b := _roster({"n1": 50, "n2": 50})
	var res := GuildBattle.new().resolve(a, b, 7)
	_assert(res["resolved"], "resolved with odd counts")
	# Total pairs = max(3,2) = 3; at least one bye present.
	var byes := 0
	for p in res["pairs"]:
		if p["a"] == GuildBattle.BYE or p["b"] == GuildBattle.BYE:
			byes += 1
	_assert(byes >= 1, "at least one bye round for odd counts (got %d)" % byes)
	_assert(res["pairs"].size() == 3, "3 pairings for 3v2 (got %d)" % res["pairs"].size())

# --- 2. Guild with 0 opted-in members handled gracefully --------------------
static func _test_zero_opted_in_members_graceful() -> void:
	print("T2 guild with 0 opted-in members is graceful (no crash)")
	var a := _roster({"m1": 50})
	var empty := {}
	var res := GuildBattle.new().resolve(a, empty, 3)
	_assert(not res["resolved"], "unresolved when a guild has 0 members")
	_assert(res["reason"] == "no_opted_in_members", "reason reports no opted-in members")
	# Reverse direction also graceful.
	var res2 := GuildBattle.new().resolve(empty, a, 3)
	_assert(not res2["resolved"], "reverse direction also graceful")

# --- 3. Scoring uses participation-adjusted % not raw win count -----------
static func _test_scoring_participation_adjusted() -> void:
	print("T3 scoring uses participation-adjusted percentage")
	# Guild A: 2 members. Guild B: 5 members but only 2 are paired (rest bye).
	# BattleSimulator uses a single shared level, so level alone doesn't decide
	# a pair; instead we assert the SCORING MECHANICS: B's 3 extra members are
	# byes (not participating) and must NOT count as losses against B's score,
	# and each guild's score equals its participating-win % (not raw headcount).
	var a := _roster({"a1": 50, "a2": 50})
	var b := _roster({"b1": 1, "b2": 1, "b3": 1, "b4": 1, "b5": 1})
	var res := GuildBattle.new().resolve(a, b, 11)
	_assert(res["guild_a_participating"] == 2, "A participating = 2")
	# B's 3 extra members are byes (not participating) and must NOT count as
	# losses against B's score (sitters don't tank the guild).
	_assert(res["guild_b_participating"] == 2, "B participating = 2 (byes excluded)")
	# Scores equal participating-win percentages (computed independently).
	var exp_a: float = float(res["guild_a_wins"]) / float(max(1, res["guild_a_participating"]))
	var exp_b: float = float(res["guild_b_wins"]) / float(max(1, res["guild_b_participating"]))
	_assert(abs(res["guild_a_score"] - exp_a) < 0.001, "A score = participating-win %% (got %f, want %f)" % [res["guild_a_score"], exp_a])
	_assert(abs(res["guild_b_score"] - exp_b) < 0.001, "B score = participating-win %% (got %f, want %f)" % [res["guild_b_score"], exp_b])
	# A 2v2 with 3 byes means 2 real pairs + 3 byes = 5 total pairings.
	_assert(res["pairs"].size() == 5, "5 pairings for 2v5 (got %d)" % res["pairs"].size())

# --- 4. Reward feeds the EXISTING pooled guild currency ---------------------
static func _test_reward_feeds_pooled_currency() -> void:
	print("T4 reward feeds existing pooled guild currency (no new currency)")
	var a := _roster({"a1": 50, "a2": 50})
	var b := _roster({"b1": 1, "b2": 1})
	var res := GuildBattle.new().resolve(a, b, 5)
	var w := PlayerWallet.new()
	var before := w.guild_treasury
	var deposited := GuildBattle.new().award_guild_reward(w, res)
	_assert(deposited > 0, "a reward was deposited (%d)" % deposited)
	_assert(w.guild_treasury == before + deposited, "deposited into EXISTING guild_treasury pool")
	# Reward scales with participating wins (no new currency created).
	_assert(not res.has("new_currency"), "no new currency introduced")
	# Draw path still deposits a (smaller) stipend.
	var draw_res := {"resolved": true, "winning_guild": "draw", "guild_a_wins": 1, "guild_b_wins": 1}
	var w2 := PlayerWallet.new()
	var dep2 := GuildBattle.new().award_guild_reward(w2, draw_res)
	_assert(dep2 > 0, "draw still awards a stipend (%d)" % dep2)

# --- helpers ---------------------------------------------------------------
static func _roster(spec: Dictionary) -> Dictionary:
	# spec: member_id -> level. Elements are a fixed strong trio (protagonist).
	var out: Dictionary = {}
	for mid in spec.keys():
		out[mid] = {
			"level": int(spec[mid]),
			"elements": [ElementData.Element.PYRE, ElementData.Element.AQUA, ElementData.Element.TERRA]
		}
	return out
