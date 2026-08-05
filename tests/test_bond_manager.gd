extends SceneTree

# Single-process unit suite for BondManager (Section 21.4). Mirrors
# test_guild_manager.gd: extends SceneTree, counts pass/fail, exits non-zero on
# any failure. Runs headless:
#   godot --headless --path . --script res://tests/test_bond_manager.gd
#
# Uses STANDALONE BondManager instances (get_tree() == null) so no networking or
# autoload wiring interferes with the assertions.

const BondManagerScript := preload("res://scripts/systems/bond_manager.gd")
const BondData := preload("res://scripts/systems/bond_data.gd")
const PlayerWallet := preload("res://scripts/systems/player_wallet.gd")

static var _passed: int = 0
static var _failed: int = 0


func _init():
	run_all_tests()
	print()
	print("=== BOND MANAGER TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT 21.4: BOND MANAGER TESTS ===")
	print()
	test_deterministic_bond_id()
	print()
	test_persistence_roundtrip()
	print()
	test_leveling_and_merge()
	print()
	test_gift_daily_cap()
	print()
	test_break_and_cooldown()
	print()
	test_stacking_caps()
	print()
	test_resolver_bounded_coop_only()
	print()
	test_reconcile_no_loop()


static func _new_bm(persist := false) -> Node:
	var bm = BondManagerScript.new()
	bm.persist_enabled = persist
	bm.set_local_profile_id("pid_alice")
	return bm


# ---------------------------------------------------------------------------
static func test_deterministic_bond_id() -> void:
	print("--- Test 1: Deterministic Bond-ID ---")
	var a = BondManagerScript.make_bond_id(["alice", "bob"], BondData.Type.COUPLE)
	var b = BondManagerScript.make_bond_id(["bob", "alice"], BondData.Type.COUPLE)  # order-independent
	var c = BondManagerScript.make_bond_id(["alice", "bob"], BondData.Type.BEST_FRIEND)
	assert_true(a.begins_with("bnd_"), "id prefixed bnd_")
	assert_equals(a, b, "member order does not change id (deterministic)")
	assert_false(a == c, "different type -> different id")
	print("✓ Bond IDs deterministic and member-order-independent")


static func test_persistence_roundtrip() -> void:
	print("--- Test 2: Persistence Roundtrip ---")
	var id = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var bm = _new_bm(true)
	bm.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1000)
	bm.record_coop_clear(id, "pid_alice")
	bm.record_coop_clear(id, "pid_alice")
	assert_true(FileAccess.file_exists("user://bonds.save"), "save file written")
	var before_level = bm.get_bond_level(id)
	var before_xp = bm.bonds[id].xp

	var bm2 = _new_bm(true)
	assert_true(bm2.load_active(), "load_active restores bonds")
	assert_equals(bm2.get_bond_level(id), before_level, "level restored")
	assert_equals(bm2.bonds[id].xp, before_xp, "xp restored")
	assert_equals(bm2.bond_count(), 1, "bond count restored")

	DirAccess.remove_absolute("user://bonds.save")
	print("✓ Bond persists to disk and reloads identically")


static func test_leveling_and_merge() -> void:
	print("--- Test 3: Leveling + Idempotent Host Merge ---")
	var id = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var host = _new_bm()
	host.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	for i in 4:
		host.record_coop_clear(id, "pid_alice")   # 100 xp -> level 2
	assert_equals(host.get_bond_level(id), 2, "4 co-op clears (100xp) -> level 2")

	var client = _new_bm()
	client.create_bond(BondData.Type.COUPLE, "pid_bob", ["pid_alice"], 1)
	for i in 8:
		client.record_coop_clear(id, "pid_bob")   # 200 xp -> level 3 on client

	# Client (higher) merges into host -> change, host adopts MAX.
	var changed = host.on_peer_bond_received(client.get_current_bond_dict())
	assert_true(changed, "merge reports change when incoming is higher")
	assert_equals(host.get_bond_level(id), 3, "host adopts MAX level after merge (no double-count)")
	assert_equals(host.bonds[id].xp, 200, "host adopts MAX xp after merge")

	var changed2 = host.on_peer_bond_received(client.get_current_bond_dict())
	assert_false(changed2, "re-submitting same state is idempotent (no loop)")
	assert_equals(host.merge_count, 2, "exactly two merges (bounded)")
	print("✓ Leveling works; host merge is MAX-based and idempotent (no double count)")


