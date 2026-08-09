extends SceneTree

# =============================================================================
# SECTION 27.10 — PROVIDER-AGNOSTIC HTTP BACKEND ADAPTER: integration test.
#
# Verifies the adapter is a DROP-IN replacement for MockAccountBackend behind
# the AccountManager duck-typed surface, shaped for a later PlayFab wiring:
#   A. it implements every method AccountManager calls (has_method surface)
#   B. sync reads return the local cache immediately (eventual-consistency)
#   C. offline (config not live) behaves like the mock — fully playable, no net
#   D. PlayFab-shaped mapping: per-category Statistics, scoped statistic names
#      for per-dungeon + guild standings, presence pool -> entity data
#   E. it drives the real consumers (AetherwalkerManager, LeaderboardBoard)
#      unchanged through AccountManager, proving the swap is a one-liner
# =============================================================================

const AccountManager = preload("res://scripts/systems/account_manager.gd")
const AccountBackendConfig = preload("res://scripts/systems/account_backend_config.gd")
const AccountBackendHttp = preload("res://scripts/systems/account_backend_http.gd")
const AetherwalkerManager = preload("res://scripts/systems/aetherwalker_manager.gd")
const LeaderboardBoard = preload("res://scripts/systems/leaderboard_board.gd")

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
	print("=== CHECKPOINT — §27.10 HTTP BACKEND ADAPTER ===")
	_test_method_surface()
	_test_offline_is_mock_equivalent()
	_test_sync_reads_return_cache()
	_test_playfab_shaped_mapping()
	_test_route_table()
	_test_drives_aetherwalker()
	_test_drives_leaderboard()


# A. The exact surface AccountManager probes via has_method/backend.call.
static func _test_method_surface() -> void:
	print("T1 adapter implements the full AccountManager backend surface")
	var b = AccountBackendHttp.new()
	for m in ["create_account", "login", "upload_profile", "download_profile",
			"record_presence", "pull_snapshots", "submit_score",
			"pull_leaderboard", "reset_leaderboard"]:
		_assert(b.has_method(m), "adapter implements %s" % m)
	# And it slots into AccountManager without error (duck-typed).
	var am := AccountManager.new()
	am.backend = b
	_assert(am.backend == b, "AccountManager accepts the adapter as backend")


# B. Offline (config not live) is behaviourally the mock — local cache only.
static func _test_offline_is_mock_equivalent() -> void:
	print("T2 offline adapter == mock (no network, fully playable)")
	var b = AccountBackendHttp.new()
	_assert(not b.config.is_live(), "default config is not live (offline)")
	var create: Dictionary = b.create_account("p@example.com", "pw")
	_assert(create["ok"], "create_account ok offline")
	var login: Dictionary = b.login("p@example.com", "pw")
	_assert(login["ok"] and login["account_id"] == create["account_id"], "login ok offline")
	# Profile round-trips through the cache.
	b.upload_profile(create["account_id"], {"id": "local", "display_name": "P"})
	var dl = b.download_profile(create["account_id"])
	_assert(dl.get("display_name", "") == "P", "profile cached + downloadable offline")


# C. Sync reads return the cache immediately (no await) — the contract every
#    consumer relies on.
static func _test_sync_reads_return_cache() -> void:
	print("T3 sync reads return cached data immediately")
	var b = AccountBackendHttp.new()
	b.record_presence({"player_id": "other", "display_name": "O", "cosmetics": {}, "anim": "idle"})
	var snaps: Array = b.pull_snapshots("me", 16)
	_assert_eq(snaps.size(), 1, "presence in cache, returned synchronously")
	_assert(snaps[0]["player_id"] == "other", "cached snapshot is the one we recorded")
	# Self excluded, same as the mock.
	_assert_eq(b.pull_snapshots("other", 16).size(), 0, "self excluded from own pool")
	# Leaderboard round-trips through cache.
	b.submit_score("aetherling_level", "", {"id": "me", "name": "Me", "score": 42.0})
	var lb: Array = b.pull_leaderboard("aetherling_level", "")
	_assert_eq(lb.size(), 1, "score cached, returned synchronously")
	_assert_eq(float(lb[0]["score"]), 42.0, "cached score value correct")


