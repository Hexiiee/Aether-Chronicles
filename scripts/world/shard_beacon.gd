extends Node3D
class_name ShardBeacon

## =============================================================================
## SHARD BEACON — fast-travel waypoint object (Genshin-style teleport anchor)
##
## Dropped into any nation hub. Reads its lit/unlit state from the persistent
## fast-travel discovery flag, so the visual always matches save data. Lighting
## it calls FastTravel.discover_waypoint(waypoint_id), which is what makes the
## beacon selectable in the fast-travel map later.
##
## Reusable: every nation sets `waypoint_id` to its registered WaypointRegistry
## id. No per-nation code required.
##
## Fast-travel *wiring itself* (the map UI + teleport action) is a separate,
## already-existing system (FastTravel / WaypointRegistry). This node only owns
## the physical beacon object and its lit state. See the build report.
##
## PHASE 1 — DELVE VIGOR OFFERING: the first time the player lights THIS
## beacon, the shared Vigor pool's MAX grows by VIGOR_OFFERING. One offering
## per waypoint (`beacon_vigor_offering_<waypoint_id>` player flag), so every
## nation hub holds a soft Vigor upgrade. The flag rides the unified save
## envelope (player flags) and the granted bonus already persists in the
## envelope's "vigor": {current, max_bonus} state — no new save wiring, the
## offering is exactly as durable as the pool itself.
## =============================================================================

@export var waypoint_id: String = "stonewarren_gate"
@export var lit_color: Color = Color(0.55, 0.32, 0.16)   # Terra ember by default

signal vigor_offering_granted(amount: float, new_max: float)

## Max-Vigor growth per beacon (canon: Shard Beacon offerings grow max Vigor).
const VIGOR_OFFERING := 25.0
const OFFERING_FLAG_PREFIX := "beacon_vigor_offering_"

var _crystal: MeshInstance3D = null
var _light: OmniLight3D = null
var _mat: StandardMaterial3D = null
var _ft: FastTravel = null


## Resolve the GameManager autoload safely (same pattern as FastTravel).
static func _gm() -> Object:
	var tree := Engine.get_main_loop()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameManager")
	return null


func _ready() -> void:
	_ft = FastTravel.new()
	_build()
	refresh()


func _build() -> void:
	_crystal = MeshInstance3D.new()
	_crystal.name = "Crystal"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.34
	cyl.height = 1.5
	_crystal.mesh = cyl
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crystal.material_override = _mat
	add_child(_crystal)

	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.position = Vector3(0, 1.0, 0)
	add_child(_light)

	var ped := MeshInstance3D.new()
	ped.name = "Pedestal"
	var box := CylinderMesh.new()
	box.top_radius = 0.55
	box.bottom_radius = 0.75
	box.height = 0.4
	ped.mesh = box
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.34, 0.29, 0.24)
	ped_mat.roughness = 0.9
	ped.material_override = ped_mat
	ped.position = Vector3(0, -0.8, 0)
	add_child(ped)


## Sync the visual to the persistent discovery flag.
func refresh() -> void:
	set_lit(_ft != null and _ft.is_discovered(waypoint_id))


## Whether this beacon's waypoint has been discovered (persisted). Safe when
## the GameManager autoload is absent (bare unit tests) — returns false.
func is_lit() -> bool:
	if _gm() == null:
		return false
	return _ft != null and _ft.is_discovered(waypoint_id)


func set_lit(lit: bool) -> void:
	if _mat == null:
		return
	if lit:
		_mat.albedo_color = Color(lit_color.r, lit_color.g, lit_color.b, 0.85)
		_mat.emission = lit_color
		_mat.emission_enabled = true
		_mat.emission_energy_multiplier = 2.6
		if _light:
			_light.light_color = lit_color
			_light.light_energy = 2.6
			_light.omni_range = 6.5
	else:
		_mat.albedo_color = Color(0.30, 0.30, 0.33, 0.5)
		_mat.emission_enabled = false
		if _light:
			_light.light_energy = 0.0


## Light the beacon: registers the waypoint (persists via FastTravel/GameManager)
## and grants the one-time Vigor offering on first discovery. Returns false for
## an unknown waypoint id.
func light_now() -> bool:
	var ok := _ft != null and _ft.discover_waypoint(waypoint_id)
	if ok:
		set_lit(true)
		offer_vigor_bonus()
	return ok


## The one-time max-Vigor offering for this beacon (no-op once granted).
## Public so tests / future menu flows can invoke it directly; skipped when the
## GameManager autoload is absent (bare unit tests).The flag and the granted
## bonus both persist through the unified save envelope.
func offer_vigor_bonus() -> void:
	var gm := _gm()
	if gm == null or not gm.has_method("grant_vigor_max_bonus"):
		return
	var flag := OFFERING_FLAG_PREFIX + waypoint_id
	if gm.get_player_flag(flag, false):
		return
	gm.set_player_flag(flag, true)
	gm.grant_vigor_max_bonus(VIGOR_OFFERING)
	var new_max := VIGOR_OFFERING
	if gm.get("vigor") != null:
		new_max = float(gm.vigor.effective_max())
	vigor_offering_granted.emit(VIGOR_OFFERING, new_max)


## Whether this beacon's Vigor offering has already been collected.
func is_vigor_offering_claimed() -> bool:
	var gm := _gm()
	if gm == null:
		return false
	return gm.get_player_flag(OFFERING_FLAG_PREFIX + waypoint_id, false)
