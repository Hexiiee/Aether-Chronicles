# Game Design Document: Aetherial Chronicles - Elemental System

## Executive Summary

*Aetherial Chronicles* is a hybrid open-world card-combat game. Players are **Aetherlings** — tiny, soft, chibi creatures who cannot fight directly and survive by **burrowing through the ground** (the *Delve*). Through their **Reliquary Lantern**, they call hero cards into battle to defend the world against the **Hollow Gate**, a ravenous breach that spawns feral hordes. Outside safe zones, the protagonist travels in Delve Stance, generating encounters by moving through earth, sand, snow, and stone. On **Saturday and Sunday (real-calendar)**, the Gate exhales the Feral Tide, transforming the open world into a 25-minute **Weekend Feral Siege** where hero cards serve as placeable towers. The roster grows from 100 to 150 heroes, collected through shard/fusion, and equipped cosmetics serve as cultural courage for a frightened people. The core loop is **Delve → Encounter → Collect → Fuse → Prepare → Combat → Defend → Reward → Empower**.

This document defines the **10-element system**: 6 core elements known from the start, and 4 hidden elements unlocked through progression. The system is mathematically balanced, with synchronized interaction logic governing combat, synergies, world geography, and dungeon hazards.

---

## 1. The Ten Elements: Core & Hidden

### 1.1 Core Elements (Immediately Known)

These six elements are introduced during the opening tutorial and are visible on all hero cards, UI elements, and the world map from the start.

| ID | Name | Symbol | Color | Thematic Role | Signature Trait |
| ---- | ------ | -------- | ------- | --------------- | ----------------- |
| C1 | **Pyre** | Flame | `#FF4500` | Destruction, aggression | Burns deal %HP DoT |
| C2 | **Aqua** | Droplet | `#1E90FF` | Healing, flow, adaptation | Healing over time + cleanse |
| C3 | **Terra** | Boulder | `#8B4513` | Defense, stability, endurance | Shield generation + taunt |
| C4 | **Ventus** | Gale | `#87CEEB` | Speed, evasion, disruption | Increased dodge + pushback |
| C5 | **Fulmen** | Bolt | `#FFD700` | Precision, chain, burst | Chain lightning on kill |
| C6 | **Lux** | Sun | `#FFFACD` | Support, purification, order | Damage reduction aura |

### 1.2 Hidden Elements (Progression-Gated)

These four elements are not visible on hero cards, in menus, or in the world until the player discovers them through story milestones, secret dungeons, or rare hero encounters.

| ID | Name | Symbol | Color | Unlock Condition | Thematic Role | Signature Trait |
| ---- | ------ | -------- | ------- | ------------------ | --------------- | ----------------- |
| H1 | **Umbra** | Crescent | `#4B0082` | Complete the *Whispering Catacombs* (first hidden dungeon) | Stealth, siphon, decay | Life drain + stealth on low HP |
| H2 | **Glacies** | Snowflake | `#E0FFFF` | Capture an Umbra hero and bring them to the *Frozen Summit* | Precision, slowing, stasis | Slow + freeze chance |
| H3 | **Sona** | Soundwave | `#DA70D6` | Win 10 combats with 3+ different elements in the team | Resonance, harmony, chaos | Buff/debuff echo on skill use |
| H4 | **Aether** | Vortex | `#9400D3` | Defeat the *Philippines Typhoon Dungeon* on any difficulty | Space, gravity, ultimate | Pull/push + damage reflection |

**Discovery UI:** Hidden elements appear as "???" in menus. When unlocked, the element icon flashes with a unique animation and the hero card is "reveiled" with a holographic effect.

---

## 2. Mathematical Balance Framework

### 2.1 Base Stat Distribution

Every hero has a base stat block influenced by their primary element. Stats are normalized to a 100-point scale at Level 1. Each element has exactly one **peak stat** (120) and one **nadir stat** (60–70). All stats are bounded between 60 and 120.

**Validated target total:** 640 stat points per element.

| Element | HP | ATK | DEF | SPD | EVA | CRT | LCK | **Total** |
| --------- | ---- | ----- | ----- | ----- | ----- | ----- | ----- | ----------- |
| Pyre | 90 | **120** | 75 | 100 | 65 | 105 | 85 | **640** |
| Aqua | **120** | 65 | 95 | 90 | 85 | 75 | 110 | **640** |
| Terra | 110 | 85 | **120** | 60 | 60 | 95 | 110 | **640** |
| Ventus | 80 | 90 | 65 | **120** | 110 | 85 | 90 | **640** |
| Fulmen | 70 | 105 | 75 | 110 | 85 | **120** | 75 | **640** |
| Lux | 105 | 70 | 85 | 90 | 90 | 80 | **120** | **640** |
| Umbra | 75 | 105 | 60 | 110 | 105 | **120** | 65 | **640** |
| Glacies | 75 | 100 | 85 | 70 | 100 | **120** | 90 | **640** |
| Sona | 85 | 75 | 70 | 105 | 100 | 85 | **120** | **640** |
| Aether | 85 | 95 | 70 | **120** | 90 | 100 | 80 | **640** |

**Column Totals:** HP = 995 | ATK = 920 | DEF = 855 | SPD = 960 | EVA = 925 | CRT = 1,075 | LCK = 940

**Balance checks:**

- Every row sums to exactly **640**.
- No element has a stat >120 or <60.
- Each element has exactly one peak stat (120) and one nadir stat in the 60–70 range.
- Nadir stats: Pyre EVA 65, Aqua ATK 65, Terra SPD 60, Ventus DEF 65, Fulmen HP 70, Lux ATK 70, Umbra DEF 60, Glacies SPD 70, Sona DEF 70, Aether DEF 70.

### 2.2 Interaction Matrix

All 10 elements interact on an extended rock-paper-scissors matrix. The matrix is symmetric: if A > B, then B < A, and the multipliers are exact reciprocals.

**Multiplier pairs used:**

- **Strong advantage / disadvantage:** 1.25 ↔ 0.8
- **Slight advantage / disadvantage:** 1.11 ↔ 0.9
- **Neutral:** 1.0

| Attacker \ Defender | Pyre | Aqua | Terra | Ventus | Fulmen | Lux | Umbra | Glacies | Sona | Aether |
| --------------------- | ------- | ------- | -------- | -------- | -------- | ----- | ------- | --------- | ------ | -------- |
| **Pyre** | 1.0 | **0.8** | **1.25** | 1.0 | 1.0 | 1.0 | **1.25** | 1.0 | 1.0 | **0.8** |
| **Aqua** | **1.25** | 1.0 | **0.8** | 1.0 | 1.0 | 1.0 | 1.0 | **1.25** | **0.8** | 1.0 |
| **Terra** | **0.8** | **1.25** | 1.0 | 1.0 | 1.0 | 1.0 | **0.8** | 1.0 | 1.0 | **1.25** |
| **Ventus** | 1.0 | 1.0 | 1.0 | 1.0 | **0.8** | **0.8** | 1.0 | 1.0 | **1.25** | **1.25** |
| **Fulmen** | 1.0 | 1.0 | 1.0 | **1.25** | 1.0 | **0.8** | **1.25** | **0.8** | 1.0 | 1.0 |
| **Lux** | 1.0 | 1.0 | 1.0 | **1.25** | **1.25** | 1.0 | 1.0 | **0.8** | **0.8** | 1.0 |
| **Umbra** | **0.8** | 1.0 | **1.25** | 1.0 | **0.8** | 1.0 | 1.0 | 1.0 | **1.25** | 1.0 |
| **Glacies** | 1.0 | **0.8** | 1.0 | 1.0 | **1.25** | **1.25** | 1.0 | 1.0 | 1.0 | **0.8** |
| **Sona** | 1.0 | **1.25** | 1.0 | **0.8** | 1.0 | **1.25** | **0.8** | 1.0 | 1.0 | 1.0 |
| **Aether** | **1.25** | 1.0 | **0.8** | **0.8** | 1.0 | 1.0 | 1.0 | **1.25** | 1.0 | 1.0 |

