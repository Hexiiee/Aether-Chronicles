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

## -----------------------------------------------------------------------------
## PRIMITIVE -> REAL MODEL SWAP POINT
## -----------------------------------------------------------------------------
## The lantern body is currently built from Godot primitives (CylinderMesh /
## BoxMesh / TorusMesh / PrismMesh) in _build_primitive_body(). That is a
## PLACEHOLDER, not the intended final art.
##
## To swap in a real authored 3D model later, you do NOT need to edit any
## skinning, particle, orbit, tether, or wardrobe code:
##
##   1. Set `body_model_scene` to the .glb/.tscn of the authored lantern
##      (either in the Inspector on reliquary_lantern_3d.tscn, or per-skin).
##   2. Name the nodes inside that model to match BODY_PART_* below. Any part
##      that is present gets picked up automatically; any part that is missing
##      is simply skipped (no errors, no hardcoded assumptions).
##   3. Delete nothing. _setup_3d_geometry() already prefers the model when
##      `body_model_scene` is set and only falls back to primitives when it is
##      null, so both paths stay live and testable.
##
## The skin contract is the ONLY coupling: apply_skin() drives materials through
## the _frame_mat / _glass_mat / _core_mat / _particle_mat members. A real model
## just needs those same slots resolved in _bind_model_materials().
## -----------------------------------------------------------------------------

## Optional authored lantern model. When null (default), the primitive
## placeholder body is built instead. Assigning this is the entire swap.
@export var body_model_scene: PackedScene = null

## Optional bloomed (open-petals) authored model. When set, summon_bloom()
## swaps the live body from `body_model_scene` to this one so the petals
## actually open, instead of only pulsing the light. The skin tint + weave
## persist because the same material instances are re-bound to the new model.
@export var bloomed_model_scene: PackedScene = null

## Tracks the currently-shown authored model instance so summon_bloom() can
## swap (closed <-> bloomed) without leaving stale nodes behind.
var _body_instance: Node = null

## The PackedScene currently shown as the live body (body_model_scene before
## bloom, bloomed_model_scene after). Used to assert which model is active.
var _active_model_scene: PackedScene = null

## Node names the swap looks for inside `body_model_scene`. Declared as
## constants (not string literals scattered through the build code) so the
## art-side naming contract lives in exactly one place.
const BODY_PART_FRAME: StringName = &"Frame"       ## metal cage -> _frame_mat
const BODY_PART_GLASS: StringName = &"Glass"       ## translucent housing -> _glass_mat
const BODY_PART_CORE: StringName = &"CoreShard"    ## emissive shard -> _core_mat
const BODY_PART_EMBER_ANCHOR: StringName = &"EmberAnchor"  ## optional mote origin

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
## Ember mote materials. Held as members (not looked up ad-hoc) so apply_skin()
## can retint the motes without rebuilding the particle system every equip.
var _particle_mat: StandardMaterial3D      ## draw-pass mesh material (mote albedo/emission)
var _particle_proc_mat: ParticleProcessMaterial  ## process material (color ramp + orbit)

## Baseline ember tuning captured at build time. apply_skin() multiplies these
## by the skin's orbit_speed rather than compounding onto the live values, so
## repeated equips stay idempotent instead of drifting faster each swap.
const EMBER_BASE_ORBIT_VELOCITY: float = 0.35
const EMBER_BASE_ANGULAR_VELOCITY: float = 45.0

## Phase 4 — low-Vigor dimming (§14.10 sync). Above LOW_VIGOR_THRESHOLD the
## lantern burns at full skin brightness; below it the light and core emission
## scale down to DIM_FLOOR × baseline at zero Vigor, so the flame visibly
## gutter out as the shared pool empties (the same 25% band the pool's
## breath reserve uses for natural regen). _apply_dim() re-asserts after skin
## swaps and after the bloom tween so a dim lantern never snaps back to full.
const LOW_VIGOR_THRESHOLD: float = 0.25
const DIM_FLOOR: float = 0.35
const CORE_EMISSION_BASE: float = 3.0
const FALLBACK_FLAME_ENERGY: float = 1.8

## Current dim factor 1.0 (full) .. DIM_FLOOR (empty). Written by
## set_vigor_ratio(), read by tests and the play-through probe.
var _dim_scale: float = 1.0


func _ready() -> void:
	_setup_3d_geometry()
	apply_skin_by_id(default_skin_id)
	update_active_team_elements([0, 1, 2]) # Default Pyre, Aqua, Terra panes


