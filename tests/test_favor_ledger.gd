extends SceneTree

# SECTION 27.15 — STONEWARREN FAVOR LEDGER.
#
# THE CENTRAL ASSERTION OF THIS SUITE: the ledger NEVER gates, blocks, throttles
# or restricts ANY action, for EITHER party, at ANY favor balance. A player who
# has received many favors and reciprocated NONE must be in exactly the same
# mechanical state as a player who has never touched the system.
#
# This is a deliberate refusal of the forced-repayment "favor debt" pattern used
# by some shipped social games, which is manipulative design. The tests below
# assert the absence of gating both behaviourally (T3/T4) and STRUCTURALLY (T5 —
# the API surface exposes no balance-derived predicate a caller could gate on).

const FavorLedger = preload("res://scripts/systems/favor_ledger.gd")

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
	print("=== CHECKPOINT 27.15: STONEWARREN FAVOR LEDGER ===")
	print()
	_test_records_contributions()
	_test_courtesy_note_is_informational()
	_test_never_gates_with_zero_reciprocation()
	_test_never_gates_at_any_balance()
	_test_no_gating_api_exists()
	_test_reciprocation_is_voluntary_and_inert()
	_test_guild_build_tasks()

# --- 1. Basic recording -------------------------------------------------------
static func _test_records_contributions() -> void:
	print("T1 contributions to a build task are logged as favors")
	var l := FavorLedger.new()
	var e = l.record_favor("helper", "builder", FavorLedger.KIND_MATERIALS, 5, FavorLedger.TARGET_PLAYER, "task_1", 1000)
	_assert(e != null, "favor recorded")
	_assert(e["helper_id"] == "helper", "helper recorded")
	_assert(e["beneficiary_id"] == "builder", "beneficiary recorded")
	_assert(int(e["amount"]) == 5, "amount recorded")
	_assert(e["reciprocated"] == false, "new favor starts un-reciprocated")
	_assert(l.favors_received_from("builder", "helper") == 1, "count from helper is 1")
	_assert(l.favors_given_to("helper", "builder") == 1, "reverse view agrees")
	# Guard rails.
	_assert(l.record_favor("solo", "solo") == null, "helping your own build is not a favor")
	_assert(l.record_favor("", "builder") == null, "empty helper rejected")
	_assert(l.record_favor("helper", "") == null, "empty beneficiary rejected")

# --- 2. The visible information is a gentle statement, not a demand ----------
static func _test_courtesy_note_is_informational() -> void:
	print("T2 courtesy note is factual information, never a demand or countdown")
	var l := FavorLedger.new()
	_assert(l.courtesy_note("builder", "helper") == "", "no note at all when there is nothing to say")
	l.record_favor("helper", "builder")
	_assert(l.courtesy_note("builder", "helper", "Mossback") == "Mossback has helped you once.",
		"singular phrasing")
	l.record_favor("helper", "builder")
	_assert(l.courtesy_note("builder", "helper", "Mossback") == "Mossback has helped you twice.",
		"the brief's exact 'helped you twice' phrasing")
	l.record_favor("helper", "builder")
	_assert(l.courtesy_note("builder", "helper", "Mossback") == "Mossback has helped you 3 times.",
		"plural phrasing")
	# The note must never contain coercive language.
	var note := l.courtesy_note("builder", "helper", "Mossback")
	for bad in ["must", "required", "owe", "debt", "repay", "locked", "before you", "until"]:
		_assert(note.to_lower().find(bad) < 0, "courtesy note contains no coercive word '%s'" % bad)

