# Aether & Steel — Game Design Master Reference
### (Carry-over document: every system below is CONFIRMED WORKING in the 2D Phaser build and must be preserved exactly when porting to 3D/Godot. Only the *presentation layer* changes — sprites become 3D models, the 2D arena becomes a 3D environment. Numbers, formulas, and mechanics do not change unless explicitly marked "OPEN FOR REDESIGN" below.)

---

## 1. Core Concept

A top-down (soon-to-be third-person/isometric 3D) rogue-survival action RPG. The player fights waves of enemies, collects procedurally generated loot across 12 equipment slots, builds toward 6 named equipment sets with elemental identities, and periodically enters a base-building phase to spend gold on permanent stat structures.

**Original stack:** Phaser 3.90 + TypeScript + Vite (single `GameScene.ts`, ~1000+ lines).
**Target stack:** Godot 4.x + GDScript, 3D.

---

## 2. Player

- Base max HP: **100**
- Base attack cooldown: **500ms**
- Base skill cooldown: **2000ms**
- Movement: 4-directional/free movement, world-bounds collision
- Basic attack element: **Physical** (deliberately not tied to any elemental prefix — basic attack is the "always available" damage source; elemental damage comes from skills and gear)
- 3 elemental skills, each on their own cooldown, each finds the nearest valid enemy within range and applies elemental damage + any on-hit status effect:
  - **Lightning** (Space key originally) — base 15 damage, applies no innate status by default
  - **Water** (Q key originally) — base 12 damage, applies **Slow** status to the target on hit
  - **Earth** (E key originally) — base 14 damage
- Death/respawn loop: player takes damage from enemy contact, dies at 0 HP (red tint + "DEAD" text), movement/input blocked while dead, respawns after ~1500ms at a fixed point with full HP restored.
- Player elemental resistance: reduces incoming damage of a matching element. Formula:
  ```
  totalResistance% = setResistance[element] + itemResistance[element] + itemDef
  totalResistance% capped at 100
  finalDamage = max(1, round(baseDamage * (1 - totalResistance / 100)))
  ```
  (Floor of 1 damage — resistance can never grant full immunity.)

---

## 3. Enemies

- Base HP formula: `50 + (level - 1) * 12` (level = player's level, not enemy's own)
- Base movement speed: **120** (tuned up from an original 80 specifically so the player's 200 speed doesn't trivially outrun it forever)
- Base contact damage formula: `8 + playerLevel * 2` (Physical element)
- On respawn: gets a **self-healing 1.5–2 second invulnerability window** (`applyEnemyInvulnerable(duration)` pattern — sets an `invulnerable` flag true, schedules its own timer to clear it, independent of any other system). Status text shows "Invulnerable" during this window.
- **Multi-enemy support is fully implemented and confirmed working**: up to 3 concurrent enemies exist in a shared physics group, each spawned at a distinct position, each tracking its own HP, element tag, and **its own independent `StatusEffectController` instance** (critical — status effects must never be shared across enemies).
- Helper functions that must exist in some form: `getActiveEnemies()` (returns all currently-alive enemies), `getNearestEnemy(x, y)` (returns closest alive enemy to a point, or null if none).
- Loot, gold, and XP drop from the enemy's death position on kill.

---

## 4. Elemental System — 12 Elements, 66 Combos

### The 12 elements, grouped by category:
- **Physical:** Bleed, Concuss
- **Primal:** Fire, Water, Earth, Air
- **Energy:** Lightning, Ice
- **Cosmic:** Light, Void
- **Eldritch:** Toxic, Blood

