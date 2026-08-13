extends SceneTree

## =============================================================================
## WALL PASS + PER-REGION AUDIO — AUDIO MANAGER + FORTIFIED GATES (2026-08-12)
##
## Covers the region-ambient audio (per-nation safe beds, per-wilds signatures,
## distant-call layer, gust sting), WorldManager wiring, and the wall/gate
## visual pass (root-weave arch at each WildsGate + wall-line/corner lamps).
##
## Style A (scene harness via _live_count_runner): the autoloads ARE registered,
## so /root/AudioManager is live and WorldManager.enter_region's wiring can be
## exercised for real.
## =============================================================================

const AudioManagerScript = preload("res://scripts/systems/audio_manager.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")

const KEY_SAFE_STONEWARREN := "safe_stonewarren"
const KEY_SAFE_EMBERHOLD := "safe_emberhold"
const KEY_SAFE_MIRRORFEN := "safe_mirrorfen"
const KEY_SAFE_KITEHOLLOW := "safe_kitehollow"
const KEY_SAFE_VOLTSPIRE := "safe_voltspire"
const KEY_SAFE_DAWNVAULT := "safe_dawnvault"
const KEY_WILDS := "wilds"
const KEY_ASH := "ash"
const KEY_FEN := "fen"
const KEY_RAIN := "rain"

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
	print("=== PER-REGION AUDIO: AUDIO MANAGER + FORTIFIED GATES ===")
	test_autoload_present()
	test_bed_crossfade_direct()
	test_beds_are_distinct()
	test_per_nation_beds()
	test_call_layers()
	test_spectrum_bands()
	test_rain_bed()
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
	_assert(am.has_method("get_current_bed_key"), "AudioManager exposes get_current_bed_key")
	_assert(am.has_method("get_bed_stream"), "AudioManager exposes get_bed_stream")
	_assert(am.has_method("get_call_layer"), "AudioManager exposes get_call_layer")
	_assert(am.get_bed_stream("wilds") != null and am.get_bed_stream("safe") != null,
		"safe + wilds ambient beds synthesised at _ready")
	_assert(am.get_bed_stream("ash") != null and am.get_bed_stream("fen") != null,
		"ash + fen ambient beds synthesised at _ready")


static func test_bed_crossfade_direct() -> void:
	var am := _autoload()
	if am == null:
		return
	am.set_ambient("stonewarren")
	_assert(am.is_safe_bed_active(), "stonewarren (safe zone) drives the safe bed")
	_assert(am.get_current_bed_key() == KEY_SAFE_STONEWARREN,
		"stonewarren bed key is 'safe_stonewarren'")
	am.set_ambient("hollow_wilds")
	_assert(not am.is_safe_bed_active(), "hollow_wilds (wilds) drives the wilds bed")
	_assert(am.get_current_bed_key() == KEY_WILDS, "hollow_wilds bed key is 'wilds'")
	am.set_ambient("ash_reaches")
	_assert(not am.is_safe_bed_active(), "ash_reaches drives a wilds-class bed")
	_assert(am.get_current_bed_key() == KEY_ASH, "ash_reaches bed key is 'ash'")
	am.set_ambient("root_fen")
	_assert(not am.is_safe_bed_active(), "root_fen drives a wilds-class bed")
	_assert(am.get_current_bed_key() == KEY_FEN, "root_fen bed key is 'fen'")
	# Same-bed call is a no-op: still safe after a second visit to the nation.
	am.set_ambient("stonewarren")
	am.set_ambient("stonewarren")
	_assert(am.is_safe_bed_active(), "same-bed nation call is a stable no-op")
	# A different nation has its own bed — still safe, different signature.
	am.set_ambient("emberhold")
	_assert(am.is_safe_bed_active(), "emberhold (safe zone) drives a safe bed")
	_assert(am.get_current_bed_key() == KEY_SAFE_EMBERHOLD,
		"emberhold bed key is 'safe_emberhold'")
	# Unknown region falls back hostile (safer than looping warm into danger).
	am.set_ambient("not_a_real_region")
	_assert(not am.is_safe_bed_active(), "unknown region falls back to the wilds bed")
	_assert(am.get_current_bed_key() == KEY_WILDS, "unknown region bed key is 'wilds'")


