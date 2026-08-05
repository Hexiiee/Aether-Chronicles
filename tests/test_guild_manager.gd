extends SceneTree

# Single-process unit suite for GuildManager (Section 21.3). Mirrors the
# test_discovery_progression.gd style: extends SceneTree, counts pass/fail,
# exits non-zero on any failure. Runs headless:
#   godot --headless --path . --script res://tests/test_guild_manager.gd
#
# Uses STANDALONE GuildManager instances (get_tree() == null) so no networking
# or autoload wiring interferes with the assertions.

const GuildManagerScript := preload("res://scripts/systems/guild_manager.gd")
const PlayerWallet := preload("res://scripts/systems/player_wallet.gd")

static var _passed: int = 0
static var _failed: int = 0


func _init():
	run_all_tests()
	print()
	print("=== GUILD MANAGER TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func run_all_tests() -> void:
	_passed = 0
	_failed = 0
	print("=== CHECKPOINT 21.3: GUILD MANAGER TESTS ===")
	print()
	test_deterministic_guild_id()
	print()
	test_persistence_roundtrip()
	print()
	test_contribution_tracking()
	print()
	test_host_merge_no_double_count()
	print()
	test_client_reconcile_no_loop()
	print()
	test_guild_data_merge_semantics()
	print()
	test_bounty_shop_integration()
	print()
	test_permission_gating()


# ---------------------------------------------------------------------------
# New isolated manager per test (no tree -> no network, no autoload side effects)
# ---------------------------------------------------------------------------
static func _new_gm(persist := false) -> Node:
	var gm = GuildManagerScript.new()
	gm.persist_enabled = persist
	gm.set_local_profile_id("pid_alice")
	return gm


static func test_deterministic_guild_id() -> void:
	print("--- Test 1: Deterministic Guild-ID Scheme ---")
	var a1 = GuildManagerScript.make_guild_id("founder_x", "Alpha Enclave")
	var a2 = GuildManagerScript.make_guild_id("founder_x", "Alpha Enclave")
	var b = GuildManagerScript.make_guild_id("founder_x", "Beta Enclave")
	var c = GuildManagerScript.make_guild_id("founder_y", "Alpha Enclave")
	assert_true(a1.begins_with("enc_"), "id is prefixed enc_")
	assert_equals(a1, a2, "same founder+name -> identical id (deterministic)")
	assert_false(a1 == b, "different name -> different id")
	assert_false(a1 == c, "different founder -> different id")
	# format sanity: 8 hex chars after prefix
	assert_equals(a1.length(), 12, "enc_ + 8 hex chars")
	print("✓ Guild IDs are deterministic and founder/name-unique")


static func test_persistence_roundtrip() -> void:
	print("--- Test 2: Persistence Roundtrip ---")
	var gid = GuildManagerScript.make_guild_id("founder_p", "Persistent Enclave")
	var gm = _new_gm(true)
	gm.create_guild("founder_p", "Persistent Enclave", "P", 1000)
	gm.record_dungeon_clear()
	gm.record_dungeon_clear()
	gm.contribute_treasury(40)
	assert_true(FileAccess.file_exists("user://guild_%s.save" % gid), "save file written")
	var before_contrib = gm.get_member_contributions("founder_p")
	var before_treasury = gm.current.treasury

	# Simulate restart: fresh manager loads the persisted active guild.
	var gm2 = _new_gm(true)
	assert_true(gm2.load_active(), "load_active finds persisted guild")
	assert_equals(gm2.current.guild_id, gid, "guild id restored")
	assert_equals(gm2.get_member_contributions("founder_p"), before_contrib, "contributions restored")
	assert_equals(gm2.current.treasury, before_treasury, "treasury restored")
	assert_equals(gm2.get_member_count(), 1, "membership restored")

	# cleanup
	DirAccess.remove_absolute("user://guild_%s.save" % gid)
	DirAccess.remove_absolute("user://guild_active.save")
	print("✓ Guild state persists and reloads with identical data")


static func test_contribution_tracking() -> void:
	print("--- Test 3: Contribution Tracking + Leveling ---")
	var gm = _new_gm()
	gm.create_guild("pid_alice", "Clr Enclave", "C")
	# add a second member through the data model directly for leveling math
	gm.current.add_member("pid_bob", GuildManagerScript.GuildData.Role.MEMBER, "Bob", 5)
	var xp0 = gm.get_member_contributions("pid_alice")
	for i in 5:
		gm.record_dungeon_clear("pid_alice")
	for i in 2:
		gm.record_raid_participation("pid_bob")
	assert_equals(gm.get_member_contributions("pid_alice"), xp0 + 5 * 10, "alice dungeon XP summed (5*10)")
	assert_equals(gm.get_member_contributions("pid_bob"), 2 * 25, "bob raid XP summed (2*25)")
	assert_true(gm.get_level() >= 1, "guild has a level")
	assert_true(gm.current.member_count() == 2, "two members tracked")
	print("✓ Dungeon/raid activity accrues per-member contributions; guild levels")


# Helper kept inline: add a member to current without networking.
static func _add_member(gm: Node, pid: String) -> void:
	if gm.current != null and not gm.current.members.has(pid):
		gm.current.add_member(pid, GuildManagerScript.GuildData.Role.MEMBER, pid, 1)


static func test_host_merge_no_double_count() -> void:
	print("--- Test 4: Host Merge (additive delta, no double count) ---")
	# Host starts with alice (leader) + her own 2 dungeon clears.
	var host = _new_gm()
	host.create_guild("pid_alice", "Host Enclave", "Alice")
	host.record_dungeon_clear("pid_alice")
	host.record_dungeon_clear("pid_alice")

	# Client state: bob with 3 dungeon clears (delta to fold into host).
	var client = _new_gm()
	client.join_guild(host.current.guild_id, "pid_alice", "pid_bob", "Bob")
	client.record_dungeon_clear("pid_bob")
	client.record_dungeon_clear("pid_bob")
	client.record_dungeon_clear("pid_bob")

	# Host receives client's state + the additive contributions delta.
	var before_bob = host.get_member_contributions("pid_bob")  # 0 (bob not known yet)
	var delta := {"pid_bob": {"dungeons": 3, "raids": 0, "contributions": 30, "last_seen": 9}}
	var changed = host.on_peer_guild_received(client.get_current_guild_dict(), delta)
	assert_true(changed, "first merge reports a change")
	assert_equals(host.get_member_contributions("pid_bob"), 30, "bob contributions = additive delta (no double count)")
	assert_equals(host.get_member_count(), 2, "membership unioned")

	# A second identical submission must be a no-op (idempotent) -> prevents loops.
	var changed2 = host.on_peer_guild_received(client.get_current_guild_dict(), delta)
	assert_false(changed2, "re-submitting same delta is a no-op")
	assert_equals(host.get_member_contributions("pid_bob"), 30, "still 30 after idempotent re-merge")
	assert_equals(host.merge_count, 2, "exactly two merges occurred (bounded)")
	print("✓ Host merge folds additive deltas once; repeat is idempotent (no loop)")


static func test_client_reconcile_no_loop() -> void:
	print("--- Test 5: Client Reconcile (folds host view, never resubmits) ---")
	# Client has local activity + a pending delta it has not yet pushed.
	var client = _new_gm()
	client.join_guild(GuildManagerScript.make_guild_id("founder_h", "Host Enclave"), "founder_h", "pid_bob", "Bob")
	client.record_dungeon_clear("pid_bob")  # local: 1 dungeon, pending accumulates
	var pending_before = client._pending.duplicate()

	# Host's authoritative view after folding bob's delta (includes bob's activity).
	var host = _new_gm()
	host.create_guild("founder_h", "Host Enclave", "Alice")
	host.on_peer_guild_received(client.get_current_guild_dict(), pending_before)

	# Client receives the merged broadcast and reconciles.
	var merges_before = host.merge_count
	client.reconcile_from_sync(host.get_current_guild_dict())
	assert_equals(client.reconcile_count, 1, "reconcile happened once")
	assert_equals(client.get_member_count(), 2, "client now sees host member too")
	# reconcile must NOT trigger a host merge (asymmetry = no RPC storm).
	assert_equals(host.merge_count, merges_before, "reconcile did NOT call on_peer_guild_received")
	# our pending should be cleared because the host already has our activity.
	assert_true(not client._pending.has("pid_bob") or client._pending["pid_bob"].get("dungeons", 0) == 0, "pending delta cleared after reconcile")
	print("✓ Client reconcile is silent (no resubmit) -> RPC loop avoided")


static func test_guild_data_merge_semantics() -> void:
	print("--- Test 6: GuildData.merge_from Semantics ---")
	var g = GuildManagerScript.GuildData.create_new("enc_x", "X", "founder_f", "F", 1)
	g.apply_activity("founder_f", "dungeon", 2)
	g.add_member("pid_z", GuildManagerScript.GuildData.Role.OFFICER, "Z", 2)
	var other = GuildManagerScript.GuildData.create_new("enc_x", "X", "founder_f", "F", 1)
	other.add_member("pid_z", GuildManagerScript.GuildData.Role.MEMBER, "Z", 2)
	other.apply_activity("pid_z", "raid", 1)
	other.set_role("founder_f", GuildManagerScript.GuildData.Role.MEMBER)  # demote attempt, lower priority
	var changed = g.merge_from(other)
	assert_true(changed, "merge reports change")
	assert_equals(g.member_count(), 2, "union membership")
	assert_equals(g.get_role("pid_z"), GuildManagerScript.GuildData.Role.OFFICER, "role last-write-wins by priority (leader demote rejected)")
	assert_equals(int(g.members["pid_z"].get("raids", 0)), 1, "z raid counter kept")
	assert_equals(int(g.members["founder_f"].get("dungeons", 0)), 2, "f dungeon counter kept")
	# Mismatched founder must reject.
	var wrong = GuildManagerScript.GuildData.create_new("enc_x", "X", "other_founder", "OF", 1)
	assert_false(g.merge_from(wrong), "merge rejects different founder (no accidental fusion)")
	print("✓ GuildData.merge_from: union, role LWW, rejects mismatched founder")


static func test_bounty_shop_integration() -> void:
	print("--- Test 7: Bounty / Guild Shop Integration ---")
	var gm = _new_gm()
	gm.create_guild("founder_s", "Shop Enclave", "Leader", 1)
	gm.current.add_member("pid_alice", GuildManagerScript.GuildData.Role.LEADER, "Alice", 1)
	gm.current.add_member("pid_bob", GuildManagerScript.GuildData.Role.MEMBER, "Bob", 2)
	gm.contribute_treasury(200)
	var wallet = PlayerWallet.new()
	wallet.soft_currency = 0

	# Leader buys a currency item -> treasury drops, wallet gains, no combat stat touched.
	var r = gm.purchase("resupply", "pid_alice", wallet)
	assert_true(r.get("ok", false), "leader purchase succeeds")
	assert_equals(gm.current.treasury, 150, "treasury reduced by cost (200-50)")
	assert_equals(wallet.soft_currency, 200, "wallet gained currency")
	assert_equals(wallet.guild_treasury, 0, "per-player guild_treasury untouched (separate pool)")

	# Member (non-officer) cannot spend.
	var denied = gm.purchase("resupply", "pid_bob", wallet)
	assert_false(denied.get("ok", false), "member purchase denied (no permission)")
	assert_equals(denied.get("reason"), "no_permission", "reason is no_permission")

	# Insufficient treasury -> denied.
	gm.current.treasury = 0
	var poor = gm.purchase("banner", "pid_alice", wallet)
	assert_false(poor.get("ok", false), "purchase denied when broke")
	assert_equals(poor.get("reason"), "insufficient_treasury", "reason is insufficient_treasury")

	# Unknown item -> denied.
	gm.current.treasury = 500
	var weird = gm.purchase("does_not_exist", "pid_alice", wallet)
	assert_false(weird.get("ok", false), "unknown item denied")
	print("✓ Guild shop spends pooled treasury into the existing wallet (resources only)")


static func test_permission_gating() -> void:
	print("--- Test 8: Officer+ Permission Gating ---")
	var gm = _new_gm()
	gm.create_guild("founder_g", "Gate Enclave", "L")
	gm.current.add_member("pid_officer", GuildManagerScript.GuildData.Role.OFFICER, "O", 1)
	gm.current.add_member("pid_member", GuildManagerScript.GuildData.Role.MEMBER, "M", 1)
	assert_true(gm.current.can_manage("founder_g"), "leader can manage")
	assert_true(gm.current.can_manage("pid_officer"), "officer can manage")
	assert_false(gm.current.can_manage("pid_member"), "member cannot manage")
	assert_true(gm.current.is_leader("founder_g"), "leader flag correct")
	print("✓ Officer+ can manage; members cannot (spend protection)")


# --- assertion helpers -------------------------------------------------------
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