static func test_gift_daily_cap() -> void:
	print("--- Test 4: Gifting — Daily Cap + Diminishing Returns ---")
	var id = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var bm = _new_bm()
	bm.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	var wallet = PlayerWallet.new()
	wallet.hero_shards[3] = 100   # 100 shards available to gift

	# Day 1, gift 10 shards (raw 50xp), full multiplier (first gift) -> 50
	var r1 = bm.gift(id, "pid_alice", 3, 10, wallet, 1000)
	assert_true(r1.get("ok", false), "first gift ok")
	assert_equals(r1.get("xp"), 50, "first gift = 50xp (no diminishing yet)")
	# Second gift same day, 10 shards, multiplier 0.5 -> 25xp
	var r2 = bm.gift(id, "pid_alice", 3, 10, wallet, 1000)
	assert_equals(r2.get("xp"), 25, "second same-day gift = 25xp (diminishing 0.5x)")
	# Third gift same day, multiplier 0.25 -> 12xp (floored)
	var r3 = bm.gift(id, "pid_alice", 3, 10, wallet, 1000)
	assert_equals(r3.get("xp"), 12, "third same-day gift = 12xp (diminishing 0.25x)")

	# New day resets the multiplier; full 50xp again
	var r4 = bm.gift(id, "pid_alice", 3, 10, wallet, 1001)
	assert_equals(r4.get("xp"), 50, "new day resets diminishing returns")

	# Daily hard cap: exhaust remaining budget -> further gifts capped
	# (DAILY_GIFT_CAP_XP = 120). Force many gifts on a fresh day to hit the cap.
	var bm2 = _new_bm(); bm2.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	var w2 = PlayerWallet.new(); w2.hero_shards[3] = 1000
	var day := 2000
	var cumulative := 0
	for k in 20:
		var r = bm2.gift(id, "pid_alice", 3, 50, w2, day)
		if r.get("ok", false):
			cumulative += r.get("xp")
	assert_true(cumulative <= 120, "accepted gift xp never exceeds daily cap (got %d)" % cumulative)
	print("✓ Gifting respects daily cap and diminishes per-gift within a day")


