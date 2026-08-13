extends Node

## =============================================================================
## AUDIO MANAGER — per-region ambient system (2026-08-12, 4-bed + per-nation
## + call-layer pass).
##
## Region-ambient crossfade driven by WorldManager.region_entered. Every region
## class gets its own looping bed so no two areas sound alike:
##   * SAFE (nations) — one signature per nation hub:
##       stonewarren  Terra  warm A-major drone (the classic safe bed)
##       emberhold    Pyre   low D-rooted warmth with a slow ember pulse
##       mirrorfen    Aqua   watery, lapping low drone
##       kitehollow   Ventus light, fluttering high air
##       voltspire    FULMEN 60/120/180 Hz mains-hum stack with a tremolo
##       dawnvault    Lux    luminous C-major shimmer in the upper register
##   * WILDS (hollow_wilds) — dark detuned E2/F2/B2 drone with slow beating.
##   * ASH  (ash_reaches)   — harsher: tritone + deep fast beating, louder.
##   * FEN  (root_fen)      — muffled: sub-100 Hz partials through a one-pole
##                             lowpass with a lapping wobble, quieter.
## Plus a THIRD sonic layer for the wilds beds: distant feral calls / wind
## howls that drift in and out (dedicated low-volume player, silent in safe
## zones). And the gate-crossing gust one-shot.
##
## No audio assets: every bed, layer and sting is synthesised at runtime as
## AudioStreamWAV, reusing the main-menu hover-sting pattern. Headless-safe:
## all nodes are created defensively and every public call null-guards, so test
## suites (which never drive audio) can't crash on a missing audio device.
## =============================================================================

const MIX_RATE := 22050
const BED_SECONDS := 2.0                 # loop length; 0..end envelope => seamless
const CROSSFADE_SECONDS := 1.4
const BED_SAFE_DB := -20.0
const BED_WILDS_DB := -18.0
const BED_ASH_DB := -14.0                # harsher — more presence, louder
const BED_FEN_DB := -24.0                # muffled — quieter, sunk in the mire
const CALL_WILDS_DB := -30.0             # distant — barely-there howls
const CALL_ASH_DB := -24.0               # closer, more insistent
const CALL_FEN_DB := -34.0               # farthest, sunk in the water
const GUST_SECONDS := 1.4
const RAIN_DB := -16.0                   # weather layer — sits over any region bed

## Bed keys. Safe keys all begin with "safe" (used by is_safe_bed_active).
const KEY_SAFE := "safe"                                  # generic safe fallback
const KEY_SAFE_STONEWARREN := "safe_stonewarren"
const KEY_SAFE_EMBERHOLD := "safe_emberhold"
const KEY_SAFE_MIRRORFEN := "safe_mirrorfen"
const KEY_SAFE_KITEHOLLOW := "safe_kitehollow"
const KEY_SAFE_VOLTSPIRE := "safe_voltspire"
const KEY_SAFE_DAWNVAULT := "safe_dawnvault"
const KEY_WILDS := "wilds"
const KEY_ASH := "ash"
const KEY_FEN := "fen"
const KEY_AETHERFALL := "aetherfall"
const KEY_RAIN := "rain"
const KEY_SNOW := "snow"
## Delve-biome ambience beds (layer over the region bed, like rain).
const KEY_DELVE_GRASS := "delve_grass"
const KEY_DELVE_SNOW := "delve_snow"
const KEY_DELVE_AETHER := "delve_aether"

const SAFE_NATION_KEYS := [
	KEY_SAFE_STONEWARREN, KEY_SAFE_EMBERHOLD, KEY_SAFE_MIRRORFEN,
	KEY_SAFE_KITEHOLLOW, KEY_SAFE_VOLTSPIRE, KEY_SAFE_DAWNVAULT,
]
## The wilds keys that get the distant-call layer.
const WILDS_KEYS := [KEY_WILDS, KEY_ASH, KEY_FEN, KEY_AETHERFALL]

var _beds: Dictionary = {}               # bed key -> AudioStreamWAV
var _call_layers: Dictionary = {}        # wilds key -> AudioStreamWAV
var _gust: AudioStreamWAV = null

