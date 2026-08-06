@tool
extends SceneTree

## Tool script to generate all 70 Reliquary Lantern Skin .tres resources across F -> SSS+ tiers.

const LanternSkinDataClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")
const OUTPUT_DIR := "res://data/lantern_skins/"

func _init() -> void:
	print("=== GENERATING 70 RELIQUARY LANTERN SKINS (F -> SSS+) ===")
	var dir := DirAccess.open("res://data/")
	if not dir.dir_exists("lantern_skins"):
		dir.make_dir("lantern_skins")

	var skins: Array = get_skin_definitions()
	print("Processing %d lantern skin definitions..." % skins.size())

	var generated_count: int = 0
	for d in skins:
		var res := LanternSkinDataClass.new()
		res.skin_id = d["id"]
		res.skin_name = d["name"]
		res.tier = d["tier"]
		res.frame_color = d["frame_color"]
		res.glass_tint = d["glass_tint"]
		res.flame_color = d["flame_color"]
		res.flame_energy = d["flame_energy"]
		res.orbit_speed = d["orbit_speed"]
		res.particle_color = d["particle_color"]
		res.lore_snippet = d["lore"]
		res.acquisition_source = d["source"]

		var save_path := OUTPUT_DIR + "%s.tres" % res.skin_id
		var err := ResourceSaver.save(res, save_path)
		if err == OK:
			generated_count += 1
		else:
			printerr("Failed to save skin %s: err %d" % [res.skin_id, err])

	print("Successfully generated %d / 70 Reliquary Lantern skins!" % generated_count)
	quit(0 if generated_count == 70 else 1)


