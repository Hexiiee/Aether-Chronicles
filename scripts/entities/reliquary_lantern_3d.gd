class_name ReliquaryLantern3D
extends Node3D

## =============================================================================
## RELIQUARY LANTERN 3D NODE
## The Aetherling's floating hero card holder and 3D miracle vessel.
## Implements:
##   • 3D ribbed cage frame & stained glass card panes (active team elements)
##   • Core shard illumination (OmniLight3D + particle motes)
##   • Shard-light tether line to host shoulder anchor
##   • Smooth 3D shoulder orbit & bobbing physics
##   • Delve stance subterranean height adaptation
##   • Summon Bloom animation (opening cage petals & card pane ejection)
##   • F → SSS+ Cosmetic Skin customization (Zero-Stat Guarantee)
## =============================================================================

signal bloom_finished

@export var default_skin_id: String = "reliquary_lantern_base"
@export var float_speed: float = 3.0
@export var float_amplitude: float = 0.06
@export var surface_offset: Vector3 = Vector3(0.45, 0.85, 0.2)
@export var delve_offset: Vector3 = Vector3(0.30, 0.22, 0.1)

var current_skin_id: String = ""
var current_skin_data: ReliquaryLanternSkinData = null
var is_delving: bool = false
var is_blooming: bool = false

# Internal 3D Node References
var frame_root: Node3D
var glass_mesh: MeshInstance3D
var core_shard: MeshInstance3D
var light_node: OmniLight3D
var particles_node: GPUParticles3D
var panes_root: Node3D
var tether_line: MeshInstance3D

var _time_passed: float = 0.0
var _pane_meshes: Array[MeshInstance3D] = []
var _target_position: Vector3 = Vector3.ZERO
var _frame_ribs: Array[MeshInstance3D] = []

# Materials
var _frame_mat: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _tether_mat: StandardMaterial3D


func _ready() -> void:
	_setup_3d_geometry()
	apply_skin_by_id(default_skin_id)
	update_active_team_elements([0, 1, 2]) # Default Pyre, Aqua, Terra panes


