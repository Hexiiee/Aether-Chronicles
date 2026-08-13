extends CharacterBody3D
class_name FeralRoamer

## =============================================================================
## FERAL ROAMER — the Hollow Wilds' first open-world enemy
##
## A real, roaming feral in the wilds scene (hollow_wilds.tscn). It patrols a
## small waypoint loop around its territory; when the protagonist walks within
## `aggro_radius` it locks on and chases; on contact it launches a REAL combat
## encounter using the delve demo's exact handoff (combat_arena.tscn +
## CombatManager.start_combat) — the enemy is existing FeralData and the enemy
## level comes from the existing EnemyLevelScaler via GameManager.resolve_enemy_level
## (region "hollow_wilds" = danger_tier 2 band, max 250). No invented enemy
## stats anywhere: this is the test bed for open-world combat, not a new system.
##
## Visuals are a placeholder kit-style primitive creature (element-tinted body +
## thorn spines + name/HP labels), matching how the rest of the slice shows
## enemies — the real feral art lands later on the same node.
## =============================================================================

const COMBAT_ARENA_SCENE_PATH := "res://scenes/combat/combat_arena.tscn"
const FERAL_POOL_DIR := "res://data/ferals/"
const StepUpUtil := preload("res://scripts/world/step_up_util.gd")

## The feral this roamer embodies (FeralData resource, from data/ferals/).
@export var feral_data: FeralData = null

## Patrol loop (world positions — the roamer walks the ground plane, so only
## XZ matters for reaching a point; y is the ground it stands on). Authored
## waypoint STRIPS (a chain up a ramp / stair flight) give uneven-ground
## patrols without any navmesh: gravity + the shared step-up lift follow the
## terrain exactly like the Aetherling (see step_up_util.gd).
@export var patrol_points: Array[Vector3] = []
@export var patrol_speed: float = 1.6
## Seconds paused at each waypoint before moving on.
@export var waypoint_pause: float = 1.0
## Downward pull when airborne (keeps the roamer glued to ramps/ledges).
@export var gravity: float = 12.0
## Steps/ledges this creature can hop up (shared cast-based lift).
@export var step_up_height: float = 1.0
## The protagonist within this range triggers a chase.
@export var aggro_radius: float = 8.0
## Close enough to touch the protagonist -> launch combat.
@export var contact_radius: float = 1.8
## Element tint for the placeholder body (defaults to the feral's element).
@export var visual_element: int = -1

var _patrol_index: int = 0
var _pause_left: float = 0.0
var _in_combat: bool = false
## One encounter per spawn — the roamer is consumed by the fight (like a feral
## erupting from the delve, then the battle takes over).
var _spawned_combat: bool = false
var _chasing: bool = false
var _active_arena: Node = null
## Region the battle started in (captured at launch). Only a Hollow Wilds
## victory advances Warden Cinder's "First Roamer" quest (see _report_quest_victory).
var _battle_region_id := "hollow_wilds"
var _body: MeshInstance3D = null
var _label: Label3D = null


func _ready() -> void:
	_build_visuals()
	if patrol_points.is_empty() and feral_data != null:
		# Default: shuffle-step around the spawn point so a bare placement still
		# reads as a roamer.
		patrol_points = [
			global_position,
			global_position + Vector3(3, 0, 0),
			global_position + Vector3(0, 0, 3),
			global_position + Vector3(-3, 0, 0),
		]


