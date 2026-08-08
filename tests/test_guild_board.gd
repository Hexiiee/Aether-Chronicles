extends SceneTree

# FEATURE 3 — GUILD MESSAGE BOARD: integration test.
# Verifies (a) board posts are scoped to guild members only (non-members see
# nothing), (b) member notes + automated system posts both work, (c) the
# GuildData-style MERGE union-correctly combines boards without cross-guild
# leakage.

const GuildBoardManager = preload("res://scripts/systems/guild_board_manager.gd")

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
	print("=== CHECKPOINT — GUILD MESSAGE BOARD ===")
	_test_member_scoping()
	_test_system_posts()
	_test_merge_no_cross_guild()

## Posts are visible ONLY to guild members; outsiders get an empty board.
static func _test_member_scoping() -> void:
	print("T1 board scoped to guild members only")
	var bm := GuildBoardManager.new()
	bm.add_member_post("guild_alpha", "member_1", "Raid at midnight!")
	bm.add_system_post("guild_alpha", "member_2 reached Aetherling Lv 200")
	# Member of guild_alpha sees both posts.
	var as_member = bm.get_posts("guild_alpha", true)
	_assert(as_member.size() == 2, "member sees 2 posts (got %d)" % as_member.size())
	# Non-member sees nothing.
	var as_outsider = bm.get_posts("guild_alpha", false)
	_assert(as_outsider.size() == 0, "non-member sees 0 posts (scoped)")
	# A different guild's member cannot read guild_alpha's board.
	var other_guild = bm.get_posts("guild_beta", true)
	_assert(other_guild.size() == 0, "other guild member sees nothing of guild_alpha")

## Both member notes and automated system posts are supported.
static func _test_system_posts() -> void:
	print("T2 member + system posts both stored with kind")
	var bm := GuildBoardManager.new()
	var m = bm.add_member_post("g", "a", "note")
	var s = bm.add_system_post("g", "X won a Guild Battle match")
	_assert(m["kind"] == "member", "member post kind tagged")
	_assert(s["kind"] == "system", "system post kind tagged")
	_assert(s["author_id"] == "system", "system post authored by system")
	_assert("X won a Guild Battle match" in s["text"], "system text preserved")

## Merge unions posts by id without cross-guild leakage (mirrors GuildData).
static func _test_merge_no_cross_guild() -> void:
	print("T3 async merge unions posts, no cross-guild leak")
	var bm_a := GuildBoardManager.new()
	bm_a.add_member_post("guild_alpha", "a1", "post from peer A")
	var bm_b := GuildBoardManager.new()
	bm_b.add_member_post("guild_alpha", "b1", "post from peer B")
	bm_b.add_member_post("guild_beta", "any", "secret of beta")
	# Peer A merges peer B's guild_alpha board in.
	var changed := bm_a.merge_board("guild_alpha", bm_b.board_to_dict("guild_alpha"))
	_assert(changed, "merge reported change")
	var merged = bm_a.get_posts("guild_alpha", true)
	_assert(merged.size() == 2, "both guild_alpha posts present after merge (got %d)" % merged.size())
	# guild_beta's post must NOT leak into guild_alpha.
	var has_beta := false
	for p in merged:
		if p["text"] == "secret of beta":
			has_beta = true
	_assert(not has_beta, "guild_beta post did not leak into guild_alpha")
	# Merging a mismatched guild_id is rejected.
	var leaked := bm_a.merge_board("guild_alpha", bm_b.board_to_dict("guild_beta"))
	_assert(not leaked, "merge of a different guild_id is rejected")
	_assert(bm_a.get_posts("guild_alpha", true).size() == 2, "no leakage after bad merge")
