# MASTER PROMPT — Aetherial Chronicles: Design-Doc-Only Expansion (v2.1 → v3.0)

---

## ⛔ READ THIS BLOCK FIRST — SCOPE LOCK

**This is a DOCUMENTATION-ONLY task. Do not write, refactor, or generate any game code.**

You are updating exactly one file: `GAME_DESIGN_SUMMARY.md`.

**DO NOT:**
- Do not create, edit, or delete any `.gd`, `.tscn`, `.tres`, `.import`, `.cfg`, or `project.godot` file.
- Do not write tests or run test suites for this content.
- Do not implement, prototype, or scaffold any system described below.
- Do not touch, "improve", or rebalance anything already in the document: the 10-element table, the 640-point stat block, the 10×10 interaction matrix, the damage formula, resonance/dual-aspect values, the reaction priority order, or the Phase 1–3B completion log. Those are locked and validated. **Additive changes only.**
- Do not reorder or renumber existing sections 1–12.
- Do not pause development of pressing work to build any of this.

**DO:**
- Append new sections and appendices, update the Executive Summary, update the Content Unlock Roadmap row for Weekend Tower Defense, add the new content to the roadmap, and bump the document version to **3.0**.
- Mark every new system with status `📋 DESIGN ONLY — NOT SCHEDULED` unless stated otherwise.
- Preserve all existing formatting conventions (tables, GDScript fences, ID prefixes, bold element names).

**PRIORITY ORDER — this is critical:**
1. **Core/pressing work comes first.** Phase 3C (Discovery event flow), Phase 4 (World & Dungeon Integration), and Phase 5 (Polish & Balance) remain the active development track. Nothing in this prompt outranks them.
2. This expansion is **backlog design capture**. It gets written down now so it isn't lost, and built later.
3. **The single exception — the one creative deliverable I want produced now:** the *Main Character Concept Brainstorm* (Section 13 below). Deliver that as written design + concept description sheets. Still no code.

**After you finish, report back with:** a list of sections added, the new version line, and the Main Character Concept Brainstorm contents. Do not ask me to approve mid-way; write the full document update in one pass.

---

## 🎮 CONTEXT

The game is *Aetherial Chronicles* — a hybrid open-world card-combat game in Godot, with 10 elements (6 core, 4 hidden), 100 collectible hero cards, and a Philippines-difficulty calamity dungeon system. The existing doc is at v2.1.

This expansion adds five things:
- **A) The player character identity** — the game previously had no defined protagonist. It now does: a tiny, weak, adorable chibi creature who cannot fight and travels by **burrowing through the ground**.
- **B) A ground-traversal encounter system** that replaces "tall grass" as the monster-encounter trigger.
- **C) The Weekend Feral Siege** — a real-calendar tower-defense event using hero cards as towers.
- **D) Roster expansion** 100 → 150 heroes, with a shard/fusion acquisition system.
- **E) An item rarity ladder** F → SSS+, plus cosmetics, equipment visualization, endgame traversal, and teleport waypoints.

All of it must be reconciled with existing lore: the *Aetherial Cataclysm*, the 10 shards, the 6 worshipping nations, the 4 sealed hidden shards, and the player as an *Aetherwalker*.

---

# SECTION 13 — THE PROTAGONIST: AETHERLINGS *(deliver this now)*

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
|---|---|---|---|---|---|
| **A** | **Moplet** | Mochi-soft, wobbles when it walks, squishes on landing | Teardrop/bean body, no visible neck, head = 55% of total height, two nub arms, two stub legs, two soft leaf-tufts where ears would be | Body is semi-fluid; it *pours* into soil rather than digs | Squish-deform on every impact. Cheeks puff when scared. A faint elemental sigil glows on the forehead and changes color with equipped element. |
| **B** | **Nibb** | Twitchy, quick, nose-first, sniffs before moving | Velvet-furred mole/otter hybrid, big shovel-paws (oversized relative to arms), tiny snout, single tail-nub, eyes as glossy black beads | Shovel-paws are literal digging tools — the most mechanically honest option | Ears fold flat over eyes when frightened. Sneezes dust after surfacing. |
| **C** | **Wispkin** | Floaty, hesitant, drifts a half-beat behind its own steps | Seed-pod body with a hood-like husk that snaps up over the head like a hoodie when scared, translucent lower body, wispy trailing legs | Semi-incorporeal; it "sinks" through earth the way smoke sinks through water | The husk-hood snap is the entire personality in one animation. Glows dimmer the lower its Courage. |

**Recommended primary: A (Moplet)** — best 64px silhouette, cheapest to animate expressively via squash-and-stretch, and the blankest canvas for cosmetics. **Nibb** is the strongest fallback if playtesters find burrowing unreadable, since the shovel-paws sell the mechanic instantly.

