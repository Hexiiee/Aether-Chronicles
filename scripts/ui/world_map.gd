extends Control
class_name WorldMap

## =============================================================================
## FULLSCREEN WORLD MAP — the real map that replaces the old "coming soon"
## placeholder (scenes/ui/map_system.tscn). Consumes MapSystem (the already-
## built POI/logic layer) through a shared MapView component, and adds the
## Genshin-style toggle filter bar + a detail/readout panel for the hovered POI.
##
## Opening this is what the hub's "World Map" button and the Shard Beacon [E]
## interaction were already wired to do — they just pointed at the stub before.
## =============================================================================

const MapSystemClass := preload("res://scripts/systems/map_system.gd")
const MapViewScene := preload("res://scenes/ui/map_view.tscn")
const FastTravelClass := preload("res://scripts/systems/fast_travel.gd")

@onready var _panel: PanelContainer = $Panel
@onready var _map_host: Control = $Panel/VBox/MapHost
@onready var _filter_bar: HBoxContainer = $Panel/VBox/FilterBar
@onready var _detail: Label = $Panel/VBox/Detail

var _map = null
var _map_system: MapSystem = null


func _ready() -> void:
	_build_map_system()
	_map = MapViewScene.instantiate()
	_map.compact = false
	_map.map_system = _map_system
	_map.poi_clicked.connect(_on_poi_clicked)
	_map.poi_hovered.connect(_on_poi_hovered)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_host.add_child(_map)
	_build_filter_bar()
	_apply_burrow_theme()
	_refresh()
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)


## =============================================================================
## BURROW FRAME — matches the main menu's gold-lantern visual language
## =============================================================================
## Purely presentational: reuses MenuBurrowTheme (the same parchment/wood/
## lantern palette + fonts the main menu's burrow pass uses) so the map screen
## reads as part of the same game. Every lookup is null-guarded — a trimmed
## scene or the headless harness degrades to "unstyled" rather than erroring.
## =============================================================================

func _apply_burrow_theme() -> void:
	# Parchment plate behind the whole panel (aged-wood frame feel).
	if _panel != null:
		_panel.add_theme_stylebox_override("panel", MenuBurrowTheme.parchment_stylebox())

	# Title: warm lantern-gold serif with the same dark outline as the menu.
	var title := get_node_or_null("Panel/VBox/Title") as Label
	if title != null:
		var display := MenuBurrowTheme.display_font()
		if display != null:
			title.add_theme_font_override("font", display)
		title.add_theme_font_size_override("font_size", 30)
		title.add_theme_color_override("font_color", MenuBurrowTheme.LANTERN)
		title.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.85))
		title.add_theme_constant_override("outline_size", 5)

	# A thin gold divider under the title (added once).
	var vbox := _panel.get_node_or_null("VBox") as VBoxContainer
	if vbox != null and vbox.get_node_or_null("TitleSep") == null:
		var sep := ColorRect.new()
		sep.name = "TitleSep"
		sep.color = Color(MenuBurrowTheme.LANTERN.r, MenuBurrowTheme.LANTERN.g, MenuBurrowTheme.LANTERN.b, 0.55)
		sep.custom_minimum_size = Vector2(240, 2)
		sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vbox.add_child(sep)
		vbox.move_child(sep, 1)

	# Body copy — parchment-toned serif (same as the menu's stats panel).
	if _detail != null:
		_style_body_label(_detail)
	var hint := get_node_or_null("Panel/VBox/CloseHint") as Label
	if hint != null:
		_style_body_label(hint)

	# Filter bar buttons — carved-plate plates with a lantern hover rim.
	for btn in _filter_bar.get_children():
		if btn is Button:
			_style_filter_button(btn as Button)

	# Warm the overlay dim slightly so it sits with the lantern palette.
	var dim := get_node_or_null("Dim") as ColorRect
	if dim != null:
		dim.color = Color(0.03, 0.02, 0.04, 0.62)


func _style_body_label(lbl: Label) -> void:
	var body := MenuBurrowTheme.body_font()
	if body != null:
		lbl.add_theme_font_override("font", body)
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", MenuBurrowTheme.PARCHMENT_D)


func _style_filter_button(btn: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.12, 0.08, 0.85)
	sb.border_color = Color(0.36, 0.26, 0.16, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.16, 0.10, 0.95)
	hover.border_color = MenuBurrowTheme.LANTERN
	btn.add_theme_stylebox_override("hover", hover)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.12, 0.09, 0.06, 1.0)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", MenuBurrowTheme.PARCHMENT)