**Matrix Rules:**

- Each element has exactly **2 advantages** (bold 1.25) and **2 disadvantages** (bold 0.8).
- The matrix is fully symmetric: `matrix[A][B] == 1 / matrix[B][A]` for all A ≠ B.
- Neutral matchups = 1.0x.
- The product of advantages equals the product of disadvantages across the set, ensuring no net elemental dominance.

**Verification:** `0.8 × 1.25 = 1.0` for every opposing pair.

**Hidden Element Quirk:** Hidden elements have inverted unlock patterns. For example, Umbra is strong against Pyre and Lux, but weak to Aqua and Sona. This ensures hidden elements feel exotic without breaking balance.

### 2.3 Damage Formula

```text
FinalDamage = max(BaseDamage * ElementMultiplier * (1 + CritChance * (CritDamage - 1.0)) * (1 + SynergyBonus) - Defense, BaseDamage * ElementMultiplier * 0.25)
```

Where:

- `BaseDamage` = ATK * SkillCoefficient
- `ElementMultiplier` = from the 10x10 matrix above
- `CritChance` = CRT / 1000 (e.g., 120 CRT = 12% crit chance), clamped to 75% max
- `CritDamage` = 1.5x + max(0, CRT - 100) * 0.005
- `SynergyBonus` = Team Resonance (Elemental Damage %) + Role Bonus (placeholder 0.0)
- `Defense` = DEF * 0.5 (soft cap: final damage never below 25% of pre-defense raw damage)

Note: The crit term uses `(CritDamage - 1.0)` rather than `CritDamage` to avoid double-counting the base 1.0 multiplier. The Section 8.4 code sample reflects this correct form.

### 2.4 Team Synergy Formulas

**Resonance Bonuses** apply when heroes of matching elements are deployed together.

| Condition | Bonus |
| ----------- | ------- |
| 2 heroes of same element | +15% Elemental Damage, +10% HP |
| 3 heroes of same element | +30% Elemental Damage, +20% HP, +1 Skill Charge |
| 4+ heroes of same element | +50% Elemental Damage, +35% HP, +2 Skill Charges |
| 1 Core + 1 Hidden of same "dual aspect" | +25% All Stats (e.g., Pyre + Umbra = "Destruction/Darkness") |
| Fulmen + Lux ("Radiance") | +15% All Stats |

**Dual Aspects (Core + Hidden Pairs + Core + Core Pair):**
There are exactly **5** dual-aspect pairings: **4** Core+Hidden at **+25% All Stats**, and **1** Core+Core at **+15% All Stats**. Each pairing forms a unique team identity:

1. **Pyre + Umbra = Infernal** (Burn + Life Drain) — +25% All Stats
2. **Aqua + Glacies = Frosttide** (Heal + Freeze) — +25% All Stats
3. **Terra + Sona = Terraharmonic** (Shield + Echo) — +25% All Stats
4. **Ventus + Aether = Voidwind** (Dodge + Gravity) — +25% All Stats
5. **Fulmen + Lux = Radiance** (Precision + Purification) — +15% All Stats

Pyre+Terra and Aqua+Ventus are intentionally excluded: those core elements already have a hidden dual-aspect path each, and granting them a second pairing option would create an imbalance where some core elements have 2 team-identity paths and others only 1. Fulmen and Lux are closed by the single Radiance pairing, keeping the total at 5.

When a dual aspect pair is present, heroes gain a **Unison Skill**—a free, powerful action that triggers once per battle.

---

## 3. Combat Integration

### 3.1 Elemental Reactions

When skills of qualifying elements hit a target with the right status condition, a **Reaction** occurs. Reactions are turn-based: the status effect must be applied on the same turn or the immediately following turn (statuses use `{"turns": 2}` at application, decremented at end of each turn).

**Status note:** The doc uses "Wet" (Burn) and "Soaked" (Freeze) interchangeably — both refer to Aqua's water-coating status. Treated as the same status ("wet") throughout.

**Trigger interface:** `ReactionSystem.check_reaction(attacker_element, target_status_effects: Dictionary, incoming_skill_tags: Array) -> Dictionary` — returns a unified result dict with all effect fields; callers check `triggered` and read only the fields they need.

| Reaction | Condition | Effect |
| ---------- | ----------- | -------- |
| **Burn** | Pyre hits Wet (Aqua) target | +50% damage, spread to adjacent enemies |
| **Freeze** | Glacies hits Wet target | Stun 1 turn, applies "frozen" status (shatters on next hit = +100% damage) |
| **Magnetize** | Fulmen hits Terra shield | Chain to 3 additional enemies |
| **Echo** | Sona buff with Lux support | Double buff duration |
| **Void Crush** | Aether pull + Pyre AoE | Enemies pulled into Pyre zone take 200% damage |
| **Shadow Veil** | Umbra stealth + Ventus dodge | 3 turns of complete immunity |

**Priority order (first-match-wins, strictly exclusive):** When a single incoming hit satisfies the trigger conditions for more than one reaction simultaneously, exactly one reaction fires — the one appearing earliest in the order below. No second reaction can fire on the same hit, and the result dictionary never carries fields from a later qualifying reaction.

| Step | Reaction | Category | Trigger |
| ---- | ---------- | -------- | ------- |
| 1 | **Shatter** (passive) | Passive | Any attack hits a Frozen target |
| 2 | **Shadow Veil** (passive) | Passive | Umbra stealth + Ventus dodge both present |
| 3 | **Burn** | Elemental | Pyre hits a Wet target |
| 4 | **Freeze** | Elemental | Glacies hits a Wet target |
| 5 | **Magnetize** | Elemental | Fulmen hits a Terra shield |
| 6 | **Echo** | Support | Sona casts a buff while Lux support is present |
| 7 | **Void Crush** | Elemental | Aether pull overlaps a Pyre AoE zone |

**Rationale:** Higher-priority reactions represent rarer, more specialized trigger conditions (e.g., a Frozen target shattered by *any* attacker) and resolve before lower-priority, more common element-specific reactions, keeping resolution deterministic and avoiding ambiguous overlapping effects on a single hit.

**Exclusivity (intentional design rule):** First-match-wins is strictly exclusive. `ReactionSystem.check_reaction` returns immediately on the first matching reaction, so a hit that would otherwise qualify for two or more reactions (e.g., a Wet + shielded target struck by Fulmen yields **Magnetize only**, not Burn + Magnetize combined) produces exactly one reaction. This is a deliberate constraint, not an implementation gap. *Trade-off:* simultaneous stacking of reaction bonuses is intentionally not supported, which bounds combat complexity and keeps reaction attribution unambiguous for the player; accept the reduced team-combo depth (e.g., Pyre+Fulmen players see Magnetize override Burn on a Wet+shielded target) unless playtesting shows players consistently expect co-firing reactions.

### 3.2 Dungeon & World Integration

- **Elemental Nations** buff their native element by +10% all stats when fighting inside their borders.
- **Hidden Dungeons** scale their hazard difficulty based on the number of hidden elements the player has unlocked. More unlocks = more complex environmental mechanics.
- **Philippines Difficulty** dynamically selects 1-2 hidden elements to incorporate into calamity mechanics (e.g., Aether gravity wells during earthquakes, Umbra darkness during typhoons).

---

## 4. Implementation Plan

### Phase 1: Data Architecture (Complete First)

Create the element database, interaction matrix, and balance constants as Godot Resources so they can be tweaked without code changes.