# --- 3. *** THE MOST IMPORTANT TEST *** --------------------------------------
# A player with ZERO reciprocated favors suffers NO restriction whatsoever.
static func _test_never_gates_with_zero_reciprocation() -> void:
	print("T3 *** a player with ZERO reciprocated favors suffers NO restriction ***")
	var l := FavorLedger.new()
	# A deeply "indebted" freeloader: helped 25 times, has returned nothing.
	for i in range(25):
		l.record_favor("generous_neighbor", "freeloader", FavorLedger.KIND_MATERIALS, 99, FavorLedger.TARGET_PLAYER, "task_%d" % i, i)
	_assert(l.favors_received_from("freeloader", "generous_neighbor") == 25, "25 favors received")
	_assert(l.outstanding_from("freeloader", "generous_neighbor") == 25, "all 25 are outstanding")
	# Zero returned.
	var returned := 0
	for e in l.received_by("freeloader"):
		if e["reciprocated"]:
			returned += 1
	_assert(returned == 0, "the player has reciprocated exactly ZERO favors")

	# Now: every conceivable game action must still be permitted.
	var every_action := [
		"request_help", "post_build_task", "contribute_materials", "join_guild",
		"leave_guild", "enter_arena", "enter_guild_battle", "start_dare_duel",
		"deposit_courier_cache", "take_courier_cache", "begin_purification_rite",
		"fast_travel", "open_wardrobe", "buy_cosmetic", "claim_login_reward",
		"enter_dungeon", "summon_hero", "fuse_shards", "trade", "delve",
	]
	for action in every_action:
		_assert(l.permits_action("freeloader", action) == true,
			"freeloader may still '%s' despite 25 unreciprocated favors" % action)
	_assert(l.is_in_good_standing("freeloader") == true, "freeloader is in good standing")
	# The GENEROUS party is likewise unrestricted (no "you gave too much" throttle).
	for action in every_action:
		_assert(l.permits_action("generous_neighbor", action) == true,
			"the helper may still '%s' too" % action)
	# And a player entirely unknown to the ledger is equally unrestricted —
	# i.e. participating in the system can never make you WORSE off than
	# abstaining, which is the property forced-repayment systems violate.
	for action in every_action:
		_assert(l.permits_action("total_stranger", action) == true,
			"a player with no ledger history may '%s'" % action)

# --- 4. No balance, however lopsided, changes the answer ---------------------
static func _test_never_gates_at_any_balance() -> void:
	print("T4 no favor balance whatsoever produces a restriction")
	var l := FavorLedger.new()
	# Sweep a wide range of lopsided balances in both directions.
	for received in [0, 1, 2, 5, 50, 500]:
		for given in [0, 1, 2, 5, 50, 500]:
			var fresh := FavorLedger.new()
			for i in range(received):
				fresh.record_favor("other", "subject", FavorLedger.KIND_MATERIALS, 1, FavorLedger.TARGET_PLAYER, "r%d" % i, i)
			for i in range(given):
				fresh.record_favor("subject", "other", FavorLedger.KIND_MATERIALS, 1, FavorLedger.TARGET_PLAYER, "g%d" % i, i)
			_assert(fresh.permits_action("subject", "any_action") == true,
				"permitted at received=%d given=%d" % [received, given])
			_assert(fresh.is_in_good_standing("subject") == true,
				"good standing at received=%d given=%d" % [received, given])
	# permits_action ignores its arguments entirely — including nonsense input.
	_assert(l.permits_action("", "") == true, "permitted for empty ids")
	_assert(l.permits_action() == true, "permitted with no arguments at all")

# --- 5. STRUCTURAL: there is no gating predicate to misuse -------------------
static func _test_no_gating_api_exists() -> void:
	print("T5 the API exposes NO balance-derived predicate that could become a gate")
	var l := FavorLedger.new()
	# Names a forced-repayment implementation would need. None may exist.
	var forbidden := [
		"can_request_help", "can_receive_help", "is_blocked", "is_locked",
		"has_debt", "is_debtor", "check_debt", "enforce_repayment",
		"require_repayment", "is_restricted", "get_penalty", "apply_penalty",
		"is_delinquent", "gate", "is_gated", "deny", "debt_balance",
	]
	for name in forbidden:
		_assert(not l.has_method(name), "ledger has NO method named '%s'" % name)
	# The two boolean methods that DO exist are hard-coded true and do not read
	# the ledger: proven by them answering identically on an empty vs loaded book.
	var loaded := FavorLedger.new()
	for i in range(10):
		loaded.record_favor("h", "b", FavorLedger.KIND_MATERIALS, 1, FavorLedger.TARGET_PLAYER, "t%d" % i, i)
	_assert(l.permits_action("b", "x") == loaded.permits_action("b", "x"),
		"permits_action is identical on empty and loaded ledgers")
	_assert(l.is_in_good_standing("b") == loaded.is_in_good_standing("b"),
		"is_in_good_standing is identical on empty and loaded ledgers")
	# Read APIs return counts/text/arrays — information, never verdicts.
	_assert(typeof(loaded.favors_received_from("b", "h")) == TYPE_INT, "favors_received_from returns a count")
	_assert(typeof(loaded.outstanding_from("b", "h")) == TYPE_INT, "outstanding_from returns a count")
	_assert(typeof(loaded.courtesy_note("b", "h")) == TYPE_STRING, "courtesy_note returns display text")
	_assert(typeof(loaded.received_by("b")) == TYPE_ARRAY, "received_by returns a list")
	_assert(typeof(loaded.helpers_of("b")) == TYPE_ARRAY, "helpers_of returns a list")