static func test_break_and_cooldown() -> void:
	print("--- Test 5: Break + Re-bond Cooldown ---")
	var id = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var bm = _new_bm()
	bm.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	assert_true(bm.is_breakable_now(id, 10), "bond breakable initially")
	bm.break_bond(id, 10)
	assert_false(bm.is_breakable_now(id, 10), "broken now -> not breakable")
	assert_true(bm.is_breakable_now(id, 10 + bm.BREAK_COOLDOWN_MS + 1), "breakable after cooldown elapses")
	# Cannot re-create a Couple while the old one is within cooldown (max 1 Couple)
	assert_false(bm.can_create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"]), "re-bond blocked during cooldown")
	print("✓ Bonds break with a re-bond cooldown; no penalty, but capped per slot")


static func test_stacking_caps() -> void:
	print("--- Test 6: Stacking Caps (1 Couple / 1 Family) ---")
	var bm = _new_bm()
	bm.set_local_profile_id("pid_alice")
	assert_true(bm.can_create_bond(BondData.Type.COUPLE, "pid_alice", ["x1"]), "first Couple allowed")
	bm.create_bond(BondData.Type.COUPLE, "pid_alice", ["x1"], 1)
	assert_false(bm.can_create_bond(BondData.Type.COUPLE, "pid_alice", ["x2"]), "second Couple blocked (max 1)")
	# Best Friends are unlimited
	assert_true(bm.can_create_bond(BondData.Type.BEST_FRIEND, "pid_alice", ["y1"]), "first Best Friend allowed")
	bm.create_bond(BondData.Type.BEST_FRIEND, "pid_alice", ["y1"], 1)
	assert_true(bm.can_create_bond(BondData.Type.BEST_FRIEND, "pid_alice", ["y2"]), "second Best Friend allowed (unlimited)")
	print("✓ Stacking caps enforced: max 1 Couple, unlimited Best Friend")


static func test_resolver_bounded_coop_only() -> void:
	print("--- Test 7: Bounded Co-op-Only Combat Resolver ---")
	var bid = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var fid = BondManagerScript.make_bond_id(["pid_alice", "pid_carol"], BondData.Type.BEST_FRIEND)
	var bm = _new_bm()
	bm.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	bm.create_bond(BondData.Type.BEST_FRIEND, "pid_alice", ["pid_carol"], 1)
	for i in 20:
		bm.record_coop_clear(bid, "pid_alice")   # max both bonds to L5
	for i in 20:
		bm.record_coop_clear(fid, "pid_alice")

	# Both partners present -> bonuses apply, clamped to per-axis cap.
	var full = bm.compute_party_bonus(["pid_alice", "pid_bob", "pid_carol"])
	assert_true(full["damage_pct"] <= BondManagerScript.MAX_BOND_BONUS_PER_AXIS + 0.0001, "damage clamped to cap")
	assert_true(full["cooldown_pct"] <= BondManagerScript.MAX_BOND_BONUS_PER_AXIS + 0.0001, "cooldown clamped to cap")
	assert_true(full["damage_pct"] > 0.0, "Couple damage bonus present when partner in party")
	assert_true(full["cooldown_pct"] > 0.0, "Best Friend cooldown bonus present when partner in party")

	# Partner NOT in party -> bond inactive, no bonus (co-op-only envelope).
	var solo = bm.compute_party_bonus(["pid_alice"])
	assert_equals(solo["damage_pct"], 0.0, "no bonus when bonded partner absent (co-op-only)")
	assert_equals(solo["cooldown_pct"], 0.0, "no bonus when bonded partner absent (co-op-only)")

	# Inert types contribute nothing even if present (data-only this slice).
	var rid = BondManagerScript.make_bond_id(["pid_alice", "pid_dan"], BondData.Type.BROS)
	bm.create_bond(BondData.Type.BROS, "pid_alice", ["pid_dan"], 1)
	for i in 20:
		bm.record_coop_clear(rid, "pid_alice")
	var with_bros = bm.compute_party_bonus(["pid_alice", "pid_bob", "pid_carol", "pid_dan"])
	assert_equals(with_bros["offense_pct"], 0.0, "Bros bonus is 0 this slice (data-only)")
	print("✓ Resolver is co-op-only and per-axis bounded; unbuilt types inert")


static func test_reconcile_no_loop() -> void:
	print("--- Test 8: Client Reconcile (silent, no resubmit) ---")
	var id = BondManagerScript.make_bond_id(["pid_alice", "pid_bob"], BondData.Type.COUPLE)
	var host = _new_bm()
	host.create_bond(BondData.Type.COUPLE, "pid_alice", ["pid_bob"], 1)
	host.record_coop_clear(id, "pid_alice")
	host.record_coop_clear(id, "pid_alice")
	host.record_coop_clear(id, "pid_alice")
	host.record_coop_clear(id, "pid_alice")   # 100 xp -> level 2

	var client = _new_bm()
	client.create_bond(BondData.Type.COUPLE, "pid_bob", ["pid_alice"], 1)
	client.record_coop_clear(id, "pid_bob")
	client.record_coop_clear(id, "pid_bob")   # 50 xp -> level 1

	var merges_before = host.merge_count
	client.reconcile_from_sync(host.get_current_bond_dict())
	assert_equals(client.reconcile_count, 1, "reconcile happened once")
	assert_equals(client.get_bond_level(id), 2, "client adopted host's MAX level (L2)")
	# reconcile must NOT trigger a host merge (asymmetry = no RPC storm)
	assert_equals(host.merge_count, merges_before, "reconcile did NOT call on_peer_bond_received")
	print("✓ Client reconcile folds host view silently (no resubmit) -> loop avoided")


# --- assertion helpers ---------------------------------------------------------
static func assert_equals(actual, expected, message: String) -> void:
	if actual != expected:
		_failed += 1
		push_error("ASSERT FAILED: " + message + " (got " + str(actual) + ", expected " + str(expected) + ")")
	else:
		_passed += 1


static func assert_true(condition, message: String) -> void:
	if not condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1


static func assert_false(condition, message: String) -> void:
	if condition:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1
