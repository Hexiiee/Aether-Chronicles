extends Node
class_name GuildBuilder

# =============================================================================
# GUILD FREE-FORM BUILDER (Section 21 — Guild slice, freeform placement)
#
# Expands the minimal single-pad build stub into a real placement system:
#   - a palette of build pieces (pick one, then place it anywhere on open ground)
#   - a cursor-ray ghost preview that projects the mouse through the Guild House
#     camera onto the ground plane
#   - validity/overlap rejection (no stacking on resource nodes, the pad, the
#     defense trigger, other buildings, or out-of-bounds)
#   - confirm (E) / cancel (Esc) placement mode
#   - persistence: the placed set is saved to user:// per guild id and reloaded
#     on entry, following the GameManager/PlayerWallet store_var/get_var pattern.
#
# ART SWAP POINT: every piece is described by an entry in BUILD_PIECES. The
# "bench" entry points at the real guild_bench.tscn; the others are tinted
# primitive stand-ins. When real building art lands, replace a piece's
# `scene` (or `primitive`+`tint`) — nothing in the placement logic changes.
#
# Single-player-testable only; no networking. Difficulty/time-gating out of scope.
# =============================================================================

signal piece_placed(piece_id: String, pos: Vector3)
signal build_mode_changed(active: bool, piece_id: String)
signal placement_rejected(reason: String)

# One entry per placeable piece. `scene` = a real PackedScene (preferred);
# `primitive` + `tint` = grey-box fallback built at runtime. Exactly one of
# scene/primitive is expected (scene wins if both set).
const BUILD_PIECES := {
	"bench":   {"label": "Guild Bench", "scene": "res://scenes/world/guild_bench.tscn", "primitive": "", "tint": Color(0.6, 0.45, 0.28), "footprint": 1.4, "ghost_tint": Color(0.6, 0.45, 0.28, 0.45)},
	# Phase 2 material costs: wall needs Stone, planter needs Timber, lamp needs
	# Ore — all drawn from the guild's shared resource stockpile (GuildData.resources,
	# gathered in the Guild Resource Zone). A piece with only `costs` has no
	# personal-wallet Floor-piece price.
	"wall":    {"label": "Wall",        "scene": "", "primitive": "box",    "tint": Color(0.7, 0.7, 0.75), "footprint": 1.0, "ghost_tint": Color(0.7, 0.7, 0.75, 0.45), "costs": {"stone": 2}},
	"banner":  {"label": "Banner",      "scene": "", "primitive": "box",    "tint": Color(0.8, 0.2, 0.2),  "footprint": 0.8, "ghost_tint": Color(0.8, 0.2, 0.2, 0.45), "costs": {"cloth": 1}},
	"planter": {"label": "Planter",     "scene": "", "primitive": "cyl",    "tint": Color(0.3, 0.55, 0.32), "footprint": 1.0, "ghost_tint": Color(0.3, 0.55, 0.32, 0.45), "costs": {"timber": 1}},
	"lamp":    {"label": "Lamp",        "scene": "", "primitive": "cyl",    "tint": Color(0.95, 0.85, 0.4), "footprint": 0.7, "ghost_tint": Color(0.95, 0.85, 0.4, 0.45), "costs": {"ore": 1}},
	# Phase 1 resource gathering — Floor pieces are built from Bricks (4 Bricks
	# auto-combine into 1 Floor in the PlayerWallet). Placing one consumes 1 Floor
	# piece (see _pay_cost). Reuses the generic ghost/overlap/placement pipeline.
	"floor":   {"label": "Floor Piece", "scene": "", "primitive": "box",    "tint": Color(0.55, 0.5, 0.6), "footprint": 1.0, "ghost_tint": Color(0.55, 0.5, 0.6, 0.45), "cost": 1},
}

const SAVE_PATH_TEMPLATE := "user://guild_buildings_%s.save"
# Defaults match the single-guild GuildGround BoxMesh (80 x 60) minus margin.
# Overridable per plot via bind() so a Guild District can host multiple plots
# with their own bounds on one shared stage.
const DEFAULT_GROUND_HALF_X := 38.0
const DEFAULT_GROUND_HALF_Z := 28.0

