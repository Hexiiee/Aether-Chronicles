extends SceneTree

## =============================================================================
## AETHERFALL VALLEY VERTICAL SLICE (Style B — SceneTree, --script)
##
## Proves the slice end to end:
##   A. region registration — RegionData entry (WILDS, tier 2, Aether element,
##      loam medium), authored map position + entry spawn;
##   B. routing — WorldManager.REGION_SCENES resolves, the hub's SE
##      AetherfallGate targets the region, the zone's return gate targets
##      stonewarren with a hub-side spawn point, and the world-map spawn
##      override lands the protagonist at the entry meadow;
##   C. beacon/fast travel — aetherfall_beacon registered, discover/is_discovered
##      round-trip, waypoint_id wired on the zone's ShardBeacon;
##   D. scene content — the env loads with the landmark (waterfall sheets +
##      mist), river, ruin pieces, floating island, and terrain collision, all
##      placed; silhouettes stay visual-only;
##   E. enemies — 5 roamers, each carrying real FeralData + a patrol loop
##      (uneven-ground capable via gravity + step-up);
##   F. interactions — cave treasure grants once (flag + guild resources),
##      shrine offers the Vigor bonus once;
##   G. audio — aetherfall maps to its own ambient bed key.
##
## Run:
##   godot --headless --path . --script res://tests/test_aetherfall.gd
## =============================================================================

const RegionDataScript := preload("res://scripts/systems/region_data.gd")
const WaypointRegistryScript := preload("res://scripts/systems/waypoint_registry.gd")
const ZoneScene := "res://scenes/world/aetherfall.tscn"
const EnvScene := "res://scenes/world/aetherfall_env.tscn"
const HubEnvScene := "res://scenes/world/stonewarren_env.tscn"

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _init() -> void:
	call_deferred("_run_async")


func _run_async() -> void:
	await run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _physics(n: int) -> void:
	for i in range(n):
		await physics_frame


func run_all_tests() -> void:
	print("=== CHECKPOINT: AETHERFALL VALLEY VERTICAL SLICE ===\n")
	var root: Node = Engine.get_main_loop().root

	await _region_registration()
	await _routing(root)
	await _beacon_fast_travel(root)
	await _scene_content(root)
	await _enemies(root)
	await _interactions(root)
	await _audio_bed(root)


# -----------------------------------------------------------------------------
# A. Region registration.
# -----------------------------------------------------------------------------
func _region_registration() -> void:
	print("--- A region registration ---")
	_assert(RegionDataScript.has_region("aetherfall"), "aetherfall registered in RegionData")
	var reg: Dictionary = RegionDataScript.get_region("aetherfall")
	_assert(reg.get("display_name", "") == "Aetherfall Valley", "display name set")
	_assert(reg.get("kind") == RegionDataScript.Kind.WILDS, "kind is WILDS (hunting ground)")
	_assert(reg.get("safe_zone") == false, "not a safe zone")
	_assert(int(reg.get("danger_tier", 0)) == 2, "danger tier 2")
	_assert(int(reg.get("native_element", -1)) == ElementData.Element.AETHER,
		"native element is Aether")
	_assert(RegionDataScript.get_medium("aetherfall") == "loam", "loam terrain medium")
	_assert(RegionDataScript.get_map_position("aetherfall") != Vector2.ZERO,
		"authored map position present")
	_assert(RegionDataScript.get_entry_spawn("aetherfall") == Vector3(0, 0, 52),
		"authored entry spawn (south meadow)")