### Elemental Combo Matrix
- Every unordered pair of the 12 elements has a named combo with a damage multiplier — **66 unique pairs total** (12 choose 2, plus same-element pairs where relevant per the original design doc).
- Lookup is **order-independent** (sorted key, e.g. `Fire-Lightning` and `Lightning-Fire` resolve to the same entry).
- Multipliers are clamped to the range **[0.5, 2.2]** — no combo can exceed 2.2x or go below 0.5x.
- Example confirmed pairs: `Fire + Lightning = Plasma (2.2x, cap)`, `Fire + Water = Steam Burst (0.9x, anti-synergy)`, `Bleed + Void = Soul Rend (1.9x)`.
- **Combo window: 3000ms.** If the enemy was hit with a different element within the last 3 seconds, the new hit checks for a combo against that recent element and applies the multiplier. A visible status text above the enemy shows all currently "active" recent elements (e.g. "Fire + Lightning").
- Combos apply on **top of** base damage, before set/item damage multipliers.

---

## 5. Loot & Equipment System

- **12 equipment slots:** Headgear, Torso, Hands, Legs, Feet, Shield, Ring, Amulet, Cape, Belt, Bracer, Trinket
- **9 rarity tiers** with drop weights (sums to exactly 100%):
  | Rarity | Weight |
  |---|---|
  | F | 43.0% |
  | E | 24.0% |
  | D | 15.0% |
  | C | 9.0% |
  | B | 5.0% |
  | A | 2.5% |
  | S | 1.2% |
  | SS | 0.25% |
  | SSS+ | 0.05% |
- **5 base item names per slot** (e.g. Headgear: Helm, Circlet, Mask, Crown, Hood — exact names vary; the key rule is each of the 6 named sets below claims a specific base-name + prefix combination per slot, and base names are NOT unique to one set — the same base name (e.g. "Helm") can appear across multiple sets, differentiated only by elemental prefix).
- **12 elemental prefixes** — one per element listed in Section 4 — applied to generated items (e.g. "Fire Helm", "Void Mask").
- Items carry rolled stats: `hp, mp, atk, def, spd, crit, elemDmg{}, elemRes{}` (elemDmg/elemRes are per-element partial maps, not flat numbers).
- **Inventory:** 10-slot base capacity (expansion system designed but not yet built — see Section 9).
- Item stats aggregate into live player stats exactly like set bonuses do (see Section 6) — atk becomes flat outgoing damage bonus, elemDmg[element] adds elemental flat bonus, def+elemRes[element] combine into incoming damage reduction, spd is a percentage move-speed bonus, crit combines with set crit chance for the crit roll.
- **`mp` stat is defined but currently unused** — OPEN FOR REDESIGN in 3D (could gate skill casting, or be repurposed).

---

## 6. Equipment Set System — 6 Named Sets

Set membership requires **both** matching base item name AND matching elemental prefix per slot (this was a hard-won fix — the original design allowed base-name-only matching, which caused multiple sets to falsely claim the same equipped item; the fix requires `acceptedPrefixes` to match per piece).

Each set covers 6 slots (Headgear, Torso, Hands, Legs, Feet, Shield) with tiered bonuses at **2/4/6 pieces equipped**. Bonuses stack **additively across tiers** — e.g. a 6-piece set gets the 2pc bonus AND 4pc bonus AND 6pc bonus all summed together, not just the highest tier.

| Set | Element | 2pc | 4pc | 6pc |
|---|---|---|---|---|
| **Ashen Juggernaut** | Fire | +10% max HP, +5% Fire resistance | +20% max HP, +10% Fire resistance, +10% Physical damage | +30% max HP, +15% Fire resistance, +20% Physical damage, **taunt on hit** *(not yet implemented — see Section 9)* |
| **Frost-Guard Titan** | Ice | +10% max HP, +10% Ice resistance | +20% max HP, +20% Ice resistance, slow on hit | +30% max HP, +30% Ice resistance, **freeze chance on crit** ✅, reflect 5% damage |
| **Vortex Saboteur** | Void | +10% Void resistance, +5% move speed | +20% Void resistance, +10% move speed, **void explosion on kill** ✅ | +35% Void resistance, +15% move speed, **void link on kill** ✅ (supersedes 4pc void-explosion — see Section 8) |
| **Bio-Electric Plague Mage** | Lightning | +10% Lightning resistance, +5% cooldown reduction | +20% Lightning resistance, +10% cooldown reduction, **chain lightning on hit** ✅ | +35% Lightning resistance, +15% cooldown reduction, **chain lightning + plague spread on hit** ✅ (both fire together, no superseding) |
| **Blood Burn Set** | Bleed (also accepts Blood prefix) | +10% Bleed resistance, +5% life steal | +20% Bleed resistance, +10% life steal, **bleed on hit** ✅ | +35% Bleed resistance, +15% life steal, bleed on hit + **execute below 20% HP** ✅ |
| **Storm-Tide Siren** | Water | +10% Water resistance, +5% move speed | +20% Water resistance, +10% move speed, **knockback on hit** ✅ | +35% Water resistance, +15% move speed, knockback + **tidal wave AOE on kill** ✅ |

