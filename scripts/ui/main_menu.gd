extends Control
class_name MainMenu

@onready var quick_battle_button: Button = $QuickBattleButton
@onready var team_builder_button: Button = $TeamBuilderButton
@onready var discovery_label: Label = $DiscoveryPanel/DiscoveryLabel

func _ready() -> void:
	quick_battle_button.pressed.connect(_on_quick_battle)
	team_builder_button.pressed.connect(_on_team_builder)
	_update_discovery_label()

func _update_discovery_label() -> void:
	var manager = get_node("/root/GameManager") as GameManager
	if manager and manager.element_discovery:
		var pct = manager.element_discovery.get_discovery_percentage()
		discovery_label.text = "Hidden Elements Discovered: %.0f / 4 (%.0f%%)" % [pct / 25.0 * 4.0, pct]

func _on_quick_battle() -> void:
	var team_builder = preload("res://scenes/ui/team_builder.tscn").instantiate()
	get_tree().current_scene.add_child(team_builder)
	team_builder.team_confirmed.connect(_start_combat)

func _on_team_builder() -> void:
	var team_builder = preload("res://scenes/ui/team_builder.tscn").instantiate()
	get_tree().current_scene.add_child(team_builder)
	team_builder.team_confirmed.connect(_start_combat)

func _start_combat(team: Array[HeroData]) -> void:
	var arena = preload("res://scenes/combat/combat_arena.tscn").instantiate()
	get_tree().current_scene.add_child(arena)

	var enemy_team: Array[HeroData] = []
	var dir = DirAccess.open("res://data/heroes/")
	if dir:
		dir.list_dir_begin()
		var file = dir.get_next()
		while file != "" and enemy_team.size() < 3:
			if file.ends_with(".tres"):
				var path = "res://data/heroes/" + file
				var resource = load(path)
				if resource is HeroData and not team.has(resource):
					enemy_team.append(resource)
			file = dir.get_next()

	if enemy_team.size() < 3:
		for hero in team:
			if enemy_team.size() < 3:
				enemy_team.append(hero)

	var combat_manager = arena.get_node("CombatArena") as CombatManager
	if combat_manager:
		combat_manager.start_combat(team, enemy_team, 1)

	var combat_ui = arena.get_node("CombatUI") as CombatUI
	if combat_ui:
		combat_ui.initialize(combat_manager)

# Skill assignment now lives in CombatManager.start_combat via
# SkillLoadoutManager (auto by primary element, non-mutating). Removed the
# old _ensure_skills hack that mutated the shared cached HeroData resource.