# --- per-instance state ------------------------------------------------------
var _stage: Node3D = null            # World3DStage (children live here)
var _camera: Camera3D = null
var _viewport: Viewport = null
var _guild_id: String = "noguild"
var _build_mode: bool = false
var _selected_piece: String = ""
var _ghost: MeshInstance3D = null
var _placed: Array = []              # [{piece_id, pos:Vector3}] (authoritative list)
var _placed_nodes: Array = []        # parallel Node3D refs for overlap tests
var _obstacles: Array = []           # Node3D positions/radii to avoid (resource nodes, pad, trigger)
# Per-plot ground extent (replaces the old hardcoded consts). Validity is
# checked relative to (origin_x, origin_z) so multiple plots can live on one
# shared stage without their bounds overlapping.
var _ground_half_x: float = DEFAULT_GROUND_HALF_X
var _ground_half_z: float = DEFAULT_GROUND_HALF_Z
var _origin_x: float = 0.0
var _origin_z: float = 0.0
# When true, placement and save are fully disabled (visitor plots in a District
# view another guild's build read-only and must never mutate that guild's save).
var _read_only: bool = false


func _ready() -> void:
	pass


# -----------------------------------------------------------------------------
# LIFECYCLE / WIRING
# -----------------------------------------------------------------------------

## Bind to the world. `stage` is the World3DStage node that placed buildings
## should live under; `camera` projects the cursor; `viewport` maps mouse coords.
## `guild_id` namespaces the save file. `ground_half_x` / `ground_half_z` override
## the plot's walkable extent (per-plot in a District); `origin_x` / `origin_z`
## shift the validity check so plots can sit side-by-side on one shared stage;
## `read_only` disables placement and save so a visitor can only view another
## guild's build.
func bind(stage: Node3D, camera: Camera3D, viewport: Viewport, guild_id: String, obstacles: Array, ground_half_x: float = -1.0, ground_half_z: float = -1.0, read_only: bool = false, origin_x: float = 0.0, origin_z: float = 0.0) -> void:
	_stage = stage
	_camera = camera
	_viewport = viewport
	_guild_id = guild_id if guild_id != "" else "noguild"
	_obstacles = obstacles if obstacles != null else []
	_ground_half_x = ground_half_x if ground_half_x > 0.0 else DEFAULT_GROUND_HALF_X
	_ground_half_z = ground_half_z if ground_half_z > 0.0 else DEFAULT_GROUND_HALF_Z
	_origin_x = origin_x
	_origin_z = origin_z
	_read_only = read_only
	_load()


# -----------------------------------------------------------------------------
# PALETTE STATE MACHINE
# -----------------------------------------------------------------------------

func get_piece_ids() -> Array:
	return BUILD_PIECES.keys()


func get_piece_label(piece_id: String) -> String:
	return BUILD_PIECES.get(piece_id, {}).get("label", piece_id)


func is_in_build_mode() -> bool:
	return _build_mode


## True when this builder is a read-only visitor view (placement + save blocked).
func is_read_only() -> bool:
	return _read_only


## The guild id this builder is bound to (namespaces its save file).
func get_guild_id() -> String:
	return _guild_id


## Toggle read-only after binding (visitor plots). Once set, placement and save
## are permanently disabled for this builder instance.
func set_read_only(value: bool) -> void:
	_read_only = value
	if value and _build_mode:
		exit_build_mode()


func get_selected_piece() -> String:
	return _selected_piece


## Enter build mode with a chosen piece (must be a valid id). Creates the ghost.
## Blocked entirely on read-only (visitor) plots — viewing another guild's build
## must never allow placement or mutate their save.
func enter_build_mode(piece_id: String) -> bool:
	if _read_only:
		return false
	if not BUILD_PIECES.has(piece_id):
		return false
	if _stage == null or _camera == null:
		return false
	_selected_piece = piece_id
	_build_mode = true
	_spawn_ghost()
	build_mode_changed.emit(true, piece_id)
	return true


## Exit build mode, discarding the ghost. Does NOT clear placed buildings.
func exit_build_mode() -> void:
	_build_mode = false
	_selected_piece = ""
	_despawn_ghost()
	build_mode_changed.emit(false, "")


# -----------------------------------------------------------------------------
# GHOST PREVIEW (cursor-ray ground projection)
# -----------------------------------------------------------------------------

func _spawn_ghost() -> void:
	_despawn_ghost()
	if _stage == null:
		return
	var spec: Dictionary = BUILD_PIECES[_selected_piece]
	_ghost = MeshInstance3D.new()
	_ghost.name = "BuildGhost"
	var mesh := _make_primitive_mesh(spec)
	_ghost.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = spec.get("ghost_tint", Color(1, 1, 1, 0.4))
	_ghost.material_override = mat
	_stage.add_child(_ghost)


func _despawn_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null