**Stat aggregation rule (critical, applies to sets AND item stats AND structures — all feed the SAME pool):**
All `%HP` bonus sources (set text, structure `hpBonus` multiplier ×100, etc.) sum into ONE `maxHpBonus` percentage-point number. Final formula:
```
maxHp = base + round(base * totalMaxHpBonus% / 100)
```
Same additive-pool pattern applies to damage multiplier, cooldown reduction, and gold-per-kill — one number per stat, all sources add into it, single final formula, no separate buckets, no multiplicative layering, no ordering ambiguity.

---

## 7. Status Effect System

5 effects, each with concrete numbers:

| Effect | Category | Duration | Tick Interval | Tick Damage | Max Stacks | Magnitude | Refreshable |
|---|---|---|---|---|---|---|---|
| Burn | DoT | 5000ms | 1000ms | 3 | 5 | — | Yes |
| Poison | DoT | 8000ms | 1000ms | 2 | 5 | — | Yes |
| Bleed | DoT | 4000ms | 1000ms | 4 | 5 | — | Yes |
| Slow | CC | 3000ms | — | — | 0 (non-stackable) | 0.3 (30% speed reduction) | Yes |
| Freeze | CC | 2000ms | — | — | 0 (non-stackable) | 0 (hard stop) | No (clears on expiry only) |

**Stacking/refresh rules:**
- DoTs: stackable up to 5. Re-applying before expiry increments stacks (capped) AND resets the duration timer if `refreshable`.
- Slow: non-stackable, re-apply refreshes duration, magnitude stays fixed at 0.3.
- Freeze: non-stackable, re-apply while already frozen does nothing, clears only on natural expiry.

**Movement speed formula:**
```
getMoveSpeedMultiplier():
  if isStunned() (any freeze active): return 0   // hard override, short-circuits everything else
  else: mult = 1.0 - sum(all active CC magnitudes)  // slows stack additively among themselves
  return max(0, mult)
```

**Critical implementation detail from a hard-won bug fix:** each entity's status controller `update(delta)` must clamp `delta` to a reasonable max (250ms was used) before subtracting it from effect durations. Without this, a single large delta spike (tab switch, frame hitch, or time elapsed between debug console commands) can instantly wipe every active effect on that entity in one frame, causing effects to vanish far earlier than their real duration. This is a genuine, previously-confirmed bug — replicate the clamp in the Godot port's equivalent ticking logic.

---

## 8. Set Proc / Special Effect System — 8 Confirmed, 3 Pending

**Architecture (important — do not recreate the original mistake):** procs must be **structured data**, not parsed from human-readable bonus description text. The original build initially tried scanning bonus description strings for keywords (e.g. looking for the word "bleed" inside "+10% Bleed resistance, +5% life steal") — this was fragile and got scrapped. The correct, confirmed-working shape:
```
interface SetProc {
  event: 'onHit' | 'onCrit' | 'onKill';
  effect: string;        // e.g. 'bleed', 'knockback', 'execute', 'chain-lightning', 'plague'
  chance?: number;       // 0-100, defaults to 100 if omitted
  condition?: (enemy) => boolean;   // e.g. execute checks enemy.hp/enemy.maxHp <= 0.2
}
```
`SetBonus` objects carry an optional `proc` field. Description text stays purely cosmetic/display.

