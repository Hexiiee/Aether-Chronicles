class_name World3DStage
extends Node3D

## 3D Environment Stage providing background lighting, depth scenery,
## 3D floor geometry, and 2.5D camera positioning.

@onready var camera_3d: Camera3D = $Camera3D
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var player_spawns: Node3D = $PlayerSpawns
@onready var enemy_spawns: Node3D = $EnemySpawns

func _ready() -> void:
	setup_stage_lighting()

func setup_stage_lighting() -> void:
	if sun_light:
		sun_light.shadow_enabled = true
		sun_light.light_energy = 1.2
		sun_light.rotation_degrees = Vector3(-45, 30, 0)
		
func get_player_spawn_pos(index: int) -> Vector3:
	if player_spawns and index < player_spawns.get_child_count():
		return player_spawns.get_child(index).global_position
	# Fallback grid layout on left side of stage
	return Vector3(-6.0 + (index * 1.5), 0.0, (index % 2) * 1.2 - 0.6)

func get_enemy_spawn_pos(index: int) -> Vector3:
	if enemy_spawns and index < enemy_spawns.get_child_count():
		return enemy_spawns.get_child(index).global_position
	# Fallback grid layout on right side of stage
	return Vector3(6.0 - (index * 1.5), 0.0, (index % 2) * 1.2 - 0.6)
