extends SceneTree

# SECTION 9 — GUILD DISTRICT reachability (Task 2 close-out).
# Verifies the District is no longer orphaned: a GuildDistrictPortal placed in the
# Guild House wires into the real GuildDistrictWorld scene, gated on guild
# membership exactly like the existing GuildPortal. Does NOT perform an actual
# scene swap (that would replace the running test scene and hang the runner),
# it verifies the wiring + the launched scene's integrity headlessly.
#
# Run: godot --headless --path <project> --script res://tests/test_guild_district_portal.gd

const DistrictPortalClass = preload("res://scripts/world/guild_district_portal.gd")
const DistrictWorldScene = preload("res://scenes/world/guild_district_world.tscn")
const GuildManagerScript = preload("res://scripts/systems/guild_manager.gd")
const GuildDataScript = preload("res://scripts/systems/guild_data.gd")
const GUILD_DISTRICT_WORLD := "res://scenes/world/guild_district_world.tscn"
const GUILD_HOUSE_SCENE := "res://scenes/world/guild_house.tscn"

var _passed := 0
var _failed := 0


func _init() -> void:
	# Defer until this SceneTree (and get_tree().root) is fully inside the tree,
	# otherwise absolute get_node("/root/...") calls inside the portal/world error
	# with "outside the active scene tree".
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== CHECKPOINT: GUILD DISTRICT PORTAL (reachability) ===")

	# 1. Portal active when the player is in a guild (GuildManager.current != null).
	var gm := _stub_guild_manager(true)
	var portal := DistrictPortalClass.new()
	root.add_child(portal)  # _ready() runs automatically — do NOT call it manually
	await process_frame
	_assert(portal.is_active(), "portal active when player is in a guild")
	portal.queue_free()

	# 2. Portal suppressed when NOT in a guild.
	var gm2 := _stub_guild_manager(false)
	var portal2 := DistrictPortalClass.new()
	root.add_child(portal2)
	await process_frame
	_assert(not portal2.is_active(), "portal inactive when player has no guild")
	portal2.queue_free()

	# 3. Target scene exists and is the registered world (mirrors GuildPortal pattern).
	_assert(ResourceLoader.exists(GUILD_DISTRICT_WORLD), "district world scene exists")
	_assert(GUILD_DISTRICT_WORLD == DistrictPortalClass.GUILD_DISTRICT_WORLD, "portal targets the district world scene")

	# 4. The district world instantiates with the plot system + navigation + back.
	var world := DistrictWorldScene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	_assert(world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict") != null, "district world hosts the GuildDistrict plot system")
	_assert(world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict/AetherlingProtagonist25D") != null, "district world has a protagonist")
	_assert(world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict/Camera3D") != null, "district plot scene keeps its own Camera3D")
	_assert(world.get_node_or_null("HUD/TopPanel/HBoxContainer/BackButton") != null, "district world has back button to guild house")
	# The plot system inside must still expose its two builders (the tested slice).
	var district := world.get_node_or_null("SubViewportContainer/SubViewport/GuildDistrict")
	if district != null and district.has_method("get_builder_a"):
		_assert(district.get_builder_a() != null, "plot A builder present in launched world")
		_assert(district.get_builder_b() != null and district.is_plot_b_read_only(), "plot B builder present and read-only in launched world")
	world.queue_free()

	# 5. Back button returns to the Guild House (the portal's parent world).
	_assert(ResourceLoader.exists(GUILD_HOUSE_SCENE), "guild house scene exists for back navigation")

	gm.queue_free()
	gm2.queue_free()

	print()
	print("=== GUILD DISTRICT PORTAL SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


## In --script mode Godot still loads project.godot autoloads, so a real
## /root/GuildManager already exists. We reuse it (or create one if somehow absent)
## and set its `current` so the portal's gating sees the right guild state — exactly
## how the live game drives the portal.
func _stub_guild_manager(with_guild: bool) -> Node:
	var gm: Node
	if root.has_node("GuildManager"):
		gm = root.get_node("GuildManager")
	else:
		gm = GuildManagerScript.new()
		gm.name = "GuildManager"
		root.add_child(gm)
	if with_guild:
		gm.current = GuildDataScript.create_new("test_guild", "Test Guild", "founder", "Founder")
	else:
		gm.current = null
	return gm


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % msg)
	else:
		_failed += 1
		printerr("  FAIL  %s" % msg)