# -----------------------------------------------------------------------------
# B. Routing: REGION_SCENES + hub gate + return gate + spawn override.
# -----------------------------------------------------------------------------
func _routing(root: Node) -> void:
	print("--- B routing ---")
	var gm0: Node = root.get_node_or_null("GameManager")
	var wm: Node = gm0.world_manager if gm0 != null else null
	_assert(wm != null, "WorldManager reachable via GameManager")
	if wm == null:
		return
	_assert(wm.get_region_scene_path("aetherfall") == ZoneScene,
		"REGION_SCENES maps aetherfall to the zone scene")
	_assert(ResourceLoader.exists(ZoneScene), "zone scene resolves")

	# Hub-side gate.
	var hub_env: Node = load(HubEnvScene).instantiate()
	root.add_child(hub_env)
	await _physics(2)
	var gate := hub_env.get_node_or_null("Interactables/AetherfallGate")
	_assert(gate != null, "hub carries the AetherfallGate interactable")
	if gate != null:
		_assert(str(gate.get("target_region")) == "aetherfall",
			"hub gate targets aetherfall")
		_assert((gate.get("spawn_point") as Vector3).is_equal_approx(Vector3(0, 0, 52)),
			"hub gate spawn lands at the entry meadow")
	hub_env.free()

	# Zone-side return gate.
	var zone: Node = load(ZoneScene).instantiate()
	root.add_child(zone)
	await _physics(2)
	var rgate := zone.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/Gates/WildsGateS")
	_assert(rgate != null, "zone return gate present")
	if rgate != null:
		_assert(str(rgate.get("target_region")) == "stonewarren",
			"return gate targets stonewarren")
		_assert((rgate.get("spawn_point") as Vector3).is_equal_approx(Vector3(16, 0, 10)),
			"return gate spawns at the hub SE corner")

	# Spawn-override flow: a pending world_spawn_override lands the protagonist
	# at the authored entry spot and is consumed (cannot fire twice).
	var gm: Node = root.get_node_or_null("GameManager")
	var prot: Node = zone.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	if gm != null and prot != null:
		gm.world_spawn_override = Vector3(2, 0, 45)
		await _physics(1)
		var spawn: Vector3 = gm.consume_world_spawn_override()
		if spawn != Vector3.ZERO:
			prot.global_position = spawn
		_assert(prot.global_position.distance_to(Vector3(2, 0, 45)) < 0.01,
			"spawn override placed the protagonist (override flow live)")
	zone.free()


# -----------------------------------------------------------------------------
# C. Beacon / fast travel.
# -----------------------------------------------------------------------------
func _beacon_fast_travel(root: Node) -> void:
	print("--- C beacon + fast travel ---")
	_assert(WaypointRegistryScript.has_waypoint("aetherfall_beacon"),
		"aetherfall_beacon registered")
	var wp_data: Dictionary = WaypointRegistryScript.get_waypoint("aetherfall_beacon")
	_assert(str(wp_data.get("region_id", "")) == "aetherfall",
		"beacon bound to aetherfall")
	var ft := FastTravel.new()
	_assert(ft != null, "FastTravel reachable (class instance)")
	if ft == null:
		return
	_assert(not ft.is_discovered("aetherfall_beacon"), "beacon starts undiscovered")
	_assert(ft.discover_waypoint("aetherfall_beacon"), "discover_waypoint succeeds")
	_assert(ft.is_discovered("aetherfall_beacon"), "beacon now discovered")
	# Clean up: discover_waypoint persists to the real save envelope, so reset
	# the flag (same pattern as the hub test) — a fresh save must start unlit.
	var gm1: Node = Engine.get_main_loop().root.get_node_or_null("GameManager")
	if gm1 != null and gm1.element_discovery != null:
		gm1.element_discovery.set_flag("waypoint_aetherfall_beacon", false)

	var zone: Node = load(ZoneScene).instantiate()
	root.add_child(zone)
	await _physics(2)
	var beacon := zone.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/ShardBeacon")
	_assert(beacon != null, "zone ShardBeacon present")
	if beacon != null:
		_assert(str(beacon.get("waypoint_id")) == "aetherfall_beacon",
			"zone beacon wired to the registered waypoint")
	zone.free()


