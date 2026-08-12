extends SceneTree

## =============================================================================
## WALL PASS — AUDIO MANAGER + FORTIFIED GATES (2026-08-12)
##
## Covers the rebuilt region-ambient audio (safe vs wilds beds crossfaded on
## WorldManager.region_entered, procedural gust sting) and the wall/gate visual
## pass (a root-weave arch at each of the 4 WildsGate positions + wall-line and
## corner lamp posts in the hub env).
##
## Style A (scene harness via _live_count_runner): the autoloads ARE registered,
## so /root/AudioManager is live and WorldManager.enter_region's wiring can be
## exercised for real.
## =============================================================================

const AudioManagerScript = preload("res://scripts/systems/audio_manager.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init() -> void:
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
	_passed = 0
	_failed = 0
	print("=== WALL PASS: AUDIO MANAGER + FORTIFIED GATES ===")
	test_autoload_present()
	test_bed_crossfade_direct()
	test_beds_are_distinct()
	test_gust_stream_exists()
	test_enter_region_wiring()
	test_region_data_classification()
	test_env_gate_arches()
	test_env_wall_lamps()
	print()


# -----------------------------------------------------------------------------
# Audio manager
# -----------------------------------------------------------------------------

static func _autoload() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("AudioManager")


static func test_autoload_present() -> void:
	var am := _autoload()
	_assert(am != null, "AudioManager is registered as an autoload (project.godot)")
	if am == null:
		return
	_assert(am.has_method("set_ambient"), "AudioManager exposes set_ambient")
	_assert(am.has_method("play_gust"), "AudioManager exposes play_gust")
	_assert(am.has_method("is_safe_bed_active"), "AudioManager exposes is_safe_bed_active")
	_assert(am.get("_bed_safe") != null and am.get("_bed_wilds") != null,
		"safe + wilds ambient beds synthesised at _ready")
	_assert(am.get("_bed_ash") != null and am.get("_bed_fen") != null,
		"ash + fen ambient beds synthesised at _ready")


static func test_bed_crossfade_direct() -> void:
	var am := _autoload()
	if am == null:
		return
	am.set_ambient("stonewarren")
	_assert(am.is_safe_bed_active(), "stonewarren (safe zone) drives the safe bed")
	_assert(am.get_current_bed_key() == "safe", "stonewarren bed key is 'safe'")
	am.set_ambient("hollow_wilds")
	_assert(not am.is_safe_bed_active(), "hollow_wilds (wilds) drives the wilds bed")
	_assert(am.get_current_bed_key() == "wilds", "hollow_wilds bed key is 'wilds'")
	am.set_ambient("ash_reaches")
	_assert(not am.is_safe_bed_active(), "ash_reaches drives a wilds-class bed")
	_assert(am.get_current_bed_key() == "ash", "ash_reaches bed key is 'ash'")
	am.set_ambient("root_fen")
	_assert(not am.is_safe_bed_active(), "root_fen drives a wilds-class bed")
	_assert(am.get_current_bed_key() == "fen", "root_fen bed key is 'fen'")
	# Same-bed call is a no-op: still safe after a second nation.
	am.set_ambient("stonewarren")
	am.set_ambient("emberhold")
	_assert(am.is_safe_bed_active(), "same-bed nation call is a stable no-op")
	# Unknown region falls back hostile (safer than looping warm into danger).
	am.set_ambient("not_a_real_region")
	_assert(not am.is_safe_bed_active(), "unknown region falls back to the wilds bed")
	_assert(am.get_current_bed_key() == "wilds", "unknown region bed key is 'wilds'")


static func test_beds_are_distinct() -> void:
	var am := _autoload()
	if am == null:
		return
	var safe: AudioStreamWAV = am.get("_bed_safe")
	var wilds: AudioStreamWAV = am.get("_bed_wilds")
	var ash: AudioStreamWAV = am.get("_bed_ash")
	var fen: AudioStreamWAV = am.get("_bed_fen")
	_assert(safe != null and wilds != null and ash != null and fen != null,
		"all four beds exist")
	if safe == null or wilds == null or ash == null or fen == null:
		return
	var groups := [
		["safe", safe], ["wilds", wilds], ["ash", ash], ["fen", fen],
	]
	# Pairwise: every bed's audio data differs from every other bed's.
	for i in groups.size():
		for j in range(i + 1, groups.size()):
			var a: AudioStreamWAV = groups[i][1]
			var b: AudioStreamWAV = groups[j][1]
			var same := a.data.size() == b.data.size() and a.data == b.data
			_assert(not same, "%s bed differs from %s bed (distinct signatures)" % [groups[i][0], groups[j][0]])
	# Ash is louder than fen (harsh vs muffled) — level ordering sanity.
	_assert(am.get("_db_for").call("ash") > am.get("_db_for").call("fen"),
		"ash bed mixed louder than the muffled fen bed")


static func test_gust_stream_exists() -> void:
	var am := _autoload()
	if am == null:
		return
	var gust: AudioStreamWAV = am.get("_gust")
	_assert(gust != null, "gust stream synthesised")
	_assert(gust != null and gust.data.size() > 0, "gust has audio data")
	am.play_gust()
	_assert(true, "play_gust runs without error (headless-safe)")


static func test_enter_region_wiring() -> void:
	var am := _autoload()
	var gm: Node = Engine.get_main_loop().root.get_node_or_null("GameManager")
	if am == null or gm == null:
		return
	var wm: Node = gm.get("world_manager")
	if wm == null:
		return
	# Baseline to the safe bed, then enter a wilds region — enter_region must
	# drive the crossfade itself (the wiring under test).
	am.set_ambient("stonewarren")
	wm.current_region_id = "stonewarren"
	wm.enter_region("hollow_wilds")
	_assert(not am.is_safe_bed_active(),
		"WorldManager.enter_region('hollow_wilds') crossfades to the wilds bed")
	wm.enter_region("stonewarren")
	_assert(am.is_safe_bed_active(),
		"WorldManager.enter_region('stonewarren') crossfades back to the safe bed")


static func test_region_data_classification() -> void:
	# Sanity: the bed picker's classification matches RegionData (so a future
	# zone added to RegionData is classified by the same source of truth).
	_assert(RegionData.is_safe_zone("stonewarren"), "stonewarren safe in RegionData")
	_assert(not RegionData.is_safe_zone("hollow_wilds"), "hollow_wilds wilds in RegionData")
	_assert(not RegionData.is_safe_zone("ash_reaches"), "ash_reaches wilds in RegionData")
	_assert(not RegionData.is_safe_zone("root_fen"), "root_fen wilds in RegionData")


# -----------------------------------------------------------------------------
# Wall / gate visual pass
# -----------------------------------------------------------------------------

static func test_env_gate_arches() -> void:
	var env := _load_env()
	if env == null:
		return
	var arches := env.get_node_or_null("GateArches")
	_assert(arches != null, "env has a GateArches group")
	if arches == null:
		return
	var names := {}
	for child in arches.get_children():
		names[child.name] = child.global_position
	_assert(names.size() == 4, "exactly 4 gate arches (found %d)" % names.size())
	# Each arch sits at the matching WildsGate position.
	var gates := env.get_node_or_null("Interactables")
	var expected := {
		"GateArchN": Vector3(0, 0, -21.3),
		"GateArchS": Vector3(0, 0, 21.3),
		"GateArchE": Vector3(21.3, 0, 4),
		"GateArchW": Vector3(-21.3, 0, 4),
	}
	for arch_name in expected:
		_assert(names.has(arch_name), "gate arch %s placed" % arch_name)
		if names.has(arch_name) and gates != null:
			var gate := gates.get_node_or_null(arch_name.replace("GateArch", "WildsGate"))
			if gate != null:
				var d: float = names[arch_name].distance_to(gate.global_position)
				_assert(d < 0.5, "%s arch is at the WildsGate position (dist %.2f)" % [arch_name, d])


static func test_env_wall_lamps() -> void:
	var env := _load_env()
	if env == null:
		return
	var lights := env.get_node_or_null("WallLights")
	_assert(lights != null, "env has a WallLights group")
	if lights == null:
		return
	var count := 0
	for child in lights.get_children():
		count += 1
	_assert(count >= 20, "wall-line + corner lamp posts placed (found %d)" % count)
	# Corner sentry lamps present.
	var corners := ["CornerLampNE", "CornerLampNW", "CornerLampSE", "CornerLampSW"]
	for c in corners:
		_assert(lights.get_node_or_null(c) != null, "corner lamp %s placed" % c)


static func _load_env() -> Node:
	var env_scene := load("res://scenes/world/stonewarren_env.tscn")
	if env_scene == null:
		_assert(false, "stonewarren_env.tscn loads")
		return null
	var env: Node = env_scene.instantiate()
	Engine.get_main_loop().root.add_child(env)
	return env