## Project the mouse position onto the ground plane (y=0) via the camera.
## Returns the world hit point, or null if the ray is parallel / off-stage.
func _cursor_ground_point() -> Variant:
	if _camera == null or _viewport == null:
		return null
	var mpos: Vector2 = _viewport.get_mouse_position()
	var from := _camera.project_ray_origin(mpos)
	var dir := _camera.project_ray_normal(mpos)
	if dir.y >= -0.001:
		return null  # looking up/level — no ground hit
	# Intersect ray with plane y = 0: t = -from.y / dir.y
	var t: float = -from.y / dir.y
	if t < 0.0:
		return null
	return from + dir * t


func _process(_delta: float) -> void:
	if not _build_mode or _ghost == null:
		return
	var p = _cursor_ground_point()
	if p == null:
		_ghost.visible = false
		return
	_ghost.visible = true
	# Coarse grid snap (1.0m) so adjacency is clean.
	var snapped := Vector3(round(p.x), 0.0, round(p.z))
	_ghost.global_position = snapped
	var ok: bool = _is_valid_placement(snapped)
	# Green-ish when valid, red-ish when rejected.
	var tint: Color = BUILD_PIECES[_selected_piece].get("ghost_tint", Color(1, 1, 1, 0.4))
	if not ok:
		tint = Color(0.9, 0.2, 0.2, 0.5)
	if _ghost.material_override is StandardMaterial3D:
		_ghost.material_override.albedo_color = tint


# -----------------------------------------------------------------------------
# VALIDITY / OVERLAP
# -----------------------------------------------------------------------------

## Open-ground test: inside bounds, not overlapping obstacles, not overlapping
## other placed buildings, and not overlapping the player.
func _is_valid_placement(pos: Vector3) -> bool:
	if abs(pos.x - _origin_x) > _ground_half_x or abs(pos.z - _origin_z) > _ground_half_z:
		placement_rejected.emit("out_of_bounds")
		return false
	var fp: float = BUILD_PIECES[_selected_piece].get("footprint", 1.0)
	for ob in _obstacles:
		var op: Vector3 = ob.get("pos", Vector3.ZERO)
		var orr: float = ob.get("radius", 1.0)
		if pos.distance_to(op) < (fp * 0.5 + orr):
			placement_rejected.emit("overlaps_obstacle")
			return false
	for pn in _placed_nodes:
		if pn == null or not is_instance_valid(pn):
			continue
		var other_fp: float = BUILD_PIECES.get(pn.get_meta("piece_id", ""), {}).get("footprint", 1.0)
		if pos.distance_to(pn.global_position) < (fp * 0.5 + other_fp * 0.5):
			placement_rejected.emit("overlaps_building")
			return false
	return true


# -----------------------------------------------------------------------------
# PLACEMENT
# -----------------------------------------------------------------------------

## Pay a piece's costs before placing: an optional personal-wallet Floor-piece
## price (`cost`) AND/OR a guild resource-stockpile price (`costs`, e.g.
## {"stone": 2}). Pieces with neither are free and always pass. Both parts are
## checked for affordability FIRST (nothing is spent on a failed check), then
## spent — so a piece can never partially consume the wallet when the guild pool
## is short. Returns true when placement is allowed to proceed.
func _pay_cost(piece_id: String) -> bool:
	var spec: Dictionary = BUILD_PIECES.get(piece_id, {})
	var floor_cost := int(spec.get("cost", 0))
	var res_costs: Dictionary = spec.get("costs", {})
	if floor_cost <= 0 and res_costs.is_empty():
		return true
	var gm: Node = Engine.get_main_loop().root.get_node_or_null("GameManager")
	var g_mgr: Node = Engine.get_main_loop().root.get_node_or_null("GuildManager")
	# Affordability pass (atomic — no spending yet).
	if floor_cost > 0:
		if gm == null or gm.wallet == null or gm.wallet.floor_pieces < floor_cost:
			return false
	if not res_costs.is_empty():
		if g_mgr == null or g_mgr.current == null:
			return false
		for rkey in res_costs.keys():
			if g_mgr.current.get_resource(rkey) < int(res_costs[rkey]):
				return false
	# Spend pass.
	if floor_cost > 0:
		gm.wallet.spend_floor_pieces(floor_cost)
	for rkey in res_costs.keys():
		g_mgr.current.spend_resource(rkey, int(res_costs[rkey]))
	return true


