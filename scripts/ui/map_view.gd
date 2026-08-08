extends Control
class_name MapView

## =============================================================================
## SHARED MAP RENDERER — Genshin-style world map surface.
##
## One component consumed by BOTH the fullscreen World Map (world_map.tscn)
## and the always-on Minimap HUD (minimap_hud.tscn), so we never build two
## POI renderers. It reads POI state from MapSystem.build_pois() and draws:
##   - a stylized backdrop
##   - one marker per POI, coloured by IconState, labelled on hover
##   - the player's current region as a pulsing blip
##   - the active Hollow Peddler with a countdown ring + edge-arrow indicator
##
## The component is data-driven: it does NOT know about GameManager. The host
## (World Map or Minimap) wires the MapSystem callbacks and passes the instance
## in. Click handling (beacon fast-travel, siege entry, peddler ping) is
## delegated back to the host via signals so each host can decide what "open
## map" / "travel" means in its context.
## =============================================================================

signal poi_clicked(poi: Dictionary)
signal poi_hovered(poi: Dictionary)

const POI_COLOR: Dictionary = {
	MapSystem.IconState.UNDISCOVERED: Color(0.45, 0.45, 0.5, 1.0),
	MapSystem.IconState.DISCOVERED:   Color(0.55, 0.85, 1.0, 1.0),
	MapSystem.IconState.LOCKED:       Color(0.30, 0.30, 0.34, 1.0),
	MapSystem.IconState.ACTIVE:       Color(1.0, 0.78, 0.25, 1.0),
	MapSystem.IconState.LOST:         Color(0.6, 0.6, 0.6, 0.55),
}

## The MapSystem instance that supplies POI state. Set by the host before
## refresh() is first called.
var map_system: MapSystem = null

## Compact mode = minimap (no labels, smaller markers, no filter bar).
var compact: bool = false

## Optional fixed world rect; when null, bounds are derived from POI positions.
var world_rect: Rect2 = Rect2(0, 0, 0, 0)

var _pois: Array = []
var _player_pos: Vector2 = Vector2.ZERO
var _hovered_index: int = -1
var _filter: String = ""
var _marker_radius: float = 10.0

## Region-level fog state, derived from the POI cluster each refresh. Keyed by
## region id -> {"center": Vector2, "radius": float, "discovered": bool,
## "display_name": String}. Undiscovered regions render as a dark "???" tile
## (full World Map only). Mirrors the locked-element-card convention.
var _region_footprints: Dictionary = {}

@onready var _bg: ColorRect = $Backdrop
@onready var _labels: Control = $Labels


func _ready() -> void:
	refresh()


## Rebuild the POI list and redraw. `player_pos` is the player's current world
## position (from WorldManager) used to place the player blip. `now_unix` /
## `weekday` are forwarded to MapSystem for time-gated POIs.
func refresh(player_pos: Vector2 = Vector2.ZERO, now_unix: int = 0, weekday: int = 1) -> void:
	_player_pos = player_pos
	if map_system == null:
		_pois = []
	else:
		_pois = map_system.build_pois(now_unix, weekday)
	if _filter != "":
		_pois = map_system.filter_pois(_pois, _filter)
	_compute_region_footprints()
	queue_redraw()
	_rebuild_labels()


## Set the active World Map filter category ("" = show all). Only meaningful in
## full mode; the minimap ignores it.
func set_filter(category: String) -> void:
	_filter = category
	refresh(_player_pos)


func _compute_bounds() -> Rect2:
	if world_rect.size.x > 0 and world_rect.size.y > 0:
		return world_rect
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	for p in _pois:
		var pos: Vector2 = p.get("position", Vector2.ZERO)
		min_x = min(min_x, pos.x)
		min_y = min(min_y, pos.y)
		max_x = max(max_x, pos.x)
		max_y = max(max_y, pos.y)
	min_x = min(min_x, _player_pos.x)
	min_y = min(min_y, _player_pos.y)
	max_x = max(max_x, _player_pos.x)
	max_y = max(max_y, _player_pos.y)
	if not is_finite(min_x):
		return Rect2(0, 0, 512, 512)
	# Pad by 10% so edge markers aren't clipped.
	var pad_x := (max_x - min_x) * 0.10 + 40.0
	var pad_y := (max_y - min_y) * 0.10 + 40.0
	return Rect2(min_x - pad_x, min_y - pad_y, (max_x - min_x) + pad_x * 2.0, (max_y - min_y) + pad_y * 2.0)