# --- 6. Reciprocating is voluntary and mechanically inert --------------------
static func _test_reciprocation_is_voluntary_and_inert() -> void:
	print("T6 reciprocation is voluntary and changes nothing mechanically")
	var l := FavorLedger.new()
	var e = l.record_favor("helper", "builder", FavorLedger.KIND_LABOR, 1, FavorLedger.TARGET_PLAYER, "t", 0)
	_assert(l.outstanding_from("builder", "helper") == 1, "one outstanding before")
	var before := l.permits_action("builder", "request_help")
	_assert(l.mark_reciprocated(e["id"]) == true, "favor can be voluntarily marked returned")
	_assert(l.outstanding_from("builder", "helper") == 0, "outstanding count drops")
	_assert(l.favors_received_from("builder", "helper") == 1, "historical record is preserved")
	var after := l.permits_action("builder", "request_help")
	_assert(before == after, "reciprocating changed NOTHING about what is permitted")
	_assert(before == true and after == true, "both before and after are permitted")
	# reciprocate_oldest picks the oldest outstanding one, and is never automatic.
	l.record_favor("h2", "builder", FavorLedger.KIND_MATERIALS, 1, FavorLedger.TARGET_PLAYER, "a", 1)
	l.record_favor("h2", "builder", FavorLedger.KIND_MATERIALS, 1, FavorLedger.TARGET_PLAYER, "b", 2)
	var oldest = l.reciprocate_oldest("builder", "h2")
	_assert(oldest != null and oldest["task_id"] == "a", "oldest outstanding favor returned first")
	_assert(l.outstanding_from("builder", "h2") == 1, "one still outstanding, with no penalty")
	_assert(l.reciprocate_oldest("builder", "nobody") == null, "nothing to reciprocate is a no-op, not an error")
	_assert(l.mark_reciprocated("favor_does_not_exist") == false, "unknown id is a graceful false")

# --- 7. Guild build tasks work the same way ----------------------------------
static func _test_guild_build_tasks() -> void:
	print("T7 guild-scoped contributions log identically and still never gate")
	var l := FavorLedger.new()
	l.record_favor("mason", "warren_guild", FavorLedger.KIND_RESOURCES, 20, FavorLedger.TARGET_GUILD, "great_hall", 5)
	l.record_favor("mason", "warren_guild", FavorLedger.KIND_LABOR, 3, FavorLedger.TARGET_GUILD, "great_hall", 6)
	l.record_favor("digger", "warren_guild", FavorLedger.KIND_MATERIALS, 8, FavorLedger.TARGET_GUILD, "granary", 7)
	_assert(l.favors_received_from("warren_guild", "mason") == 2, "guild sees 2 favors from mason")
	var helpers := l.helpers_of("warren_guild")
	_assert(helpers.size() == 2, "guild has two distinct helpers")
	_assert(helpers[0]["helper_id"] == "mason", "most-helpful contributor sorts first")
	_assert(int(helpers[0]["count"]) == 2, "mason count is 2")
	_assert(int(helpers[0]["outstanding"]) == 2, "both still outstanding")
	# The guild is under no obligation either.
	_assert(l.permits_action("warren_guild", "start_build_task") == true, "guild may start another build task")
	_assert(l.permits_action("warren_guild", "request_contributions") == true, "guild may request more help")
	# Given-view for the contributor.
	_assert(l.given_by("mason").size() == 2, "mason's given list has 2 entries")
	_assert(l.given_by("digger").size() == 1, "digger's given list has 1 entry")
