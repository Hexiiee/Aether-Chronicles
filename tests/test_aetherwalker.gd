extends SceneTree

# FEATURE 1 — WANDERING AETHERWALKERS: integration test.
# Verifies echoes (a) are pulled from the §27.10 account snapshot, (b) are
# NEVER interactive and NEVER collidable, (c) only carry cosmetics + idle/walk
# anim (no combat/inventory), and (d) are frequency-capped (~1 per 10 min).

const AccountManager = preload("res://scripts/systems/account_manager.gd")
const AetherwalkerManager = preload("res://scripts/systems/aetherwalker_manager.gd")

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

## Build an AccountManager with a MockBackend seeded with OTHER players' presence.
static func _seed_backend() -> AccountManager:
	var am := AccountManager.new()
	am.backend = AccountManager.MockAccountBackend.new()
	am.record_presence({"account_id": "other_a", "display_name": "Wanderer A",
		"cosmetic_head": "ember_circlet", "cosmetic_feet": "mud_treader_boots", "cosmetic_body": ""}, "idle", 1000)
	am.record_presence({"account_id": "other_b", "display_name": "Wanderer B",
		"cosmetic_head": "", "cosmetic_feet": "", "cosmetic_body": "stonefur"}, "walk", 2000)
	return am

static func run_all_tests() -> void:
	print("=== CHECKPOINT — WANDERING AETHERWALKERS ===")
	_test_echo_non_interactive()
	_test_echo_caps_frequency()
	_test_echo_no_combat_data()
	_test_self_excluded()

## Echoes are non-interactive and non-collidable by construction.
static func _test_echo_non_interactive() -> void:
	print("T1 echo is never interactive / collidable")
	var am := _seed_backend()
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	var echo = mgr.force_spawn()
	_assert(echo != null, "an echo spawned from a snapshot")
	_assert(echo.interactive == false, "echo.interactive is false (no chat/menu/click)")
	_assert(echo.collision_layer == 0, "echo.collision_layer is 0 (cannot be touched)")
	var d: Dictionary = echo.to_dict()
	_assert(d["interactive"] == false, "to_dict reports interactive=false")
	_assert(d["collision_layer"] == 0, "to_dict reports collision_layer=0")
	# Even if a hostile source dict claims interactivity, the echo must reject it.
	var evil := {"player_id": "x", "display_name": "x", "cosmetics": {}, "anim": "idle",
		"interactive": true, "collision_layer": 3}
	var e2 := AetherwalkerManager.AetherwalkerEcho.new()
	e2.apply_snapshot(evil)
	_assert(e2.interactive == false, "echo overrides a lying interactive=true")
	_assert(e2.collision_layer == 0, "echo overrides a lying collision_layer=3")

## Frequency cap: a single sighting per ~10 min of exploration, not spammy.
static func _test_echo_caps_frequency() -> void:
	print("T2 sightings capped (~1 per 10 min)")
	var am := _seed_backend()
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	# Explore for 9 minutes straight -> no spawning yet.
	var spawned := 0
	for i in range(0, 540):   # 540 * 1s = 9 min
		if mgr.update_exploration(1.0) != null:
			spawned += 1
	_assert(spawned == 0, "no echo in the first 9 minutes (got %d)" % spawned)
	# Cross the 10-min threshold -> exactly one sighting, then silence.
	var e = mgr.update_exploration(60.0)   # +1 min -> 10 min total
	_assert(e != null, "one echo appears at ~10 min")
	# Continue exploring; the cap (max concurrent 1) blocks another until dismissed.
	for i in range(0, 60):
		mgr.update_exploration(10.0)
	var extra = mgr.update_exploration(1.0)
	_assert(extra == null, "no second concurrent echo while first is active")
	mgr.echo_dismissed()
	# After dismissal + another 10 min, a new one may appear.
	var respawned := false
	for i in range(0, 601):
		if mgr.update_exploration(1.0) != null:
			respawned = true
			break
	_assert(respawned, "a new echo can appear after dismiss + cooldown")

## Echoes carry only cosmetics + idle/walk anim — never combat stats/inventory.
static func _test_echo_no_combat_data() -> void:
	print("T3 echo exposes no combat/inventory data")
	var am := _seed_backend()
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	var echo = mgr.force_spawn()
	var d: Dictionary = echo.to_dict()
	_assert(not d.has("hp"), "echo has no HP")
	_assert(not d.has("atk"), "echo has no ATK")
	_assert(not d.has("inventory"), "echo has no inventory")
	_assert(d.has("cosmetics"), "echo has cosmetics")
	_assert(d["anim"] == "idle" or d["anim"] == "walk", "anim is idle/walk only")
	_assert(echo.allowed_anim() == "idle" or echo.allowed_anim() == "walk", "allowed_anim idle/walk")

## Your own snapshot is excluded so you never see your own echo.
static func _test_self_excluded() -> void:
	print("T4 self excluded from own echoes")
	# Fresh backend with ONLY self recorded (no other players).
	var am := AccountManager.new()
	am.backend = AccountManager.MockAccountBackend.new()
	am.record_presence({"account_id": "me", "display_name": "Me",
		"cosmetic_head": "", "cosmetic_feet": "", "cosmetic_body": ""}, "idle", 5000)
	var mgr := AetherwalkerManager.new()
	mgr.snapshot_source = am
	mgr.self_id = "me"
	var echo = mgr.force_spawn()
	_assert(echo == null, "no echo when only self is in the snapshot pool")