var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _active: int = 0                     # 0 = player A is the audible bed, 1 = B
var _layer_player: AudioStreamPlayer = null
var _gust_player: AudioStreamPlayer = null
var _rain_player: AudioStreamPlayer = null
var _delve_player: AudioStreamPlayer = null
var _crossfade_tween: Tween = null
var _current_bed_key: String = KEY_SAFE
var _current_is_safe: bool = true
var _rain_active: bool = false
var _snow_active: bool = false


func _ready() -> void:
	for key in SAFE_NATION_KEYS + [KEY_SAFE, KEY_WILDS, KEY_ASH, KEY_FEN, KEY_AETHERFALL]:
		_beds[key] = _build_bed(key)
	for key in WILDS_KEYS:
		_call_layers[key] = _build_call_layer(key)
	_gust = _build_gust()
	var rain_bed := _build_bed(KEY_RAIN)
	_beds[KEY_RAIN] = rain_bed
	_beds[KEY_SNOW] = _build_bed(KEY_SNOW)
	_beds[KEY_DELVE_GRASS] = _build_bed(KEY_DELVE_GRASS)
	_beds[KEY_DELVE_SNOW] = _build_bed(KEY_DELVE_SNOW)
	_beds[KEY_DELVE_AETHER] = _build_bed(KEY_DELVE_AETHER)

	_amb_a = AudioStreamPlayer.new()
	_amb_a.name = "AmbientA"
	_amb_a.stream = _beds[KEY_SAFE]
	_amb_a.volume_db = -80.0
	add_child(_amb_a)
	_amb_b = AudioStreamPlayer.new()
	_amb_b.name = "AmbientB"
	_amb_b.stream = _beds[KEY_WILDS]
	_amb_b.volume_db = -80.0
	add_child(_amb_b)
	_layer_player = AudioStreamPlayer.new()
	_layer_player.name = "DistantCalls"
	_layer_player.stream = _call_layers[KEY_WILDS]
	_layer_player.volume_db = -80.0
	add_child(_layer_player)
	_gust_player = AudioStreamPlayer.new()
	_gust_player.name = "Gust"
	_gust_player.stream = _gust
	_gust_player.volume_db = -12.0
	add_child(_gust_player)
	_rain_player = AudioStreamPlayer.new()
	_rain_player.name = "Rain"
	_rain_player.stream = rain_bed
	_rain_player.volume_db = -80.0
	add_child(_rain_player)
	_rain_player.play()
	_delve_player = AudioStreamPlayer.new()
	_delve_player.name = "DelveAmbience"
	_delve_player.stream = _beds[KEY_DELVE_AETHER]
	_delve_player.volume_db = -80.0
	add_child(_delve_player)
	_delve_player.play()

	# Start the safe bed audible so a crossfade always has a real source.
	_current_bed_key = KEY_SAFE
	_current_is_safe = true
	_active = 0
	_amb_a.volume_db = BED_SAFE_DB
	_amb_a.play()
	_amb_b.play()
	_layer_player.play()


## Switch the ambient bed (and its call layer) to match a region. Safe zones
## get the nation's bed; each wilds zone gets its own bed + distant calls.
## Same-bed calls are no-ops. RegionData is a plain Resource with statics, so
## unknown ids fall back to the shared wilds bed (safer to under-announce
## danger than to loop a warm bed into a hunting ground).
func set_ambient(region_id: String) -> void:
	var key := _bed_key_for(region_id)
	if key == _current_bed_key:
		return
	_current_bed_key = key
	_current_is_safe = key.begins_with("safe")
	_set_bed_to(_beds.get(key, _beds[KEY_WILDS]), _db_for(key), key)


## Play the one-shot gate-crossing gust.
func play_gust() -> void:
	if _gust_player == null:
		return
	_gust_player.stop()
	_gust_player.play()


## Current ambient-bed state (test hook): true = a warm safe bed is audible.
func is_safe_bed_active() -> bool:
	return _current_is_safe


## Weather layer: fade the procedural rain bed in/out over whatever region bed
## is playing. WeatherManager calls this on its state changes. Rain and snow
## share the one weather-layer player; snow owns it while snowing.
func set_rain(raining: bool) -> void:
	if _snow_active:
		return
	_rain_active = raining
	if _rain_player == null:
		return
	var target := RAIN_DB if raining else -80.0
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
		_crossfade_tween = null
	_crossfade_tween = create_tween()
	_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_crossfade_tween.tween_property(_rain_player, "volume_db", target, 1.2)