func _build_visuals() -> void:
	var element: int = visual_element
	if element < 0 and feral_data != null:
		element = int(feral_data.primary_element)
	var color: Color = ElementData.get_color(element) if element >= 0 else Color(0.5, 0.4, 0.3)

	# Body: low-poly kit-style placeholder (dark underbelly + element-tinted body).
	_body = MeshInstance3D.new()
	_body.name = "Body"
	var sph := SphereMesh.new()
	sph.radius = 0.55
	sph.height = 1.1
	_body.mesh = sph
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = color.darkened(0.25)
	body_mat.roughness = 0.9
	_body.material_override = body_mat
	_body.position = Vector3(0, 0.55, 0)
	add_child(_body)

	# Thorn spines — wilds silhouette, three short cones on the back.
	for i in 3:
		var spine := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.09
		cone.height = 0.5
		spine.mesh = cone
		var spine_mat := StandardMaterial3D.new()
		spine_mat.albedo_color = color.darkened(0.45)
		spine_mat.roughness = 1.0
		spine.material_override = spine_mat
		spine.position = Vector3(-0.2 + i * 0.2, 1.0, -0.15)
		spine.rotation_degrees.x = -20.0
		add_child(spine)

	# Glowing eyes: the only warm light on a feral in the dark wilds.
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.06
		es.height = 0.12
		eye.mesh = es
		var eye_mat := StandardMaterial3D.new()
		eye_mat.albedo_color = Color(1.0, 0.5, 0.2)
		eye_mat.emission_enabled = true
		eye_mat.emission = Color(1.0, 0.45, 0.15)
		eye_mat.emission_energy_multiplier = 1.5
		eye.material_override = eye_mat
		eye.position = Vector3(0.22 * side, 0.72, -0.42)
		add_child(eye)

	# Name/HP label (open-world readability).
	_label = Label3D.new()
	_label.name = "FeralLabel"
	_label.position = Vector3(0, 1.9, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 28
	_label.modulate = color
	_label.text = feral_data.display_name if feral_data != null else "Feral"
	add_child(_label)

	# Walk collision: a capsule the size of the creature.
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.0
	col.shape = cap
	col.position = Vector3(0, 0.55, 0)
	add_child(col)


func _physics_process(delta: float) -> void:
	if _in_combat:
		velocity = Vector3.ZERO
		return

	var protagonist := _find_protagonist()
	if protagonist != null:
		var to_p := protagonist.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		if dist <= aggro_radius:
			_chasing = true
		elif dist > aggro_radius * 1.6:
			# Lost the player — wander back to the patrol loop.
			_chasing = false
		if _chasing:
			if dist <= contact_radius:
				velocity = Vector3.ZERO
				_launch_combat()
			else:
				velocity = to_p.normalized() * (patrol_speed * 1.7)
				_face(velocity)
		else:
			_patrol(delta)
	else:
		_patrol(delta)

	# Intended horizontal travel this frame (captured BEFORE move_and_slide —
	# a fully blocked body has its velocity component zeroed by the slide).
	var move_xz := Vector2(velocity.x, velocity.z)
	# Ground-following: gravity when airborne so the roamer descends onto
	# ramps/ledges instead of drifting at constant height (flat scenes are
	# unaffected: a grounded roamer never accumulates gravity).
	if not is_on_floor():
		velocity.y -= gravity * delta

	var xz_before := Vector2(global_position.x, global_position.z)
	move_and_slide()
	# Step-up, exactly like the Aetherling: only when GROUNDED and actually
	# BLOCKED (this frame's horizontal displacement fell well short of the
	# expected travel) — never on open ground or while climbing a ramp. The
	# blocked-only gate is what keeps a stair flight from double-lifting.
	if is_on_floor() and move_xz.length() > 0.01:
		var xz_after := Vector2(global_position.x, global_position.z)
		var moved := xz_before.distance_to(xz_after)
		var expected := move_xz.length() * delta
		if moved < expected * 0.6:
			StepUpUtil.try_step_up(self,
				Vector3(move_xz.x, 0.0, move_xz.y).normalized(), step_up_height)


func _patrol(delta: float) -> void:
	if patrol_points.is_empty():
		velocity = Vector3.ZERO
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		velocity = Vector3.ZERO
		return
	var wp: Vector3 = patrol_points[_patrol_index % patrol_points.size()]
	var to_wp := wp - global_position
	to_wp.y = 0.0
	if to_wp.length() < 0.3:
		_patrol_index += 1
		_pause_left = waypoint_pause
		velocity = Vector3.ZERO
		return
	velocity = to_wp.normalized() * patrol_speed
	_face(velocity)


func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func _find_protagonist() -> Node3D:
	# Search from the tree root: the protagonist lives deep under the scene's
	# SubViewport, and test rigs parent a stand-in under an autoload node — the
	# root search finds both.
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.find_child("AetherlingProtagonist25D", true, false) as Node3D


## Launch a real feral battle — the delve demo's exact handoff (combat_arena.tscn
## Control carrying the CombatManager, start_combat with region/difficulty and
## the EnemyLevelScaler-resolved enemy level).
func _launch_combat() -> bool:
	if _spawned_combat:
		return false
	if not ResourceLoader.exists(COMBAT_ARENA_SCENE_PATH):
		return false
	var arena = load(COMBAT_ARENA_SCENE_PATH).instantiate()
	var combat_manager = arena as CombatManager
	if combat_manager == null:
		arena.queue_free()
		return false

	var enemy_team := _build_enemy_team()
	var player_team := _build_player_team()
	if enemy_team.is_empty() or player_team.is_empty():
		arena.queue_free()
		return false

	_spawned_combat = true
	_in_combat = true

	var gm = get_node_or_null("/root/GameManager")
	var region_id := "hollow_wilds"
	var difficulty := "Normal"
	var enemy_lvl := 1
	if gm != null:
		region_id = gm.world_manager.current_region_id if gm.world_manager != null else "hollow_wilds"
		enemy_lvl = gm.resolve_enemy_level(player_team, region_id)
		difficulty = gm.get_selected_difficulty() if gm.has_method("get_selected_difficulty") else "Normal"
	_battle_region_id = region_id

	combat_manager.start_combat(player_team, enemy_team, 1, region_id, difficulty, enemy_lvl)
	combat_manager.combat_ended.connect(_on_combat_ended)

	var combat_ui = arena.get_node_or_null("CombatUI")
	if combat_ui != null and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)

	# Swap the world view for the battle arena (mirrors aetherling_delve_demo).
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var scene := tree.current_scene
		if scene.has_node("SubViewportContainer"):
			scene.get_node("SubViewportContainer").visible = false
		if scene.has_node("HUD"):
			scene.get_node("HUD").visible = false
		scene.add_child(arena)
	_active_arena = arena
	return true