func _build_map_system() -> void:
	_map_system = MapSystemClass.new()
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	# Region discovery is tracked by WorldManager.visited_regions.
	_map_system.is_region_discovered_callback = func(region_id: String) -> bool:
		var wm = gm.world_manager
		if wm != null and wm.visited_regions.has(region_id):
			return true
		return gm.get_player_flag("region_%s" % region_id, false)
	# One-time chest looted state (persisted in player flags).
	_map_system.is_chest_looted_callback = func(chest_id: String) -> bool:
		return gm.get_player_flag("chest_%s" % chest_id, false)
	# Boss/calamity active — surface when any calamity dungeon is flagged.
	_map_system.is_boss_active_callback = func() -> bool:
		return gm.get_player_flag("boss_active", false)
	# Live Hollow Peddler instance (null when not spawned).
	var peddler = get_node_or_null("/root/HollowPeddler")
	if peddler != null and peddler.is_expired(_now_unix()) == false:
		_map_system.peddler = peddler


func _now_unix() -> int:
	return int(Time.get_unix_time_from_system())


func _build_filter_bar() -> void:
	for def in [
		{"label": "All", "cat": ""},
		{"label": "Beacons", "cat": MapSystemClass.FILTER_BEACONS},
		{"label": "Dungeons", "cat": MapSystemClass.FILTER_DUNGEONS},
		{"label": "Peddler", "cat": MapSystemClass.FILTER_PEDDLER},
	]:
		var btn := Button.new()
		btn.text = def["label"]
		btn.custom_minimum_size = Vector2(110, 34)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_filter_pressed.bind(def["cat"]))
		_filter_bar.add_child(btn)


func _on_filter_pressed(category: String) -> void:
	if _map != null:
		_map.set_filter(category)
	_refresh()


func _refresh() -> void:
	if _map != null:
		var wm = _gm_world_manager()
		var player_pos := Vector2.ZERO
		if wm != null:
			player_pos = _region_position(wm.current_region_id)
		_map.refresh(player_pos, _now_unix(), _weekday())


func _weekday() -> int:
	var d := Time.get_datetime_dict_from_system()
	return int(d.get("weekday", 1))


func _gm_world_manager():
	var gm := get_node_or_null("/root/GameManager")
	return gm.world_manager if gm != null else null


func _region_position(region_id: String) -> Vector2:
	# Mirror MapSystem._region_position via WaypointRegistry when available.
	for wp in WaypointRegistry.get_all_waypoint_ids():
		if WaypointRegistry.get_region_id(wp) == region_id:
			return WaypointRegistry.get_position(wp)
	return Vector2.ZERO


func _on_poi_clicked(poi: Dictionary) -> void:
	var result := _map_system.click_poi(poi)
	match result.get("action", ""):
		"fast_travel":
			var ft := FastTravelClass.new()
			# Beacon POIs hand us the region id; FastTravel resolves it to the
			# region's canonical beacon waypoint.
			if ft.travel_to(result.get("region_id", "")):
				_detail.text = "Fast-travelling to %s…" % poi.get("display_name", "region")
				queue_free()
			else:
				_detail.text = "Cannot travel there yet."
		"enter_hunt":
			# Hunting grounds are real walkable scenes — enter via WorldManager so
			# region state + scene swap happen together, the same path the
			# WildsGate interactable uses. The map POI lands at the region's
			# canonical entry fringe (RegionData.get_entry_spawn) via the transient
			# spawn override. Regions without a registered scene (hunt POIs for
			# unbuilt regions) are locked instead of silently flipping region
			# state with nowhere to go.
			var gm := get_node_or_null("/root/GameManager")
			if gm != null and gm.world_manager != null:
				var region_id: String = result.get("region_id", "")
				var scene_path: String = gm.world_manager.get_region_scene_path(region_id)
				if scene_path.is_empty():
					_detail.text = "%s isn't open yet — return when the breach stirs." % poi.get("display_name", "This hunting ground")
				else:
					_detail.text = "Entering %s…" % poi.get("display_name", "Hunting Ground")
					queue_free()
					if gm.has_method("consume_world_spawn_override"):
						gm.world_spawn_override = RegionData.get_entry_spawn(region_id)
					gm.world_manager.enter_region(region_id)
			else:
				_detail.text = "Cannot enter that hunting ground yet."
		"enter_siege":
			_detail.text = "Entering Feral Siege…"
		"locked":
			_detail.text = "%s is locked for now." % poi.get("display_name", "This")
		"info_ping", "info":
			_detail.text = "%s — visit it in the world to learn more." % poi.get("display_name", "POI")


func _on_poi_hovered(poi: Dictionary) -> void:
	var states: Array = MapSystemClass.IconState.keys()
	var state_name: String = states[int(poi.get("state", 0))]
	_detail.text = "%s  [%s]" % [poi.get("display_name", "POI"), state_name]


func _on_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