func _setup_3d_geometry() -> void:
	# Main container
	frame_root = Node3D.new()
	frame_root.name = "FrameRoot"
	add_child(frame_root)

	# 1. Base Cage Frame (Top cap, bottom cap, ribbed bars)
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.metallic = 0.8
	_frame_mat.roughness = 0.3
	_frame_mat.albedo_color = Color(0.75, 0.6, 0.35)

	var top_cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.12
	cap_mesh.bottom_radius = 0.18
	cap_mesh.height = 0.05
	top_cap.mesh = cap_mesh
	top_cap.material_override = _frame_mat
	top_cap.position = Vector3(0, 0.22, 0)
	frame_root.add_child(top_cap)

	var bottom_cap := MeshInstance3D.new()
	var bot_mesh := CylinderMesh.new()
	bot_mesh.top_radius = 0.16
	bot_mesh.bottom_radius = 0.10
	bot_mesh.height = 0.05
	bottom_cap.mesh = bot_mesh
	bottom_cap.material_override = _frame_mat
	bottom_cap.position = Vector3(0, -0.22, 0)
	frame_root.add_child(bottom_cap)

	# 4 Ribs surrounding the cage
	for i in range(4):
		var rib := MeshInstance3D.new()
		var rib_mesh := BoxMesh.new()
		rib_mesh.size = Vector3(0.02, 0.40, 0.02)
		rib.mesh = rib_mesh
		rib.material_override = _frame_mat
		var angle := i * (PI / 2.0)
		rib.position = Vector3(cos(angle) * 0.16, 0, sin(angle) * 0.16)
		frame_root.add_child(rib)
		_frame_ribs.append(rib)

	# Hanging top ring
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.04
	ring_mesh.outer_radius = 0.07
	ring.mesh = ring_mesh
	ring.material_override = _frame_mat
	ring.position = Vector3(0, 0.28, 0)
	frame_root.add_child(ring)

	# 2. Translucent Stained Glass Housing
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.albedo_color = Color(0.7, 0.9, 1.0, 0.5)
	_glass_mat.roughness = 0.1
	_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	glass_mesh = MeshInstance3D.new()
	var glass_cyl := CylinderMesh.new()
	glass_cyl.top_radius = 0.15
	glass_cyl.bottom_radius = 0.15
	glass_cyl.height = 0.38
	glass_mesh.mesh = glass_cyl
	glass_mesh.material_override = _glass_mat
	frame_root.add_child(glass_mesh)

	# 3. Core Shard Crystal & Light
	_core_mat = StandardMaterial3D.new()
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(0.35, 0.75, 1.0)
	_core_mat.emission_energy_multiplier = 3.0

	core_shard = MeshInstance3D.new()
	var shard_mesh := PrismMesh.new()
	shard_mesh.size = Vector3(0.1, 0.18, 0.1)
	core_shard.mesh = shard_mesh
	core_shard.material_override = _core_mat
	frame_root.add_child(core_shard)

	light_node = OmniLight3D.new()
	light_node.light_color = Color(0.35, 0.75, 1.0)
	light_node.light_energy = 1.8
	light_node.omni_range = 4.5
	frame_root.add_child(light_node)

	# 4. Particles (Light Motes)
	particles_node = GPUParticles3D.new()
	particles_node.amount = 12
	particles_node.lifetime = 1.2
	var proc_mat := ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc_mat.emission_sphere_radius = 0.25
	proc_mat.direction = Vector3(0, 1, 0)
	proc_mat.spread = 60.0
	proc_mat.initial_velocity_min = 0.2
	proc_mat.initial_velocity_max = 0.6
	proc_mat.gravity = Vector3(0, 0.1, 0)
	proc_mat.scale_min = 0.04
	proc_mat.scale_max = 0.09
	particles_node.process_material = proc_mat

	var p_mesh := SphereMesh.new()
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.albedo_color = Color(0.4, 0.8, 1.0, 0.8)
	p_mesh.material = p_mat
	p_mesh.radius = 0.03
	p_mesh.height = 0.06
	particles_node.draw_pass_1 = p_mesh
	frame_root.add_child(particles_node)

	# 5. Stained Glass Card Panes Container
	panes_root = Node3D.new()
	panes_root.name = "PanesRoot"
	frame_root.add_child(panes_root)

	_create_card_panes(3)

	# 6. Shoulder Shard-Light Tether Line
	_tether_mat = StandardMaterial3D.new()
	_tether_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tether_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tether_mat.albedo_color = Color(0.4, 0.8, 1.0, 0.6)

	tether_line = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.height = 1.0
	tether_line.mesh = cyl
	tether_line.material_override = _tether_mat
	add_child(tether_line)


func _create_card_panes(count: int) -> void:
	for p in _pane_meshes:
		p.queue_free()
	_pane_meshes.clear()

	for i in range(count):
		var pane := MeshInstance3D.new()
		var p_mesh := BoxMesh.new()
		p_mesh.size = Vector3(0.08, 0.14, 0.01)
		pane.mesh = p_mesh

		var p_mat := StandardMaterial3D.new()
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p_mat.albedo_color = Color(1, 1, 1, 0.85)
		p_mat.emission_enabled = true
		p_mat.emission = Color(0.5, 0.5, 0.5)
		p_mat.emission_energy_multiplier = 1.2
		pane.material_override = p_mat

		var angle := i * (TAU / count)
		pane.position = Vector3(cos(angle) * 0.11, 0, sin(angle) * 0.11)
		pane.rotation.y = -angle
		panes_root.add_child(pane)
		_pane_meshes.append(pane)


func update_active_team_elements(elements: Array) -> void:
	if elements.is_empty():
		return
	if elements.size() != _pane_meshes.size():
		_create_card_panes(elements.size())

	for i in range(elements.size()):
		if i >= _pane_meshes.size():
			break
		var elem_id: int = int(elements[i])
		var color := Color.WHITE
		if ElementData != null:
			color = ElementData.get_color(elem_id)
		var mat := _pane_meshes[i].material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
			mat.emission = color
			mat.emission_energy_multiplier = 1.5


