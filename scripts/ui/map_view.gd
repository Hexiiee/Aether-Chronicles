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

## Per-region theme tint for the region tiles (full World Map). Nations use
## their native element colour (ElementData.COLORS); the wilds/dungeons use the
## kit palette tones they render in (build_stonewarren_kit.py PAL). No new art
## — the same palette data the 3D world and the main menu already use.
const REGION_TINTS: Dictionary = {
	# Nations — native element colours.
	"emberhold": Color("#FF4500"),
	"mirrorfen": Color("#1E90FF"),
	"stonewarren": Color("#8B4513"),
	"kitehollow": Color("#87CEEB"),
	"voltspire": Color("#FFD700"),
	"dawnvault": Color("#FFFACD"),
	# Built wilds — kit palette tones (loam / shale / root).
	"hollow_wilds": Color("#5E4630"),
	"ash_reaches": Color("#6B5F52"),
	"root_fen": Color("#4E3826"),
	# Outer wilds — hidden-element colours.
	"shadow_abyss": Color("#4B0082"),
	"frozen_peaks": Color("#E0FFFF"),
	"sona_valley": Color("#DA70D6"),
	"aether_gateway": Color("#9400D3"),
	"aetherfall": Color("#B44AE3"),  # Aetherfall Valley (Aether wild, SE of the hub)
	# Dungeons.
	"wardens_hold_interior": Color("#6E5A45"),  # safe stone stronghold hall (Warden's Hold)
	"gate_verge_warrens": Color("#3A2A1C"),
	"whispering_catacombs": Color("#3A2A1C"),
	"frozen_summit": Color("#E0FFFF"),
	"symphony_of_spires": Color("#DA70D6"),
	"aether_rift": Color("#9400D3"),
	"philippines_typhoon": Color("#1567B2"),
}
## Fallback tile tint (kit StoneDark) for any region without an authored entry.
const TINT_FALLBACK := Color("#6E635A")

## Lantern gold (MenuBurrowTheme.LANTERN) — the reveal glow's inner ring.
const LANTERN_GOLD := Color(1.0, 0.78, 0.42)

## Session-scoped cache of the last known discovered state per region (static so
## the fullscreen map remembers across open/close within a session). First-ever
## view in a session initialises silently — the flourish only plays for regions
## that flip to discovered AFTER the map has been seen once.
static var _last_known_discovered: Dictionary = {}
## Active one-shot reveal effects: region_id -> start ticks msec.
var _reveal_effects: Dictionary = {}
const REVEAL_DURATION_MS := 1200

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


func _process(_delta: float) -> void:
	# Redraw only while something is animating (an active peddler ring or a live
	# reveal flourish) — otherwise the map is static and stays idle.
	if _needs_animation():
		_prune_reveal_effects()
		queue_redraw()


func _needs_animation() -> bool:
	if _reveal_effects.size() > 0:
		return true
	for p in _pois:
		if int(p.get("type", -1)) == MapSystem.PoiType.PEDDLER and int(p.get("state", -1)) == MapSystem.IconState.ACTIVE:
			return true
	return false


func _prune_reveal_effects() -> void:
	var now := Time.get_ticks_msec()
	for rid in _reveal_effects.keys():
		if now - int(_reveal_effects[rid]) > REVEAL_DURATION_MS:
			_reveal_effects.erase(rid)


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
	_detect_reveals()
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