## Group POIs by region and derive an approximate circular footprint from the
## POI cluster positions. A region is "discovered" once any of its POIs reports
## a discovered/active state (the beacon is the canonical marker). Cost is tiny
## — a few dozen POIs at most.
func _compute_region_footprints() -> void:
	_region_footprints.clear()
	if map_system == null:
		return
	var clusters: Dictionary = {}  # region_id -> [positions...]
	for p in _pois:
		var rid: String = p.get("region_id", "")
		if rid.is_empty():
			continue
		if not clusters.has(rid):
			clusters[rid] = []
		clusters[rid].append(p)

	for rid in clusters.keys():
		var positions: Array = clusters[rid]
		var cx := 0.0
		var cy := 0.0
		for pos in positions:
			cx += pos.get("position", Vector2.ZERO).x
			cy += pos.get("position", Vector2.ZERO).y
		cx /= float(positions.size())
		cy /= float(positions.size())
		var max_dist := 0.0
		for pos in positions:
			max_dist = max(max_dist, pos.get("position", Vector2.ZERO).distance_to(Vector2(cx, cy)))
		# Pad so the tile comfortably contains the POI cluster + labels.
		var radius := max_dist + 36.0
		# Discovered once the beacon POI for the region is DISCOVERED/ACTIVE.
		var discovered := false
		for p in positions:
			var st: int = int(p.get("state", MapSystem.IconState.UNDISCOVERED))
			if st == MapSystem.IconState.DISCOVERED or st == MapSystem.IconState.ACTIVE:
				discovered = true
				break
		var name := ""
		for p in positions:
			if not p.get("display_name", "").ends_with("Beacon") and not p.get("display_name", "").ends_with("Hunting Ground") and not p.get("display_name", "").ends_with("Spawn"):
				name = p.get("display_name", "")
				break
		if name.is_empty() and positions.size() > 0:
			name = positions[0].get("display_name", "").replace(" Beacon", "")
		_region_footprints[rid] = {
			"center": Vector2(cx, cy),
			"radius": radius,
			"discovered": discovered,
			"display_name": name,
		}


## Map a world position to a local pixel position within this control.
func _world_to_local(pos: Vector2, bounds: Rect2) -> Vector2:
	if bounds.size.x <= 0 or bounds.size.y <= 0:
		return Vector2.ZERO
	var fx := (pos.x - bounds.position.x) / bounds.size.x
	var fy := (pos.y - bounds.position.y) / bounds.size.y
	return Vector2(fx * size.x, fy * size.y)


