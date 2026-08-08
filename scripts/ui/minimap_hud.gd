extends Control
class_name MiniMapHUD

## =============================================================================
## MINIMAP HUD — always-on, top-left-under-panel corner map. Reuses the shared
## MapView component in compact mode. Reads live state from GameManager each
## refresh so the player blip and POI states stay current as regions are visited.
## =============================================================================

const MapViewScene := preload("res://scenes/ui/map_view.tscn")
const MapSystemClass := preload("res://scripts/systems/map_system.gd")

@onready var _frame: PanelContainer = $Frame
@onready var _title: Label = $Frame/VBox/Title
@onready var _map_host: Control = $Frame/VBox/MapHost

var _map = null
var _map_system: MapSystem = null
var _refresh_timer: float = 0.0


func _ready() -> void:
	_map_system = MapSystemClass.new()
	_wire_callbacks()
	_map = MapViewScene.instantiate()
	_map.compact = true
	_map.map_system = _map_system
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_host.add_child(_map)
	_refresh()
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)
	# Clicking the minimap opens the full world map.
	_map.poi_clicked.connect(func(_p): _open_full_map())


func _wire_callbacks() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	_map_system.is_region_discovered_callback = func(region_id: String) -> bool:
		var wm = gm.world_manager
		if wm != null and wm.visited_regions.has(region_id):
			return true
		return gm.get_player_flag("region_%s" % region_id, false)
	_map_system.is_chest_looted_callback = func(chest_id: String) -> bool:
		return gm.get_player_flag("chest_%s" % chest_id, false)
	_map_system.is_boss_active_callback = func() -> bool:
		return gm.get_player_flag("boss_active", false)
	var peddler = get_node_or_null("/root/HollowPeddler")
	if peddler != null and not peddler.is_expired(int(Time.get_unix_time_from_system())):
		_map_system.peddler = peddler


func _refresh() -> void:
	if _map == null:
		return
	var wm = get_node_or_null("/root/GameManager/world_manager") if get_node_or_null("/root/GameManager") != null else null
	var gm := get_node_or_null("/root/GameManager")
	var player_pos := Vector2.ZERO
	if gm != null and gm.world_manager != null:
		player_pos = _region_position(gm.world_manager.current_region_id)
	var d := Time.get_datetime_dict_from_system()
	var weekday: int = int(d.get("weekday", 1))
	_map.refresh(player_pos, int(Time.get_unix_time_from_system()), weekday)


func _region_position(region_id: String) -> Vector2:
	for wp in WaypointRegistry.get_all_waypoint_ids():
		if WaypointRegistry.get_region_id(wp) == region_id:
			return WaypointRegistry.get_position(wp)
	return Vector2.ZERO


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer >= 1.0:
		_refresh_timer = 0.0
		_refresh()


func _open_full_map() -> void:
	var map_scene = load("res://scenes/ui/world_map.tscn")
	if map_scene != null and get_node_or_null("/root/GameManager") != null:
		var tree := get_tree()
		if tree.current_scene != null and tree.current_scene.get_node_or_null("WorldMapOverlay") == null:
			var overlay = map_scene.instantiate()
			overlay.name = "WorldMapOverlay"
			tree.current_scene.add_child(overlay)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_open_full_map()