### The 8 confirmed-working procs:

1. **Bleed on hit** (Blood Burn 4pc) — applies 1 stack of Bleed status to the target enemy.
2. **Knockback on hit** (Storm-Tide 4pc) — pushes the enemy 400 units/sec away from the player, along the player→enemy angle. **Requires a 1000ms per-enemy cooldown** (`lastKnockback` timestamp check) or it re-triggers on every overlapping hit and jitters uselessly. **Also requires a ~250-300ms "no-chase" movement lock** on the enemy immediately after the push (separate flag from any damage-invulnerability flag — do not reuse that name, it caused confusion) so the enemy's normal chase-AI doesn't instantly cancel the knockback's visual travel by re-targeting the player before the push registers.
3. **Execute below 20% HP** (Blood Burn 6pc) — on hit, if `enemy.hp / enemy.maxHp <= 0.2`, instantly zero the enemy's HP and show distinct "EXECUTE" feedback instead of a normal damage number. **Critical bug to avoid replicating:** the death-check that triggers loot/respawn/kill-procs must re-read the enemy's LIVE HP value *after* all procs run, not a stale local variable captured before procs executed — otherwise execute zeroes the real HP but the death-sequence check still sees the old pre-execute number and skips the death entirely, leaving a zero-HP enemy that's technically still "alive" with no loot/respawn.
4. **Freeze chance on crit** (Frost-Guard 6pc) — on a critical hit, apply Freeze status to the enemy.
5. **Void explosion on kill** (Vortex 4pc) — on kill, deal **75% of the killed enemy's maxHP** as Void damage to all OTHER active enemies within **120px** of the death position (excludes the enemy that just died — it's already dead, dealing it more damage does nothing).
6. **Void link on kill** (Vortex 6pc) — on kill, deal the same 75%-of-maxHP total damage pool, but split evenly (floor division) among the **3 nearest** other enemies within **150px** (not all enemies in radius — capped at 3, and if fewer than 3 exist in range, split only among however many are actually there). **6pc void-link supersedes 4pc void-explosion** — a 6pc-geared player should trigger ONLY void-link on a kill, never both. (This was a genuine two-part bug during development: first the 6pc proc wasn't being detected in the data at all due to a base-item-name typo in a test script; second, even after the data was fixed, both effects fired together because the "supersede" filtering logic only excluded the 4pc effect *within a single loop iteration* rather than across the full list of active procs for that kill event — the fix pre-filters the whole proc list before the loop runs, removing void-explosion entirely if void-link is present.)
7. **Chain lightning on hit** (Bio-Electric 4pc) — on hit, find the nearest OTHER enemy within **150px** of the primary target and deal **50% of the primary hit's damage** to it as a separate hit. Single bounce only, no further chaining. Does NOT trigger secondary on-hit procs on the bounced target (no double-bleed, no double-knockback from the bounce itself).
8. **Plague spread on hit** (Bio-Electric 6pc) — on hit, apply **3 stacks of Poison** to ALL enemies (including the primary target) within **180px** of the hit position. Fires in addition to (not instead of) chain lightning on the same hit at 6pc — these two effects are deliberately complementary (burst vs. AOE sustained), unlike Vortex's supersede relationship.

### 3 procs NOT yet implemented (design intent known, no code written):
- **Taunt on hit** (Ashen Juggernaut 6pc) — requires enemies to have a redirectable "current target" concept; right now enemies always chase the player directly with no aggro system. This needs real design work before porting, not just a straight code port.
- **Reflect 5% damage** (Frost-Guard 6pc) — mentioned in the bonus description but never actually wired into the incoming-damage calculation.
- **Reflect / other minor text-only bonuses** — audit all 6 sets' description text against actual implemented `proc` fields before considering the port "complete"; some flavor-text bonuses (reflect, plague spread beyond the poison application, void link's "3 nearest" wording) may have nuances not fully captured above.

---

## 9. Base-Building System