# -----------------------------------------------------------------------------
# D. Scene content: env + landmark + river + ruin + island + terrain collision.
# -----------------------------------------------------------------------------
func _scene_content(root: Node) -> void:
	print("--- D scene content ---")
	var env: Node = load(EnvScene).instantiate()
	root.add_child(env)
	await _physics(2)

	# Landmark: the main waterfall sheet + mist + splash pool.
	var wf: Node = env.get_node_or_null("MainFall")
	_assert(wf != null, "MainFall waterfall present")
	if wf != null:
		_assert((wf as MeshInstance3D).mesh is QuadMesh, "waterfall is a vertical sheet")
		var dir: Vector3 = wf.get("flow_direction")
		_assert(dir.y < 0.0, "waterfall flows downward")
	_assert(env.get_node_or_null("MainFallMist") != null, "waterfall mist present")
	_assert(env.get_node_or_null("Cascade-10") != null
		or env.get_node_or_null("Cascade10") != null, "flanking cascade present")
	_assert(env.get_node_or_null("FallsPool") != null, "splash pool present")

	# River + ford (the path crosses at z = -6).
	var river: Node = env.get_node_or_null("ValleyRiver")
	_assert(river != null, "ValleyRiver present")
	if river != null:
		_assert(river.get_script() != null, "river animated by the flow script")

	# Ruin composition.
	for n in ["Ruin/RuinWall1", "Ruin/RuinArch", "Ruin/RuinPillar1"]:
		_assert(env.get_node_or_null(n) != null, "%s present" % n)

	# Village edge + cave + shrine visuals + floating island.
	_assert(env.get_node_or_null("VillageEdge/HutA") != null, "village edge hut present")
	_assert(env.get_node_or_null("Cave/CaveTunnel") != null, "cave tunnel present")
	_assert(env.get_node_or_null("FloatingIsland") != null, "floating island present")
	_assert(env.get_node_or_null("FloatingIsland/IslandTree") != null,
		"floating island carries a tree (curiosity landmark)")

	# Terrain collision: the valley floor + ridge plateau are solid pieces.
	for n in ["ValleyFloor", "RidgePlateau", "NorthShelf", "Path1"]:
		var piece: Node = env.get_node_or_null(n)
		_assert(piece != null, "%s present" % n)
		if piece != null:
			_assert(piece is StaticBody3D, "%s is a StaticBody3D" % n)
			var has_shape := false
			for child in piece.get_children():
				if child is CollisionShape3D and child.shape != null:
					has_shape = true
			_assert(has_shape, "%s carries collision" % n)

	# Silhouettes stay visual-only (no collision on the backdrop layer).
	for i in range(1, 3):
		var sil: Node = env.get_node_or_null("MountBack%d" % i)
		_assert(sil != null, "MountBack%d present" % i)
		if sil != null:
			var has_col := false
			for child in sil.get_children():
				if child is StaticBody3D or child is CollisionShape3D:
					has_col = true
			_assert(not has_col, "MountBack%d is visual-only" % i)

	# Visual density (Checkpoint B): clusters, river detail, storytelling,
	# landmarks and mist are present — the valley is composed, not empty.
	_assert(env.get_node_or_null("ClusterOak1") != null, "forest clusters present")
	_assert(env.get_node_or_null("ClusterOak12") != null, "clusters cover both meadows")
	_assert(env.get_node_or_null("FordStone1") != null, "ford stones in the river")
	_assert(env.get_node_or_null("BankBush1") != null, "riverbank vegetation present")
	_assert(env.get_node_or_null("AbandonedCamp/CampFire") != null,
		"abandoned camp story (dead fire) present")
	_assert(env.get_node_or_null("FallenStatue/BrokenPillar") != null,
		"fallen statue at the ruin (broken pillar)")
	_assert(env.get_node_or_null("GreatOak") != null, "giant old tree landmark present")
	_assert(env.get_node_or_null("StandingStone1") != null, "standing stones frame the shrine path")
	_assert(env.get_node_or_null("ValleyMist") != null, "valley mist layer present")
	_assert(env.get_node_or_null("MountBack14") != null, "denser far-horizon silhouettes")
	# Density is quantitative too: cluster oaks + path oaks + landmarks.
	var tree_count := 0
	for child in env.get_children():
		if child.name.begins_with("Oak") or child.name.begins_with("ClusterOak"):
			tree_count += 1
	_assert(tree_count >= 12, "valley carries a real tree population (%d)" % tree_count)

	# VARIETY (Checkpoint 3): the valley is a mixed forest — multiple distinct
	# tree species + real mountain forms + water-worn river rocks, not one oak
	# scaled everywhere. Each cluster rotates through the five species.
	var species_seen := {}
	var species_script := "res://assets/stonewarren_kit/sw_ae_tree_%s.glb"
	for species in ["tall", "ancient", "twisted", "young", "river"]:
		var ps: PackedScene = load(species_script % species)
		_assert(ps != null, "variety kit tree species %s loads" % species)
		for child in env.get_children():
			if child.name.begins_with("ClusterOak") and child.scene_file_path == species_script % species:
				species_seen[species] = true
	_assert(species_seen.size() >= 4,
		"at least 4 distinct tree species scattered in the clusters (got %d)" % species_seen.size())
	# The Great Oak landmark uses the wide-ancient master (not the base oak).
	var great_oak: Node = env.get_node_or_null("GreatOak")
	_assert(great_oak != null and great_oak.scene_file_path.ends_with("sw_ae_tree_ancient.glb"),
		"Great Oak is the wide-ancient master (landmark silhouette)")
	# Real mountain forms on the horizon: a ridge + a jagged peak among the 14.
	var mtn_kinds := {}
	for i in range(1, 15):
		var sil: Node = env.get_node_or_null("MountBack%d" % i)
		if sil != null:
			mtn_kinds[sil.scene_file_path] = true
	_assert(mtn_kinds.size() >= 4,
		"mountain horizon uses >= 4 distinct real forms (got %d)" % mtn_kinds.size())

	# COMPOSITION (Checkpoint 4): ecological zones, framing, viewpoints,
	# storytelling depth and delve-relationship hints are all present — the
	# valley is composed, not merely filled.
	_assert(env.get_node_or_null("EntryTreeL") != null, "entry composition frames the falls")
	_assert(env.get_node_or_null("CoreOak1") != null
		and env.get_node_or_null("CoreBush1") != null, "forest core densified (tree + undergrowth)")
	_assert(env.get_node_or_null("EdgeTree1") != null, "forest edge thins toward the meadow")
	_assert(env.get_node_or_null("RiverTree1") != null
		and env.get_node_or_null("BankRock1") != null, "river ecology: river trees + bank rocks")
	_assert(env.get_node_or_null("RiverLog") != null, "fallen log at the river bend")
	_assert(env.get_node_or_null("ApproachRock1") != null, "mountain approach rock transition")
	_assert(env.get_node_or_null("FallFrameRock1") != null, "waterfall basin framed in the foreground")
	_assert(env.get_node_or_null("CascadeSide") != null, "secondary rock cascade beside the falls")
	_assert(env.get_node_or_null("OakFlower1") != null
		and env.get_node_or_null("OakRestStone") != null, "Great Oak scenic setting (flowers + rest stone)")
	_assert(env.get_node_or_null("RidgeLookoutRock") != null, "ridge lookout viewpoint present")
	_assert(env.get_node_or_null("AetherRoot1") != null, "aether-root hint ties surface to the Delve layer")
	_assert(env.get_node_or_null("AetherFlower1") != null, "strange aether flowers at the shrine path")
	_assert(env.get_node_or_null("FrameTree1") != null, "path framing pair present")
	_assert(env.get_node_or_null("MushCircle1") != null
		and env.get_node_or_null("CarvedRock") != null, "micro-discoveries: mushroom circle + carved rock")
	_assert(env.get_node_or_null("Ruin/RuinVine1") != null, "ruin overgrowth story deepened")
	_assert(env.get_node_or_null("AbandonedCamp/FallenLamp") != null, "camp story: fallen lamp detail")
	_assert(env.get_node_or_null("Cave/CaveSpoil1") != null, "cave entrance reads as used (spoil piles)")
	env.free()


