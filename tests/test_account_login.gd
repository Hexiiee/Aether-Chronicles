extends SceneTree

# SECTION 27.10 — ACCOUNT / LOGIN SYSTEM (live integration test).
# Mirrors the other _live_count_runner suites: static run_all_tests() + assert
# helpers, driven by the scene harness. Asserts the GUEST-FIRST gating logic
# and the upgrade-to-account data-preservation flow against a MOCK backend.

const AccountManager = preload("res://scripts/systems/account_manager.gd")
const PlayerProfile = preload("res://scripts/systems/player_profile.gd")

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
	print("=== CHECKPOINT 27.10: ACCOUNT / LOGIN SYSTEM ===")
	print()
	_test_fresh_install_plays_single_player()
	_test_arena_guild_prompt_login_not_silent()
	_test_single_player_never_requires_login()
	_test_upgrade_preserves_local_data()
	_test_returning_player_restores_progress()

# --- 1. Fresh install: full single-player access, zero login prompts -------
static func _test_fresh_install_plays_single_player() -> void:
	print("T1 fresh install plays single-player with zero login prompts")
	var am := _guest()
	_assert(am.is_guest(), "fresh install starts as guest")
	# Single-player content never requires login.
	var delve := am.attempt_entry(-1)   # -1 = not a gated reason (single-player)
	_assert(delve["ok"], "single-player (Delve/dungeon/wardrobe) allowed without login")
	_assert(not delve.has("prompt_login"), "no login prompt for single-player")

# --- 2. Arena / Guild Battle prompt login (not silent failure) -------------
static func _test_arena_guild_prompt_login_not_silent() -> void:
	print("T2 Arena/Guild Battle prompt login rather than silent fail")
	var am := _guest()
	var arena := am.attempt_entry(AccountManager.LoginReason.ARENA)
	_assert(not arena["ok"] and arena["prompt_login"] == true, "Arena without account PROMPTS login")
	_assert(arena["reason"] == AccountManager.LoginReason.ARENA, "prompt carries ARENA reason")
	var guild := am.attempt_entry(AccountManager.LoginReason.GUILD_BATTLE)
	_assert(not guild["ok"] and guild["prompt_login"] == true, "Guild Battle without account PROMPTS login")
	_assert(guild["reason"] == AccountManager.LoginReason.GUILD_BATTLE, "prompt carries GUILD_BATTLE reason")
	# Still a guest afterward (prompting did not link or lose state).
	_assert(am.is_guest(), "still guest after being prompted")

# --- 3. Single-player reasons never require login ---------------------------
static func _test_single_player_never_requires_login() -> void:
	print("T3 single-player never requires login")
	var am := _guest()
	_assert(not am.requires_login(-1), "arbitrary single-player reason not gating")
	_assert(am.requires_login(AccountManager.LoginReason.ARENA), "Arena gating")
	_assert(am.requires_login(AccountManager.LoginReason.GUILD_BATTLE), "Guild Battle gating")

# --- 4. Upgrade-to-account preserves local profile data ---------------------
static func _test_upgrade_preserves_local_data() -> void:
	print("T4 upgrade-to-account preserves local data (mock backend)")
	var prof := PlayerProfile.new()
	prof.id = "local-anon-1234"
	prof.display_name = "Wanderer"
	prof.login_state = PlayerProfile.LoginState.GUEST
	var am := AccountManager.new()
	am.backend = AccountManager.MockAccountBackend.new()
	am.start_guest(prof)
	var res := am.link_account("player@example.com", "hunter2")
	_assert(res["ok"], "link_account ok")
	_assert(not am.is_guest(), "now linked")
	_assert(prof.login_state == PlayerProfile.LoginState.LINKED, "profile marked LINKED")
	_assert(prof.account_id == res["account_id"], "profile.account_id set")
	# Local id + display name preserved (no data loss).
	_assert(prof.id == "local-anon-1234", "local anon id preserved")
	_assert(prof.display_name == "Wanderer", "display name preserved")
	# Backend received the full profile dict (upload happened).
	var uploaded: Dictionary = am.backend.call("download_profile", res["account_id"])
	_assert(uploaded.get("id", "") == "local-anon-1234", "backend has uploaded local id")
	_assert(uploaded.get("display_name", "") == "Wanderer", "backend has uploaded name")

# --- 5. Returning player logs in and restores server progress --------------
static func _test_returning_player_restores_progress() -> void:
	print("T5 returning player restores progress via login")
	var backend := AccountManager.MockAccountBackend.new()
	# Pre-seed an account with a saved profile dict (cross-device progress).
	var create: Dictionary = backend.call("create_account", "returning@example.com", "pw")
	var acc_id: String = create["account_id"]
	backend.call("upload_profile", acc_id, {"id": "local-old", "display_name": "Veteran", "account_id": acc_id})
	var prof := PlayerProfile.new()
	prof.id = "local-anon-9999"
	var am := AccountManager.new()
	am.backend = backend
	am.start_guest(prof)
	var login_res := am.login("returning@example.com", "pw")
	_assert(login_res["ok"], "login ok")
	_assert(not am.is_guest(), "returning player linked")
	_assert(login_res.has("profile_dict"), "server profile dict returned for restore")
	_assert(login_res["profile_dict"].get("display_name", "") == "Veteran", "restored server display name")
	_assert(prof.account_id == acc_id, "local profile linked to returned account")

# --- helper ----------------------------------------------------------------
static func _guest() -> AccountManager:
	var am := AccountManager.new()
	am.backend = AccountManager.MockAccountBackend.new()
	var prof := PlayerProfile.new()
	prof.id = "local-anon-0001"
	am.start_guest(prof)
	return am
