# Aetherial Chronicles — Element System

*Aetherial Chronicles* is a hybrid open-world card-combat game built in **Godot 4.7+**.
You play an **Aetherling** — a tiny, soft, chibi creature who cannot fight directly and
survives by burrowing through the earth (the *Delve*). Through the **Reliquary Lantern**
you call hero cards into battle against the **Hollow Gate**, a breach that spawns feral
hordes. The core loop is:
**Delve → Encounter → Collect → Fuse → Prepare → Combat → Defend → Reward → Empower**.

## What's in the box

- **10-element combat system** — 6 core (Pyre, Aqua, Terra, Ventus, Fulmen, Lux) + 4
  hidden (Umbra, Glacies, Sona, Aether), with a symmetric 10×10 interaction matrix,
  elemental reactions, and a balanced stat framework.
- **150-hero roster** with two signature skills each, level 1–500 soft-capped growth,
  and an F→SSS+ cosmetic tier ladder (zero-stat cosmetics).
- **Protagonist & Delve** — a 2.5D billboarded Aetherling (1.10 m) with Delve stance,
  burrow offset, climb/wall-delve, shared Delve Vigor stamina, and an Encounter Meter.
- **Open world** — element-themed regions (the 6 nations + 4 WILDS zones + Hollow Wilds),
  Stonewarren hub, Voltspire hub, fast travel, and the Weekend Feral Siege.
- **Social & multiplayer (Phase 6/§21)** — host-authoritative ENet networking: co-op
  Aether Warden raids, Resonance Squads, Guilds, and Bonds (lobby/meta state proven
  across two real processes; full synced client-input combat is deferred by design).
- **Accessibility** — colorblind modes, text-size scaling, simplified controls, high
  contrast; persisted to `user://accessibility.cfg`.

## Project layout

```
project.godot                 # Engine config + autoloads + Input Map
GAME_DESIGN_SUMMARY.md        # Full design doc (elements, balance, status of every system)
ARCHITECTURE_25D.md           # 2.5D character/rendering architecture
scenes/                       # .tscn scenes (ui, combat, world, entities)
scripts/
  systems/                    # Combat math, progression, economy, networking, world systems
  ui/                         # Scene controllers
  entities/                   # Character25D base + Aetherling/Unit/NPC
  tools/                      # Generators + live verification harnesses
tests/                        # ~97 test_*.gd suites + 5 P2P acceptance gates
data/                         # Hero/skill/cosmetic .tres resources
shaders/character_25d.gdshader
```

## Running the game

Open the project in **Godot 4.7+** and run `scenes/main.tscn` (main menu → Delve World,
Build Team, Wardrobe & Boutique, Settings, Weekend Siege).

## Tests & verification

The project is verified by an extensive GDScript suite. Run from the project root:

```powershell
# All non-P2P suites (classifies each suite and dispatches scene vs --script automatically)
powershell -ExecutionPolicy Bypass -File run_all_tests.ps1

# The five two-process peer-to-peer acceptance gates
powershell -ExecutionPolicy Bypass -File run_all_acceptance_gates.ps1
```

Live balance / star×gear harnesses (not test suites): `_balance_report.gd`,
`_reaction_optimized.gd`, `_star_gear_matrix.gd`.

## Key systems (entry points)

| System | File |
|--------|------|
| 10-element data + matrix | `scripts/systems/element_data.gd`, `element_matrix.gd` |
| Damage / crit / resonance | `scripts/systems/battle_calculator.gd` |
| Reactions | `scripts/systems/reaction_system.gd` |
| Live combat | `scripts/systems/combat_manager.gd` |
| Team / flags / discovery | `scripts/systems/game_manager.gd` |
| Progression / economy | `scripts/systems/progression_manager.gd`, `player_wallet.gd`, `reward_manager.gd` |
| Networking | `scripts/systems/network_manager.gd`, `party.gd` |
| 2.5D character | `scripts/entities/character_25d.gd` + `shaders/character_25d.gdshader` |
| Delve / world | `scripts/world/*`, `scripts/systems/encounter_meter.gd`, `vigor_pool.gd` |

---

*Status notes:* Combat balance (§5 win-rate gap) target is met after the 2026-08-07
rebalance; EVA is wired into live combat (`combat_manager.gd` passes `target.eva`).
See `GAME_DESIGN_SUMMARY.md` for the per-section implementation/verification status of
every system, including the remaining design-only gaps (Courage meter resource, §18.1
cosmetic drop-rate table, physical 3D siege tower placement, remaining paperdoll slots).