func _setup_3d_geometry() -> void:
	# Main container
	frame_root = Node3D.new()
	frame_root.name = "FrameRoot"
	add_child(frame_root)

	# SWAP POINT (see header above): prefer an authored model when one is
	# assigned, otherwise build the primitive placeholder. Everything after this
	# call — particles, panes, tether, skinning — is body-agnostic.
	if body_model_scene != null:
		_build_authored_body()
	else:
		_build_primitive_body()

	_build_ember_motes()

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


## Instantiate the authored lantern model and resolve its material slots.
## Missing parts are tolerated — a model that only defines Frame + Glass still
## works, it just won't receive a core tint.
## Capture an authored model surface's albedo (+ normal) maps so a skin's
## tint can MULTIPLY on top of the weave instead of flattening it to a solid
## colour. Duck-typed because imported PBR materials may be StandardMaterial3D
## OR ORMMaterial3D (both expose albedo_texture / normal_texture).
func _capture_surface_maps(node: Node, mat: StandardMaterial3D) -> void:
	if not (node is MeshInstance3D):
		return
	var orig: Material = (node as MeshInstance3D).get_active_material(0)
	if orig == null or not ("albedo_texture" in orig):
		return
	if orig.albedo_texture != null:
		mat.albedo_texture = orig.albedo_texture
	if ("normal_enabled" in orig) and orig.normal_enabled and orig.normal_texture != null:
		mat.normal_enabled = true
		mat.normal_texture = orig.normal_texture


## Derive the standalone weave albedo/normal paths that belong to the imported
## GLB (e.g. reliquary_lantern_closed.glb -> reliquary_lantern_closed_weave.png /
## _weave_normal.png). Some GLB exports ship geometry + base-colour materials
## without the texture maps embedded, so we fall back to these authored files
## (the model's original weave) to keep the fabric visible under the skin tint.
func _weave_paths(scene: PackedScene = null) -> Dictionary:
	if scene == null:
		scene = body_model_scene
	if scene == null:
		return {}
	var base: String = scene.resource_path.get_basename()
	return {
		"albedo": base + "_weave.png",
		"normal": base + "_weave_normal.png",
	}


## Bind the authored weave onto `mat`, preferring the model's own embedded map
## and falling back to the standalone weave files derived from `scene` (so the
## bloomed model uses its own weave, not the closed one's). Returns true if a
## weave albedo was bound (so the caller can leave the base colour white for a
## clean multiply).
func _apply_weave(mat: StandardMaterial3D, node: Node, scene: PackedScene = null) -> bool:
	_capture_surface_maps(node, mat)
	if mat.albedo_texture != null:
		return true
	var wp: Dictionary = _weave_paths(scene)
	if wp.has("albedo") and ResourceLoader.exists(wp["albedo"]):
		mat.albedo_texture = load(wp["albedo"]) as Texture2D
	if wp.has("normal") and ResourceLoader.exists(wp["normal"]):
		mat.normal_enabled = true
		mat.normal_texture = load(wp["normal"]) as Texture2D
	return mat.albedo_texture != null


func _build_authored_body() -> void:
	_frame_mat = StandardMaterial3D.new()
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_mat = StandardMaterial3D.new()
	_core_mat.emission_enabled = true

	light_node = OmniLight3D.new()
	light_node.light_color = Color(0.35, 0.75, 1.0)
	light_node.light_energy = 1.8
	light_node.omni_range = 4.5

	# Attach the closed authored model; reset_colors=true because the materials
	# are freshly created (white base) and the weave must be bound for the first
	# time. summon_bloom() re-attaches with reset_colors=false to keep the tint.
	_attach_authored_model(body_model_scene)


