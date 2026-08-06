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
## =============================================================================

@export var waypoint_id: String = "stonewarren_gate"
@export var lit_color: Color = Color(0.55, 0.32, 0.16)   # Terra ember by default

var _crystal: MeshInstance3D = null
var _light: OmniLight3D = null
var _mat: StandardMaterial3D = null
var _ft: FastTravel = null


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


## Light the beacon: registers the waypoint (persists via FastTravel/GameManager).
## Returns false for an unknown waypoint id.
func light_now() -> bool:
	var ok := _ft != null and _ft.discover_waypoint(waypoint_id)
	if ok:
		set_lit(true)
	return ok