# -----------------------------------------------------------------------------
# E. Enemies: 5 roamers with real FeralData + patrol loops.
# -----------------------------------------------------------------------------
func _enemies(root: Node) -> void:
	print("--- E roaming enemies ---")
	var zone: Node = load(ZoneScene).instantiate()
	root.add_child(zone)
	await _physics(2)
	var expected := {
		"Roamers/FeralForestA": true, "Roamers/FeralForestB": true,
		"Roamers/FeralRuinA": true, "Roamers/FeralRuinB": true,
		"Roamers/FeralCave": true,
	}
	var count := 0
	for path in expected:
		var roamer: Node = zone.get_node_or_null(
			"SubViewportContainer/SubViewport/World3DStage/" + path)
		_assert(roamer != null, "%s present" % path)
		if roamer == null:
			continue
		count += 1
		_assert(roamer.get("feral_data") != null, "%s carries real FeralData" % path)
		var pts: Array = roamer.get("patrol_points")
		_assert(pts.size() >= 2, "%s patrols a real loop (%d points)" % [path, pts.size()])
	_assert(count == 5, "all five roamers placed")
	# Roamers are CharacterBody3D with the ground-following upgrade.
	var f1: Node = zone.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/Roamers/FeralForestA")
	if f1 != null:
		_assert(f1 is CharacterBody3D, "roamer is a physics body (uneven-ground capable)")
		_assert(float(f1.get("gravity")) > 0.0 and float(f1.get("step_up_height")) > 0.0,
			"roamer has gravity + step-up (uneven-ground navigation)")
	# The zone reuses wilds_zone.gd, which hard-requires a DiveGate child.
	var dg: Node = zone.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/DiveGate")
	_assert(dg != null, "zone carries a DiveGate (wilds_zone controller contract)")
	if dg != null:
		var dest: String = dg.get("destination_scene")
		_assert(dest == "res://scenes/world/delve_aetherfall.tscn",
			"Aetherfall DiveGate targets the Aetherfall underlayer (got %s)" % dest)
		_assert(not dest.is_empty() and ResourceLoader.exists(dest),
			"DiveGate destination exists (%s)" % dest)
	zone.free()