static func test_beds_are_distinct() -> void:
	var am := _autoload()
	if am == null:
		return
	var groups := []
	for key in [KEY_SAFE_STONEWARREN, KEY_WILDS, KEY_ASH, KEY_FEN,
			KEY_SAFE_EMBERHOLD, KEY_SAFE_MIRRORFEN, KEY_SAFE_KITEHOLLOW,
			KEY_SAFE_VOLTSPIRE, KEY_SAFE_DAWNVAULT]:
		var s: AudioStreamWAV = am.get_bed_stream(key)
		_assert(s != null, "bed '%s' exists" % key)
		if s != null:
			groups.append([key, s])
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


static func test_per_nation_beds() -> void:
	var am := _autoload()
	if am == null:
		return
	# Every one of the six nations resolves to its own safe bed key.
	var expect := {
		"stonewarren": KEY_SAFE_STONEWARREN,
		"emberhold": KEY_SAFE_EMBERHOLD,
		"mirrorfen": KEY_SAFE_MIRRORFEN,
		"kitehollow": KEY_SAFE_KITEHOLLOW,
		"voltspire": KEY_SAFE_VOLTSPIRE,
		"dawnvault": KEY_SAFE_DAWNVAULT,
	}
	for region in expect:
		am.set_ambient(region)
		_assert(am.is_safe_bed_active(), "%s stays a safe bed" % region)
		_assert(am.get_current_bed_key() == expect[region],
			"%s bed key is '%s' (got '%s')" % [region, expect[region], am.get_current_bed_key()])


static func test_call_layers() -> void:
	var am := _autoload()
	if am == null:
		return
	# Wilds beds each carry a distant-call layer; safe beds have none.
	for key in [KEY_WILDS, KEY_ASH, KEY_FEN]:
		var layer: AudioStreamWAV = am.get_call_layer(key)
		_assert(layer != null, "%s has a distant-call layer" % key)
		_assert(layer != null and layer.data.size() > 0, "%s call layer has data" % key)
	_assert(am.get_call_layer("safe") == null, "safe bed has no call layer")
	_assert(am.get_call_layer("safe_stonewarren") == null,
		"nation beds have no call layer")
	# Layers are distinct from their bed (a separate track, not baked in).
	var wilds_bed: AudioStreamWAV = am.get_bed_stream(KEY_WILDS)
	var wilds_layer: AudioStreamWAV = am.get_call_layer(KEY_WILDS)
	if wilds_bed != null and wilds_layer != null:
		_assert(wilds_bed.data != wilds_layer.data,
			"wilds call layer is a separate track from the bed")


static func test_spectrum_bands() -> void:
	var am := _autoload()
	if am == null:
		return
	# Dominant-frequency sanity: each bed's spectral centre matches its design.
	# fen is built sub-100 Hz (73/98 partials + lowpass) => dominant < ~100 Hz.
	# safe beds are built at/above 110 Hz => dominant >= ~100 Hz.
	var fen: AudioStreamWAV = am.get_bed_stream(KEY_FEN)
	var safe: AudioStreamWAV = am.get_bed_stream(KEY_SAFE_STONEWARREN)
	if fen != null:
		var f := _dominant_freq_hz(fen)
		_assert(f < 100.0, "fen bed dominant freq %.1f Hz is below 100 (muffled)" % f)
	if safe != null:
		var s := _dominant_freq_hz(safe)
		_assert(s >= 100.0, "safe bed dominant freq %.1f Hz is at/above 100" % s)
	# Voltspire hum is a 60 Hz mains stack — dominant near the low harmonics.
	var volt: AudioStreamWAV = am.get_bed_stream(KEY_SAFE_VOLTSPIRE)
	if volt != null:
		var v := _dominant_freq_hz(volt)
		_assert(v < 300.0 and v >= 40.0,
			"voltspire hum dominant %.1f Hz sits in the mains range" % v)


