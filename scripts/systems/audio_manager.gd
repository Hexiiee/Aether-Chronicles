extends Node

## =============================================================================
## AUDIO MANAGER — per-region ambient system (rebuilt 2026-08-12, 4-bed pass).
##
## Region-ambient crossfade driven by WorldManager.region_entered. Each region
## class gets its own looping bed so the wilds stop sounding interchangeable:
##   * SAFE      — nations: warm two-octave A-major drone (A2/E3/A3 shimmer).
##   * WILDS     — hollow_wilds: dark detuned E2/F2/B2 drone with slow beating.
##   * ASH       — ash_reaches: harsher — stronger detune beating + a tritone
##                 (Bb2), louder and faster — reads as the breach scar's land.
##   * FEN       — root_fen: wetter and MUFFLED — only sub-100 Hz partials with
##                 a slow lapping amplitude wobble, mixed quieter.
## Plus a single procedural "gust" one-shot for gate crossings. No audio
## assets: every bed and the gust are synthesised at runtime as AudioStreamWAV,
## reusing the exact pattern proven in the main menu's hover sting (main_menu.gd
## `_build_hover_sting`). Headless-safe: all nodes are created defensively and
## every public call null-guards, so test suites (which never drive audio)
## can't crash on a missing audio device.
## =============================================================================

const MIX_RATE := 22050
const BED_SECONDS := 2.0                 # loop length; 0..end envelope => seamless
const CROSSFADE_SECONDS := 1.4
const BED_SAFE_DB := -20.0
const BED_WILDS_DB := -18.0
const BED_ASH_DB := -14.0                # harsher — more presence, louder
const BED_FEN_DB := -24.0                # muffled — quieter, sunk in the mire
const GUST_SECONDS := 1.4

## Bed keys used by _bed_key_for / _db_for / _bed_for. "safe" is the only warm
## bed; every wilds zone has its own signature so no two hunting grounds loop
## the same drone.
const KEY_SAFE := "safe"
const KEY_WILDS := "wilds"
const KEY_ASH := "ash"
const KEY_FEN := "fen"

var _bed_safe: AudioStreamWAV = null
var _bed_wilds: AudioStreamWAV = null
var _bed_ash: AudioStreamWAV = null
var _bed_fen: AudioStreamWAV = null
var _gust: AudioStreamWAV = null

var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _active: int = 0                     # 0 = player A is the audible bed, 1 = B
var _gust_player: AudioStreamPlayer = null
var _crossfade_tween: Tween = null
var _current_bed_key: String = KEY_SAFE


func _ready() -> void:
	_bed_safe = _build_bed(KEY_SAFE)
	_bed_wilds = _build_bed(KEY_WILDS)
	_bed_ash = _build_bed(KEY_ASH)
	_bed_fen = _build_bed(KEY_FEN)
	_gust = _build_gust()

	_amb_a = AudioStreamPlayer.new()
	_amb_a.name = "AmbientA"
	_amb_a.stream = _bed_safe
	_amb_a.volume_db = -80.0
	add_child(_amb_a)
	_amb_b = AudioStreamPlayer.new()
	_amb_b.name = "AmbientB"
	_amb_b.stream = _bed_wilds
	_amb_b.volume_db = -80.0
	add_child(_amb_b)
	_gust_player = AudioStreamPlayer.new()
	_gust_player.name = "Gust"
	_gust_player.stream = _gust
	_gust_player.volume_db = -12.0
	add_child(_gust_player)

	# Start the safe bed audible so a crossfade always has a real source.
	_current_bed_key = KEY_SAFE
	_active = 0
	_amb_a.volume_db = BED_SAFE_DB
	_amb_a.play()
	_amb_b.play()


## Switch the ambient bed to match a region. Safe zones (nations) get the warm
## bed; each wilds zone gets its own signature (see the header). Same-bed calls
## are no-ops; the crossfade swaps the incoming player's stream then tweens the
## two players against each other. RegionData is a plain Resource with statics,
## so unknown ids fall back to the shared wilds bed (safer to under-announce
## danger than to loop the warm bed into a hunting ground).
func set_ambient(region_id: String) -> void:
	var key := _bed_key_for(region_id)
	if key == _current_bed_key:
		return
	_current_bed_key = key
	_set_bed_to(_bed_for(key), _db_for(key))