- Toggled with a dedicated key (originally `B`), opens/closes a purchase panel.
- **5 structures**, each with `baseCost`, `costPerTier`, `maxTier`, and per-tier numeric effects (no code/function references in the data layer — pure numbers, interpreted generically by the scene):

| Structure | Category | Base Cost | Cost/Tier | Max Tier | T1 | T2 | T3 |
|---|---|---|---|---|---|---|---|
| Wall | Defensive | 50g | +25g | 3 | `hpBonus: 0.1` | `hpBonus: 0.5` | `hpBonus: 1.0` |
| Barracks | Economic | 75g | +60g | 3 | `goldPerKillBonus: 2` | `goldPerKillBonus: 5` | `goldPerKillBonus: 10` |
| Skill Sanctuary | Buff | 120g | +90g | 2 | `cooldownBonus: -0.15` | `cooldownBonus: -0.25` | — |
| Forge & Armory | Buff | 150g | +120g | 2 | `damageBonus: 0.1` | `damageBonus: 0.2` | — |
| Sanctuary of Vigor | Buff | 100g | +80g | 2 | `hpBonus: 0.05` | `hpBonus: 0.1` | — |

- Purchasing: click a structure row → checks affordability → deducts gold → increments owned tier → recalculates aggregated structure bonuses → refreshes the panel display. Unaffordable/maxed rows show visually disabled.
- Structure bonuses feed into the SAME additive stat pools as set bonuses and item stats (see Section 6's aggregation rule) — a structure's `hpBonus: 0.5` (50%) adds 50 percentage points to the same `maxHpBonus` accumulator that set bonuses use.
- **Tower is explicitly deferred** — the design calls for a 6th structure ("Tower," defensive, auto-fires nearest enemy in range) but it needs real targeting/projectile logic that's meaningfully more complex than the other 5 passive-stat structures, and was intentionally scoped out of the first implementation pass.
- **"Every 10th stage" auto-trigger is not yet built** — currently the panel only opens via manual keypress; the original design calls for it to trigger automatically at stage intervals, with tutorial stages 10/20/30 introducing defense → economy → buffs in sequence.

---

## 10. Known Gaps / Deferred Items (full honest list)

- Tower structure (needs targeting + projectiles)
- Taunt proc (needs aggro/target-redirect system)
- Reflect damage proc (mentioned, never wired)
- "Every 10th stage" auto-trigger for base-building
- Enemy-side elemental resistance (player resistance is fully implemented; enemies currently have no resistance data at all, so future enemy abilities/attacks with elements wouldn't be reduced by anything)
- Save/persistence (everything resets on page refresh — was deliberately deferred throughout)
- Inventory expansion UI (data model supports it, no UI built)
- `mp` stat completely unused
- Balance pass explicitly deferred to a later phase: def-to-damage-reduction is currently a flat 1:1 conversion (1 point of def = 1% reduction) which can stack toward high values quickly when combined with set/item resistance — flagged as needing diminishing returns or a scaling divisor before final balance
- Combo multiplier floor/ceiling (0.5–2.2x) and skill base damage numbers are placeholder-reasonable, not final-tuned

## 11. One Honest Warning From the 2D Build

Late in development, an intermittent bug surfaced where — specifically after repeated use of Bio-Electric Plague Mage's plague-spread proc (applies poison to multiple enemies simultaneously) — player input (movement, skills, basic attack) and enemy damage-taking would both freeze for roughly 1 second, then self-resolve with no crash and no error. Extensive debugging (12+ ruled-out theories including exceptions, performance stalls, physics world pausing, and per-body collision state) never found a definitive root cause; the working theory pointed at some kind of race condition around multiple simultaneous status-effect expirations across enemies sharing a physics group, but this was never proven. **This is a Phaser/Arcade-Physics-specific investigation and its findings don't necessarily transfer to Godot's physics engine** — but it's worth being alert to the general failure pattern (multiple entities' timed effects expiring in the same frame, touching a shared physics/collision system) while building the Godot version, in case an analogous issue exists there too.
