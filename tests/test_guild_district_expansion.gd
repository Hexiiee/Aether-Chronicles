extends Node

## PHASE 2 — GUILD DISTRICT PLOT EXPANSION (Style A, run via _live_count_runner)
##
## Proves the approved District scope (shared ground + grow-away rule):
##   1. district_geometry: tier 0 = the shipped layout; each tier shifts plot
##      A's centre +X and grows its halves with the INNER edge pinned at the
##      aisle (x = 4) — so an expanding plot can never grow into the neighbour;
##      the ground enlarges to fit.
##   2. Economy is SHARED with the Guild House plot: the DistrictExpander uses
##      the same escalating GuildPlotExpander costs + per-guild save, so
##      expanding in either world advances one tier; underfunded attempts spend
##      nothing; max tier is a no-op.
##   3. Live district scene: the ground mesh/collision resize to the tier, plot
##      A's builder bounds + border grow outward, and plot B (the read-only
##      neighbour) is untouched.

const GuildDistrictScript := preload("res://scripts/world/guild_district.gd")
const GuildDistrictExpander := preload("res://scripts/world/guild_district_expander.gd")
const GuildPlotExpander := preload("res://scripts/world/guild_plot_expander.gd")
const GuildDataScript := preload("res://scripts/systems/guild_data.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


static func run_all_tests() -> void:
	print("=== CHECKPOINT: PHASE 2 GUILD DISTRICT EXPANSION (grow-away, shared tiers) ===")
	_cleanup()
	_test_geometry_table()
	_test_shared_tier_economy()
	_test_live_district_resize()
	_cleanup()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


# -----------------------------------------------------------------------------
# 1. Grow-away geometry table
# -----------------------------------------------------------------------------
static func _test_geometry_table() -> void:
	print("--- T1 district_geometry: inner edge pinned at the aisle ---")
	var t0: Dictionary = GuildDistrictScript.district_geometry(0)
	_assert(absf(float(t0["a_center_x"]) - 24.0) < 0.001, "tier 0 keeps A centred at 24")
	_assert(absf(float(t0["build_half_x"]) - 20.0) < 0.001, "tier 0 build half x = 20 (shipped)")
	for i in GuildDistrictScript.DISTRICT_TIERS.size():
		var t: Dictionary = GuildDistrictScript.district_geometry(i + 1)
		var inner := float(t["a_center_x"]) - float(t["build_half_x"])
		_assert(absf(inner - 4.0) < 0.001, "tier %d inner edge pinned at the aisle (x=4), got %.1f" % [i + 1, inner])
		var outer := float(t["a_center_x"]) + float(t["build_half_x"])
		_assert(outer > 44.0, "tier %d grows outward past the tier-0 edge (x=%d), got %.1f" % [i + 1, 44, outer])
		_assert(float(t["ground_half_x"]) > 50.0, "tier %d enlarges the shared ground (half x %.0f)" % [i + 1, float(t["ground_half_x"])])
	_assert(GuildDistrictScript.DISTRICT_TIERS.size() == 2, "first slice ships exactly 2 district tiers")
	_assert(GuildPlotExpander.MAX_TIER == GuildDistrictScript.DISTRICT_TIERS.size(),
		"district tiers align with the shared house tier count")


# -----------------------------------------------------------------------------
# 2. Shared tier economy (DistrictExpander reuses house costs + save)
# -----------------------------------------------------------------------------
static func _test_shared_tier_economy() -> void:
	print("--- T2 DistrictExpander economy shared with the house plot ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	_assert(g_mgr != null, "GuildManager autoload present")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_district", "District Expansion Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "District Expansion Guild"
	g_mgr.current = g

	_assert(GuildPlotExpander.load_tier(gid) == 0, "fresh guild starts at district tier 0")
	var expander := GuildDistrictExpander.new()
	root.add_child(expander)
	var emitted: Array = []
	expander.plot_expanded.connect(func(t): emitted.append(t))

	# Underfunded: nothing spent, no emission.
	g.treasury = 100  # tier 1 needs 150
	g.add_resource("stone", 4)
	expander._on_interacted(expander)
	_assert(emitted.is_empty(), "underfunded district expansion emits nothing")
	_assert(g.treasury == 100 and g.get_resource("stone") == 4, "underfunded attempt spends nothing")

	# Funded tier 1: spends 150 treasury + 4 stone, bumps + persists the SAME
	# per-guild save the house uses.
	g.treasury = 150
	expander._on_interacted(expander)
	_assert(emitted.size() == 1 and emitted[0] == 1, "district expansion emits tier 1")
	_assert(g.treasury == 0 and g.get_resource("stone") == 0, "tier 1 spent treasury + stone")
	_assert(GuildPlotExpander.load_tier(gid) == 1, "tier 1 persisted to the shared plot save")

	# Funded tier 2 (escalated: 350 + 10 stone + 4 ore).
	g.treasury = 350
	g.add_resource("stone", 10)
	g.add_resource("ore", 4)
	expander._on_interacted(expander)
	_assert(emitted.size() == 2 and emitted[1] == 2, "district expansion emits tier 2")
	_assert(GuildPlotExpander.load_tier(gid) == 2, "tier 2 persisted")

	# Max tier: no-op.
	expander._on_interacted(expander)
	_assert(emitted.size() == 2, "no emission past max tier")
	_assert(GuildPlotExpander.load_tier(gid) == 2, "tier stays 2 at max")

	expander.queue_free()
	g_mgr.current = null
	if FileAccess.file_exists("user://guild_plot_%s.save" % gid):
		DirAccess.remove_absolute("user://guild_plot_%s.save" % gid)


# -----------------------------------------------------------------------------
# 3. Live district scene resize (ground + plot A grow, neighbour untouched)
# -----------------------------------------------------------------------------
static func _test_live_district_resize() -> void:
	print("--- T3 live district: ground resizes, A grows outward, B untouched ---")
	var root: Node = Engine.get_main_loop().root
	var g_mgr: Node = root.get_node_or_null("GuildManager")
	if g_mgr == null:
		return
	var gid := make_guild_id("rz_district_live", "District Live Guild")
	var g := GuildDataScript.new()
	g.guild_id = gid
	g.name = "District Live Guild"
	g_mgr.current = g
	g_mgr.persist_enabled = false

	# Drive the setup synchronously (the scene's own deferred setup is guarded
	# idempotent, so the manual call is the only real run) — no frames needed,
	# which keeps run_all_tests a plain function the live runner can drive.
	var district = load("res://scenes/world/guild_district.tscn").instantiate()
	district.name = "DistrictLive"
	root.add_child(district)
	district._setup_plots()

	_assert(district.get_builder_a() != null, "plot A builder bound at tier 0")
	_assert(district.get_builder_b() != null, "plot B builder bound (neighbour)")
	var ground := district.get_node_or_null("DistrictGround") as StaticBody3D
	_assert(ground != null, "district ground present")

	# Tier 0 baseline: A at origin 24, half 20; B at -24, half 20.
	if district.get_builder_a() != null:
		_assert(absf(district.get_builder_a()._origin_x - 24.0) < 0.001, "tier 0 A origin x = 24")
		_assert(absf(district.get_builder_a()._ground_half_x - 20.0) < 0.001, "tier 0 A half x = 20")
		var mi := ground.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if mi != null and mi.mesh is BoxMesh:
			var bx: BoxMesh = mi.mesh
			_assert(absf(bx.size.x - 100.0) < 0.001, "tier 0 ground 100 wide")
	if district.get_builder_b() != null:
		_assert(absf(district.get_builder_b()._origin_x + 24.0) < 0.001, "neighbour B origin x = -24")

	# Expand to tier 2 through the real scene path.
	GuildPlotExpander.save_tier(gid, 2)
	district._apply_plot_tier(2)
	if district.get_builder_a() != null:
		_assert(absf(district.get_builder_a()._origin_x - 44.0) < 0.001, "tier 2 A origin x = 44 (grew +X)")
		_assert(absf(district.get_builder_a()._ground_half_x - 40.0) < 0.001, "tier 2 A half x = 40")
	var mi2 := ground.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mi2 != null and mi2.mesh is BoxMesh:
		var bx2: BoxMesh = mi2.mesh
		_assert(absf(bx2.size.x - 160.0) < 0.001, "tier 2 ground grew to 160 wide (got %.0f)" % bx2.size.x)
		_assert(absf(bx2.size.z - 96.0) < 0.001, "tier 2 ground grew to 96 deep (got %.0f)" % bx2.size.z)
	if district.get_builder_b() != null:
		_assert(absf(district.get_builder_b()._origin_x + 24.0) < 0.001, "neighbour B STILL at x = -24 after A grew")
		_assert(absf(district.get_builder_b()._ground_half_x - 20.0) < 0.001, "neighbour B half x unchanged")

	district.queue_free()
	g_mgr.current = null
	if FileAccess.file_exists("user://guild_plot_%s.save" % gid):
		DirAccess.remove_absolute("user://guild_plot_%s.save" % gid)


static func _cleanup() -> void:
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.begins_with("guild_plot_") and fname.ends_with(".save"):
				dir.remove(fname)
			fname = dir.get_next()
		dir.list_dir_end()


static func make_guild_id(founder_id: String, guild_name: String) -> String:
	var s := "%s|%s" % [founder_id, guild_name]
	var h := 0x811C9DC5
	for i in s.length():
		h ^= s.unicode_at(i)
		h = (h * 0x01000193) & 0xFFFFFFFF
	return "enc_%08x" % h