## Play the one-shot gate-crossing gust.
func play_gust() -> void:
	if _gust_player == null:
		return
	_gust_player.stop()
	_gust_player.play()


## Current ambient-bed state (test hook): true = the warm safe bed is audible.
## Back-compat with the 2-bed version — every wilds zone (incl. ash/fen) is
## still "not safe", so suites asserting safe-vs-hostile keep working.
func is_safe_bed_active() -> bool:
	return _current_bed_key == KEY_SAFE


## Current bed key (test hook): "safe" | "wilds" | "ash" | "fen".
func get_current_bed_key() -> String:
	return _current_bed_key


## Resolve which bed key a region maps to. Safe zones -> safe; the two flavored
## wilds zones -> their own beds; everything else hostile -> the shared wilds.
func _bed_key_for(region_id: String) -> String:
	if RegionData.has_region(region_id) and RegionData.is_safe_zone(region_id):
		return KEY_SAFE
	match region_id:
		"ash_reaches":
			return KEY_ASH
		"root_fen":
			return KEY_FEN
		_:
			return KEY_WILDS


func _db_for(key: String) -> float:
	match key:
		KEY_SAFE:
			return BED_SAFE_DB
		KEY_ASH:
			return BED_ASH_DB
		KEY_FEN:
			return BED_FEN_DB
		_:
			return BED_WILDS_DB


func _bed_for(key: String) -> AudioStreamWAV:
	match key:
		KEY_SAFE:
			return _bed_safe
		KEY_ASH:
			return _bed_ash
		KEY_FEN:
			return _bed_fen
		_:
			return _bed_wilds


## Crossfade the ambient players toward a specific bed: swap the incoming
## player's stream, then tween the pair so the outgoing bed sinks to silence
## while the incoming rises to its per-zone level.
func _set_bed_to(stream: AudioStreamWAV, target_db: float) -> void:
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


## Build a looping ambient bed from a per-key spec. A 0..1 amplitude envelope
## over the whole loop makes the seam inaudible. The four signatures:
##   safe — consonant major drone, gentle LFO.
##   wilds — dark minor-ish drone with a slow detuned beating.
##   ash — the harshest: a tritone + fast, deep beating, no clean fifth.
##   fen — muffled: only sub-100 Hz partials with a slow lapping wobble.
func _build_bed(key: String) -> AudioStreamWAV:
	var frames := int(MIX_RATE * BED_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var partials: Array
	var lfo_rate := 0.4
	var beat_rate := 0.0
	var beat_depth := 0.0
	var gain := 0.9
	# One-pole lowpass coefficient (0 = no filter). The fen bed gets a strong
	# lowpass so it is genuinely MUFFLED, not just quieter — the wet, sunk-in-
	# the-mire read.
	var lp_alpha := 0.0
	match key:
		KEY_SAFE:
			partials = [
				{"f": 110.0,  "a": 0.40},   # A2 — root
				{"f": 164.81, "a": 0.26},   # E3 — fifth
				{"f": 220.0,  "a": 0.16},   # A3 — octave shimmer
			]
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
			# Muffled: only sub-100 Hz partials, lapping amplitude wobble, plus
			# a strong lowpass so the bed is genuinely sunk in the mire.
			partials = [
				{"f": 73.42, "a": 0.45},    # D2 — low root
				{"f": 98.0,  "a": 0.20},    # G2 — low fifth
			]
			lfo_rate = 0.15
			gain = 0.85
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
			# Detuned-pair beating (darker for ash than the plain wilds).
			wave *= (1.0 - beat_depth) + beat_depth * sin(TAU * beat_rate * t)
		if key == KEY_FEN:
			# Water lapping: a second, slower wobble on top of the bed LFO.
			wave *= 0.82 + 0.18 * sin(TAU * 1.1 * t)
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
