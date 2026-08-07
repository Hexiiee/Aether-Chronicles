class_name PaperdollSlot3D
extends Node3D

## =============================================================================
## PAPERDOLL SLOT 3D  (Paperdoll §20.2 — worn-cosmetic renderer)
##
## A reusable node that renders ONE equipped paperdoll cosmetic for ONE slot
## (Head, Face, Ears, ...). It is attached to a character (the Aetherling
## protagonist) and:
##   • builds procedural geometry from a CosmeticData resource (no model assets),
##   • re-poses itself when the character switches between Upright (surface) and
##     Delve stances so the item never clips the ground while burrowing (§20.3).
##
## Head slot = first implementation / the TEMPLATE. Every later slot reuses this
## class unchanged; only the CosmeticData (mesh_type + anchor_offset) differs.
## =============================================================================

signal cosmetic_changed(cosmetic_id: String)

const CosmeticDataClass := preload("res://scripts/systems/cosmetic_slot_data.gd")

## Which paperdoll slot this node renders. Must match the WardrobeManager slot
## key (e.g. "Head", "Face", "Neck", ...). Set by the host before _ready.
@export var slot_name: String = "Head"

## Default cosmetic to show if the player has none equipped for this slot.
@export var default_cosmetic_id: String = ""

## Delve stance: when true the cosmetic adopts its buried pose (§20.3).
var is_delving: bool = false:
	set(value):
		is_delving = value
		_apply_pose()

var current_cosmetic_id: String = ""
var current_data = null

@onready var mesh_root: Node3D = $MeshRoot

## Built-in catalog: slot -> cosmetic_id -> CosmeticData. Head cosmetics are
## seeded here from the RewardManager theme table (§20.4 earnable by play).
## Other slots add their entries the same way as they are implemented.
static var CATALOG: Dictionary = {
	"Head": {
		"ember_circlet": _make("ember_circlet", "Head", "Emberforge Circlet", CosmeticDataClass.MeshType.CIRCLET, Color(0.9, 0.45, 0.15)),
		"gilded_halo": _make("gilded_halo", "Head", "Gilded Halo", CosmeticDataClass.MeshType.HALO, Color(1.0, 0.85, 0.3), Color(1.0, 0.9, 0.4), 1.5),
		"voidlight_diadem": _make("voidlight_diadem", "Head", "Voidlight DIadem", CosmeticDataClass.MeshType.DIadem, Color(0.7, 0.4, 1.0), Color(0.8, 0.5, 1.0), 2.0),
	},
	"Feet": {
		"mud_treader_boots": _make("mud_treader_boots", "Feet", "Mud-Treader Boots", CosmeticDataClass.MeshType.BOOTS, Color(0.73, 0.49, 0.33), Color(0.3, 0.18, 0.1), 0.0),
	}
}

static func get_catalog() -> Dictionary:
	return CATALOG

static func _make(id: String, slot: String, name: String, mesh: int, color: Color, emissive: Color = Color(0,0,0,1), emissive_energy: float = 0.0) -> Resource:
	var d := CosmeticDataClass.new()
	d.cosmetic_id = id
	d.slot = slot
	d.display_name = name
	d.mesh_type = mesh
	d.color = color
	d.emissive = emissive
	d.emissive_energy = emissive_energy
	return d


func _ready() -> void:
	if mesh_root == null:
		mesh_root = Node3D.new()
		mesh_root.name = "MeshRoot"
		add_child(mesh_root)
	# §13.3: a fresh Moplet starts bare. Only auto-equip if the host explicitly
	# sets a default_cosmetic_id; otherwise the slot renders nothing until the
	# player equips something via the Wardrobe (or a caller invokes equip()).
	if default_cosmetic_id != "":
		equip(default_cosmetic_id)


func _first_id_for_slot() -> String:
	var slot_dict: Dictionary = CATALOG.get(slot_name, {})
	if slot_dict.is_empty():
		return ""
	for id in slot_dict.keys():
		return id
	return ""


## Equip a cosmetic by id. Looks the CosmeticData up in the catalog, rebuilds the
## mesh, and re-applies the current stance pose. Empty id clears the slot.
func equip(cosmetic_id: String) -> void:
	_ensure_mesh_root()
	current_cosmetic_id = cosmetic_id
	current_data = null
	_clear_mesh()
	if cosmetic_id != "" and CATALOG.has(slot_name):
		var entry = CATALOG[slot_name].get(cosmetic_id, null)
		current_data = entry
	_build_mesh()
	_apply_pose()
	cosmetic_changed.emit(cosmetic_id)


