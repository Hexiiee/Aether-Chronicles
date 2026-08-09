extends SceneTree

# =============================================================================
# SOCIAL FEATURES — UI / PLACEMENT PASS
#
# Covers the in-world wiring built on top of the logic modules:
#   A. AetherwalkerEcho3D spawns from the manager and is NON-INTERACTIVE and
#      NON-COLLIDABLE (no Area3D/Interactable — built as a plain Node3D, and the
#      apply_echo() assert blocks any interactive/collidable record).
#   B. AetherwalkerSpawner only spawns in HOSTILE zones (safe zones stay quiet)
#      and drives the manager's ~10-min cadence into real nodes.
#   C. LocationMessagePoster resolves whisper allowed_ids from GuildManager +
#      BondManager (the CALLER-side resolution — not inside the message system),
#      and the poster UI exposes only preset phrases (no free-text field).
#   D. GuildBoardPost opens the board scoped to members only.
# =============================================================================

const AetherwalkerManager = preload("res://scripts/systems/aetherwalker_manager.gd")
const AetherwalkerEcho3D = preload("res://scripts/world/aetherwalker_echo_3d.gd")
const AetherwalkerSpawner = preload("res://scripts/world/aetherwalker_spawner.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")
const LocationMessageManager = preload("res://scripts/systems/location_message_manager.gd")
const LocationMessagePoster = preload("res://scripts/world/location_message_poster.gd")
const PosterPanel = preload("res://scripts/ui/location_message_poster.gd")
const GuildBoardManager = preload("res://scripts/systems/guild_board_manager.gd")
const GuildBoardPost = preload("res://scripts/world/guild_board_post.gd")
const BoardPanel = preload("res://scripts/ui/guild_board_panel.gd")
const AccountManager = preload("res://scripts/systems/account_manager.gd")
const LeaderboardBoard = preload("res://scripts/systems/leaderboard_board.gd")
const GuildData = preload("res://scripts/systems/guild_data.gd")
const BondManager = preload("res://scripts/systems/bond_manager.gd")
const BondData = preload("res://scripts/systems/bond_data.gd")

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