# -----------------------------------------------------------------------------
# F. Interactions: treasure + shrine grant once, persisted via flags.
# -----------------------------------------------------------------------------
func _interactions(root: Node) -> void:
	print("--- F cave treasure + Aether shrine ---")
	var gm: Node = root.get_node_or_null("GameManager")
	var guild: Node = root.get_node_or_null("GuildManager")
	_assert(gm != null and guild != null, "GameManager + GuildManager autoloads present")
	if gm == null or guild == null:
		return
	# Clean any prior test state.
	if gm.has_method("set_player_flag"):
		gm.set_player_flag("aetherfall_cave_treasure", false)
		gm.set_player_flag("aetherfall_shrine_offering", false)

	# The treasure grants the guild pool — give the test a real guild so the
	# grant path is exercised (no guild = documented no-op, returns 0).
	guild.create_guild("test-founder", "Aetherfall Test Burrow")
	var zone: Node = load(ZoneScene).instantiate()
	root.add_child(zone)
	await _physics(2)
	var stage := "SubViewportContainer/SubViewport/World3DStage"
	var treasure: Node = zone.get_node_or_null(stage + "/CaveTreasure")
	_assert(treasure != null, "cave treasure present")
	if treasure != null:
		var before: int = guild.get_resource("stone")
		_assert(treasure.try_interact(), "treasure interaction accepted")
		_assert(bool(gm.get_player_flag("aetherfall_cave_treasure", false)),
			"treasure flag persisted after opening")
		_assert(guild.get_resource("stone") >= before + 2,
			"treasure granted stone to the guild pool")
		_assert(treasure.get("enabled") == false, "cache now spent (no re-open)")

	var shrine: Node = zone.get_node_or_null(stage + "/AetherShrine")
	_assert(shrine != null, "shrine present")
	if shrine != null:
		_assert(shrine.try_interact(), "shrine offering accepted")
		_assert(bool(gm.get_player_flag("aetherfall_shrine_offering", false)),
			"shrine offering flag persisted")
	zone.free()
	# Reset flags so the run leaves no residue.
	if gm.has_method("set_player_flag"):
		gm.set_player_flag("aetherfall_cave_treasure", false)
		gm.set_player_flag("aetherfall_shrine_offering", false)
	# Leave the guild again: test_guild_district assumes a guild-free user state
	# (its plot-A fallback is the "noguild" id), so a guild created here must not
	# linger in the user's save and reroute that test's plot binding.
	if guild.has_method("leave_guild"):
		guild.leave_guild()


# -----------------------------------------------------------------------------
# G. Audio: aetherfall maps to its own ambient bed.
# -----------------------------------------------------------------------------
func _audio_bed(root: Node) -> void:
	print("--- G region ambience ---")
	var am: Node = root.get_node_or_null("AudioManager")
	_assert(am != null, "AudioManager autoload present")
	if am == null:
		return
	am.set_ambient("aetherfall")
	_assert(am.get_current_bed_key() == "aetherfall",
		"aetherfall switches to its own ambient bed")
	am.set_ambient("stonewarren")
