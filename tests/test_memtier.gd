extends SceneTree

# ITEM 4 (design doc Section 25) — "???" MEME TIER: live integration test.
# Mirrors the other live suites: static run_all_tests() + assert helpers,
# driven by _live_count_runner. MemeTierManager / PlayerWallet are global
# class_names (registered in the script-class cache).

# Lightweight stand-in for the player_flags store (ElementDiscoveryManager).
class ScriptedFlags:
	extends RefCounted
	var _flags: Dictionary = {}
	func get_flag(name: String, default: bool = false) -> bool:
		return _flags.get(name, default)
	func set_flag(name: String, value: bool) -> void:
		_flags[name] = value


static var _passed: int = 0
static var _failed: int = 0

# MemeTierManager is preloaded (not referenced by global class_name) so the
# suite runs under headless without a fresh editor script-class cache scan.
# PlayerWallet is already cached and used as a global.
const MemeTierManager = preload("res://scripts/systems/meme_tier_manager.gd")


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
	print("=== CHECKPOINT 25: ??? MEME TIER ===")
	print()
	_test_locked_initially()
	_test_unlock_grants_title()
	_test_effects_all_cosmetic()
	_test_effect_identities()
	_test_title_metadata()
	_test_no_stat_effect()
	_test_persistence()


static func _test_locked_initially() -> void:
	print("T1 meme tier locked initially")
	var flags := ScriptedFlags.new()
	_assert(not MemeTierManager.is_unlocked(flags), "meme tier not unlocked initially")


static func _test_unlock_grants_title() -> void:
	print("T2 unlock sets flag and grants cosmetic title")
	var flags := ScriptedFlags.new()
	var wallet := PlayerWallet.new()
	MemeTierManager.unlock(flags, wallet)
	_assert(MemeTierManager.is_unlocked(flags), "meme tier unlocked after unlock()")
	_assert(wallet.has_title(MemeTierManager.TITLE_ID), "wallet owns the title")
	_assert(wallet.owned_titles.get(MemeTierManager.TITLE_ID) == "Bayanihan Spirit", "title name correct")


static func _test_effects_all_cosmetic() -> void:
	print("T3 all five effects present")
	var effects := MemeTierManager.get_effects()
	_assert(effects.size() == 5, "exactly 5 effects, got %d" % effects.size())


static func _test_effect_identities() -> void:
	print("T4 effect identities match the scoped meme set")
	var effects := MemeTierManager.get_effects()
	var ids: Array = []
	for e in effects:
		ids.append(e["id"])
	_assert(ids.has("bagyo"), "Bagyo Mode present")
	_assert(ids.has("baha"), "Baha Pool Party present")
	_assert(ids.has("kuryente"), "Kuryente Interruption present")
	_assert(ids.has("edsa"), "EDSA Traffic present")
	_assert(ids.has("pothole"), "Pothole Stumble present")


static func _test_title_metadata() -> void:
	print("T5 completion title metadata")
	var title: Dictionary = MemeTierManager.get_completion_title()
	_assert(title["id"] == "bayanihan_spirit", "title id")
	_assert(title["name"] == "Bayanihan Spirit", "title name")


static func _test_no_stat_effect() -> void:
	print("T6 ZERO gameplay/stat effect (core scope rule)")
	_assert(not MemeTierManager.has_any_stat_effect(), "no effect may carry a stat_effect")
	for e in MemeTierManager.get_effects():
		_assert(not e.get("stat_effect", false), "effect '%s' must be stat-free" % e["id"])


static func _test_persistence() -> void:
	print("T7 title persists across save/load")
	var wallet := PlayerWallet.new()
	wallet.grant_title(MemeTierManager.TITLE_ID, MemeTierManager.TITLE_NAME)
	wallet.save_progress()
	var reloaded := PlayerWallet.new()
	reloaded.load_progress()
	_assert(reloaded.has_title(MemeTierManager.TITLE_ID), "title survived save/load")