## Weather layer: fade the procedural snow bed in/out (muffled wind — see
## KEY_SNOW in _build_bed). Swaps the shared weather player's stream so rain
## and snow never play at once.
func set_snow(snowing: bool) -> void:
	_snow_active = snowing
	if _rain_player == null:
		return
	if snowing:
		_rain_player.stream = _beds[KEY_SNOW]
	var target := RAIN_DB if snowing else -80.0
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
		_crossfade_tween = null
	_crossfade_tween = create_tween()
	_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_crossfade_tween.tween_property(_rain_player, "volume_db", target, 1.2)
	if not snowing:
		_rain_player.stream = _beds[KEY_RAIN]  # restore for the next rain


## Is the rain bed audible? (test hook)
func is_rain_active() -> bool:
	return _rain_active


## Is the snow bed audible? (test hook)
func is_snow_active() -> bool:
	return _snow_active


## Delve-biome ambience layer: crossfade the biome's own bed (delve_grass /
## delve_snow / delve_aether) over the region bed while underground. Unknown
## or empty keys fade the layer silent, letting the region bed carry on.
func set_delve_bed(key: String) -> void:
	if _delve_player == null:
		return
	var stream: AudioStreamWAV = _beds.get(key)
	if stream == null:
		# Leave the region bed alone; kill the delve layer.
		if _crossfade_tween != null and _crossfade_tween.is_valid():
			_crossfade_tween.kill()
			_crossfade_tween = null
		_crossfade_tween = create_tween()
		_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_crossfade_tween.tween_property(_delve_player, "volume_db", -80.0, 1.2)
		return
	_delve_player.stream = stream
	if not _delve_player.playing:
		_delve_player.play()
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
		_crossfade_tween = null
	_crossfade_tween = create_tween()
	_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_crossfade_tween.tween_property(_delve_player, "volume_db", BED_WILDS_DB, 1.2)


## The current delve-bed key (test hook). "" = silent/off.
func get_delve_bed_key() -> String:
	if _delve_player == null or _delve_player.volume_db < -40.0:
		return ""
	for key in [KEY_DELVE_GRASS, KEY_DELVE_SNOW, KEY_DELVE_AETHER]:
		if _delve_player.stream == _beds.get(key):
			return key
	return ""


## Current bed key (test hook): "safe*" | "wilds" | "ash" | "fen".
func get_current_bed_key() -> String:
	return _current_bed_key


## The bed stream for a key (test hook). Null for unknown keys.
func get_bed_stream(key: String) -> AudioStreamWAV:
	return _beds.get(key)


## The distant-call layer for a wilds key (test hook). Null for safe/unknown.
func get_call_layer(key: String) -> AudioStreamWAV:
	return _call_layers.get(key)


## Resolve which bed key a region maps to.
func _bed_key_for(region_id: String) -> String:
	if RegionData.has_region(region_id) and RegionData.is_safe_zone(region_id):
		match region_id:
			"stonewarren":
				return KEY_SAFE_STONEWARREN
			"emberhold":
				return KEY_SAFE_EMBERHOLD
			"mirrorfen":
				return KEY_SAFE_MIRRORFEN
			"kitehollow":
				return KEY_SAFE_KITEHOLLOW
			"voltspire":
				return KEY_SAFE_VOLTSPIRE
			"dawnvault":
				return KEY_SAFE_DAWNVAULT
			_:
				return KEY_SAFE
	match region_id:
		"ash_reaches":
			return KEY_ASH
		"root_fen":
			return KEY_FEN
		"aetherfall":
			return KEY_AETHERFALL
		_:
			return KEY_WILDS


func _db_for(key: String) -> float:
	match key:
		KEY_ASH:
			return BED_ASH_DB
		KEY_FEN:
			return BED_FEN_DB
		KEY_AETHERFALL:
			return BED_WILDS_DB
		KEY_WILDS:
			return BED_WILDS_DB
		_:
			return BED_SAFE_DB