## Guarantee MeshRoot exists before any mesh build. _ready normally creates it,
## but a parent can call equip() during its own _ready (before this node's
## _ready has run), in which case the onready var is still null.
func _ensure_mesh_root() -> void:
	if mesh_root != null and is_instance_valid(mesh_root):
		return
	var found := get_node_or_null("MeshRoot")
	if found != null:
		mesh_root = found
		return
	mesh_root = Node3D.new()
	mesh_root.name = "MeshRoot"
	add_child(mesh_root)


func _clear_mesh() -> void:
	if mesh_root == null:
		return
	for c in mesh_root.get_children():
		c.queue_free()


func _build_mesh() -> void:
	if current_data == null or mesh_root == null:
		return
	match current_data.mesh_type:
		CosmeticDataClass.MeshType.CIRCLET:
			_add_circlet(current_data)
		CosmeticDataClass.MeshType.HALO:
			_add_halo(current_data)
		CosmeticDataClass.MeshType.DIadem:
			_add_diadem(current_data)
		CosmeticDataClass.MeshType.BOOTS:
			_add_boots(current_data)
		_:
			pass


func _mat_for(data: Resource) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = data.color
	if data.emissive_energy > 0.0:
		m.emissive_enabled = true
		m.emissive = data.emissive
		m.emissive_energy_multiplier = data.emissive_energy
	return m


func _add_circlet(data: Resource) -> void:
	var band := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.16
	ring.outer_radius = 0.19
	band.mesh = ring
	band.material_override = _mat_for(data)
	# Sit the band on the crown of the head; tilt to follow the forehead.
	band.position = Vector3(0.0, 0.0, 0.0)
	band.rotation.x = -0.5
	mesh_root.add_child(band)


func _add_halo(data: Resource) -> void:
	var halo := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.20
	ring.outer_radius = 0.26
	halo.mesh = ring
	halo.material_override = _mat_for(data)
	# Halo floats above the head.
	halo.position = Vector3(0.0, 0.16, 0.0)
	mesh_root.add_child(halo)


func _add_diadem(data: Resource) -> void:
	var band := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.15
	ring.outer_radius = 0.18
	band.mesh = ring
	band.material_override = _mat_for(data)
	band.rotation.x = -0.5
	mesh_root.add_child(band)

	var gem := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.height = 0.14
	cone.top_radius = 0.0
	cone.bottom_radius = 0.06
	gem.mesh = cone
	gem.material_override = _mat_for(data)
	gem.rotation.x = -PI / 2.0
	gem.position = Vector3(0.0, 0.02, -0.16)
	mesh_root.add_child(gem)


## Feet slot: a pair of boots that rides at the Moplet's feet (~y=0.05 in the
## host's local space). Built from two small box+capsule primitives, one per
## foot, so it reads as footwear without an imported mesh.
func _add_boots(data: Resource) -> void:
	var boot_mat := _mat_for(data)
	var sole_mat := StandardMaterial3D.new()
	sole_mat.albedo_color = Color(0.3, 0.18, 0.1)

	var foot_x := 0.16
	for side in [-1, 1]:
		var boot := Node3D.new()
		boot.name = "Boot" + ("L" if side < 0 else "R")

		var foot := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.16, 0.12, 0.26)
		foot.mesh = box
		foot.material_override = boot_mat
		foot.position = Vector3(0.0, 0.06, 0.02)
		boot.add_child(foot)

		var toe := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.07
		cap.height = 0.1
		cap.radial_segments = 8
		toe.mesh = cap
		toe.material_override = boot_mat
		toe.rotation.x = PI / 2.0
		toe.position = Vector3(0.0, 0.06, 0.16)
		boot.add_child(toe)

		var sole := MeshInstance3D.new()
		var sole_box := BoxMesh.new()
		sole_box.size = Vector3(0.18, 0.04, 0.30)
		sole.mesh = sole_box
		sole.material_override = sole_mat
		sole.position = Vector3(0.0, 0.0, 0.02)
		boot.add_child(sole)

		boot.position = Vector3(side * foot_x, 0.0, 0.0)
		mesh_root.add_child(boot)


## §20.3 Delve-Stance Adaptation. The Moplet shrinks to ~0.85m while burrowing,
## so the head anchor rides lower and the cosmetic tilts to avoid clipping the
## ground. Surface pose rides the full-height anchor.
func _apply_pose() -> void:
	if mesh_root == null:
		return
	var head_y: float = 1.02
	if is_delving:
		head_y = 0.78
		mesh_root.rotation.x = 0.35   # tilt back, ride the surface like a lily pad
		mesh_root.scale = Vector3(0.9, 0.9, 0.9)
	else:
		mesh_root.rotation.x = 0.0
		mesh_root.scale = Vector3(1.0, 1.0, 1.0)
	mesh_root.position = Vector3(0.0, head_y, 0.0)