## 13.3 Male / Female Base Variants

Both start fully nude and unadorned. Differences are silhouette-level only:

| | **Male base** | **Female base** |
|---|---|---|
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
|---|---|---|---|---|---|---|
| **Emberhold** | Pyre | Brash, loud, warm-hearted, hot-tempered. Courage is performance. Feelings resolved by shouting, then hugging. | Short exclamations, no filter, everything at volume | Dares, duels, escalating challenge chains | Open forges, ringed brawl-pits, no doors | Burrows loudly and on purpose — surfacing with a shout is a *greeting* |
| **Mirrorfen** | Aqua | Gentle, empathetic, indirect, incurable gossips. Never says no; says "hmm, maybe later." | Flowing run-on sentences, pre-emptive apologies | Errands of care, secret-keeping, gossip chains | Stilt-houses over still water, curtain doorways | Burrows in slow currents; considers a fast delve rude |
| **Stonewarren** | Terra | Stubborn, blunt, utterly dependable. Slow to trust, immovable once loyal. Clan-obsessed traditionalists. | Long pauses. Short sentences. Means it. | Long-haul fetch and build tasks; generational favors | Deep tunnel-halls, ancestor niches, everything load-bearing | The finest burrowers alive. Warren-etiquette is a whole legal code. |
| **Kitehollow** | Ventus | Flighty, playful, prankish, physically incapable of sitting still. The continent's courier network. | Interrupts itself, changes subject mid-clause | Timed races, chase sequences, delivery relays | Bridges, kites, no ground floors | Treats burrowing as a trampoline — surfaces in a jump, dives on a dare |
| **Voltspire** | Fulmen | Hyper, competitive, twitchy, obsessed with records to three decimal places. Rude by speed, not malice. | Fast, clipped, numbers-forward | Speedrun and precision challenges; leaderboard rivalries | Vertical spires, rail-lifts, visible timers everywhere | Delves in dead-straight lines. Detours are a personal failure. |
| **Dawnvault** | Lux | Formal, ceremonial, polite to a fault, quietly judgmental. Order is a moral position. | Complete sentences, honorifics, passive-voice disapproval | Ritual, protocol, purification, appointment-gated tasks | Symmetrical halls, processional stairs, gates that must be *opened for you* | Considers burrowing undignified. Has approved burrow lanes. Mud is a scandal. |

**Mechanical tie-in:** existing rule stands — a nation buffs its native element +10% all stats inside its borders. Add: each nation grants one **Courage Boon** (a small traversal or morale perk) once the player earns its favor.

---

# SECTION 14 — TRAVERSAL: THE DELVE SYSTEM *(replaces "tall grass")*

## 14.1 The Core Idea

There is no tall grass in this game. **Monsters are encountered by moving through the ground.**

Aetherlings walk upright **only in safe zones** — inside nation borders, cities, camps, and cleared outposts. The moment they step outside, fear takes over: the character drops to the ground and travels in **Delve Stance**, *swimming* through topsoil, sand, snow, ash, and root-mat. This is not tunneling. It is swimming — the body moves through loose earth like water, with a raised mound trail behind it and only a periscope-peek of head above the surface.

**Encounters trigger from delving.** Ferals hunt by vibration. Every meter delved fills a hidden **Encounter Meter**; when it fills, a monster **erupts from the ground** and combat begins. Where Pokémon put the danger in the grass, this game puts the danger in *the act of hiding*.

## 14.2 Stance Rules

| Stance | Where | Behavior |
|---|---|---|
| **Upright Walk** | Safe zones only | Normal walk/run. Full camera, full cosmetic showcase, no encounters. Character is visibly relaxed — this is where cosmetics get seen. |
| **Delve Stance** | Default outside safe zones | Auto-entered on leaving a safe zone. Ground-swimming, mound trail, periscope-peek idle. Generates encounters. |
| **Brave Walk** | Outside safe zones, limited | Player may force upright walking outside safety, but it burns the **Courage** meter and multiplies the Encounter Meter fill rate. Courage empties → forced back into Delve Stance with a fear-stagger animation. Used for sightseeing, screenshots, and story beats. Extendable by items, nation Boons, and certain heroes. |

## 14.3 Depth Tiers

Depth is player-controlled and is the core risk/reward dial:

| Depth | Speed | Noise / Encounter Rate | Vision | Notes |
|---|---|---|---|---|
| **Surface Skim** | Fastest | Loudest — highest encounter rate | Full landmark visibility | Travel-when-you're-brave option |
| **Mid Delve** *(default)* | Normal | Baseline | Reduced; landmarks only | The standard state |
| **Deep Delve** | Slowest | Near-silent — lowest encounter rate | Minimal; navigate by sound/pings | Can pass **under** walls, fences, and low barriers |