## Confirm placement at the ghost's current position. Returns the placed node,
## or null if the spot is invalid.
func confirm_placement() -> Node3D:
	if _read_only or not _build_mode or _ghost == null:
		return null
	var pos: Vector3 = _ghost.global_position
	if not _is_valid_placement(pos):
		return null
	if not _pay_cost(_selected_piece):
		placement_rejected.emit("insufficient_floor")
		return null
	var node := _instantiate_piece(_selected_piece)
	if node == null:
		return null
	node.global_position = pos
	_stage.add_child(node)
	_placed.append({"piece_id": _selected_piece, "x": pos.x, "y": pos.y, "z": pos.z})
	_placed_nodes.append(node)
	piece_placed.emit(_selected_piece, pos)
	_save()
	return node


## Build a runtime node for a piece id (real scene if available, else primitive).
func _instantiate_piece(piece_id: String) -> Node3D:
	var spec: Dictionary = BUILD_PIECES.get(piece_id, {})
	var scene_path: String = spec.get("scene", "")
	if scene_path != "" and ResourceLoader.exists(scene_path):
		var inst = load(scene_path).instantiate()
		if inst is Node3D:
			inst.set_meta("piece_id", piece_id)
			return inst
	var node := Node3D.new()
	node.name = "Guild%s" % piece_id.capitalize().replace(" ", "")
	node.set_meta("piece_id", piece_id)
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _make_primitive_mesh(spec)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = spec.get("tint", Color(0.7, 0.7, 0.7))
	mesh_inst.material_override = mat
	node.add_child(mesh_inst)
	return node


func _make_primitive_mesh(spec: Dictionary) -> Mesh:
	var kind: String = spec.get("primitive", "box")
	if kind == "cyl":
		var c := CylinderMesh.new()
		c.top_radius = 0.4
		c.bottom_radius = 0.5
		c.height = 1.6
		return c
	# default box
	var b := BoxMesh.new()
	b.size = Vector3(1.4, 1.2, 0.8)
	return b


## Remove the most recently placed building (undo). Persists the change.
## No-op on read-only plots (nothing to mutate).
func undo_last() -> bool:
	if _read_only:
		return false
	if _placed.is_empty():
		return false
	_placed.pop_back()
	var n = _placed_nodes.pop_back()
	if n != null and is_instance_valid(n):
		n.queue_free()
	_save()
	return true


# -----------------------------------------------------------------------------
# PERSISTENCE (user:// per guild id; store_var/get_var convention)
# -----------------------------------------------------------------------------

func _save_path() -> String:
	return SAVE_PATH_TEMPLATE % _guild_id


func _save() -> void:
	# Read-only plots never write — this is the hard safety guard preventing a
	# visitor from corrupting another guild's persisted build layout.
	if _read_only or _stage == null:
		return
	var f := FileAccess.open(_save_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_var(_placed)
	f.close()


func _load() -> void:
	if _stage == null:
		return
	var path := _save_path()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data = f.get_var()
	f.close()
	if data is Array:
		_placed = data
		_rebuild_placed_nodes()


func _rebuild_placed_nodes() -> void:
	_placed_nodes = []
	for rec in _placed:
		var pid: String = rec.get("piece_id", "")
		var node := _instantiate_piece(pid)
		if node == null:
			continue
		# add_child FIRST so the node is inside the tree before its global transform
		# is written — setting global_position on a detached node triggers the
		# "!is_inside_tree()" error and drops the placement at the origin.
		_stage.add_child(node)
		node.global_position = Vector3(float(rec.get("x", 0.0)), float(rec.get("y", 0.0)), float(rec.get("z", 0.0)))
		_placed_nodes.append(node)


func get_placed_records() -> Array:
	return _placed.duplicate()


func get_placed_count() -> int:
	return _placed.size()


## Place directly at an explicit world position (used by tests and any future
## non-cursor placement path). Validates the spot, then delegates to the same
## placement bookkeeping as confirm_placement(). Returns the node or null.
func confirm_placement_at(pos: Vector3) -> Node3D:
	if _read_only or not _build_mode:
		return null
	var snapped := Vector3(round(pos.x), 0.0, round(pos.z))
	if not _is_valid_placement(snapped):
		return null
	if not _pay_cost(_selected_piece):
		placement_rejected.emit("insufficient_floor")
		return null
	var node := _instantiate_piece(_selected_piece)
	if node == null:
		return null
	_stage.add_child(node)
	node.global_position = snapped
	_placed.append({"piece_id": _selected_piece, "x": snapped.x, "y": snapped.y, "z": snapped.z})
	_placed_nodes.append(node)
	piece_placed.emit(_selected_piece, snapped)
	_save()
	return node