## Queue the one-shot reveal flourish when a region flips to discovered (full
## map only — the minimap never touches the session cache so it cannot pre-arm
## the fullscreen map's moment). The static is also the memory across map
## open/close within a session; the first-ever view initialises silently.
func _detect_reveals() -> void:
	if compact:
		return
	for rid in _region_footprints.keys():
		var now: bool = _region_footprints[rid]["discovered"]
		var was: Variant = _last_known_discovered.get(rid, null)
		if was == null:
			_last_known_discovered[rid] = now
		elif not was and now:
			_reveal_effects[rid] = Time.get_ticks_msec()
			_last_known_discovered[rid] = true
		else:
			_last_known_discovered[rid] = now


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
			var base: Color = _region_tint(rid)
			if not fp["discovered"]:
				# Dark obscured tile (the fog) with a hinted theme outline so the
				# map teases what is out there without spoiling it.
				draw_rect(rect, Color(0.05, 0.06, 0.09, 0.82))
				var hint := base.darkened(0.58)
				hint.a = 0.45
				draw_rect(rect, hint, false, 2.0)
			else:
				# Discovered: the region's own theme tint + a brighter theme edge.
				var fill := base.darkened(0.30)
				fill.a = 0.26
				draw_rect(rect, fill)
				var edge := base.lightened(0.25)
				edge.a = 0.65
				draw_rect(rect, edge, false, 1.5)

		# One-shot reveal flourish: an expanding theme-tinted glow + inner
		# lantern ring on regions that just flipped to discovered.
		var now_ms := Time.get_ticks_msec()
		for rid in _reveal_effects.keys():
			var start: int = _reveal_effects[rid]
			if now_ms - start > REVEAL_DURATION_MS:
				continue
			var fp2: Dictionary = _region_footprints.get(rid, {})
			if fp2.is_empty():
				continue
			var c2 := _world_to_local(fp2["center"], bounds)
			var rr: float = float(fp2["radius"]) * (size.x / bounds.size.x)
			var t := float(now_ms - start) / float(REVEAL_DURATION_MS)
			var glow_r := rr * (0.35 + 0.75 * t)
			var glow_a := 0.85 * (1.0 - t)
			var base2: Color = _region_tint(rid)
			draw_arc(c2, glow_r, 0, TAU, 48, Color(base2.r, base2.g, base2.b, glow_a), 3.0)
			draw_arc(c2, glow_r * 0.8, 0, TAU, 48, Color(LANTERN_GOLD.r, LANTERN_GOLD.g, LANTERN_GOLD.b, glow_a * 0.55), 1.5)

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
		var ptype: int = int(p.get("type", -1))
		var is_peddler := ptype == MapSystem.PoiType.PEDDLER
		if is_peddler and state == MapSystem.IconState.ACTIVE:
			# Countdown ring around the peddler — pulsing so the time-limited
			# visitor reads as alive and worth chasing.
			var lf := float(p.get("life_fraction", 1.0))
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
			var ring_r := r + 5.0 + pulse * 1.5
			var ring_a := 0.65 + 0.30 * pulse
			draw_arc(pos, ring_r, -PI / 2.0, -PI / 2.0 + TAU * lf, 24, Color(0.9, 0.6, 0.2, ring_a), 3.0)
		_draw_poi_shape(pos, r, col, ptype)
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


## One distinct shape per POI type (the MapSystem.POI_ICON concepts drawn as
## simple geometry): beacon = 4-point lantern star, hunting = shard triangle,
## dungeon = gate-rune square, boss = hexagon, siege = portal double-ring,
## chest = small square, peddler = circle. State colouring stays unchanged.
func _draw_poi_shape(pos: Vector2, r: float, col: Color, ptype: int) -> void:
	match ptype:
		MapSystem.PoiType.SHARD_BEACON:
			draw_colored_polygon(_star4(pos, r), col)
		MapSystem.PoiType.HUNTING_GROUND:
			draw_colored_polygon([
				pos + Vector2(0, -r),
				pos + Vector2(r * 0.85, r * 0.7),
				pos + Vector2(-r * 0.85, r * 0.7),
			], col)
		MapSystem.PoiType.DUNGEON:
			draw_rect(Rect2(pos - Vector2(r * 0.7, r * 0.7), Vector2(r * 1.4, r * 1.4)), col)
		MapSystem.PoiType.BOSS_SPAWN:
			draw_colored_polygon(_hex(pos, r), col)
		MapSystem.PoiType.FERAL_SIEGE:
			draw_circle(pos, r, col)
			draw_arc(pos, r * 0.62, 0, TAU, 20, col.lightened(0.35), 1.5)
		MapSystem.PoiType.CHEST:
			draw_rect(Rect2(pos - Vector2(r * 0.55, r * 0.55), Vector2(r * 1.1, r * 1.1)), col)
		MapSystem.PoiType.PEDDLER:
			draw_circle(pos, r, col)
		_:
			draw_circle(pos, r, col)


## 4-point star (the beacon "lantern"): outer tips at `r`, inner tips at 0.45r.
func _star4(pos: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var inner := r * 0.45
	for i in 8:
		var ang := float(i) * PI / 4.0 - PI / 2.0
		var rad := r if i % 2 == 0 else inner
		pts.append(pos + Vector2(cos(ang), sin(ang)) * rad)
	return pts


## Regular hexagon (the boss "threat" marker).
func _hex(pos: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var ang := float(i) * TAU / 6.0 - PI / 2.0
		pts.append(pos + Vector2(cos(ang), sin(ang)) * r)
	return pts


## Themed tint for a region's tile (authored REGION_TINTS, kit StoneDark
## fallback for anything unlisted).
static func _region_tint(region_id: String) -> Color:
	return REGION_TINTS.get(region_id, TINT_FALLBACK)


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