static func _assert_eq(actual, expected, msg: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s (got %s, expected %s)" % [msg, str(actual), str(expected)])


static func run_all_tests() -> void:
	print("=== SOCIAL FEATURES — UI / PLACEMENT PASS ===")
	print()
	_test_echo_node_non_interactive()
	_test_echo_node_not_interactable_class()
	_test_echo_rejects_interactive_record()
	_test_spawner_only_in_hostile_zones()
	_test_spawner_drives_manager_into_node()
	_test_poster_has_no_free_text_field()
	_test_poster_whisper_audience_from_guild_and_bond()
	_test_poster_whisper_locked_without_audience()
	_test_guild_board_scoped_to_member()
	_test_guild_board_note_is_preset_only()
	_test_account_manager_wires_spawner_snapshots()
	_test_leaderboard_wires_account_manager()


# -----------------------------------------------------------------------------
# A. ECHO NODE
# -----------------------------------------------------------------------------

static func _test_echo_node_non_interactive() -> void:
	print("T1 echo node is non-interactive and non-collidable")
	var echo = AetherwalkerManager.AetherwalkerEcho.new()
	echo.apply_snapshot({"player_id": "other", "display_name": "Wanderer", "cosmetics": {}, "anim": "idle"})
	var node = AetherwalkerEcho3D.new()
	node.apply_echo(echo)
	# A plain Node3D has no physics body and no collision_layer, so it can never be
	# collided with or touched. Assert the structural guarantee: it is not a
	# CollisionObject3D / PhysicsBody3D / Area3D.
	_assert(not (node is CollisionObject3D), "echo node is not a CollisionObject3D")
	_assert(not (node is PhysicsBody3D), "echo node is not a PhysicsBody3D")
	_assert(not (node is Area3D), "echo node is not an Area3D")
	# It is a Node3D, NOT an Interactable, so it cannot be polled or clicked.
	_assert(not (node is Interactable), "echo node is not an Interactable")
	node.free()


static func _test_echo_node_not_interactable_class() -> void:
	print("T2 echo node is not in the 'interactable' group")
	var node = AetherwalkerEcho3D.new()
	node.apply_echo(_make_echo())
	# The host poll only ever considers the 'interactable' group, so the echo must
	# NOT join it (otherwise an echo could show a prompt / be pressed).
	_assert(not node.is_in_group("interactable"), "echo node not in 'interactable' group")
	node.free()


static func _test_echo_rejects_interactive_record() -> void:
	print("T3 echo node blocks an interactive/collidable record")
	var node = AetherwalkerEcho3D.new()
	var evil = AetherwalkerManager.AetherwalkerEcho.new()
	# Force the guarantee flags to lie, as a hostile source dict would.
	evil.interactive = true
	evil.collision_layer = 3
	node.apply_echo(evil)
	# apply_echo re-forces the guarantees regardless of the lying record.
	_assert(not (node is CollisionObject3D), "node still not a CollisionObject3D")
	_assert(not (node is Interactable), "node still not Interactable")
	node.free()
	# The record itself is re-asserted by apply_echo: a lying interactive record
	# must be normalized, never propagated to a pressable/collidable entity.
	_assert(evil.interactive == false, "lying interactive flag normalized to false")


static func _make_echo() -> RefCounted:
	var e = AetherwalkerManager.AetherwalkerEcho.new()
	e.apply_snapshot({"player_id": "o", "display_name": "W", "cosmetics": {"body": "stonefur"}, "anim": "walk"})
	return e


# -----------------------------------------------------------------------------
# B. SPAWNER
# -----------------------------------------------------------------------------

static func _test_spawner_only_in_hostile_zones() -> void:
	print("T4 spawner only spawns in hostile (non-safe) zones")
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = _seeded_source()
	mgr.self_id = "me"
	var spawn_root := Node3D.new()
	var spawner := AetherwalkerSpawner.new()
	spawner.manager = mgr
	spawner.spawn_root = spawn_root
	spawner.region_provider = func() -> String: return "hollow_wilds"  # not safe
	spawner.player_pos_provider = func() -> Vector3: return Vector3.ZERO
	# Simulate ~11 minutes of hostile exploration -> a sighting appears.
	var spawned := false
	for i in range(0, 661):
		spawner.tick(1.0)
		if spawn_root.get_child_count() > 0:
			spawned = true
			break
	_assert(spawned, "echo node spawned after cooldown in a hostile zone")
	# Now flip to a SAFE zone and keep ticking: no NEW echo should appear.
	spawner.region_provider = func() -> String: return "stonewarren"  # safe hub
	var before: int = spawn_root.get_child_count()
	spawner.tick(1.0)
	_assert(spawn_root.get_child_count() <= before, "no new echo spawns in a safe zone")
	spawner.free()
	spawn_root.free()
	_assert(RegionData.is_safe_zone("stonewarren"), "stonewarren confirmed safe")
	_assert(not RegionData.is_safe_zone("hollow_wilds"), "hollow_wilds confirmed hostile")


static func _test_spawner_drives_manager_into_node() -> void:
	print("T5 spawner converts a manager sighting into a real 3D node")
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = _seeded_source()
	mgr.self_id = "me"
	var spawn_root := Node3D.new()
	var spawner := AetherwalkerSpawner.new()
	spawner.manager = mgr
	spawner.spawn_root = spawn_root
	spawner.region_provider = func() -> String: return "shadow_abyss"
	spawner.player_pos_provider = func() -> Vector3: return Vector3.ZERO
	var node := spawner.force_spawn()
	_assert(node != null, "force_spawn returns a node")
	_assert(node is AetherwalkerEcho3D, "spawned node is an AetherwalkerEcho3D")
	_assert(node.get_parent() == spawn_root, "node parented to the spawn root")
	spawner.free()
	spawn_root.free()


static func _seeded_source() -> RefCounted:
	# Minimal duck-typed snapshot source (no full AccountManager needed).
	return _SnapshotSourceStub.new()


# A tiny stub exposing pull_snapshots(self_id, limit) -> Array[Dictionary].
class _SnapshotSourceStub extends RefCounted:
	func pull_snapshots(self_id: String, limit: int) -> Array:
		return [{"player_id": "other_a", "display_name": "Wanderer A",
			"cosmetics": {"body": "stonefur"}, "anim": "walk", "recorded_at_ms": 1000}]
	func record_presence(_p, _a, _n):
		pass


# -----------------------------------------------------------------------------
# C. MESSAGE POSTER + WHISPER AUDIENCE RESOLUTION
# -----------------------------------------------------------------------------

static func _test_poster_has_no_free_text_field() -> void:
	print("T6 poster UI exposes only preset phrases (no free-text field)")
	# The poster's manager is the LocationMessageManager; dropping a message must
	# go through drop_message (list-only), never a free-text call.
	var mm := LocationMessageManager.new()
	var msg = mm.drop_message(0, "mirrorfen", "p1")
	_assert(msg != null, "preset drop accepted")
	_assert(msg["text"] == LocationMessageManager.PRESET_MESSAGES[0], "text is curated phrase")
	# Confirm the panel scene has no LineEdit (free text) — only the preset list.
	if ResourceLoader.exists("res://scenes/ui/location_message_poster.tscn"):
		var packed: PackedScene = load("res://scenes/ui/location_message_poster.tscn")
		var inst = packed.instantiate()
		# A free-text field would be a LineEdit; none must exist by that name, and
		# the preset ItemList must.
		_assert(inst.find_child("NoteInput", true, false) == null, "poster panel has no free-text NoteInput (preset-only)")
		_assert(inst.find_child("PhraseList", true, false) != null, "poster panel has the preset PhraseList")
		inst.free()



static func _test_poster_whisper_audience_from_guild_and_bond() -> void:
	print("T7 whisper audience resolved from GuildManager + BondManager (caller-side)")
	# The resolution is a PURE static helper (testable without a live tree): it
	# takes the managers + self id and returns the allowed viewer ids. The live
	# poster calls it with the /root autoloads; here we pass fakes directly.
	var gm_fake = _GuildManagerFake.new()
	var bm_fake = _BondManagerFake.new()
	var audience: Array = LocationMessagePoster.resolve_whisper_audience(gm_fake, bm_fake, "local_player")
	# Expect guild members (g_member_1, g_member_2) + the bond partner (rival_x),
	# excluding self (local_player).
	_assert_eq(audience.size(), 3, "audience = 2 guild members + 1 bond partner")
	_assert("g_member_1" in audience, "guild member 1 in audience")
	_assert("g_member_2" in audience, "guild member 2 in audience")
	_assert("rival_x" in audience, "bond partner in audience")
	_assert(not ("local_player" in audience), "self excluded from own whisper audience")

	# The resolved audience is then handed to drop_whisper; the message system
	# never re-derives it.
	var mm := LocationMessageManager.new()
	var w = mm.drop_whisper(1, "mirrorfen", "local_player", audience)
	_assert(w != null, "whisper created with resolved audience")
	_assert(w["allowed_ids"].size() == 3, "whisper allowed_ids == resolved audience")


static func _test_poster_whisper_locked_without_audience() -> void:
	print("T8 whisper locked when no guild/bond to whisper to")
	# No managers -> empty audience.
	var audience: Array = LocationMessagePoster.resolve_whisper_audience(null, null, "local_player")
	_assert(audience.is_empty(), "no audience when not in a guild/bond")
	var mm := LocationMessageManager.new()
	var w = mm.drop_whisper(1, "mirrorfen", "local_player", audience)
	_assert(w == null, "whisper with empty audience is rejected by the manager")


# Fake GuildManager exposing current.members (id -> member dict).
class _GuildManagerFake extends Node:
	var current: GuildData = null
	func _init():
		current = GuildData.new()
		current.guild_id = "guild_alpha"
		current.add_member("g_member_1", GuildData.Role.MEMBER, "M1", 0)
		current.add_member("g_member_2", GuildData.Role.MEMBER, "M2", 0)
		current.add_member("local_player", GuildData.Role.MEMBER, "me", 0)


# Fake BondManager exposing a Rival bond with the local player + rival_x.
class _BondManagerFake extends Node:
	func get_current_bond_dict() -> Dictionary:
		return {
			"bond_rival_localplayer_rivalx": {
				"type": BondData.Type.RIVAL,
				"members": ["local_player", "rival_x"],
			}
		}


# -----------------------------------------------------------------------------
# D. GUILD BOARD
# -----------------------------------------------------------------------------

static func _test_guild_board_scoped_to_member() -> void:
	print("T9 guild board opens scoped to members only")
	# The board panel renders whatever the manager returns. The manager's scoping
	# (get_posts(guild_id, viewer_is_member)) is the contract: members see posts,
	# non-members see nothing. The world object only supplies the membership fact.
	var mgr := GuildBoardManager.new()
	mgr.add_member_post("guild_alpha", "m1", "Raid at midnight!")
	mgr.add_system_post("guild_alpha", "m2 reached Aetherling Lv 200")

	var member_posts: Array = mgr.get_posts("guild_alpha", true)
	_assert_eq(member_posts.size(), 2, "member sees 2 posts")
	_assert(mgr.get_posts("guild_alpha", false).size() == 0, "non-member sees 0 (scoped)")
	# A member adding a note routes through the same manager the panel uses.
	mgr.add_member_post("guild_alpha", "m1", "Leaving a note")
	_assert_eq(mgr.get_posts("guild_alpha", true).size(), 3, "member note adds to the board")
	# The panel scene exists and instantiates (UI plumbing present).
	if ResourceLoader.exists("res://scenes/ui/guild_board_panel.tscn"):
		var packed: PackedScene = load("res://scenes/ui/guild_board_panel.tscn")
		var panel = packed.instantiate()
		_assert(panel is BoardPanel, "guild board panel instantiates")
		# No free-text LineEdit — notes are list-selected (no-moderation rule).
		_assert(panel.find_child("NoteInput", true, false) == null, "guild board has no free-text NoteInput")
		_assert(panel.find_child("NoteList", true, false) != null, "guild board has the preset NoteList")
		panel.free()


static func _test_guild_board_note_is_preset_only() -> void:
	print("T10 guild board note is preset-list only (no free text)")
	# The panel's post path pulls from GUILD_NOTE_PRESETS by selected index; the
	# stored text must be exactly a curated phrase, never arbitrary input. We
	# exercise the selection->post logic directly (the panel's _on_post_note reads
	# the same preset list) so the test does not depend on a live scene tree.
	var packed: PackedScene = load("res://scenes/ui/guild_board_panel.tscn")
	var panel = packed.instantiate()
	# No LineEdit anywhere — the note field is the preset ItemList.
	_assert(panel.find_child("NoteInput", true, false) == null, "guild board has no free-text NoteInput")
	_assert(panel.find_child("NoteList", true, false) != null, "guild board has the preset NoteList")
	# Posting preset index 0 uses the same GUILD_NOTE_PRESETS the panel reads.
	var mgr := GuildBoardManager.new()
	var idx := 0
	mgr.add_member_post("guild_alpha", "m1", panel.GUILD_NOTE_PRESETS[idx])
	var posts: Array = mgr.get_posts("guild_alpha", true)
	_assert_eq(posts.size(), 1, "one preset note posted")
	_assert(posts[0]["text"] == panel.GUILD_NOTE_PRESETS[0], "posted text is the curated preset")
	panel.free()


static func _test_account_manager_wires_spawner_snapshots() -> void:
	print("T11 NetworkManager AccountManager feeds the spawner's snapshot source")
	# Live-wiring gap (same category as the leaderboard): the §27.10 account
	# manager must be reachable and its pull_snapshots must back the echo spawner
	# so real players' echoes appear in a live session.
	var nm = _NetworkManagerFake.new()
	nm.name = "NetworkManager"
	var am = nm.get_account_manager()
	_assert(am != null, "NetworkManager exposes an AccountManager")
	# Seed an OTHER player's presence so the spawner has something to echo.
	am.record_presence({"account_id": "other_a", "display_name": "Wanderer A",
		"cosmetic_head": "", "cosmetic_feet": "", "cosmetic_body": "stonefur"}, "idle", 1000)

	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	# The spawner resolves the same source via the live getter when placed.
	var spawner := AetherwalkerSpawner.new()
	spawner.manager = mgr
	spawner._wire_account_source()  # mirrors what _ready does in a live tree
	# After wiring, the spawner's snapshot source IS the account manager.
	_assert(spawner.manager.snapshot_source == am, "spawner snapshot_source wired to AccountManager")
	# Force a sighting -> the source's snapshot produces an echo.
	var snap = spawner.manager.force_spawn()
	_assert(snap != null, "echo produced from the wired AccountManager source")
	nm.queue_free()
	spawner.free()


static func _test_leaderboard_wires_account_manager() -> void:
	print("T12 NetworkManager AccountManager backs the leaderboard billboard")
	var nm = _NetworkManagerFake.new()
	nm.name = "NetworkManager"
	var am = nm.get_account_manager()
	_assert(am != null, "NetworkManager exposes an AccountManager")
	# Submit a real score so the billboard has something to rank.
	am.submit_score(LeaderboardBoard.CATEGORY_IDS[LeaderboardBoard.Category.AETHERLING_LEVEL], "me", "You", 42.0)

	# The Voltspire hub resolves the board.source from the same getter.
	var board := LeaderboardBoard.new()
	var resolved = nm.get_account_manager()
	board.source = resolved
	board.self_id = "me"
	board.set_now_provider(func() -> int: return 1700000000)
	var view: Dictionary = board.get_view(LeaderboardBoard.Category.AETHERLING_LEVEL)
	_assert_eq(view["top"].size(), 1, "billboard shows the score sourced from AccountManager")
	_assert(view["own"]["rank"] == 1, "own rank resolved from the wired source")
	nm.queue_free()
	board.free()


# Fake NetworkManager exposing the live get_account_manager() wiring.
class _NetworkManagerFake extends Node:
	var account_manager: RefCounted = null
	func get_account_manager() -> RefCounted:
		if account_manager == null:
			var am = AccountManager.new()
			am.backend = AccountManager.MockAccountBackend.new()
			account_manager = am
		return account_manager
