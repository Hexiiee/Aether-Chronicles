# Aether & Steel — 3D Asset Library Folder Hierarchy & Management Guide

> **Document Status:** Complete & Production-Ready  
> **Target Engine:** Godot 4.x (GDScript/C# 3D Pipeline)  
> **Source Asset Catalogs:** [`3d_asset_prompts_reference.md`](file:///C:/Users/joshu/3D%20game/3d_asset_prompts_reference.md) & [`image_asset_prompts_reference.md`](file:///C:/Users/joshu/3D%20game/image_asset_prompts_reference.md)

---

## 1. Overview & Organizational Principles

To support rapid game development, automated 2D-to-3D AI asset generation pipelines, and clean engine import workflows in Godot 4.x, this directory structure separates **source generation files** (2D concept images, raw GLTF/GLB meshes) from **production game assets** (Godot scenes, compiled materials, optimized animations).

### Primary Rules:
1. **Categorization by Function:** Top-level folders reflect primary game asset types (*Characters*, *Enemies*, *Structures*, *Equipment*, *VFX*, *Environment*, *Drops*).
2. **Dual-Gender Model Parity:** Character and equipment folders explicitly isolate `male/` and `female/` mesh variants while sharing identical texture and material resources.
3. **Asset ID Naming Standard:** All subfolders and filenames directly map to the standardized Asset IDs (e.g., `CHR_Player_Male_Base`, `ENM_Boss_Fire`, `STR_Wall_T3`, `SET_Ashen_Juggernaut`, `EQP_Headgear_Helm`).
4. **Pipeline Separation:**
   - `00_source_concepts/`: Raw AI image renders (PNG/WEBP).
   - `01_raw_3d_meshes/`: Unprocessed GLTF/GLB exports from 3D AI tools.
   - `res://assets/`: Clean, imported, production-ready Godot 4 `.tscn`, `.tres`, `.glb`, and `.gd` files.

---

## 2. Directory Tree Schema

```text
c:/Users/joshu/3D game/new-game-project/
│
├── 00_source_concepts/                      # Raw 2D AI Image Generation Outputs (Midjourney/Flux/SDXL)
│   ├── characters/
│   ├── enemies/
│   ├── structures/
│   ├── equipment/
│   ├── vfx/
│   └── environment/
│
├── 01_raw_3d_meshes/                        # Raw 3D AI Generator Exports (Tripo3D/Meshy/Rodin .glb/.gltf)
│   ├── characters/
│   ├── enemies/
│   ├── structures/
│   ├── equipment/
│   ├── vfx/
│   └── environment/
│
└── assets/                                  # Production Godot 4.x Asset Library (res://assets/)
    │
    ├── characters/                          # Player Base Hero Models (Dual-Gender)
    │   ├── player_male/                     # CHR_Player_Male_Base
    │   │   ├── models/                      # CHR_Player_Male_Base.glb
    │   │   ├── materials/                   # Mat_Player_Male_Base.tres
    │   │   ├── animations/                  # Anim_Male_Idle.res, Walk.res, Attack.res
    │   │   └── player_male.tscn             # Character Body Scene
    │   └── player_female/                   # CHR_Player_Female_Base
    │       ├── models/                      # CHR_Player_Female_Base.glb
    │       ├── materials/                   # Mat_Player_Female_Base.tres
    │       ├── animations/                  # Anim_Female_Idle.res, Walk.res, Attack.res
    │       └── player_female.tscn           # Character Body Scene
    │
    ├── enemies/                             # Enemies & Bosses
    │   ├── wave_enemies/                    # Standard Horde Wave Enemies
    │   │   ├── void_fiend/                  # ENM_Void_Fiend_Swarmer
    │   │   ├── ironclad_brute/              # ENM_Ironclad_Brute
    │   │   └── eldritch_stalker/            # ENM_Eldritch_Stalker
    │   └── bosses/                          # 12 Elemental Boss Variants
    │       ├── boss_fire/                   # ENM_Boss_Fire (Pyre Lord)
    │       ├── boss_water/                  # ENM_Boss_Water (Leviathan Sentinel)
    │       ├── boss_earth/                  # ENM_Boss_Earth (Stone Sentinel)
    │       ├── boss_air/                    # ENM_Boss_Air (Gale Phantom)
    │       ├── boss_lightning/              # ENM_Boss_Lightning (Spark Sovereign)
    │       ├── boss_ice/                    # ENM_Boss_Ice (Rime Colossus)
    │       ├── boss_light/                  # ENM_Boss_Light (Solar Archon)
    │       ├── boss_void/                   # ENM_Boss_Void (Nether Abyssal)
    │       ├── boss_toxic/                  # ENM_Boss_Toxic (Bio-Venom Horror)
    │       ├── boss_blood/                  # ENM_Boss_Blood (Hemomancer Lord)
    │       ├── boss_physical/               # ENM_Boss_Physical (Iron Tyrant)
    │       └── boss_bleed/                  # ENM_Boss_Bleed (Flesh Carver)
    │
    ├── structures/                          # Base-Building Permanent Stat Buildings
    │   ├── defensive_wall/                  # STR_Wall (Tiers 1, 2, 3)
    │   │   ├── tier_1/                      # STR_Wall_T1 (Wooden Stake Masonry)
    │   │   ├── tier_2/                      # STR_Wall_T2 (Ironclad Fortress)
    │   │   └── tier_3/                      # STR_Wall_T3 (Rune-Shielded Bastion)
    │   ├── barracks/                        # STR_Barracks (Tiers 1, 2, 3)
    │   │   ├── tier_1/                      # STR_Barracks_T1 (Scout Encampment)
    │   │   ├── tier_2/                      # STR_Barracks_T2 (Garrison Outpost)
    │   │   └── tier_3/                      # STR_Barracks_T3 (Treasury Citadel)
    │   ├── skill_sanctuary/                 # STR_Skill_Sanctuary (Tiers 1, 2)
    │   │   ├── tier_1/                      # STR_Skill_Sanctuary_T1 (Arcane Obelisk)
    │   │   └── tier_2/                      # STR_Skill_Sanctuary_T2 (Chrono-Shrine)
    │   ├── forge_armory/                    # STR_Forge_Armory (Tiers 1, 2)
    │   │   ├── tier_1/                      # STR_Forge_Armory_T1 (Blacksmith Hearth)
    │   │   └── tier_2/                      # STR_Forge_Armory_T2 (Volcanic Foundry)
    │   ├── sanctuary_vigor/                 # STR_Sanctuary_Vigor (Tiers 1, 2)
    │   │   ├── tier_1/                      # STR_Sanctuary_Vigor_T1 (Life Altar)
    │   │   └── tier_2/                      # STR_Sanctuary_Vigor_T2 (World Tree)
    │   └── towers/                          # Defense Sentry Turrets
    │       └── turret_sentry/               # STR_Tower_Sentry
    │
    ├── equipment/                           # Modular Gear & Equipment Sets
    │   ├── sets/                            # 6 Named Equipment Sets
    │   │   ├── ashen_juggernaut/            # SET_Ashen_Juggernaut (Fire)
    │   │   │   ├── male/                    # Male Fitted Mesh
    │   │   │   ├── female/                  # Female Fitted Mesh
    │   │   │   └── materials/               # Shared PBR Magma/Obsidian Materials
    │   │   ├── frost_guard_titan/           # SET_Frost_Guard_Titan (Ice)
    │   │   ├── vortex_saboteur/             # SET_Vortex_Saboteur (Void)
    │   │   ├── bio_electric_plague_mage/    # SET_Bio_Electric_Plague_Mage (Lightning)
    │   │   ├── blood_burn/                  # SET_Blood_Burn (Bleed/Blood)
    │   │   └── storm_tide_siren/            # SET_Storm_Tide_Siren (Water)
    │   │
    │   └── modular_slots/                   # 12 Individual Equipment Slots
    │       ├── headgear/                    # EQP_Headgear_Helm
    │       ├── torso/                       # EQP_Torso_Cuirass
    │       ├── hands/                       # EQP_Hands_Gauntlets
    │       ├── legs/                        # EQP_Legs_Greaves
    │       ├── feet/                        # EQP_Feet_Sabatons
    │       ├── shields/                     # EQP_Shield_Kite
    │       ├── rings/                       # EQP_Ring_Signet
    │       ├── amulets/                     # EQP_Amulet_Pendant
    │       ├── capes/                       # EQP_Cape_Mantle
    │       ├── belts/                       # EQP_Belt_Girdle
    │       ├── bracers/                     # EQP_Bracer_Vambrace
    │       └── trinkets/                    # EQP_Trinket_Relic
    │
    ├── vfx/                                 # 3D Visual Effects & Mesh Primitives
    │   ├── core_skills/                     # Active Elemental Skills
    │   │   ├── lightning_bolt/              # VFX_Skill_Lightning_Bolt
    │   │   ├── water_orb/                   # VFX_Skill_Water_Orb
    │   │   └── earth_spire/                 # VFX_Skill_Earth_Spire
    │   ├── status_overlays/                 # Entity Status Effect Visuals
    │   │   ├── burn/                        # VFX_Status_Burn
    │   │   ├── poison/                      # VFX_Status_Poison
    │   │   ├── bleed/                       # VFX_Status_Bleed
    │   │   ├── slow/                        # VFX_Status_Slow
    │   │   └── freeze/                      # VFX_Status_Freeze
    │   └── proc_effects/                    # Set Proc & Ultimate Visuals
    │       ├── void_explosion/              # VFX_Proc_Void_Explosion
    │       ├── chain_lightning/             # VFX_Proc_Chain_Lightning
    │       ├── tidal_wave/                  # VFX_Proc_Tidal_Wave
    │       └── execute_slash/               # VFX_Proc_Execute_Slash
    │
    ├── environment/                         # Maps, Levels & World Props
    │   ├── arena/                           # Main 3D Rogue Arena (ENV_Arena_Main)
    │   │   ├── terrain/                     # Floor tile meshes, soil patches
    │   │   ├── props/                       # Pillars, braziers, boundary walls
    │   │   └── arena_main.tscn              # Arena Composite Level Scene
    │   ├── skybox/                          # ENV_Skybox_Cosmic_Storm
    │   └── materials/                       # Shared basalt stone, moss, lava materials
    │
    └── drops/                               # In-Game Loot Drops & Pickups
        ├── coins/                           # DRO_Gold_Coins
        ├── xp_orbs/                         # DRO_XP_Orb
        └── loot_chests/                     # DRO_Loot_Chest_Rarity
```

---

## 3. Asset Subfolder Layout Standard

Every individual asset folder under `assets/` adheres to a strict internal file layout to maximize Godot 4.x scene organization and material reuse:

```text
assets/[category]/[asset_name]/
├── models/             # Standardized GLTF 2.0 Binary (.glb) files
├── materials/          # StandardMaterial3D or ShaderMaterial (.tres) files
├── textures/           # Albedo, Normal, Roughness, Metallic, Emissive (.png/.tga)
├── animations/         # AnimationLibrary / Animation clips (.res)
└── [asset_name].tscn   # Primary Godot Node Scene (e.g. CharacterBody3D, StaticBody3D, Area3D)
```

---

## 4. File Naming Conventions Summary

| Asset Type | Folder Name Example | 3D Mesh Filename | Godot Scene Filename | Primary Material Filename |
|---|---|---|---|---|
| **Male Hero** | `player_male/` | `CHR_Player_Male_Base.glb` | `player_male.tscn` | `Mat_Player_Male.tres` |
| **Female Hero** | `player_female/` | `CHR_Player_Female_Base.glb` | `player_female.tscn` | `Mat_Player_Female.tres` |
| **Enemy Swarmer** | `void_fiend/` | `ENM_Void_Fiend_Swarmer.glb` | `void_fiend.tscn` | `Mat_Void_Fiend.tres` |
| **Boss** | `boss_fire/` | `ENM_Boss_Fire.glb` | `boss_fire.tscn` | `Mat_Pyre_Lord.tres` |
| **Structure Tier 3**| `defensive_wall/tier_3/`| `STR_Wall_T3.glb` | `wall_tier_3.tscn` | `Mat_Wall_T3.tres` |
| **Armor Set (Male)**| `ashen_juggernaut/male/`| `SET_Ashen_Juggernaut_M.glb`| `ashen_juggernaut_m.tscn` | `Mat_Ashen_Juggernaut.tres` |
| **Armor Set (Female)**| `ashen_juggernaut/female/`| `SET_Ashen_Juggernaut_F.glb`| `ashen_juggernaut_f.tscn` | `Mat_Ashen_Juggernaut.tres` |
| **Item Prop** | `torso/` | `EQP_Torso_Cuirass.glb` | `torso_cuirass.tscn` | `Mat_Torso_Cuirass.tres` |
| **VFX Skill** | `lightning_bolt/` | `VFX_Skill_Lightning_Bolt.glb`| `vfx_lightning_bolt.tscn`| `Mat_VFX_Lightning.tres` |
| **Arena Map** | `arena/` | `ENV_Arena_Tiles.glb` | `arena_main.tscn` | `Mat_Arena_Basalt.tres` |
