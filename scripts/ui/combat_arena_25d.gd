class_name CombatArena25D
extends Control

## 2.5D Combat Arena embedding 3D Stage Environment + 2.5D Billboard Units
## connected to the underlying CombatManager backend.

@onready var stage_3d: World3DStage = $SubViewportContainer/SubViewport/World3DStage
@onready var combat_manager: CombatManager = $CombatManager
@onready var combat_ui: CombatUI = $HUD/CombatUI
@onready var log_label: Label = $HUD/BottomPanel/LogLabel
@onready var auto_fight_button: Button = $HUD/BottomPanel/AutoFightButton

var unit_25d_scene: PackedScene = preload("res://scenes/entities/unit_25d.tscn")
var spawned_units: Dictionary = {} # Maps Dictionary unit data -> Unit25D node

func _ready() -> void:
	if auto_fight_button:
		auto_fight_button.pressed.connect(_on_auto_fight_pressed)
		
	if combat_manager:
		combat_manager.damage_dealt.connect(_on_damage_dealt)
		combat_manager.evasion_occurred.connect(_on_evasion_occurred)
		combat_manager.cadence_feedback.connect(_on_cadence_feedback)
		
	setup_demo_25d_battle()

func setup_demo_25d_battle() -> void:
	# Define 3 Player Heroes and 3 Enemies
	var hero_specs := [
		{"name": "Ignis", "element": "Pyre", "atk": 110, "def": 50, "hp": 520},
		{"name": "Kaito", "element": "Aqua", "atk": 95, "def": 65, "hp": 580},
		{"name": "Gaia", "element": "Terra", "atk": 85, "def": 90, "hp": 640}
	]
	var enemy_specs := [
		{"name": "Gloom Fiend", "element": "Umbra", "atk": 100, "def": 55, "hp": 500},
		{"name": "Glacier Beast", "element": "Glacies", "atk": 90, "def": 80, "hp": 600},
		{"name": "Volt Crawler", "element": "Fulmen", "atk": 115, "def": 45, "hp": 460}
	]
	
	# Spawn Player 2.5D Units on 3D Stage
	for i in range(hero_specs.size()):
		var spec: Dictionary = hero_specs[i]
		var spawn_pos := stage_3d.get_player_spawn_pos(i)
		var u_node: Unit25D = unit_25d_scene.instantiate()
		u_node.unit_name = spec["name"]
		u_node.element_name = spec["element"]
		u_node.is_enemy = false
		u_node.max_hp = spec["hp"]
		u_node.current_hp = spec["hp"]
		stage_3d.add_child(u_node)
		u_node.global_position = spawn_pos
		u_node.base_position_3d = spawn_pos
		
	# Spawn Enemy 2.5D Units on 3D Stage
	for i in range(enemy_specs.size()):
		var spec: Dictionary = enemy_specs[i]
		var spawn_pos := stage_3d.get_enemy_spawn_pos(i)
		var u_node: Unit25D = unit_25d_scene.instantiate()
		u_node.unit_name = spec["name"]
		u_node.element_name = spec["element"]
		u_node.is_enemy = true
		u_node.max_hp = spec["hp"]
		u_node.current_hp = spec["hp"]
		stage_3d.add_child(u_node)
		u_node.global_position = spawn_pos
		u_node.base_position_3d = spawn_pos

	append_log("2.5D Stage Loaded. 3D Background & Billboard Sprites Ready.")

func _on_auto_fight_pressed() -> void:
	append_log("Auto Fight Initiated in 2.5D Arena.")

func _on_damage_dealt(target_dict: Variant, damage: int, _element: ElementData.Element) -> void:
	append_log("Hit! Dealt %d damage." % damage)

func _on_evasion_occurred(target_dict: Variant, _element: ElementData.Element) -> void:
	append_log("DODGED! Target evaded the incoming attack.")

func _on_cadence_feedback(_unit_dict: Variant, grade: String, action_type: String, _element: int) -> void:
	append_log("Cadence Timing [%s]: %s!" % [action_type.to_upper(), grade])

func append_log(msg: String) -> void:
	if log_label:
		log_label.text = msg