# D. PlayFab-shaped mapping: statistics per category, scoped names for
#    per-dungeon + guild standings.
static func _test_playfab_shaped_mapping() -> void:
	print("T4 PlayFab-shaped leaderboard mapping (Statistics)")
	# Each category is its own Statistic.
	_assert_eq(AccountBackendHttp.statistic_name("arena_rank", ""), "arena_rank", "arena -> statistic 'arena_rank'")
	_assert_eq(AccountBackendHttp.statistic_name("aetherling_level", ""), "aetherling_level", "level -> own statistic")
	# Per-dungeon = a scoped statistic name (one Statistic, not a separate system).
	_assert_eq(AccountBackendHttp.statistic_name("fastest_dungeon", "voltspire_ascent"),
		"fastest_dungeon__voltspire_ascent", "per-dungeon -> scoped statistic name")
	# Guild standings = a guild-scoped statistic name.
	_assert_eq(AccountBackendHttp.statistic_name("guild_battle", "guild_alpha"),
		"guild_battle__guild_alpha", "guild standings -> guild-scoped statistic name")
	# The submit call carries the mapped statistic name (what PlayFab's
	# UpdatePlayerStatistics would receive).
	var b = AccountBackendHttp.new()
	b.submit_score("fastest_dungeon", "emberhold_deep", {"id": "me", "name": "Me", "score": 12.5})
	var lb: Array = b.pull_leaderboard("fastest_dungeon", "emberhold_deep")
	_assert_eq(lb[0]["score"], 12.5, "scoped score stored under scoped key")


# E. Route table maps each method onto a PlayFab-shaped endpoint.
static func _test_route_table() -> void:
	print("T5 route table maps methods -> PlayFab-shaped endpoints")
	var cfg = AccountBackendConfig.new()
	cfg.base_url = "https://game.example.com"
	cfg.playfab_title_id = "ABC123"
	cfg.enabled = true
	_assert(cfg.route_url("create_account").ends_with("/Title/ABC123/Account/Register"), "create_account -> Register route")
	_assert(cfg.route_url("login").ends_with("/Title/ABC123/Account/Login"), "login -> Login route")
	_assert(cfg.route_url("upload_profile").ends_with("/Title/ABC123/Player/UpdateUserData"), "upload -> PlayerData route")
	_assert(cfg.route_url("submit_score").ends_with("/Title/ABC123/Leaderboard/Submit"), "submit -> Leaderboard route")
	_assert(cfg.route_url("pull_snapshots").ends_with("/Title/ABC123/Presence/Query"), "snapshots -> Presence route")
	_assert(cfg.is_live(), "config live once enabled + base_url set")


# F. Drives the Aetherwalker spawner through AccountManager unchanged.
static func _test_drives_aetherwalker() -> void:
	print("T6 adapter drives AetherwalkerManager through AccountManager")
	var b = AccountBackendHttp.new()
	var am := AccountManager.new()
	am.backend = b
	am.record_presence({"account_id": "other_a", "display_name": "Wanderer A",
		"cosmetic_head": "", "cosmetic_feet": "", "cosmetic_body": "stonefur"}, "idle", 1000)
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	var echo = mgr.force_spawn()
	_assert(echo != null, "echo spawned from adapter-backed snapshot source")
	_assert(echo.player_id == "other_a", "echo carries the other player's id")
	_assert(echo.interactive == false and echo.collision_layer == 0, "echo still non-interactive/non-collidable")


# G. Drives the LeaderboardBoard through AccountManager unchanged.
static func _test_drives_leaderboard() -> void:
	print("T7 adapter drives LeaderboardBoard through AccountManager")
	var b = AccountBackendHttp.new()
	var am := AccountManager.new()
	am.backend = b
	var board := LeaderboardBoard.new()
	board.source = am
	board.self_id = "me"
	board.set_now_provider(func() -> int: return 1700000000)
	am.submit_score(board.CATEGORY_IDS[board.Category.AETHERLING_LEVEL], "me", "You", 42.0)
	am.submit_score(board.CATEGORY_IDS[board.Category.AETHERLING_LEVEL], "rival", "Rival", 99.0)
	var view: Dictionary = board.get_view(board.Category.AETHERLING_LEVEL)
	_assert_eq(view["top"].size(), 2, "two scores ranked from adapter-backed source")
	_assert_eq(int(view["own"]["rank"]), 2, "own rank resolved (42 < 99)")
	_assert_eq(int(view["top"][0]["rank"]), 1, "higher score is rank 1")
