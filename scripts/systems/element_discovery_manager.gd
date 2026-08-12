extends Node
class_name ElementDiscoveryManager

signal element_discovered(element: ElementData.Element)

var player_flags: Dictionary = {}
var discovered_elements: Array[ElementData.Element] = []
var player_flags_dirty: bool = false

func _ready() -> void:
	_load_progress()

func discover_element(element: ElementData.Element) -> void:
	if not ElementData.is_hidden(element):
		return
	if is_discovered(element):
		return
	player_flags["unlocked_" + ElementData.get_element_name(element).to_lower()] = true
	if not discovered_elements.has(int(element)):
		discovered_elements.append(element)
	element_discovered.emit(element)
	_save_progress()

func is_discovered(element: ElementData.Element) -> bool:
	if not ElementData.is_hidden(element):
		return true
	if discovered_elements.has(int(element)):
		return true
	return player_flags.get("unlocked_" + ElementData.get_element_name(element).to_lower(), false)

func get_discovery_percentage() -> float:
	var total_hidden = ElementData.get_all_hidden().size()
	if total_hidden == 0:
		return 100.0
	var discovered = 0
	for elem in ElementData.get_all_hidden():
		if is_discovered(elem):
			discovered += 1
	return discovered / float(total_hidden) * 100.0

func _save_progress() -> void:
	var save_data = {
		"player_flags": player_flags,
		"discovered_elements": discovered_elements.map(func(e: Variant) -> int: return int(e))
	}
	var file = FileAccess.open("user://element_progress.save", FileAccess.WRITE)
	if file:
		file.store_var(save_data)
		file.close()

func save_progress() -> void:
	_save_progress()

## Public reload entry point (mirrors save_progress): restores flags from disk
## mid-session. GameManager.load_game() orchestrates the subsystem loads and
## needs this so region/waypoint flags refresh on a Continue without waiting
## for a full relaunch (Bug B fix).
func load_progress() -> void:
	_load_progress()

func _load_progress() -> void:
	if not FileAccess.file_exists("user://element_progress.save"):
		return
	var file = FileAccess.open("user://element_progress.save", FileAccess.READ)
	if file:
		var save_data = file.get_var()
		file.close()
		if save_data is Dictionary:
			player_flags = save_data.get("player_flags", {})
			discovered_elements.clear()
			for e in save_data.get("discovered_elements", []):
				discovered_elements.append(e as ElementData.Element)

func reset_progress() -> void:
	player_flags.clear()
	discovered_elements.clear()
	if FileAccess.file_exists("user://element_progress.save"):
		DirAccess.remove_absolute("user://element_progress.save")

func get_flag(flag_name: String, default: bool = false) -> bool:
	return player_flags.get(flag_name, default)

func set_flag(flag_name: String, value: bool) -> void:
	if player_flags.get(flag_name, false) == value:
		return
	player_flags[flag_name] = value
	_save_progress()
	player_flags_dirty = true

func mark_discovered(element: ElementData.Element) -> void:
	discover_element(element)