## Crossfade the ambient players toward a specific bed and set the distant-
## call layer for it. Swaps the incoming player's stream, then tweens the pair
## so the outgoing bed sinks while the incoming rises to its per-zone level.
func _set_bed_to(stream: AudioStreamWAV, target_db: float, key: String) -> void:
	var incoming: AudioStreamPlayer = _amb_b if _active == 0 else _amb_a
	var outgoing: AudioStreamPlayer = _amb_a if _active == 0 else _amb_b
	incoming.stream = stream
	if not incoming.playing:
		incoming.play()
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = create_tween()
	_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_crossfade_tween.parallel().tween_property(outgoing, "volume_db", -80.0, CROSSFADE_SECONDS)
	_crossfade_tween.parallel().tween_property(incoming, "volume_db", target_db, CROSSFADE_SECONDS)
	_active = 0 if incoming == _amb_a else 1

	# Distant-call layer: wilds zones drift calls in, safe zones fall silent.
	if key in WILDS_KEYS and _layer_player != null:
		_layer_player.stream = _call_layers.get(key, _call_layers[KEY_WILDS])
		_layer_player.volume_db = _call_db_for(key)
		if not _layer_player.playing:
			_layer_player.play()
	elif _layer_player != null:
		_layer_player.volume_db = -80.0


func _call_db_for(key: String) -> float:
	match key:
		KEY_ASH:
			return CALL_ASH_DB
		KEY_FEN:
			return CALL_FEN_DB
		_:
			return CALL_WILDS_DB


