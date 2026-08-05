# Aetherial Chronicles - Element System Implementation

## Overview
This project contains the complete implementation of the 10-element system for *Aetherial Chronicles*, a hybrid open-world card-combat game.

## Quick Start
1. Open the project in Godot 4.7+
2. Run `Main.tscn` to see the element grid showcase
3. All element logic is data-driven via `scripts/systems/`

## Folder Structure
```
├── project.godot                 # Engine config
├── GAME_DESIGN_SUMMARY.md        # Full design document
├── icon.svg                      # Placeholder icon
├── scenes/
│   ├── main.tscn                 # Entry point / element showcase
│   └── ui/
│       ├── element_card.tscn     # Individual element card UI
│       └── element_discovery_notification.tscn  # Popup for hidden element unlock
├── scripts/
│   ├── systems/
│   │   ├── element_data.gd       # Element definitions, colors, stats, unlock conditions
│   │   ├── element_matrix.gd     # 10x10 interaction matrix with validation
│   │   ├── battle_calculator.gd  # Damage formulas, crit, synergy
│   │   ├── hero_data.gd          # Hero data structure with elemental stats
│   │   ├── skill_data.gd         # Skill data structure
│   │   ├── game_manager.gd       # Autoload: team management, flags, discovery
│   │   └── element_discovery_manager.gd  # Persistence & unlock gating
│   └── ui/
│       ├── element_grid.gd       # Renders all 10 elements in a grid
│       └── element_card.gd       # Single element card display
```

## Element Balance at a Glance

### Core Elements (Known from Start)
| ID | Name | Peak Stat | Nadir Stat | Advantages | Disadvantages |
|----|------|-----------|------------|------------|---------------|
| C1 | Pyre | ATK 110 | EVA 75 | Terra, Umbra | Aqua, Aether |
| C2 | Aqua | HP 100 | ATK 80 | Pyre, Glacies | Terra, Fulmen |
| C3 | Terra | DEF 110 | EVA 50 | Aqua, Lux | Pyre, Ventus |
| C4 | Ventus | SPD 120 | DEF 65 | Terra, Sona | Fulmen, Lux |
| C5 | Fulmen | CRT 120 | HP 75 | Ventus, Glacies | Terra, Aqua |
| C6 | Lux | LCK 110 | ATK 75 | Terra, Fulmen | Ventus, Umbra |

### Hidden Elements (Discovered Through Progression)
| ID | Name | Unlock Condition | Peak Stat | Nadir Stat | Advantages | Disadvantages |
|----|------|------------------|-----------|------------|------------|---------------|
| H1 | Umbra | Whispering Catacombs | CRT 110 | DEF 60 | Aqua, Lux | Pyre, Sona |
| H2 | Glacies | Umbra + Frozen Summit | CRT 105 | HP 85 | Pyre, Fulmen | Aqua, Aether |
| H3 | Sona | 10 diverse-element battles | LCK 120 | HP 95 | Ventus, Aether | Terra, Umbra |
| H4 | Aether | Philippines Typhoon Dungeon | SPD 110 | HP 80 | Pyre, Glacies | Aqua, Sona |

## Interaction Rules
- Every element has **exactly 2 advantages** and **2 disadvantages**
- Matrix is fully symmetric: `matrix[A][B] == 1 / matrix[B][A]`
- Neutral matchups = 1.0x
- Advantage range = 1.1x to 1.3x
- Disadvantage range = 0.7x to 0.9x

## Damage Formula
```
FinalDamage = BaseDamage * ElementMultiplier * (1 + CritChance * CritDamage) * (1 + SynergyBonus) - Defense
```

## Synergy System
| Team Composition | Bonus |
|------------------|-------|
| 2 matching elements | +15% Elemental Damage, +10% HP |
| 3 matching elements | +30% Elemental Damage, +20% HP, +1 Skill Charge |
| 4+ matching elements | +50% Elemental Damage, +35% HP, +2 Skill Charges |
| Core + Hidden dual aspect | +25% All Stats + Unison Skill |

## Hidden Element Unlock Progression
1. **Umbra** → Clear Whispering Catacombs (story Ch. 4)
2. **Glacies** → Capture Umbra hero + visit Frozen Summit
3. **Sona** → Win 10 battles with 3+ elements in team
4. **Aether** → Defeat Philippines Typhoon Dungeon

## Balance Validation
Run `ElementMatrix.validate_symmetry()` and `ElementMatrix.validate_advantages()` to verify the matrix. All tests should return `true`.

## Next Implementation Steps
1. Create hero database `.tres` files for all 100 heroes
2. Build combat scene with tactical grid
3. Implement elemental reaction system (Burn, Freeze, Magnetize, Echo, Void Crush, Shadow Veil)
4. Create elemental nation maps with environmental buffs
5. Build dungeon generator with calamity mechanics

---
*Implementation Version: 1.0*
*Status: Core System Complete*
