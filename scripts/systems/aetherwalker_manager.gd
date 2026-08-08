extends RefCounted
class_name AetherwalkerManager

# =============================================================================
# FEATURE 1 — WANDERING AETHERWALKERS ("echoes")
#
# While a player explores hostile-land zones, periodically surface a
# translucent, NON-INTERACTIVE echo of another real player's Moplet. The echo
# is pulled from a STALE snapshot via the §27.10 account backend
# (AccountManager.pull_snapshots) — there is NO live connection, NO chat, NO
# combat. The echo cannot be collided with or interacted with by construction.
#
# This module is the LOGIC/HOST layer only: it decides *when* an echo appears
# and *what data* it shows. The actual on-screen translucent sprite is a UI
# concern that consumes `spawn_echo()`'s returned AetherwalkerEcho. The
# guarantee flags below are the contract: any renderer must honour
# `interactive = false` and `collision_layer = 0`.
#
# Frequency is deliberately capped so sightings feel special, not spammy:
#   - a minimum cooldown between sightings (~10 min of exploration)
#   - an optional max concurrent echoes on screen
# =============================================================================

const DEFAULT_SIGHTING_INTERVAL_SEC := 600.0   # ~10 minutes of exploration
const DEFAULT_MAX_CONCURRENT := 1

# Source of other-player snapshots. Either an AccountManager instance, or any
# duck-typed object exposing pull_snapshots(self_id, limit) -> Array[Dictionary]
# (and optionally record_presence). Tests inject a lightweight stand-in.
var snapshot_source: Variant = null
var self_id: String = ""

var _explore_time := 0.0          # accumulated seconds of hostile-zone exploration
var _since_last := 0.0            # time since last sighting
var _active: int = 0              # concurrent echoes currently shown


## Feed exploration delta (seconds) spent in a hostile-land zone. Returns an
## AetherwalkerEcho to spawn this tick, or null if none should appear.
func update_exploration(delta_sec: float) -> Variant:
	_explore_time += delta_sec
	_since_last += delta_sec
	return _maybe_spawn()


func _maybe_spawn() -> Variant:
	if _active >= DEFAULT_MAX_CONCURRENT:
		return null
	if _since_last < DEFAULT_SIGHTING_INTERVAL_SEC:
		return null
	var snap = _pull_one()
	if snap == null:
		return null
	_since_last = 0.0
	_active += 1
	var echo := AetherwalkerEcho.new()
	echo.apply_snapshot(snap)
	return echo


## Called by the host when an echo's on-screen lifetime ends, so the cap frees.
func echo_dismissed() -> void:
	_active = maxi(0, _active - 1)


## Force a sighting regardless of cooldown (used by tests / scripted events).
func force_spawn() -> Variant:
	var snap = _pull_one()
	if snap == null:
		return null
	_active += 1
	var echo := AetherwalkerEcho.new()
	echo.apply_snapshot(snap)
	return echo


## Record THIS player's presence into the snapshot pool (call when profile saves).
func record_own_presence(profile_dict: Dictionary, anim: String = "idle", now_ms: int = 0) -> void:
	if snapshot_source != null and snapshot_source.has_method("record_presence"):
		snapshot_source.record_presence(profile_dict, anim, now_ms)


func _pull_one() -> Variant:
	if snapshot_source == null or not snapshot_source.has_method("pull_snapshots"):
		return null
	var snaps: Array = snapshot_source.pull_snapshots(self_id, 1)
	if snaps.is_empty():
		return null
	return snaps[0]


# =============================================================================
# AetherwalkerEcho — the immutable, non-interactive echo record.
#
# Hard guarantees (asserted in tests):
#   - interactive is ALWAYS false (no chat, no menu, no click)
#   - collision_layer is ALWAYS 0 (cannot be touched/collided)
#   - only cosmetics + idle/walk anim are present (no combat stats, no inventory)
# =============================================================================
class AetherwalkerEcho:
	extends RefCounted
	var player_id: String = ""
	var display_name: String = ""
	var cosmetics: Dictionary = {}
	var anim: String = "idle"
	var recorded_at_ms: int = 0

	# GUARANTEE FLAGS — read-only contract for any renderer.
	var interactive: bool = false
	var collision_layer: int = 0

	func apply_snapshot(snap: Variant) -> void:
		# Accept either a PlayerSnapshot or a raw dict.
		var d: Dictionary = {}
		if snap is Dictionary:
			d = snap
		elif snap != null and snap.has_method("to_dict"):
			d = snap.to_dict()
		player_id = d.get("player_id", "")
		display_name = d.get("display_name", "Aetherwalker")
		cosmetics = d.get("cosmetics", {}).duplicate()
		anim = d.get("anim", "idle")
		recorded_at_ms = int(d.get("recorded_at_ms", 0))
		# Re-assert guarantees even if the source dict tried to lie.
		interactive = false
		collision_layer = 0

	## The only anims an echo may show. Anything else is forced to idle.
	func allowed_anim() -> String:
		return "idle" if anim != "walk" else "walk"

	## Expose a read-only summary for rendering (never includes mutable refs).
	func to_dict() -> Dictionary:
		return {
			"player_id": player_id,
			"display_name": display_name,
			"cosmetics": cosmetics.duplicate(),
			"anim": allowed_anim(),
			"recorded_at_ms": recorded_at_ms,
			"interactive": false,
			"collision_layer": 0,
		}