func get_skin_definitions() -> Array:
	return [
		# --- TIER F: SCRAP (10 Items) ---
		{
			"id": "lantern_f_01_scrap_tin",
			"name": "Rustbucket Tin Canister",
			"tier": 0,
			"frame_color": Color(0.4, 0.4, 0.4),
			"glass_tint": Color(0.3, 0.3, 0.3, 0.4),
			"flame_color": Color(0.9, 0.5, 0.2),
			"flame_energy": 0.9,
			"orbit_speed": 0.7,
			"particle_color": Color(0.8, 0.4, 0.2, 0.5),
			"lore": "A makeshift lantern punched out of discarded scrap metal. It sputters constantly but keeps the dark at bay.",
			"source": "Scrap Heap Salvage"
		},
		{
			"id": "lantern_f_02_broken_cage",
			"name": "Bent Wire Cage",
			"tier": 0,
			"frame_color": Color(0.35, 0.32, 0.3),
			"glass_tint": Color(0.4, 0.4, 0.4, 0.3),
			"flame_color": Color(0.8, 0.6, 0.3),
			"flame_energy": 0.85,
			"orbit_speed": 0.75,
			"particle_color": Color(0.7, 0.5, 0.2, 0.4),
			"lore": "Bent iron wire wrapped haphazardly around a chipped glass lens.",
			"source": "Delve Trash Mound"
		},
		{
			"id": "lantern_f_03_cracked_clay",
			"name": "Cracked Clay Jar",
			"tier": 0,
			"frame_color": Color(0.45, 0.35, 0.25),
			"glass_tint": Color(0.5, 0.4, 0.3, 0.4),
			"flame_color": Color(0.85, 0.45, 0.15),
			"flame_energy": 0.9,
			"orbit_speed": 0.65,
			"particle_color": Color(0.6, 0.35, 0.15, 0.5),
			"lore": "Low-fired terracotta pot patched with tree resin. Glows dull orange.",
			"source": "Subterranean Clay Pit"
		},
		{
			"id": "lantern_f_04_salvaged_mesh",
			"name": "Salvaged Copper Mesh",
			"tier": 0,
			"frame_color": Color(0.5, 0.35, 0.25),
			"glass_tint": Color(0.6, 0.5, 0.4, 0.35),
			"flame_color": Color(0.7, 0.6, 0.2),
			"flame_energy": 0.95,
			"orbit_speed": 0.8,
			"particle_color": Color(0.7, 0.55, 0.2, 0.45),
			"lore": "Woven copper gauze salvaged from old mining sieves.",
			"source": "Abandoned Mine Shaft"
		},
		{
			"id": "lantern_f_05_mud_shard_jar",
			"name": "Mud-Caked Shard Jar",
			"tier": 0,
			"frame_color": Color(0.3, 0.25, 0.2),
			"glass_tint": Color(0.4, 0.35, 0.25, 0.45),
			"flame_color": Color(0.6, 0.7, 0.4),
			"flame_energy": 0.8,
			"orbit_speed": 0.6,
			"particle_color": Color(0.5, 0.6, 0.3, 0.4),
			"lore": "Encased in hardened river mud to muffle its flickering shard-light.",
			"source": "Siltbed Digging"
		},
		{
			"id": "lantern_f_06_tattered_oil_lamp",
			"name": "Tattered Oil Lamp",
			"tier": 0,
			"frame_color": Color(0.38, 0.35, 0.32),
			"glass_tint": Color(0.5, 0.45, 0.35, 0.35),
			"flame_color": Color(0.95, 0.55, 0.1),
			"flame_energy": 1.0,
			"orbit_speed": 0.7,
			"particle_color": Color(0.8, 0.4, 0.1, 0.5),
			"lore": "An ancient grease lamp rescued from feral encampment debris.",
			"source": "Feral Camp Raid"
		},
		{
			"id": "lantern_f_07_driftwood_casket",
			"name": "Driftwood Casket",
			"tier": 0,
			"frame_color": Color(0.42, 0.34, 0.26),
			"glass_tint": Color(0.4, 0.45, 0.5, 0.4),
			"flame_color": Color(0.5, 0.7, 0.8),
			"flame_energy": 0.85,
			"orbit_speed": 0.75,
			"particle_color": Color(0.4, 0.6, 0.7, 0.4),
			"lore": "Bleached wood slats bound with dried seaweed.",
			"source": "Coastal Drift Exploration"
		},
		{
			"id": "lantern_f_08_scrap_kettle",
			"name": "Scrap Iron Kettle",
			"tier": 0,
			"frame_color": Color(0.3, 0.3, 0.32),
			"glass_tint": Color(0.35, 0.35, 0.4, 0.3),
			"flame_color": Color(0.8, 0.5, 0.3),
			"flame_energy": 0.9,
			"orbit_speed": 0.65,
			"particle_color": Color(0.6, 0.4, 0.2, 0.45),
			"lore": "Hollow teapot body converted into a floating flame vessel.",
			"source": "Junk Heap Discovery"
		},
		{
			"id": "lantern_f_09_bent_copper_basket",
			"name": "Bent Copper Wire Basket",
			"tier": 0,
			"frame_color": Color(0.48, 0.32, 0.22),
			"glass_tint": Color(0.55, 0.45, 0.35, 0.4),
			"flame_color": Color(0.9, 0.6, 0.2),
			"flame_energy": 0.95,
			"orbit_speed": 0.8,
			"particle_color": Color(0.7, 0.45, 0.2, 0.4),
			"lore": "Hand-twisted copper wire housing a dim ember shard.",
			"source": "Tinker's Trash Box"
		},
		{
			"id": "lantern_f_10_patchwork_lantern",
			"name": "Patchwork Shard Box",
			"tier": 0,
			"frame_color": Color(0.4, 0.36, 0.32),
			"glass_tint": Color(0.5, 0.5, 0.4, 0.35),
			"flame_color": Color(0.75, 0.65, 0.3),
			"flame_energy": 0.9,
			"orbit_speed": 0.7,
			"particle_color": Color(0.6, 0.5, 0.2, 0.4),
			"lore": "Assembled from four different broken lanterns. Clunky but functional.",
			"source": "Crafting Bench Failure"
		},

		# --- TIER E: COMMON (9 Items) ---
		{
			"id": "lantern_e_01_copper_rivet",
			"name": "Copper Rivet Lantern",
			"tier": 1,
			"frame_color": Color(0.55, 0.38, 0.25),
			"glass_tint": Color(0.6, 0.7, 0.8, 0.45),
			"flame_color": Color(0.4, 0.8, 0.9),
			"flame_energy": 1.2,
			"orbit_speed": 0.85,
			"particle_color": Color(0.4, 0.75, 0.9, 0.55),
			"lore": "Cleanly riveted copper cage with clear glass panes.",
			"source": "Town Blacksmith"
		},
		{
			"id": "lantern_e_02_birch_bark",
			"name": "Birch Bark Lantern",
			"tier": 1,
			"frame_color": Color(0.65, 0.6, 0.5),
			"glass_tint": Color(0.7, 0.75, 0.65, 0.5),
			"flame_color": Color(0.6, 0.85, 0.4),
			"flame_energy": 1.15,
			"orbit_speed": 0.9,
			"particle_color": Color(0.5, 0.8, 0.3, 0.5),
			"lore": "Carved white birch bark surrounding a soft green wood-light.",
			"source": "Forest Ranger Shop"
		},
		{
			"id": "lantern_e_03_miners_torch",
			"name": "Miner's Safety Torch",
			"tier": 1,
			"frame_color": Color(0.45, 0.45, 0.48),
			"glass_tint": Color(0.55, 0.6, 0.7, 0.5),
			"flame_color": Color(1.0, 0.7, 0.2),
			"flame_energy": 1.3,
			"orbit_speed": 0.8,
			"particle_color": Color(0.9, 0.6, 0.2, 0.5),
			"lore": "Heavy iron mesh enclosure designed to survive cave damp and falls.",
			"source": "Stonewarren Outpost"
		},
		{
			"id": "lantern_e_04_riverstone_vessel",
			"name": "Riverstone Shard Vessel",
			"tier": 1,
			"frame_color": Color(0.4, 0.42, 0.45),
			"glass_tint": Color(0.5, 0.65, 0.75, 0.5),
			"flame_color": Color(0.3, 0.7, 0.85),
			"flame_energy": 1.2,
			"orbit_speed": 0.85,
			"particle_color": Color(0.3, 0.65, 0.8, 0.5),
			"lore": "Hollowed river cobblestone with crystalline light seeping through seams.",
			"source": "Riverbed Exploration"
		},
		{
			"id": "lantern_e_05_braided_root",
			"name": "Braided Twig Basket",
			"tier": 1,
			"frame_color": Color(0.45, 0.35, 0.22),
			"glass_tint": Color(0.65, 0.6, 0.45, 0.5),
			"flame_color": Color(0.85, 0.7, 0.3),
			"flame_energy": 1.1,
			"orbit_speed": 0.9,
			"particle_color": Color(0.75, 0.6, 0.2, 0.5),
			"lore": "Tight willow braid holding a warm amber shard flame.",
			"source": "Village Herbalist"
		},
		{
			"id": "lantern_e_06_dull_bronze",
			"name": "Dull Bronze Jar",
			"tier": 1,
			"frame_color": Color(0.58, 0.45, 0.3),
			"glass_tint": Color(0.6, 0.65, 0.7, 0.5),
			"flame_color": Color(0.45, 0.75, 0.95),
			"flame_energy": 1.25,
			"orbit_speed": 0.85,
			"particle_color": Color(0.4, 0.7, 0.9, 0.55),
			"lore": "Simple cast bronze lantern body with neat glass panes.",
			"source": "Basic Merchant"
		},
		{
			"id": "lantern_e_07_field_watcher",
			"name": "Field Watcher's Light",
			"tier": 1,
			"frame_color": Color(0.5, 0.42, 0.35),
			"glass_tint": Color(0.7, 0.7, 0.5, 0.5),
			"flame_color": Color(0.9, 0.8, 0.3),
			"flame_energy": 1.2,
			"orbit_speed": 0.9,
			"particle_color": Color(0.8, 0.7, 0.3, 0.5),
			"lore": "Standard issue signal light used by crop guards at dusk.",
			"source": "Farmstead Favor Reward"
		},
		{
			"id": "lantern_e_08_cobble_hearth",
			"name": "Cobblestone Hearth",
			"tier": 1,
			"frame_color": Color(0.42, 0.4, 0.38),
			"glass_tint": Color(0.65, 0.55, 0.45, 0.5),
			"flame_color": Color(0.95, 0.5, 0.2),
			"flame_energy": 1.3,
			"orbit_speed": 0.8,
			"particle_color": Color(0.85, 0.45, 0.2, 0.55),
			"lore": "Miniature stone hearth carrying a quiet ember.",
			"source": "Stonemason Craft"
		},
		{
			"id": "lantern_e_09_woven_reed",
			"name": "Woven Reed Lantern",
			"tier": 1,
			"frame_color": Color(0.55, 0.48, 0.32),
			"glass_tint": Color(0.6, 0.7, 0.6, 0.5),
			"flame_color": Color(0.5, 0.85, 0.6),
			"flame_energy": 1.15,
			"orbit_speed": 0.95,
			"particle_color": Color(0.4, 0.75, 0.5, 0.5),
			"lore": "Light Marsh reeds woven tightly over green tinted glass.",
			"source": "Marshlands Discovery"
		},

		# --- TIER D: STURDY (8 Items) ---
		{
			"id": "reliquary_lantern_base",
			"name": "The Starlight Reliquary",
			"tier": 2,
			"frame_color": Color(0.75, 0.6, 0.35),
			"glass_tint": Color(0.7, 0.9, 1.0, 0.6),
			"flame_color": Color(0.35, 0.75, 1.0),
			"flame_energy": 1.8,
			"orbit_speed": 1.0,
			"particle_color": Color(0.4, 0.8, 1.0, 0.75),
			"lore": "The foundational floating lantern carried by every Aetherling. Its bronze frame holds card panes crafted from pure crystalised shard-light.",
			"source": "Default Starter Item"
		},
		{
			"id": "lantern_d_02_emberhold_apprentice",
			"name": "Emberhold Apprentice Lamp",
			"tier": 2,
			"frame_color": Color(0.7, 0.45, 0.2),
			"glass_tint": Color(0.8, 0.6, 0.4, 0.6),
			"flame_color": Color(1.0, 0.45, 0.1),
			"flame_energy": 1.9,
			"orbit_speed": 1.0,
			"particle_color": Color(0.95, 0.4, 0.1, 0.7),
			"lore": "Forged in Emberhold brass foundries for novice shard-smiths.",
			"source": "Emberhold Reputation"
		},
		{
			"id": "lantern_d_03_carved_root",
			"name": "Stonewarren Carved Root",
			"tier": 2,
			"frame_color": Color(0.4, 0.28, 0.15),
			"glass_tint": Color(0.6, 0.8, 0.5, 0.6),
			"flame_color": Color(0.4, 0.9, 0.4),
			"flame_energy": 1.7,
			"orbit_speed": 0.95,
			"particle_color": Color(0.3, 0.8, 0.3, 0.7),
			"lore": "Ancient Ironwood root hollowed into an ornate herb-scented lantern.",
			"source": "Stonewarren Favor"
		},
		{
			"id": "lantern_d_04_ironclad_sentinel",
			"name": "Ironclad Sentinel Cage",
			"tier": 2,
			"frame_color": Color(0.35, 0.38, 0.42),
			"glass_tint": Color(0.6, 0.75, 0.9, 0.6),
			"flame_color": Color(0.2, 0.7, 1.0),
			"flame_energy": 1.85,
			"orbit_speed": 1.0,
			"particle_color": Color(0.2, 0.65, 0.95, 0.7),
			"lore": "Reinforced steel ribs forged for gatekeeper sentinels.",
			"source": "Gate Patrol Achievement"
		},
		{
			"id": "lantern_d_05_deep_mine_torch",
			"name": "Deep-Mine Core Torch",
			"tier": 2,
			"frame_color": Color(0.5, 0.38, 0.25),
			"glass_tint": Color(0.8, 0.7, 0.4, 0.6),
			"flame_color": Color(1.0, 0.65, 0.15),
			"flame_energy": 1.95,
			"orbit_speed": 1.05,
			"particle_color": Color(0.9, 0.6, 0.15, 0.7),
			"lore": "Thick quartz glass casing holding high-density sulfur flare light.",
			"source": "Deep Mine Clearance"
		},
		{
			"id": "lantern_d_06_gladesong_lantern",
			"name": "Gladesong Floral Cage",
			"tier": 2,
			"frame_color": Color(0.55, 0.5, 0.3),
			"glass_tint": Color(0.7, 0.85, 0.7, 0.6),
			"flame_color": Color(0.6, 0.95, 0.6),
			"flame_energy": 1.75,
			"orbit_speed": 1.1,
			"particle_color": Color(0.5, 0.9, 0.5, 0.7),
			"lore": "Interwoven bronze ivy leaves glowing with dewdrop essence.",
			"source": "Gladesong Forest Chest"
		},
		{
			"id": "lantern_d_07_sandstone_vessel",
			"name": "Sandstone Shard Holder",
			"tier": 2,
			"frame_color": Color(0.7, 0.55, 0.38),
			"glass_tint": Color(0.85, 0.75, 0.5, 0.6),
			"flame_color": Color(1.0, 0.75, 0.3),
			"flame_energy": 1.8,
			"orbit_speed": 1.0,
			"particle_color": Color(0.9, 0.7, 0.3, 0.7),
			"lore": "Carved from desert sandstone, emitting warm sun-ray light.",
			"source": "Dune Wastes Exploration"
		},
		{
			"id": "lantern_d_08_polished_brass",
			"name": "Polished Brass Reliquary",
			"tier": 2,
			"frame_color": Color(0.78, 0.65, 0.3),
			"glass_tint": Color(0.7, 0.85, 0.95, 0.6),
			"flame_color": Color(0.4, 0.8, 1.0),
			"flame_energy": 1.85,
			"orbit_speed": 1.05,
			"particle_color": Color(0.35, 0.75, 0.95, 0.75),
			"lore": "Mirror-polished brass cage reflecting elemental glass panes clearly.",
			"source": "City Artisan Guild"
		},

		# --- TIER C: FINE (7 Items) ---
		{
			"id": "lantern_c_01_cobalt_brass",
			"name": "Cobalt Brass Reliquary",
			"tier": 3,
			"frame_color": Color(0.2, 0.4, 0.7),
			"glass_tint": Color(0.4, 0.7, 1.0, 0.65),
			"flame_color": Color(0.2, 0.6, 1.0),
			"flame_energy": 2.1,
			"orbit_speed": 1.1,
			"particle_color": Color(0.2, 0.6, 1.0, 0.8),
			"lore": "Deep cobalt alloy frame with striking azure shard brilliance.",
			"source": "Cobalt Mine Dungeon"
		},
		{
			"id": "lantern_c_02_pearl_lantern",
			"name": "Tide-Carved Pearl Lantern",
			"tier": 3,
			"frame_color": Color(0.8, 0.82, 0.85),
			"glass_tint": Color(0.6, 0.9, 0.95, 0.65),
			"flame_color": Color(0.3, 0.85, 0.9),
			"flame_energy": 2.0,
			"orbit_speed": 1.15,
			"particle_color": Color(0.3, 0.85, 0.9, 0.8),
			"lore": "Iridescent mother-of-pearl housing carved by ocean currents.",
			"source": "Tide Vault Chest"
		},
		{
			"id": "lantern_c_03_sunforged_crucible",
			"name": "Sunforged Crucible",
			"tier": 3,
			"frame_color": Color(0.85, 0.5, 0.15),
			"glass_tint": Color(0.95, 0.7, 0.3, 0.65),
			"flame_color": Color(1.0, 0.5, 0.0),
			"flame_energy": 2.2,
			"orbit_speed": 1.1,
			"particle_color": Color(1.0, 0.5, 0.1, 0.8),
			"lore": "Heated in solar forge fires to project intense golden-red light.",
			"source": "Sun-Spire Trial"
		},
		{
			"id": "lantern_c_04_verdant_globe",
			"name": "Verdant Moss-Globe",
			"tier": 3,
			"frame_color": Color(0.3, 0.5, 0.25),
			"glass_tint": Color(0.5, 0.85, 0.55, 0.65),
			"flame_color": Color(0.3, 0.9, 0.4),
			"flame_energy": 2.0,
			"orbit_speed": 1.05,
			"particle_color": Color(0.3, 0.85, 0.4, 0.8),
			"lore": "Living glow-moss encapsulated inside a sphere of crystal glass.",
			"source": "Verdant Grove Secret"
		},
		{
			"id": "lantern_c_05_glacial_jar",
			"name": "Glacial Crystal Jar",
			"tier": 3,
			"frame_color": Color(0.6, 0.75, 0.85),
			"glass_tint": Color(0.75, 0.95, 1.0, 0.65),
			"flame_color": Color(0.5, 0.9, 1.0),
			"flame_energy": 2.1,
			"orbit_speed": 1.1,
			"particle_color": Color(0.5, 0.9, 1.0, 0.8),
			"lore": "Carved from un-melting mountain glacier ice.",
			"source": "Glacies favor Vendor"
		},
		{
			"id": "lantern_c_06_basalt_cage",
			"name": "Volcanic Basalt Cage",
			"tier": 3,
			"frame_color": Color(0.25, 0.22, 0.2),
			"glass_tint": Color(0.85, 0.45, 0.2, 0.65),
			"flame_color": Color(1.0, 0.35, 0.1),
			"flame_energy": 2.15,
			"orbit_speed": 1.05,
			"particle_color": Color(0.95, 0.35, 0.1, 0.8),
			"lore": "Dark igneous rock framing a pulsing magma shard core.",
			"source": "Magma Cavern Clear"
		},
		{
			"id": "lantern_c_07_windchime_lantern",
			"name": "Wind-Chime Bell Lantern",
			"tier": 3,
			"frame_color": Color(0.7, 0.65, 0.45),
			"glass_tint": Color(0.75, 0.85, 0.9, 0.65),
			"flame_color": Color(0.5, 0.8, 0.95),
			"flame_energy": 2.05,
			"orbit_speed": 1.2,
			"particle_color": Color(0.45, 0.8, 0.95, 0.8),
			"lore": "Tiny chime bells ring softly as the lantern orbits the shoulder.",
			"source": "Ventus Sanctuary"
		},

		# --- TIER B: SUPERIOR (7 Items) ---
		{
			"id": "lantern_b_01_silver_ribbed",
			"name": "Silver-Ribbed Reliquary",
			"tier": 4,
			"frame_color": Color(0.85, 0.88, 0.92),
			"glass_tint": Color(0.7, 0.85, 1.0, 0.7),
			"flame_color": Color(0.4, 0.75, 1.0),
			"flame_energy": 2.4,
			"orbit_speed": 1.2,
			"particle_color": Color(0.4, 0.75, 1.0, 0.85),
			"lore": "Fine sterling silver filigree reflecting pristine starlight.",
			"source": "Noble Court Reward"
		},
		{
			"id": "lantern_b_02_dawnvault_gilded",
			"name": "Dawnvault Gilded Vessel",
			"tier": 4,
			"frame_color": Color(0.9, 0.75, 0.25),
			"glass_tint": Color(0.9, 0.85, 0.6, 0.7),
			"flame_color": Color(1.0, 0.85, 0.3),
			"flame_energy": 2.45,
			"orbit_speed": 1.15,
			"particle_color": Color(0.95, 0.8, 0.25, 0.85),
			"lore": "Crafted in Dawnvault's golden ratio architecture.",
			"source": "Dawnvault Favor"
		},
		{
			"id": "lantern_b_03_frostfire_crystal",
			"name": "Frostfire Crystal Lantern",
			"tier": 4,
			"frame_color": Color(0.5, 0.7, 0.85),
			"glass_tint": Color(0.8, 0.5, 0.9, 0.7),
			"flame_color": Color(0.7, 0.4, 0.95),
			"flame_energy": 2.5,
			"orbit_speed": 1.2,
			"particle_color": Color(0.7, 0.4, 0.9, 0.85),
			"lore": "Rare blue-violet flame that glows cold to the touch.",
			"source": "Glacies Peak Boss"
		},
		{
			"id": "lantern_b_04_storm_weaver",
			"name": "Storm-Weaver Capacitor",
			"tier": 4,
			"frame_color": Color(0.3, 0.4, 0.55),
			"glass_tint": Color(0.6, 0.8, 1.0, 0.7),
			"flame_color": Color(0.3, 0.9, 1.0),
			"flame_energy": 2.55,
			"orbit_speed": 1.25,
			"particle_color": Color(0.3, 0.85, 1.0, 0.85),
			"lore": "Crackles with lightning arcs trapped inside glass panes.",
			"source": "Fulmen Tower Clear"
		},
		{
			"id": "lantern_b_05_obsidian_casket",
			"name": "Obsidian Flame-Casket",
			"tier": 4,
			"frame_color": Color(0.18, 0.16, 0.2),
			"glass_tint": Color(0.7, 0.3, 0.8, 0.7),
			"flame_color": Color(0.85, 0.2, 0.9),
			"flame_energy": 2.45,
			"orbit_speed": 1.15,
			"particle_color": Color(0.8, 0.2, 0.85, 0.85),
			"lore": "Volcanic glass cage emitting mysterious deep purple light.",
			"source": "Umbra Catacombs"
		},
		{
			"id": "lantern_b_06_royal_amber",
			"name": "Royal Amber Lantern",
			"tier": 4,
			"frame_color": Color(0.8, 0.55, 0.2),
			"glass_tint": Color(0.95, 0.75, 0.4, 0.7),
			"flame_color": Color(1.0, 0.7, 0.2),
			"flame_energy": 2.4,
			"orbit_speed": 1.1,
			"particle_color": Color(0.95, 0.65, 0.2, 0.85),
			"lore": "Fossilized tree resin core radiating warm eternal light.",
			"source": "Ancient Forest Relic"
		},
		{
			"id": "lantern_b_07_moonstone_beacon",
			"name": "Moonstone Beacon",
			"tier": 4,
			"frame_color": Color(0.75, 0.78, 0.82),
			"glass_tint": Color(0.8, 0.85, 0.95, 0.7),
			"flame_color": Color(0.6, 0.75, 0.95),
			"flame_energy": 2.35,
			"orbit_speed": 1.2,
			"particle_color": Color(0.55, 0.7, 0.95, 0.85),
			"lore": "Reflects moonbeam shimmer onto nearby ground.",
			"source": "Night Explorer Triumph"
		},

		# --- TIER A: RARE (7 Items) ---
		{
			"id": "lantern_a_01_amethyst_reliquary",
			"name": "Celestial Amethyst Reliquary",
			"tier": 5,
			"frame_color": Color(0.4, 0.25, 0.55),
			"glass_tint": Color(0.75, 0.45, 0.9, 0.75),
			"flame_color": Color(0.75, 0.35, 0.95),
			"flame_energy": 2.7,
			"orbit_speed": 1.25,
			"particle_color": Color(0.7, 0.3, 0.9, 0.9),
			"lore": "Carved amethyst crystals focus shard light into astral beams.",
			"source": "Rare Boss Trophy"
		},
		{
			"id": "lantern_a_02_dragonbone",
			"name": "Dragon-Bone Lantern",
			"tier": 5,
			"frame_color": Color(0.8, 0.75, 0.68),
			"glass_tint": Color(0.9, 0.5, 0.3, 0.75),
			"flame_color": Color(1.0, 0.4, 0.15),
			"flame_energy": 2.8,
			"orbit_speed": 1.2,
			"particle_color": Color(0.95, 0.4, 0.15, 0.9),
			"lore": "Bleached wyvern ribs housing a draconic pyre flame.",
			"source": "Dragon's Lair Clear"
		},
		{
			"id": "lantern_a_03_phoenix_ember",
			"name": "Phoenix Ember Crucible",
			"tier": 5,
			"frame_color": Color(0.85, 0.4, 0.1),
			"glass_tint": Color(1.0, 0.6, 0.2, 0.75),
			"flame_color": Color(1.0, 0.5, 0.0),
			"flame_energy": 2.85,
			"orbit_speed": 1.3,
			"particle_color": Color(1.0, 0.45, 0.0, 0.9),
			"lore": "Re-ignites constantly with fiery feather embers.",
			"source": "Pyre Pinnacle Raid"
		},
		{
			"id": "lantern_a_04_void_silk",
			"name": "Void-Silk Lantern",
			"tier": 5,
			"frame_color": Color(0.2, 0.18, 0.28),
			"glass_tint": Color(0.6, 0.3, 0.8, 0.75),
			"flame_color": Color(0.65, 0.2, 0.9),
			"flame_energy": 2.75,
			"orbit_speed": 1.25,
			"particle_color": Color(0.6, 0.2, 0.85, 0.9),
			"lore": "Bound in black spider-silk that absorbs ambient darkness.",
			"source": "Shadow Catacombs Boss"
		},
		{
			"id": "lantern_a_05_sacred_lotus",
			"name": "Sacred Lotus Bloom",
			"tier": 5,
			"frame_color": Color(0.7, 0.5, 0.6),
			"glass_tint": Color(0.95, 0.6, 0.75, 0.75),
			"flame_color": Color(1.0, 0.55, 0.75),
			"flame_energy": 2.65,
			"orbit_speed": 1.2,
			"particle_color": Color(0.95, 0.5, 0.7, 0.9),
			"lore": "Petal frame opens slightly when floating peacefully.",
			"source": "Lotus Sanctuary Favor"
		},
		{
			"id": "lantern_a_06_astral_brass",
			"name": "Astral Brass Cage",
			"tier": 5,
			"frame_color": Color(0.8, 0.68, 0.3),
			"glass_tint": Color(0.5, 0.8, 1.0, 0.75),
			"flame_color": Color(0.3, 0.85, 1.0),
			"flame_energy": 2.8,
			"orbit_speed": 1.3,
			"particle_color": Color(0.3, 0.8, 1.0, 0.9),
			"lore": "Constellation maps etched directly onto stained glass panes.",
			"source": "Astral Observatory"
		},
		{
			"id": "lantern_a_07_whispering_catacomb",
			"name": "Whispering Catacomb Lantern",
			"tier": 5,
			"frame_color": Color(0.35, 0.35, 0.4),
			"glass_tint": Color(0.5, 0.85, 0.75, 0.75),
			"flame_color": Color(0.2, 0.9, 0.7),
			"flame_energy": 2.7,
			"orbit_speed": 1.2,
			"particle_color": Color(0.2, 0.85, 0.65, 0.9),
			"lore": "Emits ghost-green light that hums with ancient hero memories.",
			"source": "Whispering Catacombs Clear"
		},

		# --- TIER S: EPIC (6 Items) ---
		{
			"id": "lantern_s_01_sovereign_sun_king",
			"name": "Sovereign Sun-King Reliquary",
			"tier": 6,
			"frame_color": Color(0.95, 0.75, 0.2),
			"glass_tint": Color(1.0, 0.8, 0.3, 0.8),
			"flame_color": Color(1.0, 0.75, 0.1),
			"flame_energy": 3.0,
			"orbit_speed": 1.35,
			"particle_color": Color(1.0, 0.75, 0.1, 0.95),
			"lore": "Royal solar vessel forged for ancient Aetherling monarchs.",
			"source": "Weekend Siege Champion"
		},
		{
			"id": "lantern_s_02_aurora_vessel",
			"name": "Glacies Aurora Vessel",
			"tier": 6,
			"frame_color": Color(0.4, 0.7, 0.85),
			"glass_tint": Color(0.5, 0.95, 0.85, 0.8),
			"flame_color": Color(0.3, 0.95, 0.7),
			"flame_energy": 2.95,
			"orbit_speed": 1.4,
			"particle_color": Color(0.3, 0.95, 0.75, 0.95),
			"lore": "Draped in shimmering green-violet aurora borealis motes.",
			"source": "Glacies Summit First Clear"
		},
		{
			"id": "lantern_s_03_magma_reliquary",
			"name": "Volcanis Magma Reliquary",
			"tier": 6,
			"frame_color": Color(0.3, 0.15, 0.1),
			"glass_tint": Color(1.0, 0.4, 0.1, 0.8),
			"flame_color": Color(1.0, 0.3, 0.0),
			"flame_energy": 3.1,
			"orbit_speed": 1.3,
			"particle_color": Color(1.0, 0.3, 0.0, 0.95),
			"lore": "Molten lava channels run along the basalt cage joints.",
			"source": "Volcano Raid Trophy"
		},
		{
			"id": "lantern_s_04_kraken_pearl",
			"name": "Abyssal Kraken Pearl",
			"tier": 6,
			"frame_color": Color(0.15, 0.25, 0.35),
			"glass_tint": Color(0.2, 0.7, 0.9, 0.8),
			"flame_color": Color(0.1, 0.8, 0.95),
			"flame_energy": 2.9,
			"orbit_speed": 1.35,
			"particle_color": Color(0.1, 0.75, 0.9, 0.95),
			"lore": "Giant deep-sea pearl radiating bioluminescent pulse waves.",
			"source": "Ocean Trench Dungeon"
		},
		{
			"id": "lantern_s_05_thunder_capacitor",
			"name": "Thunder-Spire Capacitor",
			"tier": 6,
			"frame_color": Color(0.4, 0.5, 0.7),
			"glass_tint": Color(0.6, 0.85, 1.0, 0.8),
			"flame_color": Color(0.4, 0.9, 1.0),
			"flame_energy": 3.05,
			"orbit_speed": 1.45,
			"particle_color": Color(0.4, 0.85, 1.0, 0.95),
			"lore": "Continuous electric arcs leap between its card pane holders.",
			"source": "Voltspire Raid Boss"
		},
		{
			"id": "lantern_s_06_eclipse_casket",
			"name": "Eclipse Void Casket",
			"tier": 6,
			"frame_color": Color(0.12, 0.1, 0.15),
			"glass_tint": Color(0.7, 0.2, 0.8, 0.8),
			"flame_color": Color(0.8, 0.1, 0.9),
			"flame_energy": 3.0,
			"orbit_speed": 1.3,
			"particle_color": Color(0.75, 0.1, 0.85, 0.95),
			"lore": "Creates a miniature dark moon eclipse in its core center.",
			"source": "Umbra Temple Master"
		},

		# --- TIER SS: MYTHIC (6 Items) ---
		{
			"id": "lantern_ss_01_crown_of_aether",
			"name": "Crown of Aether Reliquary",
			"tier": 7,
			"frame_color": Color(0.95, 0.85, 0.4),
			"glass_tint": Color(0.8, 0.5, 1.0, 0.85),
			"flame_color": Color(0.85, 0.4, 1.0),
			"flame_energy": 3.3,
			"orbit_speed": 1.45,
			"particle_color": Color(0.85, 0.4, 1.0, 0.95),
			"lore": "Mythic golden crown vessel emitting pure Aetherial energy.",
			"source": "Aether Warden Raid"
		},
		{
			"id": "lantern_ss_02_eternal_starlight",
			"name": "Eternal Starlight Beacon",
			"tier": 7,
			"frame_color": Color(0.85, 0.9, 0.95),
			"glass_tint": Color(0.7, 0.9, 1.0, 0.85),
			"flame_color": Color(0.5, 0.85, 1.0),
			"flame_energy": 3.35,
			"orbit_speed": 1.5,
			"particle_color": Color(0.5, 0.85, 1.0, 0.95),
			"lore": "Fires a vertical beam of starlight upward when orbiting.",
			"source": "Level 500 Paragon Achievement"
		},
		{
			"id": "lantern_ss_03_leviathan_shard",
			"name": "Leviathan Shard Lantern",
			"tier": 7,
			"frame_color": Color(0.2, 0.35, 0.5),
			"glass_tint": Color(0.4, 0.85, 1.0, 0.85),
			"flame_color": Color(0.2, 0.8, 0.95),
			"flame_energy": 3.25,
			"orbit_speed": 1.4,
			"particle_color": Color(0.2, 0.8, 0.95, 0.95),
			"lore": "Forged from a scaleshard of the mythical Deep Leviathan.",
			"source": "Subterranean Sea Raid"
		},
		{
			"id": "lantern_ss_04_zenith_solar",
			"name": "Zenith Solar Crucible",
			"tier": 7,
			"frame_color": Color(1.0, 0.7, 0.2),
			"glass_tint": Color(1.0, 0.55, 0.1, 0.85),
			"flame_color": Color(1.0, 0.45, 0.0),
			"flame_energy": 3.4,
			"orbit_speed": 1.45,
			"particle_color": Color(1.0, 0.45, 0.0, 0.95),
			"lore": "Pulses with the blinding heat of the noon-day sun.",
			"source": "Solar Citadel Clear"
		},
		{
			"id": "lantern_ss_05_chaos_orb",
			"name": "Primordial Chaos Orb",
			"tier": 7,
			"frame_color": Color(0.4, 0.2, 0.5),
			"glass_tint": Color(0.9, 0.3, 0.6, 0.85),
			"flame_color": Color(0.9, 0.2, 0.5),
			"flame_energy": 3.3,
			"orbit_speed": 1.5,
			"particle_color": Color(0.85, 0.2, 0.55, 0.95),
			"lore": "Contains swirling chaos energy that constantly shifts hues.",
			"source": "Hollow Gate Breach Event"
		},
		{
			"id": "lantern_ss_06_celestial_aegis",
			"name": "Celestial Aegis Reliquary",
			"tier": 7,
			"frame_color": Color(0.8, 0.8, 0.85),
			"glass_tint": Color(0.6, 0.85, 1.0, 0.85),
			"flame_color": Color(0.4, 0.85, 1.0),
			"flame_energy": 3.35,
			"orbit_speed": 1.4,
			"particle_color": Color(0.4, 0.85, 1.0, 0.95),
			"lore": "Projects mini shield halos around the floating lantern.",
			"source": "100 Siege Defense Wins"
		},

		# --- TIER SSS: LEGENDARY (5 Items) ---
		{
			"id": "lantern_sss_01_archon_loom",
			"name": "Archon Shard Loom",
			"tier": 8,
			"frame_color": Color(1.0, 0.8, 0.3),
			"glass_tint": Color(0.9, 0.6, 1.0, 0.9),
			"flame_color": Color(0.95, 0.5, 1.0),
			"flame_energy": 3.6,
			"orbit_speed": 1.55,
			"particle_color": Color(0.9, 0.45, 1.0, 0.95),
			"lore": "Weaves floating light threads directly into hero card panes.",
			"source": "Legendary Shard Fusion"
		},
		{
			"id": "lantern_sss_02_genesis_flame",
			"name": "Genesis World-Flame",
			"tier": 8,
			"frame_color": Color(0.95, 0.65, 0.2),
			"glass_tint": Color(1.0, 0.7, 0.3, 0.9),
			"flame_color": Color(1.0, 0.6, 0.1),
			"flame_energy": 3.7,
			"orbit_speed": 1.5,
			"particle_color": Color(1.0, 0.55, 0.1, 0.95),
			"lore": "Carries a spark from the world's creation hearth.",
			"source": "World Boss First Defeat"
		},
		{
			"id": "lantern_sss_03_singularity_core",
			"name": "Singularity Void-Core",
			"tier": 8,
			"frame_color": Color(0.15, 0.1, 0.25),
			"glass_tint": Color(0.8, 0.2, 1.0, 0.9),
			"flame_color": Color(0.7, 0.1, 0.95),
			"flame_energy": 3.65,
			"orbit_speed": 1.6,
			"particle_color": Color(0.75, 0.15, 0.95, 0.95),
			"lore": "A gravitational void core surrounded by orbiting star dust.",
			"source": "Endless Void Floor 100"
		},
		{
			"id": "lantern_sss_04_seraphic_prism",
			"name": "Seraphic Prism-Heart",
			"tier": 8,
			"frame_color": Color(0.9, 0.9, 0.95),
			"glass_tint": Color(0.7, 0.95, 1.0, 0.9),
			"flame_color": Color(0.5, 0.9, 1.0),
			"flame_energy": 3.6,
			"orbit_speed": 1.55,
			"particle_color": Color(0.5, 0.9, 1.0, 0.95),
			"lore": "Pours radiant light streams across the ground trail.",
			"source": "Seraphic Sanctuary Master"
		},
		{
			"id": "lantern_sss_05_nova_sovereign",
			"name": "Nova Sovereign Reliquary",
			"tier": 8,
			"frame_color": Color(1.0, 0.75, 0.3),
			"glass_tint": Color(1.0, 0.45, 0.8, 0.9),
			"flame_color": Color(1.0, 0.4, 0.7),
			"flame_energy": 3.75,
			"orbit_speed": 1.6,
			"particle_color": Color(1.0, 0.4, 0.7, 0.95),
			"lore": "Radiates pulsing nova waves that illuminate the whole screen.",
			"source": "Grand Siege Leaderboard #1"
		},

		# --- TIER SSS+: AETHERIAL (5 Items) ---
		{
			"id": "reliquary_lantern_prismatic_voidbloom",
			"name": "Prismatic Voidbloom Reliquary",
			"tier": 9,
			"frame_color": Color(0.2, 0.15, 0.3),
			"glass_tint": Color(0.9, 0.4, 1.0, 0.8),
			"flame_color": Color(1.0, 0.4, 0.9),
			"flame_energy": 3.2,
			"orbit_speed": 1.5,
			"particle_color": Color(0.9, 0.5, 1.0, 0.95),
			"lore": "An ultra-rare Aetherial lantern forged from dark void-steel and iridescent cosmic bloom petals. Radiates shifting prismatic energy when summoning champions.",
			"source": "SSS+ Reliquary Lottery / Weekend Siege Trophy"
		},
		{
			"id": "lantern_sss_plus_02_chronos_loom",
			"name": "Chronos Dimensional Loom",
			"tier": 9,
			"frame_color": Color(0.3, 0.7, 0.9),
			"glass_tint": Color(0.5, 0.9, 1.0, 0.95),
			"flame_color": Color(0.4, 0.95, 1.0),
			"flame_energy": 4.0,
			"orbit_speed": 1.7,
			"particle_color": Color(0.4, 0.95, 1.0, 0.95),
			"lore": "Bends space-time around the Aetherling shoulder, weaving past and future hero panes.",
			"source": "SSS+ Dimensional Rift Drop"
		},
		{
			"id": "lantern_sss_plus_03_astral_eye",
			"name": "Omniscient Astral Eye",
			"tier": 9,
			"frame_color": Color(0.85, 0.8, 0.95),
			"glass_tint": Color(0.8, 0.5, 1.0, 0.95),
			"flame_color": Color(0.85, 0.4, 1.0),
			"flame_energy": 4.0,
			"orbit_speed": 1.65,
			"particle_color": Color(0.85, 0.4, 1.0, 0.95),
			"lore": "An all-seeing cosmic eye orb surrounded by floating stained glass rings.",
			"source": "SSS+ Celestial Lottery (1 in 2,000)"
		},
		{
			"id": "lantern_sss_plus_04_sun_shard",
			"name": "God-Emperor's Sun Shard",
			"tier": 9,
			"frame_color": Color(1.0, 0.8, 0.2),
			"glass_tint": Color(1.0, 0.6, 0.1, 0.95),
			"flame_color": Color(1.0, 0.5, 0.0),
			"flame_energy": 4.2,
			"orbit_speed": 1.75,
			"particle_color": Color(1.0, 0.5, 0.0, 0.95),
			"lore": "Carries a blinding fragment of a collapsed star inside golden dragon claws.",
			"source": "SSS+ Imperial Siege Grand Prize"
		},
		{
			"id": "lantern_sss_plus_05_cosmic_supernova",
			"name": "Cosmic Supernova Reliquary",
			"tier": 9,
			"frame_color": Color(0.9, 0.4, 0.95),
			"glass_tint": Color(0.4, 0.8, 1.0, 0.95),
			"flame_color": Color(0.9, 0.5, 1.0),
			"flame_energy": 4.5,
			"orbit_speed": 1.8,
			"particle_color": Color(0.9, 0.5, 1.0, 0.95),
			"lore": "The pinnacle Aetherial lantern. Explodes in a soft planetary supernova flare whenever a hero is summoned.",
			"source": "SSS+ Ultimate Collection Mastery"
		}
	]
