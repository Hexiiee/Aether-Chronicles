extends Node3D

# =============================================================================
# GUILD DISTRICT (Section 9 — Cross-Guild Visibility, first slice)
#
# A single shared World3DStage divided into bordered, walkable plots — one per
# guild — so members can stroll between their own base and a neighbouring
# guild's territory and view what was built. This first slice is intentionally
# minimal:
#   * ONE shared stage (matches the "walkable paths connect plots" design — one
#     continuous space, not N sub-viewports).
#   * TWO plots: A = the player's own guild (fully editable, as today),
#                B = a seeded, read-only neighbour ("district_neighbor").
#   * No District-capacity / auto-spin-up (the "fills -> new instance" rule from
#     §9) — explicitly out of scope for this slice.
#
# Each plot owns a GuildBuilder bound to its own guild id with its own ground
# bounds + obstacle list. Plot B's builder is bound read_only=true, so it can
# only render the neighbour's saved layout — it can never enter build mode or
# write that guild's save (guarded in GuildBuilder itself).
# =============================================================================

const GuildBuilder := preload("res://scripts/world/guild_builder.gd")
const GuildPlotExpander := preload("res://scripts/world/guild_plot_expander.gd")

# Fixture neighbour guild id for the read-only plot (no real second guild
# required for this slice). Seed its building save once so there is something
# to view.
const NEIGHBOR_GID := "district_neighbor"
const NEIGHBOR_SEED := [
	{"piece_id": "banner", "x": -30.0, "y": 0.0, "z": -10.0},
	{"piece_id": "planter", "x": -26.0, "y": 0.0, "z": -6.0},
	{"piece_id": "lamp", "x": -34.0, "y": 0.0, "z": -14.0},
]

# --- SHARED DISTRICT PLOT GEOMETRY (Phase 2 — grow-away-from-neighbour) -----
# The District stage holds plot A (own guild) and plot B (neighbour) with a
# walkable aisle between them. GROWTH RULE: plot A may expand ONLY in +X and
# both +-Z — its inner edge stays pinned at the aisle (x = 4) so it can never
# grow into the neighbour's territory; plot B is a fixed read-only fixture.
# The guild owns ONE plot tier (shared with the Guild House via
# user://guild_plot_<gid>.save), so DISTRICT_TIERS only defines the *rendered
# geometry* per tier; costs live in GuildPlotExpander.PLOT_TIERS.
#
# Tier 0 = the shipped layout (plot A centre 24, build half 20x26, ground
# half 50x30 — the current 100x60 stage). Each tier shifts A's centre +X and
# grows its halves; the ground is enlarged to fit.
const DISTRICT_TIERS := [
	# tier 1: A centre 34, build 30x34 -> spans x [4, 64]; ground 130x76.
	{"a_center_x": 34.0, "build_half_x": 30.0, "build_half_z": 34.0, "ground_half_x": 65.0, "ground_half_z": 38.0},
	# tier 2: A centre 44, build 40x42 -> spans x [4, 84]; ground 160x96.
	{"a_center_x": 44.0, "build_half_x": 40.0, "build_half_z": 42.0, "ground_half_x": 80.0, "ground_half_z": 48.0},
]

const TIER0_GEOMETRY := {"a_center_x": 24.0, "build_half_x": 20.0, "build_half_z": 26.0, "ground_half_x": 50.0, "ground_half_z": 30.0}
# Plot B (neighbour) never moves.
const PLOT_B_CENTER := Vector3(-24.0, 0.0, 0.0)
const PLOT_B_HALF_X := 20.0
const PLOT_B_HALF_Z := 26.0

var _builder_a: GuildBuilder = null
var _builder_b: GuildBuilder = null
var _plot_borders: Array = []
var _border_a: MeshInstance3D = null
## Idempotency guard: _ready defers _setup_plots (so the node is fully in-tree
## before children are added), but a test may also drive it synchronously. A
## second run would duplicate builders/borders, so the setup runs exactly once.
var _setup_done: bool = false

## Per-tier rendered geometry for plot A (0 = shipped layout).
static func district_geometry(tier: int) -> Dictionary:
	if tier <= 0:
		return TIER0_GEOMETRY
	return DISTRICT_TIERS[clampi(tier, 1, DISTRICT_TIERS.size()) - 1]


func _ready() -> void:
	# Defer so this node is fully inside the tree before we add_child() plot
	# meshes / builder-placed nodes (binding a GuildBuilder add_child's the
	# loaded pieces to `self`, which requires `self` to be in-tree).
	call_deferred("_setup_plots")


## Write the neighbour's seeded layout once (so the read-only plot has content
## to show). Done through a throwaway editable builder so we never touch the
## read_only path for writing.
func _seed_neighbor_if_needed() -> void:
	var path := "user://guild_buildings_%s.save" % NEIGHBOR_GID
	if FileAccess.file_exists(path):
		return
	var seeder := GuildBuilder.new()
	seeder.bind(self, null, null, NEIGHBOR_GID, [])
	seeder._placed = NEIGHBOR_SEED.duplicate()
	seeder._save()
	seeder.queue_free()