## Instantiate `model_scene` as the live lantern body (named "LanternBody", so
## model-swap tests can assert which model is shown) and bind the shared
## materials + light to its nodes. Safe to call repeatedly: any previously
## shown authored model is freed first. `reset_colors` controls whether the
## base colour is reset to white — true only on the first build, false on a
## bloom swap so the current skin tint is preserved (the weave is always
## re-bound so the swapped model shows its own fabric).
func _attach_authored_model(model_scene: PackedScene, reset_colors: bool = true) -> void:
	if model_scene == null:
		return
	if _body_instance != null:
		if _body_instance.get_parent() != null:
			_body_instance.get_parent().remove_child(_body_instance)
		_body_instance.queue_free()
		_body_instance = null

	var model := model_scene.instantiate() as Node
	model.name = "LanternBody"
	frame_root.add_child(model)
	_body_instance = model
	_active_model_scene = model_scene

	# Preserve the authored weave so a skin's frame_color / glass_tint MULTIPLY
	# over the texture instead of replacing it with a flat colour (step 2).
	var frame_node := model.find_child(String(BODY_PART_FRAME), true, false)
	_apply_weave(_frame_mat, frame_node, model_scene)
	# White base so the weave shows at full strength until a skin tints it;
	# apply_skin() then multiplies the skin's frame_color over the weave.
	# Only on the first build — a bloom swap keeps the current skin tint.
	if reset_colors:
		_frame_mat.albedo_color = Color.WHITE

	var glass_node := model.find_child(String(BODY_PART_GLASS), true, false)
	_apply_weave(_glass_mat, glass_node, model_scene)
	# Glass keeps its translucent stained-glass weave; the skin's glass_tint
	# multiplies over it (apply_skin drives _glass_mat.albedo_color).
	if reset_colors:
		_glass_mat.albedo_color = Color.WHITE

	_bind_model_material(model, BODY_PART_FRAME, _frame_mat)
	_bind_model_material(model, BODY_PART_GLASS, _glass_mat)
	_bind_model_material(model, BODY_PART_CORE, _core_mat)

	var core_node := model.find_child(String(BODY_PART_CORE), true, false)
	if core_node is MeshInstance3D:
		core_shard = core_node

	# Re-parent the shared ember light onto this model's EmberAnchor.
	if light_node != null:
		var lp := light_node.get_parent()
		if lp != null:
			lp.remove_child(light_node)
		var anchor := model.find_child(String(BODY_PART_EMBER_ANCHOR), true, false)
		if anchor is Node3D:
			(anchor as Node3D).add_child(light_node)
		else:
			frame_root.add_child(light_node)


## Attach a skin-driven material override to one named part of an authored model.
func _bind_model_material(model: Node, part_name: StringName, mat: StandardMaterial3D) -> void:
	var node := model.find_child(String(part_name), true, false)
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat


## PLACEHOLDER BODY — Godot primitives standing in for authored lantern art.
## Replaced wholesale by _build_authored_body() once `body_model_scene` is set;
## see the PRIMITIVE -> REAL MODEL SWAP POINT block at the top of this file.
func _build_primitive_body() -> void:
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


## Ember mote system. Body-agnostic: identical for the primitive placeholder and
## for an authored model, which is why it lives outside both body builders.
## _particle_mat / _particle_proc_mat are cached here and retinted by apply_skin().
func _build_ember_motes() -> void:
	particles_node = GPUParticles3D.new()
	particles_node.name = "EmberMotes"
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
	# Motes orbit the core shard and spin. Both are scaled by the skin's
	# orbit_speed in apply_skin(); these are the 1.0x baselines.
	proc_mat.orbit_velocity_min = EMBER_BASE_ORBIT_VELOCITY
	proc_mat.orbit_velocity_max = EMBER_BASE_ORBIT_VELOCITY
	proc_mat.angular_velocity_min = -EMBER_BASE_ANGULAR_VELOCITY
	proc_mat.angular_velocity_max = EMBER_BASE_ANGULAR_VELOCITY
	particles_node.process_material = proc_mat
	_particle_proc_mat = proc_mat

	var p_mesh := SphereMesh.new()
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.albedo_color = Color(0.4, 0.8, 1.0, 0.8)
	# Additive + emissive so a skin's particle_color reads as glowing embers
	# rather than flat dots, and so the tint is visible against the glass.
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	p_mat.emission_enabled = true
	p_mat.emission = Color(0.4, 0.8, 1.0)
	p_mat.emission_energy_multiplier = 2.0
	p_mat.vertex_color_use_as_albedo = true
	p_mesh.material = p_mat
	p_mesh.radius = 0.03
	p_mesh.height = 0.06
	particles_node.draw_pass_1 = p_mesh
	_particle_mat = p_mat
	frame_root.add_child(particles_node)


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

	# Ember motes: tint + speed. This is the visible payoff of the skin's
	# particle_color / orbit_speed fields — without it, 67 of the 70 skins
	# would share identical white-blue embers regardless of rarity.
	_apply_particle_appearance(skin_data)

	# Phase 4 — a skin swap re-asserts the current low-Vigor dim (never resets
	# it): the skin sets flame_energy above, _apply_dim() shrinks it back down
	# by _dim_scale so a dim lantern stays dim through an equip change.
	_apply_dim()


## Phase 4 §14.10 — drive the lantern from the shared Vigor pool. `ratio` is
## current / effective_max (0..1). Above the threshold the lantern is at full
## brightness; beneath it the flame scales smoothly down to DIM_FLOOR.
func set_vigor_ratio(ratio: float) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	if r >= LOW_VIGOR_THRESHOLD:
		_dim_scale = 1.0
	else:
		_dim_scale = lerpf(DIM_FLOOR, 1.0, r / maxf(LOW_VIGOR_THRESHOLD, 0.0001))
	_apply_dim()


