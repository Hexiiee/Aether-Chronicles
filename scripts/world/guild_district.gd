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

# Fixture neighbour guild id for the read-only plot (no real second guild
# required for this slice). Seed its building save once so there is something
# to view.
const NEIGHBOR_GID := "district_neighbor"
const NEIGHBOR_SEED := [
	{"piece_id": "banner", "x": -30.0, "y": 0.0, "z": -10.0},
	{"piece_id": "planter", "x": -26.0, "y": 0.0, "z": -6.0},
	{"piece_id": "lamp", "x": -34.0, "y": 0.0, "z": -14.0},
]

# Per-plot ground half-extents on the shared stage (plots sit side by side).
const PLOT_HALF_X := 20.0
const PLOT_HALF_Z := 26.0
# Plot A centred near +X, plot B (neighbour) near -X, with a walkable aisle.
const PLOT_A_CENTER := Vector3(24.0, 0.0, 0.0)
const PLOT_B_CENTER := Vector3(-24.0, 0.0, 0.0)

var _builder_a: GuildBuilder = null
var _builder_b: GuildBuilder = null
var _plot_borders: Array = []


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
	_seed_neighbor_if_needed()
	# Plot A: player's own guild, editable.
	var gid_a := _own_guild_id()
	_builder_a = GuildBuilder.new()
	_builder_a.name = "GuildBuilderA"
	add_child(_builder_a)
	_builder_a.bind(self, _shared_camera(), _shared_viewport(), gid_a, _obstacles_for(PLOT_A_CENTER), PLOT_HALF_X, PLOT_HALF_Z, false, PLOT_A_CENTER.x, PLOT_A_CENTER.z)
	_draw_border(PLOT_A_CENTER, Color(0.4, 0.8, 0.5, 0.5))

	# Plot B: seeded neighbour, READ ONLY.
	_builder_b = GuildBuilder.new()
	_builder_b.name = "GuildBuilderB"
	add_child(_builder_b)
	_builder_b.bind(self, _shared_camera(), _shared_viewport(), NEIGHBOR_GID, _obstacles_for(PLOT_B_CENTER), PLOT_HALF_X, PLOT_HALF_Z, true, PLOT_B_CENTER.x, PLOT_B_CENTER.z)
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


## Draw a flat bordered rectangle on the ground marking a plot's extent.
func _draw_border(center: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "PlotBorder"
	var ring := BoxMesh.new()
	ring.size = Vector3(PLOT_HALF_X * 2.0, 0.05, PLOT_HALF_Z * 2.0)
	mi.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.position = center + Vector3(0, 0.03, 0)
	add_child(mi)
	_plot_borders.append(mi)


# --- public accessors (used by tests / future HUD) ---------------------------
func get_builder_a() -> GuildBuilder:
	return _builder_a


func get_builder_b() -> GuildBuilder:
	return _builder_b


func is_plot_b_read_only() -> bool:
	return _builder_b != null and _builder_b.is_read_only()