func _setup_plots() -> void:
	if _setup_done:
		return
	_setup_done = true
	_seed_neighbor_if_needed()
	var tier := GuildPlotExpander.load_tier(_own_guild_id())
	_apply_plot_tier(tier)
	_wire_district_expander()

	# Plot B: seeded neighbour, READ ONLY (fixed at tier-0 geometry).
	_builder_b = GuildBuilder.new()
	_builder_b.name = "GuildBuilderB"
	add_child(_builder_b)
	_builder_b.bind(self, _shared_camera(), _shared_viewport(), NEIGHBOR_GID, _obstacles_for(PLOT_B_CENTER), PLOT_B_HALF_X, PLOT_B_HALF_Z, true, PLOT_B_CENTER.x, PLOT_B_CENTER.z)
	_draw_border(PLOT_B_CENTER, Color(0.8, 0.4, 0.4, 0.5))


func _own_guild_id() -> String:
	var gm = get_node_or_null("/root/GuildManager")
	if gm != null and gm.current != null:
		return gm.current.guild_id
	return "noguild"


## The shared stage's camera/viewport (this node IS the stage, so its children
## resolve transforms). We resolve via group/name so the scene can wire either.
func _shared_camera() -> Camera3D:
	return get_node_or_null("Camera3D") as Camera3D


func _shared_viewport() -> Viewport:
	return get_viewport()


func _obstacles_for(center: Vector3) -> Array:
	# For the first slice there are no fixed props inside plots; return the
	# plot's own center as a no-build anchor so pieces don't stack on origin.
	return [{"pos": center, "radius": 0.0}]


## Phase 2 — render the own guild's District plot at its tier: enlarge the
## shared ground, grow plot A outward (inner edge pinned at the aisle), redraw
## its border, and update the builder's bounds. Called on setup and on each
## district expansion. Plot B is untouched (fixed neighbour).
func _apply_plot_tier(tier: int) -> void:
	var geom: Dictionary = district_geometry(tier)
	_resize_ground(float(geom["ground_half_x"]) * 2.0, float(geom["ground_half_z"]) * 2.0)
	var center := Vector3(float(geom["a_center_x"]), 0.0, 0.0)
	if _border_a != null and is_instance_valid(_border_a):
		_border_a.queue_free()
	_border_a = _draw_border(center, Color(0.4, 0.8, 0.5, 0.5), float(geom["build_half_x"]), float(geom["build_half_z"]))
	if _builder_a == null:
		_builder_a = GuildBuilder.new()
		_builder_a.name = "GuildBuilderA"
		add_child(_builder_a)
		_builder_a.bind(self, _shared_camera(), _shared_viewport(), _own_guild_id(), _obstacles_for(center), float(geom["build_half_x"]), float(geom["build_half_z"]), false, float(geom["a_center_x"]), 0.0)
	else:
		# Already bound: shift the bounds outward (never into the aisle).
		_builder_a._origin_x = float(geom["a_center_x"])
		_builder_a._ground_half_x = float(geom["build_half_x"])
		_builder_a._ground_half_z = float(geom["build_half_z"])


## Phase 2 — hook the placed District Expander's signal so the plot grows the
## moment a tier is paid for (no reload required).
func _wire_district_expander() -> void:
	var expander = get_node_or_null("DistrictExpander")
	if expander != null and expander.has_signal("plot_expanded"):
		expander.plot_expanded.connect(_apply_plot_tier)


## Resize the shared DistrictGround mesh + collision to the given extents.
func _resize_ground(gx: float, gz: float) -> void:
	var ground := get_node_or_null("DistrictGround") as StaticBody3D
	if ground == null:
		return
	var mi := ground.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mi != null:
		var m := BoxMesh.new()
		m.size = Vector3(gx, 0.4, gz)
		mi.mesh = m
	var cs := ground.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs != null:
		var s := BoxShape3D.new()
		s.size = Vector3(gx, 0.4, gz)
		cs.shape = s


## Draw a flat bordered rectangle on the ground marking a plot's extent.
## Returns the mesh so callers can replace it when the plot grows.
func _draw_border(center: Vector3, col: Color, half_x: float = 20.0, half_z: float = 26.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "PlotBorder"
	var ring := BoxMesh.new()
	ring.size = Vector3(half_x * 2.0, 0.05, half_z * 2.0)
	mi.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.position = center + Vector3(0, 0.03, 0)
	add_child(mi)
	_plot_borders.append(mi)
	return mi


# --- public accessors (used by tests / future HUD) ---------------------------
func get_builder_a() -> GuildBuilder:
	return _builder_a


func get_builder_b() -> GuildBuilder:
	return _builder_b


func is_plot_b_read_only() -> bool:
	return _builder_b != null and _builder_b.is_read_only()
