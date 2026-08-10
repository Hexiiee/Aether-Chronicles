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

## Blush/freckle toggle (Face slot). Independent of the equipped preset.
var blush_enabled: bool = false:
	set(value):
		blush_enabled = value
		_apply_blush()

## Per-part colour overrides applied on top of the CosmeticData defaults.
## Keys: "iris", "blush". Set by the wardrobe's per-part colour pickers.
var _part_colors: Dictionary = {}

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
	},
	## Face slot (§20.2). Deliberately PRESETS, not continuous sliders: the
	## Moplet face is designed to read at 64px, so each entry is a bundle of a
	## few big shapes (eye silhouette + tilt + pupil size + brow angle).
	"Face": {
		"content_default": _make_face("content_default", "Content (Default)", CosmeticDataClass.EyeShape.ROUND, 0.0, 0.55, 0.0, false),
		"content_soft": _make_face("content_soft", "Content (Soft)", CosmeticDataClass.EyeShape.NARROW, 0.05, 0.5, 0.08, false),
		"worried": _make_face("worried", "Worried", CosmeticDataClass.EyeShape.TALL, -0.22, 0.62, 0.30, true),
		"curious": _make_face("curious", "Curious", CosmeticDataClass.EyeShape.ROUND, 0.10, 0.68, 0.18, true),
		"sleepy": _make_face("sleepy", "Sleepy", CosmeticDataClass.EyeShape.NARROW, -0.08, 0.42, 0.0, false),
		"excited": _make_face("excited", "Excited", CosmeticDataClass.EyeShape.SPARKLE, 0.12, 0.72, 0.22, true),
		"brow_furrowed": _make_face("brow_furrowed", "Determined (Furrowed Brow)", CosmeticDataClass.EyeShape.ROUND, -0.05, 0.5, -0.34, true),
		"brow_raised": _make_face("brow_raised", "Surprised (Raised Brow)", CosmeticDataClass.EyeShape.TALL, 0.06, 0.66, 0.42, true),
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


## Build a Face-slot preset. Mirrors _make() but fills the face shape bundle.
## Face presets carry MeshType.FACE so the same _build_mesh() dispatch that
## handles Head/Feet handles them with no parallel system.
static func _make_face(id: String, name: String, eye_shape: int, eye_tilt: float, pupil_scale: float, brow_angle: float, has_brows: bool) -> Resource:
	var d := CosmeticDataClass.new()
	d.cosmetic_id = id
	d.slot = "Face"
	d.display_name = name
	d.mesh_type = CosmeticDataClass.MeshType.FACE
	d.color = Color(0.12, 0.10, 0.14)   # sclera/lid line default
	d.eye_shape = eye_shape
	d.eye_tilt = eye_tilt
	d.pupil_scale = pupil_scale
	d.brow_angle = brow_angle
	d.has_brows = has_brows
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
	# Remove IMMEDIATELY rather than queue_free(): equip() rebuilds on the very
	# next line, and a deferred free would leave the outgoing cosmetic parented
	# alongside the incoming one for the rest of the frame (double-rendered
	# geometry, and wrong child counts for anything inspecting the slot).
	for c in mesh_root.get_children():
		mesh_root.remove_child(c)
		c.free()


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
		CosmeticDataClass.MeshType.FACE:
			_add_face(current_data)
		_:
			pass


func _mat_for(data: Resource) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = data.color
	if data.emissive_energy > 0.0:
		# Godot 4 StandardMaterial3D property names are emission_* — the Godot 3.x
		# SpatialMaterial emissive_* names are rejected by the compat remapper
		# ("remapped parameter not found"), which silently left every emissive
		# head cosmetic (halo, circlet, diadem) unlit. data.emissive /
		# data.emissive_energy are OUR CosmeticData fields and keep their names.
		m.emission_enabled = true
		m.emission = data.emissive
		m.emission_energy_multiplier = data.emissive_energy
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


## Face slot: builds the Moplet's face from a preset bundle — two eyes (each an
## optional brow + eye white + pupil) plus optional blush spots. Everything is
## sized for a face that must read at 64px, so it is a handful of big shapes.
## Named children ("EyeL"/"EyeR"/"BrowL"/"BrowR"/"BlushL"/"BlushR") let the
## wardrobe recolour individual parts without a rebuild.
func _add_face(data: Resource) -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = data.color

	var iris := _part_colors.get("iris", data.iris_color) as Color
	var iris_mat := StandardMaterial3D.new()
	iris_mat.albedo_color = iris

	# Eye silhouette dimensions per preset shape.
	var eye_w := 0.070
	var eye_h := 0.070
	match data.eye_shape:
		CosmeticDataClass.EyeShape.TALL:
			eye_w = 0.060
			eye_h = 0.092
		CosmeticDataClass.EyeShape.NARROW:
			eye_w = 0.078
			eye_h = 0.044
		CosmeticDataClass.EyeShape.SPARKLE:
			eye_w = 0.076
			eye_h = 0.080
		_:
			pass

	var eye_x := 0.085
	for side in [-1, 1]:
		var suffix: String = "L" if side < 0 else "R"

		var eye := MeshInstance3D.new()
		eye.name = "Eye" + suffix
		var eye_mesh := SphereMesh.new()
		# SphereMesh clamps `height` to <= 2*radius, so the silhouette is shaped
		# with a unit sphere + non-uniform node scale instead of by fighting
		# that clamp (which silently flattened every preset to the same shape).
		eye_mesh.radius = 0.5
		eye_mesh.height = 1.0
		eye_mesh.radial_segments = 12
		eye_mesh.rings = 6
		eye.mesh = eye_mesh
		eye.material_override = line_mat
		eye.scale = Vector3(eye_w * 2.0, eye_h * 2.0, eye_w * 2.0)
		eye.position = Vector3(side * eye_x, 0.0, 0.14)
		# Outer-corner tilt: mirror the tilt so both eyes droop/lift outward.
		eye.rotation.z = data.eye_tilt * float(side)
		mesh_root.add_child(eye)

		# Pupil / iris disc sits just in front of the eye silhouette.
		var pupil := MeshInstance3D.new()
		pupil.name = "Pupil" + suffix
		var pupil_mesh := SphereMesh.new()
		var pupil_r: float = eye_w * data.pupil_scale
		pupil_mesh.radius = pupil_r
		pupil_mesh.height = pupil_r * 2.0
		pupil_mesh.radial_segments = 10
		pupil_mesh.rings = 5
		pupil.mesh = pupil_mesh
		pupil.material_override = iris_mat
		pupil.position = Vector3(side * eye_x, 0.0, 0.155)
		mesh_root.add_child(pupil)

		if data.has_brows:
			var brow := MeshInstance3D.new()
			brow.name = "Brow" + suffix
			var brow_box := BoxMesh.new()
			brow_box.size = Vector3(eye_w * 1.8, 0.012, 0.012)
			brow.mesh = brow_box
			brow.material_override = line_mat
			brow.position = Vector3(side * eye_x, eye_h + 0.045, 0.145)
			brow.rotation.z = data.brow_angle * float(side)
			mesh_root.add_child(brow)

	_apply_blush()


## Blush/freckle spots are a TOGGLE, independent of the equipped Face preset —
## turning them on/off never changes which preset is equipped, and recolouring
## them never touches the eyes or brows.
func _apply_blush() -> void:
	if mesh_root == null:
		return
	for existing in mesh_root.get_children():
		if str(existing.name).begins_with("Blush"):
			mesh_root.remove_child(existing)
			existing.free()
	if not blush_enabled:
		return
	var blush_mat := StandardMaterial3D.new()
	blush_mat.albedo_color = _part_colors.get("blush", Color(1.0, 0.62, 0.66)) as Color
	for side in [-1, 1]:
		var blush := MeshInstance3D.new()
		blush.name = "Blush" + ("L" if side < 0 else "R")
		var spot := SphereMesh.new()
		spot.radius = 0.042
		spot.height = 0.050
		spot.radial_segments = 10
		spot.rings = 5
		blush.mesh = spot
		blush.material_override = blush_mat
		blush.position = Vector3(side * 0.135, -0.062, 0.135)
		mesh_root.add_child(blush)


## Recolour ONE part of this slot in place (no rebuild, no cross-talk between
## parts). `part` is one of "iris" / "blush". Returns true if applied.
func set_part_color(part: String, color: Color) -> bool:
	_part_colors[part] = color
	match part:
		"iris":
			var touched := false
			for child in mesh_root.get_children() if mesh_root != null else []:
				if str(child.name).begins_with("Pupil") and child is MeshInstance3D:
					var m := StandardMaterial3D.new()
					m.albedo_color = color
					child.material_override = m
					touched = true
			return touched
		"blush":
			_apply_blush()
			return blush_enabled
	return false


## §20.3 Delve-Stance Adaptation. The Moplet shrinks to ~0.85m while burrowing,
## so the head anchor rides lower and the cosmetic tilts to avoid clipping the
## ground. Surface pose rides the full-height anchor.
func _apply_pose() -> void:
	if mesh_root == null:
		return
	var head_y: float = 1.02
	if is_delving:
		head_y = 0.78
		# The Face must stay readable head-on, so it does NOT take the lily-pad
		# tilt that headgear uses — it only rides lower and shrinks slightly.
		mesh_root.rotation.x = 0.0 if slot_name == "Face" else 0.35
		mesh_root.scale = Vector3(0.9, 0.9, 0.9)
	else:
		mesh_root.rotation.x = 0.0
		mesh_root.scale = Vector3(1.0, 1.0, 1.0)
	mesh_root.position = Vector3(0.0, head_y, 0.0)