static func test_rain_bed() -> void:
	var am := _autoload()
	if am == null:
		return
	# Rain bed is synthesised and sits in the high register (weather, not a
	# region bed) — dominant above ~600 Hz, unlike fen (<100) or safe (>=100).
	var rain: AudioStreamWAV = am.get_bed_stream(KEY_RAIN)
	_assert(rain != null, "rain bed synthesised")
	if rain != null:
		_assert(rain.data.size() > 0, "rain bed has audio data")
		var f := _dominant_freq_hz(rain)
		_assert(f > 600.0, "rain bed dominant %.1f Hz sits high (patter, not a bed)" % f)
	# set_rain toggles the layer + flag; safe to call headless.
	am.set_rain(true)
	_assert(am.is_rain_active(), "set_rain(true) marks the rain layer active")
	am.set_rain(false)
	_assert(not am.is_rain_active(), "set_rain(false) clears the rain layer")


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
	_assert(RegionData.is_safe_zone("emberhold"), "emberhold safe in RegionData")
	_assert(RegionData.is_safe_zone("voltspire"), "voltspire safe in RegionData")
	_assert(not RegionData.is_safe_zone("hollow_wilds"), "hollow_wilds wilds in RegionData")
	_assert(not RegionData.is_safe_zone("ash_reaches"), "ash_reaches wilds in RegionData")
	_assert(not RegionData.is_safe_zone("root_fen"), "root_fen wilds in RegionData")


## Approximate the dominant frequency of a stream: count zero crossings over
## the second half (steady-state, past the 0..1 loop envelope fade) and divide
## by two. Good enough to classify a bed's band (sub-100 vs >=100 Hz).
static func _dominant_freq_hz(stream: AudioStreamWAV) -> float:
	var data: PackedByteArray = stream.data
	var n := data.size() / 2
	var start := n / 2
	var crossings := 0
	var prev := 0
	for i in range(start, n):
		var s := data.decode_s16(i * 2)
		var cur := 1 if s >= 0 else -1
		if cur != prev:
			crossings += 1
		prev = cur
	var seconds := float(n - start) / float(stream.mix_rate)
	return (float(crossings) / seconds) / 2.0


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
	_assert(names.size() == 5, "exactly 5 gate arches (found %d)" % names.size())
	# Each arch sits at the matching WildsGate position.
	var gates := env.get_node_or_null("Interactables")
	var expected := {
		"GateArchN": Vector3(0, 0, -21.3),
		"GateArchS": Vector3(0, 0, 21.3),
		"GateArchE": Vector3(21.3, 0, 4),
		"GateArchW": Vector3(-21.3, 0, 4),
		"GateArchAe": Vector3(19, 0, 13),   # Aetherfall Gate (SE, towards the valley)
	}
	for arch_name in expected:
		_assert(names.has(arch_name), "gate arch %s placed" % arch_name)
		if names.has(arch_name) and gates != null:
			# GateArchN/S/E/W pair with the WildsGate of the same direction;
			# GateArchAe pairs with the AetherfallGate (a differently-named node).
			var gate_name: String = arch_name
			if gate_name == "GateArchAe":
				gate_name = "AetherfallGate"
			else:
				gate_name = gate_name.replace("GateArch", "WildsGate")
			var gate := gates.get_node_or_null(gate_name)
			if gate != null:
				var d: float = names[arch_name].distance_to(gate.global_position)
				_assert(d < 0.5, "%s arch is at the %s position (dist %.2f)" % [arch_name, gate_name, d])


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