func _draw() -> void:
	if _bg != null:
		_bg.color = Color(0.06, 0.09, 0.16, 0.92) if not compact else Color(0.06, 0.09, 0.16, 0.85)
	var bounds := _compute_bounds()
	if bounds.size.x <= 0 or size.x <= 0:
		return

	# Region-level fog tiles — full World Map only (minimap keeps marker-level
	# dimming per the fog-of-war design). Undiscovered regions are drawn as a
	# dark solid tile with a greyed outline, matching the locked-element-card
	# "???" convention; discovered regions get a faint outline so the map reads
	# as a set of places rather than a scatter of markers.
	if not compact:
		for rid in _region_footprints.keys():
			var fp: Dictionary = _region_footprints[rid]
			var center := _world_to_local(fp["center"], bounds)
			var radius: float = float(fp["radius"]) * (size.x / bounds.size.x)
			var rect := Rect2(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0)
			if not fp["discovered"]:
				# Dark obscured tile + dim outline (the "fog").
				draw_rect(rect, Color(0.05, 0.06, 0.09, 0.82))
				draw_rect(rect, Color(0.30, 0.30, 0.34, 1.0), false, 2.0)
			else:
				# Discovered: subtle filled tint + brighter outline.
				draw_rect(rect, Color(0.20, 0.30, 0.45, 0.18))
				draw_rect(rect, Color(0.45, 0.60, 0.85, 0.55), false, 1.5)

	# Subtle grid for spatial readability.
	var step := 64.0
	for gx in range(0, int(size.x) + 1, int(step)):
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color(1, 1, 1, 0.05), 1.0)
	for gy in range(0, int(size.y) + 1, int(step)):
		draw_line(Vector2(0, gy), Vector2(size.x, gy), Color(1, 1, 1, 0.05), 1.0)

	# POI markers.
	var r := _marker_radius if not compact else 5.0
	for i in range(_pois.size()):
		var p: Dictionary = _pois[i]
		var pos := _world_to_local(p.get("position", Vector2.ZERO), bounds)
		var state: int = int(p.get("state", MapSystem.IconState.UNDISCOVERED))
		var col: Color = POI_COLOR.get(state, Color(1, 1, 1, 1))
		var is_peddler := int(p.get("type", -1)) == MapSystem.PoiType.PEDDLER
		if is_peddler and state == MapSystem.IconState.ACTIVE:
			# Countdown ring around the peddler.
			var lf := float(p.get("life_fraction", 1.0))
			draw_arc(pos, r + 5.0, -PI / 2.0, -PI / 2.0 + TAU * lf, 24, Color(0.9, 0.6, 0.2, 0.9), 3.0)
		draw_circle(pos, r, col)
		if _hovered_index == i and not compact:
			draw_arc(pos, r + 3.0, 0, TAU, 24, Color(1, 1, 1, 0.9), 2.0)

	# Player blip.
	var pp := _world_to_local(_player_pos, bounds)
	draw_circle(pp, r + 2.0 if not compact else r + 1.0, Color(1.0, 1.0, 1.0, 0.95))
	draw_circle(pp, (r + 2.0 if not compact else r + 1.0) * 0.4, Color(0.2, 0.9, 0.5, 1.0))

	# Edge arrow for an off-screen active peddler (Genshin directional ping).
	for p in _pois:
		if map_system != null and map_system.is_edge_arrow_poi(p):
			var pos := _world_to_local(p.get("position", Vector2.ZERO), bounds)
			if pos.x < 0 or pos.y < 0 or pos.x > size.x or pos.y > size.y:
				_draw_edge_arrow(pos)


func _draw_edge_arrow(world_pos: Vector2) -> void:
	var center := size * 0.5
	var dir := (world_pos - center).normalized()
	var edge: Vector2 = center + dir * (min(size.x, size.y) * 0.45)
	draw_circle(edge, 8.0, Color(0.9, 0.6, 0.2, 0.95))


func _rebuild_labels() -> void:
	if _labels == null:
		return
	for c in _labels.get_children():
		c.queue_free()
	if compact:
		return
	var bounds := _compute_bounds()
	# Region titles (full World Map only). Undiscovered regions show "???"
	# in the locked-element-card magenta; discovered show their real name.
	for rid in _region_footprints.keys():
		var fp: Dictionary = _region_footprints[rid]
		var center := _world_to_local(fp["center"], bounds)
		var rlbl := Label.new()
		if fp["discovered"]:
			rlbl.text = fp["display_name"]
			rlbl.modulate = Color(0.85, 0.92, 1.0, 0.9)
		else:
			rlbl.text = "???"
			rlbl.modulate = Color(0.9, 0.3, 0.9, 0.95)  # magenta, locked convention
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.position = center - Vector2(28.0, 9.0)
		rlbl.add_theme_font_size_override("font_size", 16)
		_labels.add_child(rlbl)
	for i in range(_pois.size()):
		var p: Dictionary = _pois[i]
		var pos := _world_to_local(p.get("position", Vector2.ZERO), bounds)
		var lbl := Label.new()
		lbl.text = p.get("display_name", "POI")
		lbl.position = pos + Vector2(12.0, -10.0)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = Color(0.9, 0.95, 1.0, 0.95)
		_labels.add_child(lbl)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var idx := _pick_poi(event.position)
		if idx != _hovered_index:
			_hovered_index = idx
			queue_redraw()
			if idx >= 0:
				poi_hovered.emit(_pois[idx])
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var idx := _pick_poi(event.position)
		if idx >= 0:
			poi_clicked.emit(_pois[idx])


func _pick_poi(local_pos: Vector2) -> int:
	var bounds := _compute_bounds()
	var r := (_marker_radius if not compact else 5.0) + 6.0
	for i in range(_pois.size()):
		var pos := _world_to_local(_pois[i].get("position", Vector2.ZERO), bounds)
		if pos.distance_to(local_pos) <= r:
			return i
	return -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild_labels()