## Push the dim factor into the live light + core shard. Safe to call any time:
## both members are null-tolerant (tests build the lantern via the scene, but
## headless runtimes may miss the authored-body paths).
func _apply_dim() -> void:
	var baseline := FALLBACK_FLAME_ENERGY
	if current_skin_data != null:
		baseline = current_skin_data.flame_energy
	if light_node != null:
		light_node.light_energy = baseline * _dim_scale
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = CORE_EMISSION_BASE * _dim_scale


## Push the skin's particle_color and orbit_speed into the live ember system.
## Split out of apply_skin() so tests can assert the particle nodes specifically,
## and so a future real-model swap only has to re-point the two material members.
func _apply_particle_appearance(skin_data: ReliquaryLanternSkinData) -> void:
	var pc: Color = skin_data.particle_color

	# 1. Draw-pass mesh material — the mote's visible colour + glow.
	if _particle_mat:
		_particle_mat.albedo_color = pc
		_particle_mat.emission = Color(pc.r, pc.g, pc.b)

	if _particle_proc_mat:
		# 2. Process material colour — GPUParticles3D modulates the draw-pass
		# material by this, so it must match or the mesh tint gets washed out.
		_particle_proc_mat.color = pc

		# 3. Orbit / spin scaled by the skin's orbit_speed. Always derived from
		# the const baselines (never from the current live value) so equipping
		# the same skin repeatedly is idempotent.
		var spd: float = maxf(skin_data.orbit_speed, 0.0)
		var orbit: float = EMBER_BASE_ORBIT_VELOCITY * spd
		_particle_proc_mat.orbit_velocity_min = orbit
		_particle_proc_mat.orbit_velocity_max = orbit
		_particle_proc_mat.angular_velocity_min = -EMBER_BASE_ANGULAR_VELOCITY * spd
		_particle_proc_mat.angular_velocity_max = EMBER_BASE_ANGULAR_VELOCITY * spd

	# 4. Emission rate follows orbit_speed too, so a "faster" lantern also feels
	# livelier rather than just spinning the same sparse motes quicker.
	if particles_node:
		particles_node.speed_scale = maxf(skin_data.orbit_speed, 0.0)


func set_delve_stance(delving: bool) -> void:
	is_delving = delving


func summon_bloom() -> void:
	if is_blooming:
		return
	is_blooming = true

	# Real open-petals model swap: when a bloomed GLB is wired, replace the
	# closed authored body with it so the petals actually open. The skin tint
	# and weave persist because the same material instances are re-bound to the
	# new model (reset_colors=false keeps the current albedo).
	if bloomed_model_scene != null and body_model_scene != null:
		_attach_authored_model(bloomed_model_scene, false)

	# Bloom animation: ribs flare outward (primitive body), the body does a
	# scale-pop open, and the light energy bursts, then restores.
	var tw := create_tween().set_parallel(true)

	for i in range(_frame_ribs.size()):
		var rib := _frame_ribs[i]
		var base_angle := i * (PI / 2.0)
		var open_pos := Vector3(cos(base_angle) * 0.28, 0, sin(base_angle) * 0.28)
		var close_pos := Vector3(cos(base_angle) * 0.16, 0, sin(base_angle) * 0.16)
		tw.tween_property(rib, "position", open_pos, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(rib, "position", close_pos, 0.5).set_delay(0.6)

	if _body_instance != null:
		_body_instance.scale = Vector3(0.82, 0.82, 0.82)
		tw.tween_property(_body_instance, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if light_node:
		var orig_energy := light_node.light_energy
		tw.tween_property(light_node, "light_energy", orig_energy * 2.5, 0.3)
		tw.parallel().tween_property(light_node, "light_energy", orig_energy, 0.5).set_delay(0.6)

	tw.chain().tween_callback(func():
		# Phase 4 — the bloom burst passed; land back on the dimmed value (if
		# the pool is low) instead of the skin's full-bright baseline.
		_apply_dim()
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
		# Guard the look basis: a tether pointing straight up/down is parallel to
		# up and look_at() builds a zero-determinant basis (Godot "det == 0").
		# Skip the re-aim for those frames; the line keeps its prior orientation.
		if absf(dir.x) > 0.01 or absf(dir.z) > 0.01:
			tether_line.look_at(lantern_pos, Vector3.UP)
		tether_line.rotation_degrees.x += 90.0 # Align cylinder height along dir
		tether_line.scale = Vector3(1.0, dist, 1.0)