func apply_skin_by_id(skin_id: String) -> void:
	current_skin_id = skin_id
	var skin_res: ReliquaryLanternSkinData = null

	# Load skin resource
	var path := "res://data/lantern_skins/%s.tres" % skin_id
	if ResourceLoader.exists(path):
		skin_res = load(path) as ReliquaryLanternSkinData

	if skin_res == null:
		# Fallback to base
		skin_res = load("res://data/lantern_skins/reliquary_lantern_base.tres") as ReliquaryLanternSkinData

	if skin_res != null:
		apply_skin(skin_res)


func apply_skin(skin_data: ReliquaryLanternSkinData) -> void:
	current_skin_data = skin_data
	current_skin_id = skin_data.skin_id

	# Frame color
	if _frame_mat:
		_frame_mat.albedo_color = skin_data.frame_color

	# Glass tint
	if _glass_mat:
		_glass_mat.albedo_color = skin_data.glass_tint

	# Flame core light
	if light_node:
		light_node.light_color = skin_data.flame_color
		light_node.light_energy = skin_data.flame_energy

	if _core_mat:
		_core_mat.emission = skin_data.flame_color

	if _tether_mat:
		_tether_mat.albedo_color = Color(skin_data.particle_color.r, skin_data.particle_color.g, skin_data.particle_color.b, 0.6)


func set_delve_stance(delving: bool) -> void:
	is_delving = delving


func summon_bloom() -> void:
	if is_blooming:
		return
	is_blooming = true

	# Bloom animation: ribs flare outward, light energy bursts, then restores
	var tw := create_tween().set_parallel(true)

	for i in range(_frame_ribs.size()):
		var rib := _frame_ribs[i]
		var base_angle := i * (PI / 2.0)
		var open_pos := Vector3(cos(base_angle) * 0.28, 0, sin(base_angle) * 0.28)
		var close_pos := Vector3(cos(base_angle) * 0.16, 0, sin(base_angle) * 0.16)
		tw.tween_property(rib, "position", open_pos, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(rib, "position", close_pos, 0.5).set_delay(0.6)

	if light_node:
		var orig_energy := light_node.light_energy
		tw.tween_property(light_node, "light_energy", orig_energy * 2.5, 0.3)
		tw.parallel().tween_property(light_node, "light_energy", orig_energy, 0.5).set_delay(0.6)

	tw.chain().tween_callback(func():
		is_blooming = false
		bloom_finished.emit()
	)


func _process(delta: float) -> void:
	_time_passed += delta
	var speed_mult := current_skin_data.orbit_speed if current_skin_data != null else 1.0

	# 1. Rotate card panes inside lantern
	if panes_root != null:
		panes_root.rotate_y(delta * 0.8 * speed_mult)

	# 2. Shoulder Orbit & Bobbing Physics
	var parent_node := get_parent_node_3d()
	if parent_node != null:
		var target_offset := delve_offset if is_delving else surface_offset
		target_offset.y += sin(_time_passed * float_speed * speed_mult) * float_amplitude
		_target_position = parent_node.global_position + target_offset
		global_position = global_position.lerp(_target_position, delta * 8.0)

		# 3. Tether Line Update
		_update_tether(parent_node.global_position + Vector3(0, 0.7, 0))


func _update_tether(shoulder_pos: Vector3) -> void:
	if tether_line == null:
		return
	var lantern_pos := global_position
	var mid := (shoulder_pos + lantern_pos) * 0.5
	tether_line.global_position = mid

	var dir := lantern_pos - shoulder_pos
	var dist := dir.length()
	if dist > 0.001:
		tether_line.look_at(lantern_pos, Vector3.UP)
		tether_line.rotation_degrees.x += 90.0 # Align cylinder height along dir
		tether_line.scale = Vector3(1.0, dist, 1.0)
