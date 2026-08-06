extends Resource
class_name HeroData

## Sentinel value meaning "no secondary element assigned yet"
const NONE_ELEMENT: int = -1

@export var id: String
@export var display_name: String
@export var primary_element: ElementData.Element
## Stored as int so -1 can be used as a "no element" sentinel (NONE_ELEMENT)
@export var secondary_element: int = NONE_ELEMENT
@export var base_hp: int = 100
@export var base_atk: int = 50
@export var base_def: int = 30
@export var base_spd: int = 50
@export var base_eva: int = 50
@export var base_crt: int = 50
@export var base_lck: int = 50
@export var skills: Array[SkillData] = []
@export var hidden_unlock_flag: String = ""
@export var portrait_texture: Texture2D
@export var card_art_texture: Texture2D

func has_secondary_element() -> bool:
	return secondary_element != NONE_ELEMENT and secondary_element != int(primary_element)

func get_elemental_stats() -> Dictionary:
	# duplicate(): ElementData.BASE_STATS is the locked, validated 640-point
	# table. get_total_stats() scales this dictionary in place, so handing back
	# the shared reference would permanently corrupt the balance data.
	var stats = ElementData.get_base_stats(primary_element).duplicate()
	if has_secondary_element():
		var secondary_stats = ElementData.get_base_stats(secondary_element as ElementData.Element)
		for key in secondary_stats.keys():
			stats[key] = int(stats.get(key, 0) * 0.5 + secondary_stats.get(key, 0) * 0.5)
	return stats

func get_total_stats(level: int) -> Dictionary:
	var base = get_elemental_stats()
	var lvl: int = int(clamp(level, 1, 500))
	var growth: float = 1.0
	if lvl <= 100:
		growth = 1.0 + (lvl - 1) * 0.015
	elif lvl <= 300:
		growth = 2.485 + (lvl - 100) * 0.0075
	else:
		growth = 3.985 + (lvl - 300) * 0.0035
	for key in base.keys():
		base[key] = int(base[key] * growth)
	return base

func is_hidden() -> bool:
	var hidden = ElementData.is_hidden(primary_element)
	if has_secondary_element():
		hidden = hidden or ElementData.is_hidden(secondary_element as ElementData.Element)
	return hidden

func is_unlocked(player_flags: Dictionary) -> bool:
	if hidden_unlock_flag.is_empty():
		return true
	return player_flags.get(hidden_unlock_flag, false)