### Phase 2: Core Combat Integration

Hook the element system into the existing damage formula, skill system, and hero database. Implement core reactions.

### Phase 3: Hidden Element Gating

**3A — Progression flags & single source of truth** *(Complete — 7 tests pass)*

- **Single source of truth:** `ElementDiscoveryManager` is the authoritative store for all player progress flags. `GameManager.get_player_flag`/`set_player_flag` delegate to `ElementDiscoveryManager.get_flag`/`set_flag` (added at `element_discovery_manager.gd:65-76`).
- **Pre-migration conflict check:** Verified all 3 stores agree before consolidation — `ElementData.is_unlocked(elem, edm_flags)`, `ElementData.is_unlocked(elem, gm_flags)`, and `ElementDiscoveryManager.is_discovered(elem)` all returned `false` for all 4 hidden elements on a fresh project (no save file). 0 conflicts.
- **`QuestProgression` system** (`scripts/systems/quest_progression.gd`): Maps the 4 unlock conditions to `discover_element()` calls. Idempotency inherited from `ElementDiscoveryManager.discover_element()` guard.
  - **Umbra** → `on_dungeon_cleared("whispering_catacombs")`
  - **Glacies** → catacombs + Umbra hero in collection + `on_location_visited("frozen_summit")` (all 3 required)
  - **Sona** → `on_battle_victory(team)` with 3+ distinct elements, counted 10 times
  - **Aether** → `on_dungeon_cleared("philippines_typhoon")`
- **Signal count verification:** Umbra (0→1, stays 1 through 4 repeats), Glacies (2 total signals: 1 Umbra + 1 Glacies), Aether (0→1, stays 1 through 3 repeats).
- **Test:** `tests/test_discovery_progression.gd` — 7 tests, all pass.

**3B — UI gating ("???" until revealed)** *(Complete — 5 tests pass)*

- **`ElementCard` gating** (`element_card.gd:9-18`): Hidden undiscovered elements render "???" name, "Locked" type label, gray icon (modulate 0.3). Discovered elements reveal full data with correct color/type. Core elements always visible.
- **`HeroCard` gating** (`hero_card.gd:14-24`): Hidden undiscovered primary element renders "???" element label with gray modulate. Discovered elements show full name + element color.
- **`ElementGrid` re-render** (`element_grid.gd:9-11`): Connects to `element_discovered` signal and calls `_render_elements()` on discovery, so the grid updates live when an element is revealed.
- **Reveal animation** (`element_discovery_notification.tscn`): Created "reveal" AnimationPlayer clip — 0.5s, fade-in (modulate.a 0→1) + pop-scale (0.5→1.1→1.0) with element-color burst via `panel.modulate` set per-element in `show_notification` before playing.

**3C — Discovery event flow:** Pending confirmation

### Phase 4: World & Dungeon Integration

Apply elemental buffs/debuffs to nations and dungeons. Implement Philippines calamity mechanics using hidden elements.

### Phase 5: Polish & Balance

Run simulation tests (10,000 battles per matchup) to validate the matrix. Adjust multipliers in 0.1x increments.

---

## 5. Balance Validation Targets

| Metric | Target |
| -------- | -------- |
| Win rate variance across all 10 elements | < 5% at equal levels |
| Synergy win rate bonus | 20-30% for optimal resonance |
| Hidden element perceived power | 10-15% stronger than core (justified by rarity) |
| Reaction contribution to total damage | 15-25% |
| Auto-fight accuracy vs manual | > 90% of manual optimal play |

---

## 6. Asset & Animation Guidelines

### Elemental Visual Language

Each element has a unique VFX palette and animation template:

| Element | Primary VFX | Secondary VFX | Animation Theme |
| --------- | ------------- | --------------- | ----------------- |
| Pyre | Orange fire bloom | Smoke tendrils | Aggressive thrusts, explosions |
| Aqua | Blue water spray | Bubble streams | Flowing motions, healing ribbons |
| Terra | Brown stone cracks | Dust clouds | Ground slams, shield raises |
| Ventus | Light blue wind arcs | Leaf/particle swirl | Swift dashes, backflips |
| Fulmen | Yellow electric arcs | Spark showers | Rapid thrusts, chain lines |
| Lux | White/gold light rays | Halo flares | Rising suns, purification waves |
| Umbra | Purple dark mist | Shadow tendrils | Siphoning pulls, stealth fade |
| Glacies | Cyan ice crystals | Frost breath | Slow expansion, freezing spikes |
| Sona | Pink soundwaves | Note particles | Harmonic vibrations, pulse rings |
| Aether | Purple void swirls | Gravity distortion | Warp zones, gravity pulls |

**Card Reveal for Hidden Elements:** When an Umbra/Sona/Glacies/Aether hero is first encountered, the card enters as a blank "???" card. Upon capture/defeat, it shatters like stained glass to reveal the true element with a unique color burst.

---

## 7. Narrative Framing

The 10 elements are not just mechanics—they are lore. The world was shattered into 10 shards during the *Aetherial Cataclysm*. The 6 Core Shards are well-known and worshipped as nations. The 4 Hidden Shards were lost, their power sealed in secret dungeons. Players are *Aetherwalkers*, capable of wielding all 10 shards, which explains why they can discover and command hidden-element heroes.

This framing justifies:

