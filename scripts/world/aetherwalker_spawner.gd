extends Node3D
class_name AetherwalkerSpawner

# =============================================================================
# WANDERING AETHERWALKER — HOST SPAWNER (Feature 1, UI/placement pass)
#
# Lives inside a 3D world stage. Each frame, if the player is in a HOSTILE-LAND
# zone (safe_zone == false per RegionData), it feeds exploration delta into the
# AetherwalkerManager. When the manager decides a sighting is due it spawns an
# AetherwalkerEcho3D node near the player and starts its lifetime timer; on
# expiry it frees the node AND tells the manager echo_dismissed() so the
# concurrent cap releases.
#
# This keeps the no-live-connection contract: the manager only ever PULLS a
# stale snapshot via the §27.10 backend. The spawner never opens a network
# connection of its own — it just turns the manager's records into nodes.
#
# Determinism hooks (region_of / player_pos / now) are injectable so tests can
# drive sightings without the real world clock or a real player node.
# =============================================================================

const AetherwalkerManager = preload("res://scripts/systems/aetherwalker_manager.gd")
const AetherwalkerEcho3D = preload("res://scripts/world/aetherwalker_echo_3d.gd")
const RegionData = preload("res://scripts/systems/region_data.gd")

## The ranking/presence manager. Caller injects one wired to the §27.10
## backend (AccountManager), or a test double exposing pull_snapshots().
var manager: RefCounted = null

## Where to parent spawned echo nodes (a 3D stage). Defaults to the spawner's
## own parent at first spawn if unset.
var spawn_root: Node3D = null

## Injectable region lookup — returns the current region id string. Defaults to
## reading the live GameManager's region. Tests pass a closure.
var region_provider: Callable = Callable()

## Injectable player position — returns a Vector3 spawn anchor. Defaults to the
## spawner's own position. Tests pass a closure.
var player_pos_provider: Callable = Callable()

var _active_echo: Node3D = null


func _ready() -> void:
	if manager == null:
		manager = AetherwalkerManager.new()
		_wire_account_source()
		_record_own_presence()


## Push THIS player's presence into the snapshot pool so other players can see
## this player's echo. Called once on spawn (the host re-records on profile save
## in a full build). No-op when no backend is wired.
func _record_own_presence() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var am = nm.get_account_manager() if nm.has_method("get_account_manager") else null
	if am == null:
		return
	var prof = nm.local_profile
	if prof == null:
		return
	if am.profile == null:
		am.start_guest(prof)
	manager.record_own_presence(prof.to_dict() if prof.has_method("to_dict") else {}, "idle", 0)


## Wire the manager to the live §27.10 backend. The AccountManager is owned by
## NetworkManager (an autoload) and backed by MockAccountBackend; resolve it here
## so real players' presence snapshots actually feed the echo spawner in a live
## session. If it is absent (headless/test with an injected manager) we keep the
## caller-supplied manager unchanged.
func _wire_account_source() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("get_account_manager"):
		var am = nm.get_account_manager()
		if am != null:
			manager.snapshot_source = am
			if am.profile != null:
				manager.self_id = am.profile.account_id if am.profile.account_id != "" else am.profile.id
	elif nm != null and nm.local_profile != null and nm.local_profile.id != "":
		# Fallback: still exclude self using the network profile id.
		manager.self_id = nm.local_profile.id


func _current_region() -> String:
	if region_provider.is_valid():
		return str(region_provider.call())
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_current_region_id"):
		return str(gm.get_current_region_id())
	return ""


func _player_pos() -> Vector3:
	if player_pos_provider.is_valid():
		return player_pos_provider.call() as Vector3
	return global_position


## True only inside hostile-land zones (the spec wording). Safe hubs (nations,
## included) must NOT trigger sightings.
func is_hostile(region_id: String) -> bool:
	if region_id == "":
		return false
	return not RegionData.is_safe_zone(region_id)


## Drive the spawner. `delta` is seconds spent in the current zone. Safe to call
## every frame; it no-ops outside hostile zones and while an echo is active.
func tick(delta: float) -> void:
	if manager == null:
		return
	var region: String = _current_region()
	if not is_hostile(region):
		return
	var echo = manager.update_exploration(delta)
	if echo != null:
		_spawn_echo(echo)


## Spawn the visual node from a manager echo record. If one is already active it
## is replaced (the manager's concurrent cap normally prevents this).
func _spawn_echo(echo: RefCounted) -> void:
	if _active_echo != null and is_instance_valid(_active_echo):
		_active_echo.queue_free()
	var node = AetherwalkerEcho3D.new()
	var anchor: Vector3 = _player_pos() + Vector3(randf_range(-3.0, 3.0), 0, randf_range(3.0, 6.0))
	node.global_position = anchor
	node.apply_echo(echo)
	var root: Node3D = spawn_root if spawn_root != null else (get_parent() as Node3D)
	if root != null:
		root.add_child(node)
		_active_echo = node
		# Free + release the cap when the node's lifetime ends.
		node.tree_exited.connect(_on_echo_gone, CONNECT_ONE_SHOT)


func _on_echo_gone() -> void:
	_active_echo = null
	if manager != null:
		manager.echo_dismissed()


## Record the local player's presence so OTHERS can see THIS player's echo.
## Call when the profile saves (host responsibility). Forwards to the manager.
func record_own_presence(profile_dict: Dictionary, anim: String = "idle", now_ms: int = 0) -> void:
	if manager != null:
		manager.record_own_presence(profile_dict, anim, now_ms)


## Force a sighting regardless of cooldown (tests / scripted events).
func force_spawn() -> Node3D:
	if manager == null:
		return null
	var echo = manager.force_spawn()
	if echo != null:
		_spawn_echo(echo)
		return _active_echo
	return null


## Clear any live echo (e.g. on leaving a hostile zone).
func clear_echo() -> void:
	if _active_echo != null and is_instance_valid(_active_echo):
		_active_echo.queue_free()
	_active_echo = null
