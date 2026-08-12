extends Node

## =============================================================================
## AUDIO MANAGER — minimal region-ambient system (rebuilt 2026-08-12).
##
## Scope (per the approved wall pass): a region-ambient crossfade driven by
## WorldManager.region_entered (one SAFE bed for nations, one WILDS bed for the
## hunting grounds), plus a single procedural "gust" one-shot for gate
## crossings. No audio assets: both beds and the gust are synthesised at
## runtime as AudioStreamWAV, reusing the exact pattern proven in the main
## menu's hover sting (main_menu.gd `_build_hover_sting`). Headless-safe: all
## nodes are created defensively and every public call null-guards, so test
## suites (which never drive audio) can't crash on a missing audio device.
## =============================================================================

const MIX_RATE := 22050
const BED_SECONDS := 2.0                 # loop length; 0..end envelope => seamless
const CROSSFADE_SECONDS := 1.4
const BED_SAFE_DB := -20.0
const BED_WILDS_DB := -18.0
const GUST_SECONDS := 1.4

var _bed_safe: AudioStreamWAV = null
var _bed_wilds: AudioStreamWAV = null
var _gust: AudioStreamWAV = null

var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _active: int = 0                     # 0 = player A, 1 = player B
var _gust_player: AudioStreamPlayer = null
var _crossfade_tween: Tween = null
var _current_is_safe: bool = false


func _ready() -> void:
	_bed_safe = _build_bed(true)
	_bed_wilds = _build_bed(false)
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

	# Start the safe bed quietly so _set_bed can crossfade from a real source.
	_current_is_safe = true
	_amb_a.volume_db = BED_SAFE_DB
	_amb_a.play()
	_amb_b.play()


## Switch the ambient bed to match a region. Safe zones (nations) get the warm
## bed, hostile zones (wilds) the darker one. Same-bed calls are no-ops; the
## crossfade tweens the two players against each other. RegionData is a plain
## Resource with statics, so unknown ids fall back to hostile (safer to under-
## announce danger than to loop the warm bed into a hunting ground).
func set_ambient(region_id: String) -> void:
	var safe := RegionData.has_region(region_id) and RegionData.is_safe_zone(region_id)
	if safe == _current_is_safe:
		return
	_current_is_safe = safe
	_set_bed(safe)


## Play the one-shot gate-crossing gust.
func play_gust() -> void:
	if _gust_player == null:
		return
	_gust_player.stop()
	_gust_player.play()


## Current ambient-bed state (test hook): true = safe bed, false = wilds bed.
func is_safe_bed_active() -> bool:
	return _current_is_safe


## Crossfade the ambient players toward the requested bed.
func _set_bed(safe: bool) -> void:
	var incoming: AudioStreamPlayer = _amb_a if safe else _amb_b
	var outgoing: AudioStreamPlayer = _amb_b if safe else _amb_a
	var target_db: float = BED_SAFE_DB if safe else BED_WILDS_DB
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = create_tween()
	_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_crossfade_tween.parallel().tween_property(outgoing, "volume_db", -80.0, CROSSFADE_SECONDS)
	_crossfade_tween.parallel().tween_property(incoming, "volume_db", target_db, CROSSFADE_SECONDS)


## Build a looping ambient bed. Warm two-octave drone for safe zones; darker,
## detuned drone with a slow beating for the wilds. A 0..1 amplitude envelope
## over the whole loop makes the seam inaudible.
func _build_bed(safe: bool) -> AudioStreamWAV:
	var frames := int(MIX_RATE * BED_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var partials: Array
	if safe:
		partials = [
			{"f": 110.0,  "a": 0.40},   # A2 — root
			{"f": 164.81, "a": 0.26},   # E3 — fifth
			{"f": 220.0,  "a": 0.16},   # A3 — octave shimmer
		]
	else:
		partials = [
			{"f": 82.41,  "a": 0.42},   # E2 — low root
			{"f": 87.31,  "a": 0.24},   # F2 — detuned beating
			{"f": 123.47, "a": 0.14},   # B2 — minor colour
		]
	var lfo_rate := 0.4 if safe else 0.25
	for i in frames:
		var t := float(i) / float(MIX_RATE)
		var env: float = sin(PI * t / BED_SECONDS)          # 0 at both ends
		var lfo: float = 0.72 + 0.28 * sin(TAU * lfo_rate * t)
		var wave: float = 0.0
		for p in partials:
			wave += p["a"] * sin(TAU * p["f"] * t)
		if not safe:
			# Slight amplitude wobble from the detuned pair beating.
			wave *= 0.85 + 0.15 * sin(TAU * 4.9 * t)
		var sample: float = clampf(wave * env * lfo * 0.9, -1.0, 1.0)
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