## Build a looping ambient bed from a per-key spec. A 0..1 amplitude envelope
## over the whole loop makes the seam inaudible. See the header for the
## per-region design; `lap_rate` adds the lapping wobble (water), `beat_rate`
## the detuned-pair beating (darkness), `lp_alpha` a one-pole lowpass (muffle).
func _build_bed(key: String) -> AudioStreamWAV:
	var frames := int(MIX_RATE * BED_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var partials: Array
	var lfo_rate := 0.4
	var beat_rate := 0.0
	var beat_depth := 0.0
	var lap_rate := 0.0
	var lp_alpha := 0.0
	var gain := 0.9
	match key:
		KEY_SAFE, KEY_SAFE_STONEWARREN:
			partials = [
				{"f": 110.0,  "a": 0.40},   # A2 — root
				{"f": 164.81, "a": 0.26},   # E3 — fifth
				{"f": 220.0,  "a": 0.16},   # A3 — octave shimmer
			]
		KEY_SAFE_EMBERHOLD:
			# Pyre-warm: low D-rooted warmth, slow ember pulse, smoke shimmer.
			partials = [
				{"f": 73.42,  "a": 0.42},   # D2 — warm root
				{"f": 110.0,  "a": 0.25},   # A2 — fifth
				{"f": 146.83, "a": 0.16},   # D3 — octave
				{"f": 293.66, "a": 0.06},   # D4 — faint ember shimmer
			]
			lfo_rate = 0.3
			beat_rate = 3.1
			beat_depth = 0.08
		KEY_AETHERFALL:
			# Bright pastoral valley: airy A-major with a high shimmer and a
			# slow breeze lap — reads open and explorable, unlike the ash/fen.
			partials = [
				{"f": 110.0,  "a": 0.30},   # A2 — root
				{"f": 164.81, "a": 0.20},   # E3 — fifth
				{"f": 220.0,  "a": 0.12},   # A3 — octave
				{"f": 440.0,  "a": 0.05},   # A4 — airy shimmer
				{"f": 659.26, "a": 0.03},   # E5 — faint sparkle
			]
			lfo_rate = 0.55
			lap_rate = 0.12
		KEY_SAFE_MIRRORFEN:
			# Watery: low lapping drone, no muffle (calm surface, not the mire).
			partials = [
				{"f": 82.41,  "a": 0.38},   # E2 — root
				{"f": 123.47, "a": 0.22},   # B2 — fifth
				{"f": 164.81, "a": 0.12},   # E3 — ripple
			]
			lfo_rate = 0.2
			lap_rate = 0.9
		KEY_SAFE_KITEHOLLOW:
			# Airy: light, high, fluttering — open sky.
			partials = [
				{"f": 220.0,  "a": 0.22},   # A3
				{"f": 329.63, "a": 0.14},   # E4
				{"f": 440.0,  "a": 0.06},   # A4 — high shimmer
			]
			lfo_rate = 0.55
		KEY_SAFE_VOLTSPIRE:
			# Electric hum: 60 Hz mains stack with a subtle tremolo.
			partials = [
				{"f": 60.0,   "a": 0.35},   # 60 Hz — mains hum
				{"f": 120.0,  "a": 0.28},   # 2nd harmonic
				{"f": 180.0,  "a": 0.20},   # 3rd harmonic
				{"f": 240.0,  "a": 0.10},   # 4th harmonic
			]
			lfo_rate = 0.5
			beat_rate = 8.0
			beat_depth = 0.12
		KEY_SAFE_DAWNVAULT:
			# Luminous: bright C-major shimmer in the upper register.
			partials = [
				{"f": 261.63, "a": 0.30},   # C4 — root
				{"f": 329.63, "a": 0.22},   # E4 — third
				{"f": 392.0,  "a": 0.16},   # G4 — fifth
				{"f": 523.25, "a": 0.08},   # C5 — sparkle
			]
			lfo_rate = 0.45
		KEY_WILDS:
			partials = [
				{"f": 82.41,  "a": 0.42},   # E2 — low root
				{"f": 87.31,  "a": 0.24},   # F2 — detuned beating
				{"f": 123.47, "a": 0.14},   # B2 — minor colour
			]
			lfo_rate = 0.25
			beat_rate = 4.9
			beat_depth = 0.15
		KEY_ASH:
			# Harsher: root + detuned neighbour + tritone, deeper/faster beating.
			partials = [
				{"f": 73.42,  "a": 0.40},   # D2 — low root
				{"f": 77.78,  "a": 0.30},   # D#2 — strong detune beating
				{"f": 116.54, "a": 0.20},   # Bb2 — tritone against D2
			]
			lfo_rate = 0.35
			beat_rate = 6.3
			beat_depth = 0.30
			gain = 0.95
		KEY_FEN:
			# Muffled: only sub-100 Hz partials, lapping wobble, strong lowpass.
			partials = [
				{"f": 73.42, "a": 0.45},    # D2 — low root
				{"f": 98.0,  "a": 0.20},    # G2 — low fifth
			]
			lfo_rate = 0.15
			lap_rate = 1.1
			gain = 0.85
			lp_alpha = 0.12
		KEY_RAIN:
			# Rain: dense high-pitched noise-like patter — many partials with a
			# fast LFO flicker, band-passed feel (no low drone; reads as weather
			# on top of the region bed, not a new region).
			partials = [
				{"f": 920.0, "a": 0.16},
				{"f": 1310.0, "a": 0.14},
				{"f": 1680.0, "a": 0.10},
				{"f": 2140.0, "a": 0.07},
				{"f": 860.0, "a": 0.12},
			]
			lfo_rate = 9.0
			beat_rate = 0.0
			gain = 0.7
		KEY_SNOW:
			# Snow: muffled, slow wind — a few low partials under a slow LFO
			# and a strong lowpass. Reads as cold stillness layered over the
			# region bed, distinct from rain's high patter.
			partials = [
				{"f": 130.0, "a": 0.22},
				{"f": 205.0, "a": 0.12},
				{"f": 320.0, "a": 0.05},
			]
			lfo_rate = 0.35
			beat_rate = 0.0
			gain = 0.65
			lp_alpha = 0.18
		KEY_DELVE_GRASS:
			# Grass-rustle: soft mid rustle — close partials with a lively
			# fast LFO, low volume. "The earth is alive here."
			partials = [
				{"f": 180.0, "a": 0.2},
				{"f": 262.0, "a": 0.14},
				{"f": 340.0, "a": 0.08},
				{"f": 95.0, "a": 0.16},
			]
			lfo_rate = 1.6
			beat_rate = 0.0
			gain = 0.6
		KEY_DELVE_SNOW:
			# Frost-silence: sparse, thin high partials under a strong lowpass
			# at very low gain. "The earth here is cold and still."
			partials = [
				{"f": 392.0, "a": 0.08},
				{"f": 587.0, "a": 0.05},
				{"f": 880.0, "a": 0.03},
			]
			lfo_rate = 0.2
			beat_rate = 0.0
			gain = 0.4
			lp_alpha = 0.35
		KEY_DELVE_AETHER:
			# Root-hum: deep earth drone with a slow detuned beating and a hint
			# of the valley's amber shimmer — the underlayer's voice.
			partials = [
				{"f": 55.0,  "a": 0.4},
				{"f": 82.5,  "a": 0.26},
				{"f": 110.0, "a": 0.2},
				{"f": 220.0, "a": 0.06},
			]
			lfo_rate = 0.3
			beat_rate = 3.7
			beat_depth = 0.1
			gain = 0.75
			lp_alpha = 0.12
	var lp_state := 0.0
	for i in frames:
		var t := float(i) / float(MIX_RATE)
		var env: float = sin(PI * t / BED_SECONDS)          # 0 at both ends
		var lfo: float = 0.72 + 0.28 * sin(TAU * lfo_rate * t)
		var wave: float = 0.0
		for p in partials:
			wave += p["a"] * sin(TAU * p["f"] * t)
		if beat_rate > 0.0:
			wave *= (1.0 - beat_depth) + beat_depth * sin(TAU * beat_rate * t)
		if lap_rate > 0.0:
			wave *= 0.82 + 0.18 * sin(TAU * lap_rate * t)
		if lp_alpha > 0.0:
			lp_state += lp_alpha * (wave - lp_state)
			wave = lp_state
		var sample: float = clampf(wave * env * lfo * gain, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


## Build the distant-call layer for a wilds bed: isolated call/howl events
## with bell envelopes that start and end at 0, so they drift in and out over
## the 2 s loop and the seam stays inaudible. All events sit fully inside the
## loop (no event crosses t=0 or t=BED_SECONDS).
func _build_call_layer(key: String) -> AudioStreamWAV:
	var frames := int(MIX_RATE * BED_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var lp_state := 0.0
	for i in frames:
		var t := float(i) / float(MIX_RATE)
		var sample := 0.0
		match key:
			KEY_ASH:
				# Closer, more insistent: a wind gust + a distant shriek.
				sample += _call_event(t, 0.4, 0.5, 260.0, 420.0, 0.9)
				sample += _call_event(t, 1.15, 0.6, 520.0, 700.0, 0.7)
			KEY_FEN:
				# Farthest, sunk in the water: low gurgles, no high content.
				sample += _call_event(t, 0.5, 0.6, 95.0, 70.0, 0.8)
				sample += _call_event(t, 1.35, 0.5, 80.0, 92.0, 0.6)
			KEY_AETHERFALL:
				# Musical distant birdsong - sparse, bright trills on a falling
				# interval. The valley is wild but NOT hostile: no howls here.
				sample += _call_event(t, 0.4, 0.25, 880.0, 740.0, 0.35)
				sample += _call_event(t, 0.9, 0.2, 1046.0, 880.0, 0.28)
				sample += _call_event(t, 1.4, 0.3, 740.0, 660.0, 0.3)
			_:
				# Wind howls - drifting pitch, mid-distance.
				sample += _call_event(t, 0.45, 0.7, 180.0, 260.0, 0.9)
				sample += _call_event(t, 1.2, 0.55, 220.0, 300.0, 0.6)
		# Lowpass everything so the calls read as DISTANT, never foreground.
		lp_state += 0.07 * (sample - lp_state)
		var out: float = clampf(lp_state * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, int(out * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


## One distant call: a pitch-gliding sine under a bell envelope centred at
## `center` with half-width `width` (both in seconds), amplitude `amp`. The
## bell is 0 at its edges, so the event never clicks.
func _call_event(t: float, center: float, width: float, f0: float, f1: float, amp: float) -> float:
	var d: float = t - center
	if absf(d) > width:
		return 0.0
	var env: float = 0.5 + 0.5 * cos(PI * d / width)
	var k: float = (d + width) / (2.0 * width)   # 0..1 across the event
	var f: float = lerpf(f0, f1, k)
	return amp * env * sin(TAU * f * d)


## Build the gate-crossing gust: lowpassed noise swelling in and out over a
## rumble — reads as wind rushing through the gate. Fixed seed so it's
## deterministic (tests can rely on it existing, not on its sound).
func _build_gust() -> AudioStreamWAV:
	var frames := int(MIX_RATE * GUST_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260812
	var noise_state: float = 0.0
	for i in frames:
		var t := float(i) / float(MIX_RATE)
		# Swell in over ~0.35 s, hold, decay over the tail.
		var attack: float = clampf(t / 0.35, 0.0, 1.0)
		var release: float = clampf((GUST_SECONDS - t) / 0.55, 0.0, 1.0)
		var env: float = attack * release
		# One-pole lowpass on white noise => windy body.
		var white: float = rng.randf_range(-1.0, 1.0)
		noise_state = noise_state * 0.82 + white * 0.18
		var rumble: float = sin(TAU * 55.0 * t) * 0.22
		var sample: float = clampf((noise_state * 1.4 + rumble) * env * 0.95, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream
