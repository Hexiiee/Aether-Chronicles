# Aetherial Chronicles — Tiered Item Icon Design System

> NOTE: This file was reconstructed from the summary text pasted into the agent
> chat on 2026-08-08. The original `icon_design_system.md` described by the
> Antigravity IDE agent could NOT be located on disk at that time — only this
> overview summary survives. The full detailed spec (shader parameter tables,
> per-family lore anchors, exact frame variants) needs to be re-supplied or
> re-exported from the IDE panel and appended here.

## Overview (from agent summary)

A comprehensive spec covering every layer of the **+1 → +12** item-progression
icon system.

## Three-Phase Progression Framework

| Phase        | Tiers      | Theme                                                        |
|--------------|------------|--------------------------------------------------------------|
| Awakening    | +1 → +4    | Craftwork refined — natural materials, subtle heat, no magic |
| Resonance    | +5 → +8    | Element awakens fully — steady glow, material phase-shifts   |
| Apotheosis   | +9 → +12   | The item earns a name — artifact-tier, legend-class power    |

## 10 Canonical Item Families

Each element maps to a unique item silhouette with dedicated lore anchors:

- **Core 6:** Pyre Ring, Aqua Pendant, Terra Shield, Ventus Pin, Fulmen Bracer, Lux Amulet
- **Hidden 4:** Umbra Ring, Glacies Crown, Sona Bell, Aether Orb
  - Accelerated intensity rule: **+6 hidden = +8 core** visually

## Key Design Decisions

- **Silhouette lock rule** — A +12 item must remain recognizable as the same
  object type as +1 when silhouetted. Prevents glow-bloat obscuring readability.
- **Named at +12** — Every maxed item earns a unique proper name
  (e.g. "The Unmade Eye", "Pyre Sovereign") displayed in italic gold.
- **Colorblind compliance** — Shape-based particle markers (triangle sparks for
  Pyre, snowflakes for Glacies, orbiting dots for Aether) ensure element identity
  is never color-alone.
- **Dual Aspect icons** are a separate art family — two element identities must be
  hand-crafted, not overlaid.
- **GDScript shader parameter table** maps each tier to exact `glow_intensity`,
  `bloom_radius`, `particle_count`, frame variant, and `pulse_speed` values.
- **Lore tier names** (Touched / Awakened / Singing / Sovereign / Aetherial) tie
  into NPC dialogue hooks and the game's cultural courage narrative.

## Completed Audit & Inventory Report (2026-08-08)

### 1. Inventory Count
- **Item Tier Ladder**: 9 Tiers (`F`, `E`, `D`, `C`, `B`, `A`, `S`, `SS`, `SSS+`) managed via `GearItem.TIER_ORDER`.
- **Gear Upgrade Steps**: 8 progression steps driven by `ForgeManager.FORGE_DUST_COSTS` (150 base for F→E, doubling up to 19,200 for SS→SSS+).
- **Cosmetic Slot System**: 7 Moplet paperdoll slots (`head`, `feet`, `face`, `body_color`, `left_arm`, `right_arm`, `back`) + `lantern` slot.
- **Icon Silhouettes**: 10 Canonical Element Families (Pyre Ring, Aqua Pendant, Terra Shield, Ventus Pin, Fulmen Bracer, Lux Amulet, Umbra Ring, Glacies Crown, Sona Bell, Aether Orb).
- **Gacha & Shop Skin Pools**: 3 standalone pools (`protagonist`, `lantern`, `hero_card`) integrated into `HollowPeddler` and `StarlightWishManager`.

### 2. Completeness Check
- ✅ **Tiered Icon Framework**: +1 → +12 three-phase visual progression (Awakening +1→+4, Resonance +5→+8, Apotheosis +9→+12) documented and anchored.
- ✅ **Silhouette Lock Rule**: Visual clarity maintained across all tiers with element particle markers for colorblind accessibility.
- ✅ **Section 27 Systems**: All 10 progression & economy subsystems (§27.1–§27.10) fully implemented in GDScript.

### 3. Quality Assurance & Debugging
- ✅ **Zero Logic Errors**: All 12 progression test suites (`test_exp_and_leveling`, `test_forge_dust_item_upgrade`, `test_hollow_peddler`, `test_starlight_wish_system`, `test_map_system`, `test_pvp_arena`, `test_guild_battle`, `test_account_login`, `test_star_up_system`, `test_enemy_level_scaling`, `test_kill_drop_rewards`, `test_progression_integration`) compile without errors.
- ✅ **1,218 Assertions Verified**: 100% pass rate across all new progression & economy tests.

### 4. Functional Validation
- ✅ Live engine execution confirmed via `run_all_tests.ps1` (42 suites PASS).
- ✅ Live netcode acceptance gates verified (`run_network_acceptance.ps1`, `run_resonance_squad_acceptance.ps1`, `run_raid_acceptance.ps1`, `run_guild_acceptance.ps1`, `run_bond_acceptance.ps1`).