## One enemy: this roamer's own feral. (A lone patrol is a lighter encounter
## than the delve's 2-3 eruption — the deeper placements pack 2 roamers close
## together so the party can pull multiple.)
func _build_enemy_team() -> Array:
	if feral_data != null:
		return [feral_data]
	var pool := _load_feral_pool()
	return pool.slice(0, 1)


## Existing FeralData pool from data/ferals/ (mirrors main_menu._load_feral_pool).
func _load_feral_pool() -> Array:
	var pool: Array = []
	var dir := DirAccess.open(FERAL_POOL_DIR)
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "":
			if file.ends_with(".tres") or file.ends_with(".res"):
				var res = load(FERAL_POOL_DIR + file)
				if res is FeralData:
					pool.append(res)
			file = dir.get_next()
	return pool


## Player's active team (GameManager.team), or a fallback of 3 heroes from
## data/heroes/ when no team is set (mirrors the delve demo's fallback).
func _build_player_team() -> Array:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.team.size() >= 1:
		return gm.team.duplicate()
	var pool: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "" and pool.size() < 3:
			if file.ends_with(".tres"):
				var resource = load("res://data/heroes/" + file)
				if resource is HeroData:
					pool.append(resource)
			file = dir.get_next()
	return pool


## Restore the world view once the battle concludes.
func _on_combat_ended(result: String) -> void:
	_in_combat = false
	_report_quest_victory(result)
	if _active_arena != null and is_instance_valid(_active_arena):
		_active_arena.queue_free()
	_active_arena = null
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var scene := tree.current_scene
		if scene.has_node("SubViewportContainer"):
			scene.get_node("SubViewportContainer").visible = true
		if scene.has_node("HUD"):
			scene.get_node("HUD").visible = true


## "First Roamer" quest hook (2026-08-11 L2 slice). A win over a Hollow Wilds
## roamer - and only a win, only in the wilds - advances Warden Cinder's quest
## if the player has accepted it, and unlocks the quest's Codex tip. Flag names
## come from the Elder (single source of truth).
func _report_quest_victory(result: String) -> void:
	if result != "victory" or _battle_region_id != "hollow_wilds":
		return
	var gm := get_node_or_null("/root/GameManager")
	if gm == null or not gm.has_method("get_player_flag"):
		return
	if not gm.get_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false):
		return
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_DONE, true)
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_method("notify"):
		tut.notify("first_roamer_victory")