## 14.4 Terrain Media

| Medium | Delve Speed | Notes |
|---|---|---|
| **Loam** | 100% | Baseline. Forests, plains. |
| **Sand** | 115% | Fast but leaves a wide, loud trail |
| **Snow / Ash** | 85% | Trail lingers visibly — trackers follow it |
| **Root-Weave** | 70% | Snag chance; can be cut with tools |
| **Stone / Shale** | Locked | Requires **Stonewading** unlock (Stonewarren questline) |
| **Water** | 95% | True swimming; different encounter table |
| **Vertical Surfaces** | 60% | **Wall-Delve** — see 14.5 |

## 14.5 Wall-Delve (Climbing)

Climbable surfaces — cliff faces, moss walls, bark, ruin masonry — are treated as **vertical delve media**. The Aetherling swims *into* the surface and climbs by delving upward, with the same mound trail rendered on the wall plane. Slower than horizontal, and generates encounters from **wall-dwelling** feral types (a distinct table). Sheer polished stone and metal remain unclimbable until Stonewading, which also gates late-game vertical routes.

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
|---|---|---|---|
| 1 | **Skitter-Socks** | Early story | Baseline speed up, both stances. The "running shoes." |
| 2 | **Delve-Fins** *(forearm fins)* | Stonewarren favor | +Delve speed, quieter Mid Delve |
| 3 | **Skimsled Anklets** | Mid game | A floating shale plate under each foot — **surface-skating.** Very fast over Loam/Sand/Snow, cannot turn sharply, cannot be used in Deep Delve. The "sledge on the foot." |
| 4 | **Scarabskiff** *(rideable beetle-cart)* | Mid-late | The "bicycle." Road and open-terrain speed, ignores minor snags, **cannot delve** — riding it means being visible, so encounter rate rises. Pure risk/reward. |
| 5 | **Tether Spool** | Late | Grapple to marked anchor points. Vertical shortcuts without full Wall-Delve. |
| 6 | **Freewing Mantle** — *"wings of freedom"* | **Level 100** | **Full flight.** See Section 16. |

---

# SECTION 15 — WEEKEND FERAL SIEGE *(expands the existing roadmap stub)*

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
|---|---|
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

---

# SECTION 16 — ENDGAME TRAVERSAL

## 16.1 Flight — The Freewing Mantle *(Level 100)*

Flight unlocks at **Level 100**, granted by the **Freewing Mantle**: a mantle woven from ten shard-lights, one per element. Narratively it is the moment the timid burrowing creature stops hiding — the species' entire arc paid off in one item. The mantle's plumage visually reflects which elements the player has actually unlocked, so it is a **wearable trophy of their whole save file**.

Design notes: flight is intended as an **endgame reward, not a mid-game convenience** — gate the ceiling low enough over major settlements to preserve their layouts, and keep siege zones flight-restricted so the tower-defense mode stays grounded.

## 16.2 Shard Beacons — Teleport Waypoints

Genshin-style fast travel. Every notable landmark holds a dormant **Shard Beacon**. Beacons cannot be used remotely — they must be **physically visited once** to light them, after which they become permanent teleport destinations from the map screen. This preserves the value of first-time exploration and the Delve system while removing late-game backtracking tedium.

---

# SECTION 17 — HERO ROSTER: 100 → 150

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
|---|---|
| **Normal monster** | 1 **Hero Shard** piece. Which shard depends on the monster's elemental trait. |
| **Boss monster** | Can drop a **complete hero card** directly, bypassing fusion. |

- **3 matching shards → fuse into 1 hero card.**
- After the initial fusion, **duplicate shards feed star/rarity upgrades** on the hero you already own — so shards never become dead loot.
- Star upgrades raise hero power within the existing 640-point framework (scaling multipliers, not new peak stats — do not break the validated balance).

**Note for the doc:** hero rarity uses the **star system**. The F→SSS+ ladder in Section 18 is **items only**. Keep these two systems visually and terminologically separate so players never confuse them.

---

# SECTION 18 — ITEM RARITY LADDER: F → SSS+ *(ITEMS ONLY)*

**Applies to items only — never heroes.** Heroes use stars.

## 18.1 Tiers & Drop Rates

| Tier | Name | Drop Rate | Stat Multiplier | Substat Slots | Frame Color |
|---|---|---|---|---|---|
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

---

# SECTION 19 — THE RELIQUARY LANTERN *(hero card holder)*

## 19.1 The Object

The Aetherling's one miracle needs a vessel. **Explicitly not a Yu-Gi-Oh-style duel disk or arm-mounted card reader.** Something new:

**The Reliquary Lantern** — a small hollow lantern that **floats and orbits the Aetherling's shoulder**, tethered by a thread of shard-light. Hero cards slot into its ribbed frame as **panes of stained glass**. When a hero is summoned, the lantern **opens like a blooming flower**, the chosen pane slides free, and the card unfolds upward into the full-scale hero. Idle, the panes rotate slowly and glow faintly in their element's color — so a player's whole active team is legible at a glance from their lantern alone.

*(Alternate concepts to document as backups: the **Hearthspool** — a hip-mounted ribbon spool where cards hang like tiny laundry and are plucked free; and the **Shard Loom** — a hovering miniature loom that weaves each hero into being thread by thread.)*

## 19.2 Customization

The Lantern is a **full cosmetic platform**, all earnable in-game:

| Layer | Options |
|---|---|
| **Frame** | Material and shape — brass, bone, driftwood, obsidian, woven root, spire-steel |
| **Glass tint** | Pane color and opacity, including per-element tinting |
| **Flame** | The core light: color, shape, particle behavior |
| **Charms** | Dangling trinkets — bells, feathers, keys, tiny hero effigies |
| **Orbit** | Motion pattern — lazy circle, figure-eight, tight hover, trailing behind |
| **Bloom** | The summon-open animation style |

Every nation forges its Lantern parts in its own tradition (Emberhold brass and open flame; Dawnvault gilded symmetry; Stonewarren carved rootwood), so Lantern style becomes a visible statement of allegiance and playtime.

---

# SECTION 20 — EQUIPMENT VISUALIZATION & COSMETICS

## 20.1 Everything Equipped Is Worn *(hard rule)*

**If the player equips it, the character visibly wears it.** No stat-only invisible gear. Put a ring on, and the chibi has a ring on its nub finger. Equip headgear, and it is on its head — sized, tilted, and animated. This is the payoff for the blank-canvas base model: the character's entire look is earned, item by item.

## 20.2 Paperdoll Slots

| Slot | Notes |
|---|---|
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

---

# 📋 REQUIRED DOCUMENT EDITS

Do all of the following in one pass:

1. **Append Sections 13–20** as specified above, after Section 12 and before the Appendices.
2. **Update the Executive Summary** to introduce: the Aetherling protagonist, the Hollow Gate, the Delve traversal/encounter system, the 150-hero roster, and the Weekend Feral Siege. Revise the core loop line to include traversal and the weekend cadence — suggested: **Delve → Encounter → Collect → Fuse → Prepare → Combat → Defend → Reward → Empower**.
3. **Update Section 10 (Content Unlock Roadmap):** expand the "Weekend Tower Defense" row into "Weekend Feral Siege," and add rows for Delve upgrades (Stonewading, Skimsled, Scarabskiff), Freewing Mantle (Lv 100), Shard Beacons, and the 150-hero roster expansion.
4. **Add to Section 11 (Balance Testing Protocol):** item **6. Item Rarity Sum Check** — programmatic verification that F→SSS+ drop rates total exactly 100.00% and that stat multipliers follow the ×1.15 step.
5. **Add to Section 12 (Unique Selling Points):** two entries — *"The Coward's Journey"* (a protagonist who literally cannot fight, hides in the earth, and borrows courage from collected heroes) and *"Real-Calendar Siege Cadence"* (weekdays are yours, weekends are the Gate's).
6. **Update Appendix B (Phase Completion Log):** remove the duplicate/contradictory Phase 3B row (one row says ✅ Complete with 5 tests, the next says ⏳ Pending — resolve to the completed state). Then add new rows for **Phase 6 — Protagonist & Delve System**, **Phase 7 — Weekend Feral Siege**, **Phase 8 — Roster Expansion & Shard Fusion**, and **Phase 9 — Items, Cosmetics & Endgame Traversal**, each marked `📋 DESIGN ONLY — NOT SCHEDULED`.
7. **Add an "Open Questions" appendix** listing anything you judge under-specified and needing a decision before implementation — for example: exact Courage meter values, whether sieges are solo or co-op, siege placement-resource economy, whether Brave Walk is unlocked or available from the start, and how many of the 50 new heroes go to hidden elements.
8. **Bump the version footer** to: `Document Version: 3.0` / `Status: Phase 3C Active — Sections 13–20 captured as forward design`.

## Constraints recap
- Documentation only. Zero code.
- Additive only. Existing math and completed phases are untouched and unmoved.
- Core/pressing work (Phase 3C → 4 → 5) stays the active track.
- The Main Character Concept Brainstorm (Section 13) is the one deliverable to produce and present now.
- Report back: sections added, new version line, and the full Section 13 contents.