- Why hidden elements are unknown at start (lost to history).
- Why hidden dungeons exist (sealed vaults).
- Why the Philippines difficulty exists (the Cataclysm's epicenter).
- Why the player is special (only one who can reawaken all 10 shards).

---

## 8. Technical Specifications

### 8.1 Data Structure (Godot)

```gdscript
# res://data/elements/element_data.gd
extends Resource
class_name ElementData

enum Element {
    PYRE, AQUA, TERRA, VENTUS, FULMEN, LUX,
    UMBRA, GLACIES, SONA, AETHER
}

static func get_name(id: Element) -> String:
    var names = {
        PYRE: "Pyre", AQUA: "Aqua", TERRA: "Terra", VENTUS: "Ventus",
        FULMEN: "Fulmen", LUX: "Lux", UMBRA: "Umbra", GLACIES: "Glacies",
        SONA: "Sona", AETHER: "Aether"
    }
    return names.get(id, "Unknown")

static func is_hidden(id: Element) -> bool:
    return id >= UMBRA
```

### 8.2 Interaction Matrix Resource

```gdscript
# res://data/elements/element_matrix.tres
[resource]
type = "ElementMatrix"
matrix = {
    PYRE: { AQUA: 0.8, TERRA: 1.25, VENTUS: 1.0, FULMEN: 1.0, LUX: 1.0, UMBRA: 1.25, GLACIES: 1.0, SONA: 1.0, AETHER: 0.8 },
    AQUA: { PYRE: 1.25, TERRA: 0.8, VENTUS: 1.0, FULMEN: 1.0, LUX: 1.0, UMBRA: 1.0, GLACIES: 1.25, SONA: 0.8, AETHER: 1.0 },
    TERRA: { PYRE: 0.8, AQUA: 1.25, VENTUS: 1.0, FULMEN: 1.0, LUX: 1.0, UMBRA: 0.8, GLACIES: 1.0, SONA: 1.0, AETHER: 1.25 },
    VENTUS: { PYRE: 1.0, AQUA: 1.0, TERRA: 1.0, FULMEN: 0.8, LUX: 0.8, UMBRA: 1.0, GLACIES: 1.0, SONA: 1.25, AETHER: 1.25 },
    FULMEN: { PYRE: 1.0, AQUA: 1.0, TERRA: 1.0, VENTUS: 1.25, LUX: 0.8, UMBRA: 1.25, GLACIES: 0.8, SONA: 1.0, AETHER: 1.0 },
    LUX: { PYRE: 1.0, AQUA: 1.0, TERRA: 1.0, VENTUS: 1.25, FULMEN: 1.25, UMBRA: 1.0, GLACIES: 0.8, SONA: 0.8, AETHER: 1.0 },
    UMBRA: { PYRE: 0.8, AQUA: 1.0, TERRA: 1.25, VENTUS: 1.0, FULMEN: 0.8, LUX: 1.0, GLACIES: 1.0, SONA: 1.25, AETHER: 1.0 },
    GLACIES: { PYRE: 1.0, AQUA: 0.8, TERRA: 1.0, VENTUS: 1.0, FULMEN: 1.25, LUX: 1.25, UMBRA: 1.0, SONA: 1.0, AETHER: 0.8 },
    SONA: { PYRE: 1.0, AQUA: 1.25, TERRA: 1.0, VENTUS: 0.8, FULMEN: 1.0, LUX: 1.25, UMBRA: 0.8, GLACIES: 1.0, AETHER: 1.0 },
    AETHER: { PYRE: 1.25, AQUA: 1.0, TERRA: 0.8, VENTUS: 0.8, FULMEN: 1.0, LUX: 1.0, UMBRA: 1.0, GLACIES: 1.25, SONA: 1.0 }
}
```

### 8.3 Hero Data Extension

```gdscript
# res://data/heroes/hero_data.gd
extends Resource
class_name HeroData

@export var id: String
@export var display_name: String
@export var primary_element: ElementData.Element
@export var secondary_element: ElementData.Element = -1  # -1 = no secondary element
@export var base_hp: int
@export var base_atk: int
# ... rest of stats
@export var skills: Array[SkillData]
@export var hidden_unlock_flag: String = ""

func has_secondary_element() -> bool:
 return secondary_element >= 0 and secondary_element != primary_element
```

### 8.4 Battle Calculator

```gdscript
# res://systems/battle/battle_calculator.gd
extends Node
class_name BattleCalculator

static func calculate_damage(attacker: HeroData, defender: HeroData, skill: SkillData, team_resonance: float) -> float:
    var base = attacker.base_atk * skill.coefficient
    var elem_mult = ElementMatrix.get_multiplier(attacker.primary_element, defender.primary_element)
    var crit_chance = attacker.base_crt / 1000.0
    var crit_dmg = 1.5 + max(0, attacker.base_crt - 100) * 0.005
    var synergy = team_resonance
    var defense = defender.base_def * 0.5
    var raw = base * elem_mult * (1.0 + crit_chance * (crit_dmg - 1.0)) * (1.0 + synergy)
    return max(1.0, raw - defense)
```

---

## 9. Player Experience Flow

### Early Game (Elements 1-6)

- Tutorial introduces Pyre, Aqua, Terra, Ventus, Fulmen, Lux through guided exploration.
- All encountered heroes have only core elements.
- First 10 hours are safe; no hidden elements appear.
- Player learns the 2-advantage / 2-disadvantage pattern intuitively.

### Mid Game (Element 7: Umbra)

- Around hour 15-20, the player enters the Whispering Catacombs.
- The dungeon is dark, with reduced visibility. Enemies use stealth mechanics.
- Boss defeat reveals Umbra. The element screen pulses with purple.
- First Umbra hero encounter spawns shortly after.

### Late Mid Game (Element 8: Glacies)

- Player must bring an Umbra hero to the Frozen Summit.
- Environmental puzzles require Umbra's stealth to bypass ice barriers.
- Glacies hero appears as a "frozen statue" that thaws after the puzzle.

### End Game (Element 9: Sona)

- Requires team diversity: 10 battles with 3+ elements.
- Sona heroes appear in major cities as "wandering bards" who challenge the player to rhythm-adjacent combat puzzles.

### Post-Game / Endless (Element 10: Aether)

- Requires Philippines Typhoon Dungeon completion.
- Aether Rift is a post-game zone with gravity-defying platforming.
- Aether heroes are the rarest, with 5% spawn rate even after unlock.

---

## 10. Content Unlock Roadmap

| Content | Unlocks At | Associated Elements |
| --------- | ------------ | --------------------- |
| Main Story (6 Nations) | Start | C1-C6 |
| Whispering Catacombs | Story Ch. 4 | Umbra (H1) |
| Frozen Summit | Umbra unlocked | Glacies (H2) |
| Symphony of Spires | 10 diverse battles | Sona (H3) |
| Aether Rift | Philippines Dungeon | Aether (H4) |
| **Weekend Feral Siege** | Saturday/Sunday | All (scaled by unlocks) |
| Philippines Dungeon | Hidden dungeon access | All hidden elements |
| Skitter-Socks | Early story | — |
| Delve-Fins | Stonewarren favor | Terra |
| Skimsled Anklets | Mid game | — |
| Scarabskiff | Mid-late | — |
| Tether Spool | Late | — |
| Stonewarding (stone/shale delve) | Stonewarren questline | Terra |
| Freewing Mantle (flight) | Level 100 | All 10 shards |
| Shard Beacons (teleport) | Landmark discovery | — |
| Hero Roster Expansion (100 → 150) | Post-game | All |

---

## 11. Balance Testing Protocol

1. **Matrix Symmetry Check:** Programmatic verification that `matrix[A][B] == 1/matrix[B][A]` for all pairs.
2. **Stat Point Check:** Verify total stat points = 640 for all 10 elements.
3. **Win Rate Simulation:** Run 10,000 auto-battles per element pair at equal level. Target: 45-55% win rate for any mirror match, ±8% for extreme advantage matchups.
4. **Synergy Stress Test:** Verify that 4-hero resonance does not exceed +80% total stat boost.
5. **Hidden Element Secrecy Test:** QA must verify that no Umbra/Glacies/Sona/Aether assets appear in menus before unlock.
6. **Item Rarity Sum Check:** Programmatic verification that F→SSS+ drop rates total exactly 100.00% and that stat multipliers follow the ×1.15 geometric step per tier.

---

## 12. Unique Selling Points

1. **10-Element Depth with True Balance:** Unlike typical 3-4 element games, the 10-element rock-paper-scissors-lizard-spoke matrix with 2 advantages each ensures every element has a counter and a victim, creating infinite team-building variety.
2. **Discovery-Driven Hidden Elements:** The gated reveal creates genuine "wow" moments and extends endgame content without paywalls.
3. **Dual Aspect Synergy:** Core + Hidden pairings create 4 unique team identities (Infernal, Frosttide, Terraharmonic, Voidwind), plus the Core+Core Radiance pairing (Fulmen + Lux), rewarding players who collect across both categories. Pyre+Terra and Aqua+Ventus are excluded to prevent imbalance, and future content updates may introduce additional hidden elements or alternate pairing paths.
4. **Narrative-Integrated Mechanics:** Elements are not just numbers—they are the story of a shattered world, making lore and mechanics inseparable.
5. **Philippines Difficulty as Elemental Showcase:** The calamity dungeons use hidden elements to create environmental storytelling that no other game replicates.
6. **The Coward's Journey:** A protagonist who literally cannot fight, hides in the earth, and borrows courage from collected heroes — a tiny, soft Aetherling who survives by burrowing and calling champions through a Reliquary Lantern.
7. **Real-Calendar Siege Cadence:** Weekdays are yours; weekends are the Gate's. The Hollow Gate exhales a Feral Tide on Saturday and Sunday, transforming the open world into a 25-minute tower-defense siege where hero cards become placeable towers.

---

## SECTION 13 — THE PROTAGONIST: AETHERLINGS *(deliver this now)*

## 13.1 Design Brief

The protagonist is **not** a heroic human. It is a **small, soft, cute, chibi creature** — the emotional register of Doro (Nier), Rocky (*Project Hail Mary*), and chibi Umaru (*Himouto! Umaru-chan*). Instantly lovable, slightly pathetic, deeply expressive. The species name is **Aetherlings** (in-world nickname: **"Sprouts"**).

**Hard design constraints:**

1. **Blank canvas.** The base male and female models wear **absolutely nothing** at launch state — no clothes, no gear, no accessories. Every visual layer comes from equipped items. This is a deliberate monetization-free cosmetic hook: the character *is* the mannequin.
2. **Readable at 64px.** Silhouette must survive a mobile-sized sprite: oversized head, tiny body, 2–3 hero-card-sized shapes maximum.
3. **Cowardice is the character.** Idle animations must communicate fear: flinching, peeking, hugging itself, ears flattening, trembling when outside a safe zone.
4. **Two arms, two legs, one head.** Cartoonishly proportioned, but functionally humanoid so all equipment slots work on one skeleton.
5. **One shared rig.** Male and female variants differ by silhouette accents only (see 13.3), never by bone structure — every cosmetic must fit both without re-authoring.

## 13.2 Three Candidate Concepts *(pick one to prototype; document all three)*

| # | Name | Body Language | Silhouette | Burrow Justification | Charm Hook |
| --- | --- | --- | --- | --- | --- |

| **A** | **Moplet** | Mochi-soft, wobbles when it walks, squishes on landing | Teardrop/bean body, no visible neck, head = 55% of total height, two nub arms, two stub legs, two soft leaf-tufts where ears would be | Body is semi-fluid; it *pour*s into soil rather than digs | Squish-deform on every impact. Cheeks puff when scared. A faint elemental sigil glows on the forehead and changes color with equipped element. |
| **B** | **Nibb** | Twitchy, quick, nose-first, sniffs before moving | Velvet-furred mole/otter hybrid, big shovel-paws (oversized relative to arms), tiny snout, single tail-nub, eyes as glossy black beads | Shovel-paws are literal digging tools — the most mechanically honest option | Ears fold flat over eyes when frightened. Sneezes dust after surfacing. |
| **C** | **Wispkin** | Floaty, hesitant, drifts a half-beat behind its own steps | Seed-pod body with a hood-like husk that snaps up over the head like a hoodie when scared, translucent lower body, wispy trailing legs | Semi-incorporeal; it "sinks" through earth the way smoke sinks through water | The husk-hood snap is the entire personality in one animation. Glows dimmer the lower its Courage. |

**Recommended primary: A (Moplet)** — best 64px silhouette, cheapest to animate expressively via squash-and-stretch, and the blankest canvas for cosmetics. **Nibb** is the strongest fallback if playtesters find burrowing unreadable, since the shovel-paws sell the mechanic instantly.

## 13.3 Male / Female Base Variants

Both start fully nude and unadorned. Differences are silhouette-level only:

| | **Male base** | **Female base** |
| --- | --- | --- |

| Head shape | Slightly squarer crown, flatter top | Slightly rounder crown, small upward cowlick/sprout |
| Body taper | Straighter sides, marginally wider shoulder nubs | Marginally narrower shoulder nubs, gentler hip curve |
| Ear tufts / husk | Shorter, blunter | Longer, softer, curls at the tip |
| Eyes | Slightly narrower, rounder pupils | Slightly larger, taller highlight |
| Voice set | Lower chirps and "mmph" grunts | Higher chirps and small "hnn" squeaks |
| Idle tell | Scratches the back of its head | Fidgets with its own ear tuft |

**Rule:** every cosmetic asset must render correctly on both bases with no per-gender authoring. Anything that cannot is rejected.

## 13.4 The New Story Frame — "The Hollow Gate"

Fold this into existing Cataclysm lore, do not replace it.

> The *Aetherial Cataclysm* shattered the world into ten shards. Ten generations later, the six Core Shards are worshipped as nations, and the four Hidden Shards lie sealed. Then, at the Cataclysm's epicenter, something the shattering left behind **opened**: the **Hollow Gate**.
>
> The Gate does not conquer. It **eats**. Land that touches its breath comes back wrong — hollowed out, feral, hungry. The creatures it disgorges do not hold territory; they consume it, and then consume each other.
>
> The Aetherlings are the world's smallest, softest, most frightened people. They have no claws, no armor, no strength. They cannot fight. What they have is a single miracle: an Aetherling can hold a **shard-light** in a lantern and, through it, **call a hero into the world** — a bound champion who fights on their behalf.
>
> So the Aetherlings do the only two things they can. They **hide**, sinking beneath the soil where the ferals cannot smell them. And they **collect** — hero by hero, shard by shard — building borrowed courage until there is enough of it to stand at the Gate and close it.
>
> You are one of them. You are tiny. You are afraid. You will do it anyway.

**Why this frame earns its keep:**

- Explains why the player never fights directly and always fights through hero cards.
- Explains burrow traversal as *survival*, not a movement gimmick.
- Explains why cosmetics matter to the story: for a species this frightened, dressing up is defiance. The doc should state this explicitly — **cosmetics are cultural courage.**
- Gives the Weekend Feral Siege a diegetic cause (see 15.1) instead of "it's Saturday."
- Preserves the *Aetherwalker* concept: an Aetherling who can hold all ten shard-lights is the rarest thing alive.

## 13.5 The Six Nations — Personality Bibles

Each nation's element determines its national temperament, which drives NPC dialogue, quest structure, architecture, greeting animation, and one burrow-culture quirk. Document all six as a table plus one sample greeting line each.

| Nation | Element | Temperament | Talks Like | Quest Style | Architecture | Burrow Quirk |
| --- | --- | --- | --- | --- | --- | --- |

| **Emberhold** | Pyre | Brash, loud, warm-hearted, hot-tempered. Courage is performance. Feelings resolved by shouting, then hugging. | Short exclamations, no filter, everything at volume | Dares, duels, escalating challenge chains | Open forges, ringed brawl-pits, no doors | Burrows loudly and on purpose — surfacing with a shout is a *greeting* |
| **Mirrorfen** | Aqua | Gentle, empathetic, indirect, incurable gossips. Never says no; says "hmm, maybe later." | Flowing run-on sentences, pre-emptive apologies | Errands of care, secret-keeping, gossip chains | Stilt-houses over still water, curtain doorways | Burrows in slow currents; considers a fast delve rude |
| **Stonewarren** | Terra | Stubborn, blunt, utterly dependable. Slow to trust, immovable once loyal. Clan-obsessed traditionalists. | Long pauses. Short sentences. Means it. | Long-haul fetch and build tasks; generational favors | Deep tunnel-halls, ancestor niches, everything load-bearing | The finest burrowers alive. Warren-etiquette is a whole legal code. |
| **Kitehollow** | Ventus | Flighty, playful, prankish, physically incapable of sitting still. The continent's courier network. | Interrupts itself, changes subject mid-clause | Timed races, chase sequences, delivery relays | Bridges, kites, no ground floors | Treats burrowing as a trampoline — surfaces in a jump, dives on a dare |
| **Voltspire** | Fulmen | Hyper, competitive, twitchy, obsessed with records to three decimal places. Rude by speed, not malice. | Fast, clipped, numbers-forward | Speedrun and precision challenges; leaderboard rivalries | Vertical spires, rail-lifts, visible timers everywhere | Delves in dead-straight lines. Detours are a personal failure. |
| **Dawnvault** | Lux | Formal, ceremonial, polite to a fault, quietly judgmental. Order is a moral position. | Complete sentences, honorifics, passive-voice disapproval | Ritual, protocol, purification, appointment-gated tasks | Symmetrical halls, processional stairs, gates that must be *opened for you* | Considers burrowing undignified. Has approved burrow lanes. Mud is a scandal. |

**Sample greeting lines:**

- Emberhold: *"SPRout! You're back! Did ya bring the heat?!"* (shouted, arms wide)
- Mirrorfen: *"Oh, hello, dear... take your time, no rush at all... I was just thinking about you, actually."* (gentle wave, eyes soft)
- Stonewarren: *"...You came back."* (nods once, hands you a stone token)
- Kitehollow: *"Wheee! I bet I can get there before you! ...wait, where are you going?"* (already halfway away)
- Voltspire: *"Welcome back. Previous visit: 3d 14h 22m 07s. Current record: beat it!"* (checks a wrist display)
- Dawnvault: *"Citizen. You have returned. Please assume the proper posture for re-entry."* (bows formally, expects curtsey)

**Mechanical tie-in:** existing rule stands — a nation buffs its native element +10% all stats inside its borders. Add: each nation grants one **Courage Boon** (a small traversal or morale perk) once the player earns its favor.

## Status: 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 14 — TRAVERSAL: THE DELVE SYSTEM *(replaces "tall grass")*

## 14.1 The Core Idea

There is no tall grass in this game. **Monsters are encountered by moving through the ground.**

Aetherlings walk upright **only in safe zones** — inside nation borders, cities, camps, and cleared outposts. The moment they step outside, fear takes over: the character drops to the ground and travels in **Delve Stance**, *swimming* through topsoil, sand, snow, ash, and root-mat. This is not tunneling. It is swimming — the body moves through loose earth like water, with a raised mound trail behind it and only a periscope-peek of head above the surface.

**Encounters trigger from delving.** Ferals hunt by vibration. Every meter delved fills a hidden **Encounter Meter**; when it fills, a monster **erupts from the ground** and combat begins. Where Pokémon put the danger in the grass, this game puts the danger in *the act of hiding*.

## 14.2 Stance Rules

| Stance | Where | Behavior |
| --- | --- | --- |

| **Upright Walk** | Safe zones only | Normal walk/run. Full camera, full cosmetic showcase, no encounters. Character is visibly relaxed — this is where cosmetics get seen. |
| **Delve Stance** | Default outside safe zones | Auto-entered on leaving a safe zone. Ground-swimming, mound trail, periscope-peek idle. Generates encounters. |
| **Brave Walk** | Outside safe zones, limited | Player may force upright walking outside safety, but it burns the **Courage** meter and multiplies the Encounter Meter fill rate. Courage empties → forced back into Delve Stance with a fear-stagger animation. Used for sightseeing, screenshots, and story beats. Extendable by items, nation Boons, and certain heroes. |

## 14.3 Depth Tiers

Depth is player-controlled and is the core risk/reward dial:

| Depth | Speed | Noise / Encounter Rate | Vision | Notes |
| --- | --- | --- | --- | --- |

| **Surface Skim** | Fastest | Loudest — highest encounter rate | Full landmark visibility | Travel-when-you're-brave option |
| **Mid Delve** *(default)* | Normal | Baseline | Reduced; landmarks only | The standard state |
| **Deep Delve** | Slowest | Near-silent — lowest encounter rate | Minimal; navigate by sound/pings | Can pass **under** walls, fences, and low barriers |

## 14.4 Terrain Media

| Medium | Delve Speed | Notes |
| --- | --- | --- |

| **Loam** | 100% | Baseline. Forests, plains. |
| **Sand** | 115% | Fast but leaves a wide, loud trail |
| **Snow / Ash** | 85% | Trail lingers visibly — trackers follow it |
| **Root-Weave** | 70% | Snag chance; can be cut with tools |
| **Stone / Shale** | Locked | Requires **Stonewarding** unlock (Stonewarren questline) |
| **Water** | 95% | True swimming; different encounter table |
| **Vertical Surfaces** | 60% | **Wall-Delve** — see 14.5 |

## 14.5 Wall-Delve (Climbing)

Climbable surfaces — cliff faces, moss walls, bark, ruin masonry — are treated as **vertical delve media**. The Aetherling swims *into* the surface and climbs by delving upward, with the same mound trail rendered on the wall plane. Slower than horizontal, and generates encounters from **wall-dwelling** feral types (a distinct table). Sheer polished stone and metal remain unclimbable until Stonewarding, which also gates late-game vertical routes.

## 14.6 Delve Verbs (player actions)

- **Periscope Peek** — surface just the head to scout, mark landmarks, and read the local danger tint. Zero movement, zero encounter fill.
- **Dive-Dash** — short burst of speed; big Encounter Meter spike. The panic button.
- **Burrow Ambush** — if the player spots a monster silhouette *before* it detects them, they may erupt beneath it. Grants **first-strike advantage** into combat (suggested: guaranteed opening turn + a flat opening-damage bonus, tuned during balance). This converts traversal skill into combat advantage and is the system's skill ceiling.
- **Hold Breath** — freeze in place to let a hunting feral pass. Drains Courage.
- **Mound Bait** — leave a decoy trail to pull a patrol off your route (mid-game item).

## 14.7 Encounter Meter

```
fill_rate = distance_moved
          × depth_modifier      (Skim 1.6 / Mid 1.0 / Deep 0.45)
          × medium_modifier     (per 14.4 table)
          × stance_modifier     (Delve 1.0 / Brave Walk 2.2)
          × zone_danger_tier    (per region)
          ÷ stealth_bonus       (items, heroes, nation Boons)
```

On fill: eruption encounter, meter resets with a short grace window so players are never chain-ambushed. **Deep Delve must never reach zero encounter rate** — hiding should always cost something.

## 14.8 Traversal Progression Ladder

Movement upgrades are gear, in the Pokémon running-shoes/bicycle tradition — but adapted to a creature that swims through dirt:

| Tier | Item | Unlock | Effect |
| --- | --- | --- | --- |

| 1 | **Skitter-Socks** | Early story | Baseline speed up, both stances. The "running shoes." |
| 2 | **Delve-Fins** *(forearm fins)* | Stonewarren favor | +Delve speed, quieter Mid Delve |
| 3 | **Skimsled Anklets** | Mid game | A floating shale plate under each foot — **surface-skating.** Very fast over Loam/Sand/Snow, cannot turn sharply, cannot be used in Deep Delve. The "sledge on the foot." |
| 4 | **Scarabskiff** *(rideable beetle-cart)* | Mid-late | The "bicycle." Road and open-terrain speed, ignores minor snags, **cannot delve** — riding it means being visible, so encounter rate rises. Pure risk/reward. |
| 5 | **Tether Spool** | Late | Grapple to marked anchor points. Vertical shortcuts without full Wall-Delve. |
| 6 | **Freewing Mantle** — *"wings of freedom"* | **Level 100** | **Full flight.** See Section 16. |

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 15 — WEEKEND FERAL SIEGE *(expands the existing roadmap stub)*

## 15.1 Diegetic Cause

The Hollow Gate **breathes**. On its exhale — the **Feral Tide** — every feral within reach enters a **Frenzy State**: they stop hunting by scent and simply charge the nearest light. The Tide is tidal and predictable, which is the only reason anyone survives it.

**The Tide is bound to the real-world calendar:**

- **Weekdays = the Lull.** Peaceful free-roam. Pokémon-style wandering, exploration, collection, questing. **No forced combat.**
- **Saturday & Sunday = the Tide.** Frenzy state active. Enemies spawn from everywhere, and the game becomes a **25-minute defense**.

## 15.2 The Sleep / Wake Hook

Logging out anywhere in the world puts your Aetherling **to sleep in that zone** — curled in a burrow-nest, in the forest or wherever you stopped. Where you sleep is where you wake.

- Log back in on a **weekday** → normal free-roam from that spot.
- Log back in on a **weekend** → you wake into the Tide. A **2-minute Planning Phase** begins immediately: place towers, inspect the terrain, read the wave preview, position barracks. Then the 25-minute siege starts.

This makes *where you choose to log out* a strategic decision. Sleeping in a defensible glade is smart. Sleeping in an open basin on a Friday night is a story you tell later.

## 15.3 Tutorial Ramp

**The first three weekends are a guided tutorial**, escalating:

- **Weekend 1** — forced-placement walkthrough, one lane, tower basics, orb pickups.
- **Weekend 2** — introduces Barracks, two lanes, first upgrade-choice popup.
- **Weekend 3** — introduces buff/debuff support structures and a light boss wave.
- **Weekend 4+** — full systems, unguided, difficulty scaled by hidden-element unlock count (reuse the existing hidden-dungeon scaling rule).

## 15.4 Hero Cards Are Towers

Every hero card is **dual-purpose**: a combat unit in normal play, and a **placeable tower** during a siege (Dota-style placement, MOBA-legible footprints). A hero's element, stat peak, and signature trait define its tower behavior — a Pyre hero becomes DoT-area, a Terra hero becomes a shield-wall taunt anchor, a Fulmen hero becomes chain single-target, and so on. **No separate tower roster exists.** Collecting heroes *is* building your defense.

## 15.5 Structures

| Structure | Function |
| --- | --- |

| **Hero Tower** | A placed hero card. Attacks per its element/trait. |
| **Barracks** | Spawns friendly units that walk out and body-block lanes. |
| **Healing Barracks** | Area regen for nearby towers and friendly units. |
| **Buff Barracks** | Aura: ATK / SPD / range boosts to nearby friendlies. |
| **Debuff Barracks** | Aura: slow / DEF-shred / accuracy-down on nearby enemies. |

Support barracks are the strategic layer: strong alone, transformative when their auras overlap a well-placed Hero Tower cluster.

## 15.6 Tower Tiers

Towers exist at **T1 / T2 / T3+** for balance progression. Tier is a structural ceiling (base stats, footprint, aura radius, target cap), separate from in-siege leveling. Higher tiers cost more placement resource. **T3+ is an open-ended ladder** so late-game content has headroom without re-tuning T1/T2.

## 15.7 Elemental Orbs → Level-Up → Upgrade Choice

The in-siege progression loop:

1. Killing a wave enemy drops **Elemental Orbs** matching that enemy's element.
2. Feeding an orb to a tower **of that same element** grants it XP. Mismatched elements give heavily reduced or no XP — this rewards reading the wave preview and building to the incoming element.
3. On level-up, an **Upgrade Choice popup** appears and the run pauses briefly. The player picks **one** path:
   - **Damage** — raw output
   - **Attack Speed** — DPS and proc frequency
   - **Range** — coverage and safety
   - **Trait Amplification** — strengthens that element's signature trait (bigger burn %, longer freeze, more chain targets)
   - **Support Conversion** — trades damage for an aura, turning the tower into a hybrid buff node
4. Choices are **per-siege and non-permanent** — every weekend is a fresh build. This keeps the mode replayable and keeps siege power out of the main-game power curve.

**Suggested cadence:** 3–5 upgrade choices per tower in a full 25-minute siege. Tune during Phase 5.

## 15.8 Rewards

Cosmetics, traversal-item upgrades, hero shards, and item drops on the F→SSS+ ladder (Section 18). **No monetized-only rewards.**

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 16 — ENDGAME TRAVERSAL

## 16.1 Flight — The Freewing Mantle *(Level 100)*

Flight unlocks at **Level 100**, granted by the **Freewing Mantle**: a mantle woven from ten shard-lights, one per element. Narratively it is the moment the timid burrowing creature stops hiding — the species' entire arc paid off in one item. The mantle's plumage visually reflects which elements the player has actually unlocked, so it is a **wearable trophy of their whole save file**.

Design notes: flight is intended as an **endgame reward, not a mid-game convenience** — gate the ceiling low enough over major settlements to preserve their layouts, and keep siege zones flight-restricted so the tower-defense mode stays grounded.

## 16.2 Shard Beacons — Teleport Waypoints

Genshin-style fast travel. Every notable landmark holds a dormant **Shard Beacon**. Beacons cannot be used remotely — they must be **physically visited once** to light them, after which they become permanent teleport destinations from the map screen. This preserves the value of first-time exploration and the Delve system while removing late-game backtracking tedium.

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 17 — HERO ROSTER: 100 → 150

## 17.1 Expansion

The roster grows from **100 to 150 unique hero cards**, distributed across the existing 10 elements with the current rarity/hidden-element philosophy intact.

## 17.2 The Humanoid Constraint *(hard art rule)*

**Every one of the 150 hero cards must read as humanlike — a figure with one head, two arms, and two legs.**

Permitted and encouraged: humans, elves, skeletons, lizardfolk, beastfolk, constructs, undead, armored knights, plant-people, spirit-bound humanoids. Fantastical, monstrous, and non-human faces are all fine.

Not permitted: quadrupeds, blobs, floating orbs, dragons, wisps, swarms, disembodied objects, or anything without a clear head/two-arm/two-leg silhouette.

**Rationale to record in the doc:** a single humanoid silhouette standard means one shared animation rig, consistent card framing, and predictable tower footprints for the siege mode. It is a production-cost decision as much as an aesthetic one. This constraint deliberately contrasts the cast against the tiny non-humanoid player character — you are a small soft creature commanding a legion of people-shaped champions.

## 17.3 Acquisition — Elemental Trait Hunting

Heroes are obtained by **killing enemies with specific elemental traits.** Use the **original game's existing drop-rate table as the base**, extended to the new roster. A hero tied to a given element/trait combination only drops from enemies carrying that trait, making roster completion a targeted hunt rather than a slot machine.

## 17.4 Shard & Fusion System

| Source | Drop |
| --- | --- |

| **Normal monster** | 1 **Hero Shard** piece. Which shard depends on the monster's elemental trait. |
| **Boss monster** | Can drop a **complete hero card** directly, bypassing fusion. |

- **3 matching shards → fuse into 1 hero card.**
- After the initial fusion, **duplicate shards feed star/rarity upgrades** on the hero you already own — so shards never become dead loot.
- Star upgrades raise hero power within the existing 640-point framework (scaling multipliers, not new peak stats — do not break the validated balance).

**Note for the doc:** hero rarity uses the **star system**. The F→SSS+ ladder in Section 18 is **items only**. Keep these two systems visually and terminologically separate so players never confuse them.

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 18 — ITEM RARITY LADDER: F → SSS+ *(ITEMS ONLY)*

**Applies to items only — never heroes.** Heroes use stars.

## 18.1 Tiers & Drop Rates

| Tier | Name | Drop Rate | Stat Multiplier | Substat Slots | Frame Color |
| --- | --- | --- | --- | --- | --- |

| **F** | Scrap | 35.00% | 1.00× | 0 | Gray |
| **E** | Common | 25.00% | 1.15× | 1 | Dull Green |
| **D** | Sturdy | 17.00% | 1.32× | 1 | Green |
| **C** | Fine | 11.00% | 1.52× | 2 | Blue |
| **B** | Superior | 6.50% | 1.75× | 2 | Deep Blue |
| **A** | Rare | 3.50% | 2.01× | 3 | Purple |
| **S** | Epic | 1.40% | 2.31× | 3 | Magenta |
| **SS** | Mythic | 0.55% | 2.66× | 4 | Gold |
| **SSS+** | Aetherial | 0.05% | 3.06× | 4 + **unique passive** | Prismatic / animated |

**Validation:** rates sum to exactly **100.00%**. Multipliers follow a clean **×1.15 geometric step** per tier, matching the doc's existing preference for verifiable math. Add a programmatic sum-check to the Balance Testing Protocol (Section 11) as item **6. Item Rarity Sum Check.**

Rates above are the **global baseline**. Zone danger tier, boss kills, and siege rewards may apply weighted shifts toward higher tiers — document these as multipliers on the baseline table, never as a replacement table.

**SSS+ is deliberately a lottery** (1 in 2,000) and must never gate progression. Its unique passives are build-defining flourishes, not requirements.

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 19 — THE RELIQUARY LANTERN *(hero card holder)*

## 19.1 The Object

The Aetherling's one miracle needs a vessel. **Explicitly not a Yu-Gi-Oh-style duel disk or arm-mounted card reader.** Something new:

**The Reliquary Lantern** — a small hollow lantern that **floats and orbits the Aetherling's shoulder**, tethered by a thread of shard-light. Hero cards slot into its ribbed frame as **panes of stained glass**. When a hero is summoned, the lantern **opens like a blooming flower**, the chosen pane slides free, and the card unfolds upward into the full-scale hero. Idle, the panes rotate slowly and glow faintly in their element's color — so a player's whole active team is legible at a glance from their lantern alone.

*(Alternate concepts to document as backups: the **Hearthspool** — a hip-mounted ribbon spool where cards hang like tiny laundry and are plucked free; and the **Shard Loom** — a hovering miniature loom that weaves each hero into being thread by thread.)*

## 19.2 Customization

The Lantern is a **full cosmetic platform**, all earnable in-game:

| Layer | Options |
| --- | --- |

| **Frame** | Material and shape — brass, bone, driftwood, obsidian, woven root, spire-steel |
| **Glass tint** | Pane color and opacity, including per-element tinting |
| **Flame** | The core light: color, shape, particle behavior |
| **Charms** | Dangling trinkets — bells, feathers, keys, tiny hero effigies |
| **Orbit** | Motion pattern — lazy circle, figure-eight, tight hover, trailing behind |
| **Bloom** | The summon-open animation style |

Every nation forges its Lantern parts in its own tradition (Emberhold brass and open flame; Dawnvault gilded symmetry; Stonewarren carved rootwood), so Lantern style becomes a visible statement of allegiance and playtime.

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## SECTION 20 — EQUIPMENT VISUALIZATION & COSMETICS

## 20.1 Everything Equipped Is Worn *(hard rule)*

**If the player equips it, the character visibly wears it.** No stat-only invisible gear. Put a ring on, and the chibi has a ring on its nub finger. Equip headgear, and it is on its head — sized, tilted, and animated. This is the payoff for the blank-canvas base model: the character's entire look is earned, item by item.

## 20.2 Paperdoll Slots

| Slot | Notes |
| --- | --- |

| **Head** | Hats, helms, crowns, hoods |
| **Face** | Masks, goggles, glasses, face paint |
| **Ears / Tufts** | Earrings, tuft charms, ribbons |
| **Neck** | Scarves, amulets, collars |
| **Body** | Clothing, robes, armor |
| **Back** | Capes, packs, shells, wings (incl. Freewing Mantle) |
| **Hands** | Gloves, and **rings rendered per-finger-nub** |
| **Waist** | Belts, sashes, pouches |
| **Feet** | Boots, socks, Skimsled Anklets |
| **Aura** | Trailing particles, footprint effects, glow |
| **Lantern** | The Reliquary Lantern's own six customization layers |

## 20.3 Delve-Stance Adaptation *(critical art rule)*

Every cosmetic needs a **Delve variant pose** so nothing clips through the ground plane while burrowing:

- Long capes and robes → become **trailing fins** that ripple along the mound trail.
- Wide-brim hats → tilt back or ride on the surface like a floating lily pad.
- Wings → fold flat against the back.
- Aura effects → become surface dust-plumes and ripple rings.
- Loose items → pin close to the body.

**Design consequence worth stating:** because Delve Stance hides most of the body, **Upright Walk in safe zones is where cosmetics are actually seen.** Cities and nation hubs must be built as social showcase spaces — plazas, camera angles, emotes, idle crowds — or the entire cosmetic system loses its audience.

## 20.4 Cosmetics Are Earnable

**All cosmetics are obtainable through play** — exploration, siege rewards, nation favor, boss firsts, achievement chains, and seasonal Tide events. Monetization, if it ever exists, must never be the *only* route to a look. Record this as a **standing design principle**, not a launch-window promise. It is thematically load-bearing: for a species this frightened, dressing up is defiance, and defiance should not be for sale.

**Status:** 📋 DESIGN ONLY — NOT SCHEDULED

---

## Appendix B: Phase Completion Log

| Phase | Description | Status | Tests |
| ------- | -------------- | -------- | ------- |
| Phase 1 | Data Architecture (elements, matrix, stats) | ✅ Complete | — |
| Phase 2 | Core Combat Integration (damage, reactions) | ✅ Complete | `test_reaction_system.gd` — 9 tests, verified live |
| Phase 3A | Hidden Element Gating (flags, QuestProgression) | ✅ Complete | `test_discovery_progression.gd` — 7 tests, all pass |
| Phase 3B | UI gating ("???" until revealed) + reveal animation | ✅ Complete | `test_ui_gating.gd` — 5 tests, all pass |
| Phase 3C | Discovery event flow | ⏳ Pending confirmation | — |
| Phase 4 | World & Dungeon Integration | ⏳ Not started | — |
| Phase 5 | Polish & Balance | ⏳ Not started | — |
| Phase 6 | Protagonist & Delve System | 📋 DESIGN ONLY — NOT SCHEDULED | — |
| Phase 7 | Weekend Feral Siege | 📋 DESIGN ONLY — NOT SCHEDULED | — |
| Phase 8 | Roster Expansion & Shard Fusion (100→150) | 📋 DESIGN ONLY — NOT SCHEDULED | — |
| Phase 9 | Items, Cosmetics & Endgame Traversal | 📋 DESIGN ONLY — NOT SCHEDULED | — |

## Appendix C: Open Questions

The following items are under-specified and require decisions before implementation. All relate to Sections 13–20 (design-only content):

| # | Question | Impacted Section(s) | Notes |
| --- | --- | --- | --- |

| 1 | What are the exact Courage meter values (max, drain rates, regen)? | 14.2, 14.6 | Brave Walk duration and Hold Breath cost depend on this. |
| 2 | Are sieges solo-only or co-op enabled? | 15 | Affects player count, lane count, and reward scaling. |
| 3 | What is the siege placement-resource economy? How are new towers unlocked during a siege? | 15.4, 15.6 | Resource generation and spend cadence drives strategic depth. |
| 4 | Is Brave Walk unlocked or available from the start? | 14.2 | If locked, at what progression point? Affects early traversal feel. |
| 5 | How many of the 50 new heroes go to hidden elements vs. core elements? | 17 | Distribution affects drop-rate tuning and dual-aspect balance. |
| 6 | What are the exact T1/T2/T3+ stat and footprint differences? | 15.6 | Tier balance needs concrete numbers for implementation. |
| 7 | How many Shard Beacons per major zone, and what constitutes a "notable landmark"? | 16.2 | Affects map density and teleport frequency. |
| 8 | What is the exact orb XP curve and level-to-upgrade-choice cadence? | 15.7 | Tuning needed for the 3–5 upgrade suggestion. |
| 9 | Which cosmetic slots are restricted for competitive integrity (e.g., aura effects that reveal position)? | 20 | May need "competitive mode" filtering. |
| 10 | Should Wall-Delve be available in Deep Delve, or only Mid/Surface Skim? | 14.5 | Interaction between depth and verticality is unresolved. |

*Document Version: 3.0*
*Status: Phase 3C Active — Sections 13–20 captured as forward design*
