extends Node

signal condition_met(condition_id: String, element: int)

var unlocked_elements: Dictionary = {}

# Set by GameManager._ready (game_manager.gd). Avoids a compile-time
# dependency on the GameManager autoload global, which would otherwise
# create a circular reference: game_manager.gd preloads this script, but
# this script referenced the GameManager global at compile time.
var game_manager_ref

var catacombs_cleared: bool = false
var umbra_in_collection: bool = false
var frozen_summit_visited: bool = false
var diverse_battle_wins: int = 0
var typhoon_dungeon_defeated: bool = false

func _ready() -> void:
	pass

func check_and_unlock_all() -> void:
	for elem in ElementData.get_all_hidden():
		_try_unlock(elem)

func _try_unlock(element: ElementData.Element) -> bool:
	if game_manager_ref.element_discovery.is_discovered(element):
		return false

	var condition_met_flag = false
	match element:
		ElementData.Element.UMBRA:
			condition_met_flag = catacombs_cleared
		ElementData.Element.GLACIES:
			condition_met_flag = umbra_in_collection and frozen_summit_visited
		ElementData.Element.SONA:
			condition_met_flag = diverse_battle_wins >= 10
		ElementData.Element.AETHER:
			condition_met_flag = typhoon_dungeon_defeated

	if not condition_met_flag:
		return false

	game_manager_ref.element_discovery.discover_element(element)
	unlocked_elements[element] = true
	condition_met.emit(ElementData.get_element_name(element).to_lower(), element)
	return true

func on_dungeon_cleared(dungeon_id: String) -> void:
	match dungeon_id:
		"whispering_catacombs":
			catacombs_cleared = true
		"philippines_typhoon":
			typhoon_dungeon_defeated = true
	check_and_unlock_all()

func on_hero_added_to_collection(hero: HeroData) -> void:
	if hero.primary_element == ElementData.Element.UMBRA:
		umbra_in_collection = true
	check_and_unlock_all()

func on_location_visited(location_id: String) -> void:
	if location_id == "frozen_summit":
		frozen_summit_visited = true
	check_and_unlock_all()

func on_battle_victory(team: Array[HeroData]) -> void:
	var unique_elements: Dictionary = {}
	for hero in team:
		unique_elements[hero.primary_element] = true
	if unique_elements.size() >= 3:
		diverse_battle_wins += 1
	check_and_unlock_all()

func reset() -> void:
	catacombs_cleared = false
	umbra_in_collection = false
	frozen_summit_visited = false
	diverse_battle_wins = 0
	typhoon_dungeon_defeated = false
	unlocked_elements.clear()
