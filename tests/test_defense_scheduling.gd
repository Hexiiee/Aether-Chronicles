extends Node

# SECTION 21.x — GUILD DEFENSE WEEKEND SCHEDULING
#
# Covers the Friday-noon in-fiction prompt + scheduling model (DefenseScheduleManager
# + GuildData async vote tally):
#   1. Friday noon (weekday==5, hour==12) triggers the prompt; other times don't.
#   2. Solo player preference is stored + retrievable (drives later reminders).
#   3. Guild vote tally: each member's vote is per-member data; plurality wins;
#      and votes MERGE across GuildData copies the same way contributions do
#      (no live session) — verified by merging two GuildData with different votes.
# Date is INJECTABLE via DefenseScheduleManager.override_weekday / override_hour.

const DefenseScheduleManager = preload("res://scripts/systems/defense_schedule_manager.gd")
const GuildData = preload("res://scripts/systems/guild_data.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT: GUILD DEFENSE SCHEDULING (Friday prompt + vote tally) ===")
	_test_friday_noon_trigger()
	_test_solo_preference()
	_test_guild_vote_tally()
	_test_guild_vote_merge()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


static func _test_friday_noon_trigger() -> void:
	print("T1 Friday noon triggers; other times do not")
	var mgr := DefenseScheduleManager.new()
	mgr.override_weekday = 3; mgr.override_hour = 12
	_assert(not mgr.is_friday_noon(), "Wed noon is not Friday noon")
	mgr.override_weekday = 5; mgr.override_hour = 9
	_assert(not mgr.is_friday_noon(), "Fri 9am is not Friday noon")
	mgr.override_weekday = 5; mgr.override_hour = 12
	_assert(mgr.is_friday_noon(), "Fri noon IS the trigger window")
	var first := mgr.maybe_trigger_friday_prompt()
	_assert(first.size() == 4, "first prompt offers 4 slots (got %d)" % first.size())
	var second := mgr.maybe_trigger_friday_prompt()
	_assert(second.is_empty(), "prompt fires only once per week")
	mgr.queue_free()


static func _test_solo_preference() -> void:
	print("T2 solo player preference stored + retrievable")
	var gm = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("/root/GuildManager")
	_assert(gm != null and gm.has_method("set_solo_defense_pref"), "GuildManager solo pref API present")
	gm.set_solo_defense_pref("sun_evening")
	var got: String = gm.get_solo_defense_pref()
	_assert(got == "sun_evening", "stored solo pref should be sun_evening (got %s)" % got)
	gm.set_solo_defense_pref("")


static func _test_guild_vote_tally() -> void:
	print("T3 guild vote plurality wins")
	var g := GuildData.create_new("g1", "T", "f", "F")
	g.add_member("a", GuildData.Role.MEMBER, "A", 0)
	g.add_member("b", GuildData.Role.MEMBER, "B", 0)
	g.add_member("c", GuildData.Role.MEMBER, "C", 0)
	g.cast_defense_vote("a", "sat_morning")
	g.cast_defense_vote("b", "sat_morning")
	g.cast_defense_vote("c", "sun_evening")
	_assert(g.tally_defense_time() == "sat_morning", "sat_morning has 2 votes vs 1 (got %s)" % g.tally_defense_time())
	# Tie -> earliest slot in DEFENSE_SLOTS order wins (sat_morning before sun_morning).
	var g2 := GuildData.create_new("g2", "T", "f", "F")
	g2.add_member("a", GuildData.Role.MEMBER, "A", 0)
	g2.add_member("b", GuildData.Role.MEMBER, "B", 0)
	g2.cast_defense_vote("a", "sun_morning")
	g2.cast_defense_vote("b", "sat_evening")
	_assert(g2.tally_defense_time() == "sat_evening", "tie (sun_morning vs sat_evening) resolves to sat_evening (earlier in DEFENSE_SLOTS) (got %s)" % g2.tally_defense_time())
	# Empty -> no decision yet.
	var g3 := GuildData.create_new("g3", "T", "f", "F")
	_assert(g3.tally_defense_time() == "", "no votes -> empty tally")


static func _test_guild_vote_merge() -> void:
	print("T4 votes survive GuildData async merge (no live session)")
	# Each peer holds its OWN members voted; members must exist before voting, then
	# one merges the other's view (same eventual-consistency path as contributions).
	var host := GuildData.create_new("g1", "T", "f", "F")
	host.add_member("host_member", GuildData.Role.MEMBER, "Host", 0)
	host.add_member("peer_member", GuildData.Role.MEMBER, "Peer", 0)
	host.cast_defense_vote("host_member", "sat_evening")
	var peer := GuildData.create_new("g1", "T", "f", "F")
	peer.add_member("host_member", GuildData.Role.MEMBER, "Host", 0)
	peer.add_member("peer_member", GuildData.Role.MEMBER, "Peer", 0)
	peer.cast_defense_vote("peer_member", "sun_morning")
	peer.merge_from(host)
	_assert(peer.members.has("host_member"), "merged member should appear")
	_assert(peer.members["host_member"].get("defense_vote", "") == "sat_evening", "host_member's vote preserved through merge")
	_assert(peer.members["peer_member"].get("defense_vote", "") == "sun_morning", "peer_member's own vote preserved")
	_assert(peer.tally_defense_time() == "sat_evening" or peer.tally_defense_time() == "sun_morning",
		"merged tally should reflect union of votes (got %s)" % peer.tally_defense_time())
