# Implementation Plan: Moplet Protagonist & Reliquary Lantern Cosmetic Collection System

Design and architectural specification for a zero-stat, expression-focused cosmetic collection system in *Aetherial Chronicles*. The system treats cosmetics as **Cultural Courage** — visual defiance worn by a timid, soft species — and positions the **Reliquary Lantern** as the game's second protagonist and a major collectible customization platform.

---

## User Review Required

> [!IMPORTANT]
> **Zero Combat Power Guarantee:** All cosmetics defined in this system grant **0 combat stats** (no ATK, HP, DEF, SPD, EVA, CRT, LCK, or elemental multipliers). All progression unlocks are strictly visual titles, emotes, animations, and particle aesthetics, preserving competitive integrity and adhering to Section 20.4 of the Game Design Document.

> [!NOTE]
> **Delve Stance Compatibility:** Every cosmetic item features defined **Upright** and **Delve Stance** visual states. During burrowing (Delve Stance), gear automatically folds, flattens, or transitions into subterranean surface trails to prevent clipping and preserve the Moplet's readable periscope-peek silhouette.

---

## System Architecture & GDD Verification

### 1. Protagonist Fantasy & Identity Verification
- **Visual Silhouette & Expressiveness:** The Moplet base model maintains its 55% head-to-body teardrop ratio, soft ear tufts, blushing cheek spots, and squash-and-stretch squashiness. Cosmetics anchor cleanly to 7 bone/sprite sockets without obscuring the Moplet's emotive eyes or forehead elemental sigil.
- **Cultural Courage Theme:** Cosmetics embody the lore theme that "dressing up is defiance." Unlocks showcase nation favor, boss triumphs, hidden element discoveries, and traversal milestones.
- **Reliquary Lantern Integration:** Floating over the Moplet's shoulder, the Reliquary Lantern holds active hero card panes. It blooms open during hero summon animations, reacts dynamically to hidden element reveals, and radiates customizable idle lighting and particle trails.

---

## Component Specifications

### 1. Moplet Cosmetics (7 Slots)

| Slot | Socket Anchor | Visual Behavior | Delve Stance Adaptation |
| :--- | :--- | :--- | :--- |
| **Head** | `CrownAnchor` | Hats, flower sprouts, crowns, hoods, helmets | Tilts back 30° or floats on soil surface like a lily pad |
| **Face** | `FaceAnchor` | Eyeglasses, blush stickers, leaf masks, goggles | Conforms flat against cheeks/forehead, periscope visible |
| **Neck** | `NeckAnchor` | Scarves, bowties, flower garlands, bell collars | Wraps snug against dirt line; tail end ripples in mound |
| **Back** | `BackAnchor` | Tiny backpacks, beetle wings, capes, sprout bundles | Wings/capes fold flush to spine; packs rest on soil mound |
| **Handheld** | `HandAnchor` | Dandelion mops, acorn lanterns, twig wands, tea cups | Tucked under body when burrowing; crest protrudes slightly |
| **Aura** | `OriginAnchor` | Ambient particle motes, glowing embers, bubble swarms | Converts into surface soil ripple particles & ground dust |
| **Burrow Trail**| `TrailEmitter` | Custom ground mound textures & particle bursts | Primary visual during Delve Stance; replaces standard earth mound |

---

### 2. Reliquary Lantern Cosmetics (7 Slots)

| Slot | Component Node | Visual & VFX Role |
| :--- | :--- | :--- |
| **Lantern Body** | `BodyMesh` | Primary vessel silhouette (brass cage, crystal sphere, carved root, stained jar) |
| **Lantern Frame** | `FrameMesh` | Ornamental filigree, metallic ribs, and hero glass pane holders |
| **Lantern Glass** | `GlassMaterial` | Stained glass color, opacity, refraction, and elemental etchings |
| **Lantern Core** | `CoreNode` | Central floating catalyst (star core, dewdrop gem, ember pulse, vortex void) |
| **Lantern Flame** | `FlameParticles` | Core illumination light source, flame geometry, and ambient color modulation |
| **Summon Effect** | `SummonVFX` | Bloom animation visuals when lantern opens & projects hero card into world |
| **Idle Effect** | `IdleVFX` | Floating motes, orbiting runes, wispy aura trails surrounding floating lantern |

---

### 3. Visibility Matrix

| Context | Moplet Cosmetics | Reliquary Lantern Cosmetics |
| :--- | :--- | :--- |
| **World Exploration** | Visible in Upright (safe zones) & Delve mound form (wilds) | Hovering shoulder orbit; dynamic lighting casts real-time shadows |
| **Character / Wardrobe Screen** | 360° interactive preview with squash-and-stretch emotes | Close-up inspect view with bloom preview and lighting controls |
| **Hero Summoning Cutscenes** | Moplet holds stance and channels light | Lantern blooms open, panes slide free, custom VFX burst activates |
| **Menus & HUD** | Avatar portrait renders active head & face gear | Lantern icon displays frame, core, and current flame color |
| **Story Cutscenes** | Fully rendered on 2.5D sprite model with emotion overrides | Present in narrative framing; glows during elemental power surges |

---

### 4. Wardrobe Journal Design

The **Wardrobe Journal** is an in-game collection codex accessible from the main menu or camp safe zones.

- **Collection Progress Tracker:**
  - Total Completion % (Global & per Nation/Region)
  - Aetherling Cosmetics Unlocked (X / 100)
  - Reliquary Lantern Cosmetics Unlocked (X / 50)
  - Sets Completed (e.g., *Emberhold Forge Set*, *Whispering Umbra Set*)
- **Codex Card Details:**
  - Item Icon & 3D/2.5D Model Preview
  - Rarity Tier: `Common` (White), `Rare` (Blue), `Epic` (Purple), `Legendary` (Gold), `Aetherial` (Prismatic)
  - Discovery Source: Exact achievement, quest, chest, or boss trophy details
  - Cultural Lore Snippet: Narrative context explaining the cosmetic's origin
  - Direct Equip / Preset Save button

---

### 5. Acquisition Methods (7 Pillars)

1. **Exploration Rewards:** Hidden chests found via gliding/delving, waypoints, secret chasm nooks.
2. **Dungeon Rewards:** Secret chamber clears, hidden elemental dungeon completions, Memtier clears.
3. **Hidden Element Rewards:** Automatic ceremonial cosmetic set granted upon discovering Umbra, Glacies, Sona, or Aether.
4. **Boss Trophies:** Guaranteed first-kill drops and rare boss shard fusion milestones.
5. **Festival Rewards:** Weekend Feral Siege leaderboards and seasonal Tide events.
6. **Achievement Rewards:** Traversal records, card collection milestones, total distance delved.
7. **Friendship Rewards:** Nation favor levels, NPC gift exchanges, Guild Bond milestones.

---

## Proposed Changes & Godot Architecture

### Data Models & Resources

#### [NEW] [cosmetic_item_data.gd](file:///c:/Users/joshu/3D%20game/new-game-project/scripts/systems/cosmetic_item_data.gd)
- `Resource` subclass defining a single Moplet or Lantern cosmetic.
- Fields: `id`, `name`, `slot` (Enum), `rarity` (Enum), `category` (MOPLET / LANTERN), `icon`, `sprite_texture_upright`, `sprite_texture_delve`, `mesh_override`, `material_override`, `particle_scene`, `discovery_source`, `lore_text`, `set_id`.

#### [NEW] [wardrobe_manager.gd](file:///c:/Users/joshu/3D%20game/new-game-project/scripts/systems/wardrobe_manager.gd)
- Autoload manager for unlocking, equipping, saving, loading, and broadcasting cosmetic state changes.
- Signals: `cosmetic_unlocked(id)`, `equipment_changed(slot, cosmetic_data)`, `set_completed(set_id)`.
- Integrates with `PlayerProfile` save dictionary (`unlocked_cosmetics`, `equipped_moplet_slots`, `equipped_lantern_slots`).

#### [MODIFY] [aetherling_protagonist_25d.gd](file:///c:/Users/joshu/3D%20game/new-game-project/scripts/entities/aetherling_protagonist_25d.gd)
- Add visual attachment socket nodes (`HeadSocket`, `FaceSocket`, `NeckSocket`, `BackSocket`, `HandSocket`, `AuraSocket`, `TrailSocket`).
- Connect to `WardrobeManager.equipment_changed` to dynamically update sprite overlays, materials, and particle emitters based on stance (Upright vs Delve).

#### [NEW] [reliquary_lantern_3d.gd](file:///c:/Users/joshu/3D%20game/new-game-project/scripts/entities/reliquary_lantern_3d.gd)
- Modular 3D visual component for the floating Reliquary Lantern.
- Manages 7 customization sub-nodes: `BodyMesh`, `FrameMesh`, `GlassMesh`, `CoreMesh`, `FlameParticles`, `SummonVFX`, `IdleVFX`.
- Plays floating orbit math, bloom opening animation on summon, and element discovery color transitions.

---

## Complete Cosmetic Catalog (150 Items)

### Part 1: Moplet Cosmetics (100 Items)

#### Head Slot (15 Items)
1. **Sprout of Courage** (`Common` | Exploration) — A tiny green twin-leaf stem that wiggles when walking.
2. **Emberhold Knit Cap** (`Common` | Nation Favor: Emberhold) — Cozy red wool cap with small ear holes.
3. **Mirrorfen Lily Flower** (`Common` | Exploration) — Delicate pink lotus blossom resting on the crown.
4. **Stonewarren Miner Helmet** (`Rare` | Dungeon Reward) — Sturdy leather cap with a tiny dim glowing crystal.
5. **Kitehollow Goggles & Cap** (`Rare` | Traversal Achievement) — Aviator cap with flipped-up brass goggles.
6. **Volt-Antenna Crown** (`Rare` | Speedrun Achievement) — Twin copper coils that emit miniature static sparks.
7. **Dawnvault Ceremonial Tiara** (`Epic` | Nation Favor: Dawnvault) — Elegant silver circlet with a glowing sun emblem.
8. **Catacomb Hood of Umbra** (`Epic` | Hidden Element Unlock: Umbra) — Velvet dark hood that casts a cute shadowy veil over upper head.
9. **Frostpeak Beanie** (`Epic` | Hidden Element Unlock: Glacies) — Fluffy pom-pom beanie woven with ice thread.
10. **Resonance Bell Cap** (`Epic` | Hidden Element Unlock: Sona) — Jester-style soft cap with tiny tinkling silver chimes.
11. **Aether Crown of Stars** (`Legendary` | Hidden Element Unlock: Aether) — Floating ring of miniature violet starlets.
12. **Feral Tide Survivor Bandana** (`Legendary` | Weekend Siege Reward) — Tattered red bandana worn as a badge of honor.
13. **Master Delver Laurel** (`Legendary` | Delve Distance Achievement) — Wreath of golden earth leaves.
14. **Bayanihan Spirit Straw Hat** (`Aetherial` | Memtier Secret Dungeon Clear) — Woven rice straw hat that floats like a lily pad during Delve Stance.
15. **Warden's Horned Mask-Crown** (`Aetherial` | Raid Boss Trophy) — Miniature obsidian horns polished to a gem sheen.

#### Face Slot (15 Items)
16. **Blushing Rosy Stickers** (`Common` | Friendship Reward) — Extra prominent rosy cheeks for ultimate cuteness.
17. **Dandelion Seed Specs** (`Common` | Exploration) — Round wireframe glasses made of dried stems.
18. **Acorn Monocle** (`Common` | Exploration) — Single polished acorn cup lens over right eye.
19. **Bandage of Bravery** (`Common` | First Defeat / Revival) — Little crossed bandages across the nose bridge.
20. **Fen-Gazer Goggles** (`Rare` | Dungeon Reward) — Water-tinted brass swimming goggles.
21. **Spark-Catcher Visor** (`Rare` | Voltspire Favor) — Sleek glowing orange visor strip.
22. **Purification Veil** (`Rare` | Dawnvault Quest) — Translucent silk lower-face cloth mask.
23. **Umbral Eye-Patch** (`Epic` | Catacomb Secret Chest) — Crescent-moon embroidered eye cover.
24. **Glacial Frost-Freckles** (`Epic` | Frozen Summit Exploration) — Sparkly ice-crystal sparkles across the nose.
25. **Soundwave Paint** (`Epic` | Sona Trial) — Glowing neon wave lines drawn under both eyes.
26. **Vortex Eyewear** (`Legendary` | Aether Rift Chest) — Swirling purple galaxy lenses.
27. **Boss Hunter Warpaint** (`Legendary` | Boss Trophy) — Bold elemental stripes across cheeks.
28. **Chibi Mustache of Valor** (`Epic` | Friendship Max Level) — Hilarious tiny curly handlebar mustache sticker.
29. **Star-Dusted Freckles** (`Legendary` | Night Exploration) — Glowing starlight dots on cheeks.
30. **Mask of the Aetherwalker** (`Aetherial` | 100% Map Discovery) — Translucent porcelain half-mask with glowing sigils.

#### Neck Slot (15 Items)
31. **Adventurer's Scarf** (`Common` | Starter Gift) — Classic red wool scarf with fluttering tails.
32. **Bell of Courage** (`Common` | Friendship Reward) — Small bronze bell on a woven cord; tinkles on movement.
33. **Sunflower Garland** (`Common` | Exploration) — Bright yellow petal necklace.
34. **Emberhold Leather Collar** (`Rare` | Forge Favor) — Brass-studded red leather strap.
35. **Mirrorfen Water-Drop Pendant** (`Rare` | Aqua Dungeon) — Glowing blue teardrop crystal on a silver chain.
36. **Stonewarren Rune Choker** (`Rare` | Terra Dungeon) — Carved slate tile necklace with earthen glyphs.
37. **Wind-Ribbon Ascot** (`Rare` | Kitehollow Courier Guild) — Sky-blue silk tie that flutters in the wind.
38. **Volt-Coil Choker** (`Rare` | Voltspire Record) — Copper wire necklace with tiny glowing light beads.
39. **Sunburst Cloak Collar** (`Epic` | Dawnvault High Priest Favor) — Gold-trimmed stiff ceremonial collar.
40. **Shadow-Silk Cowl** (`Epic` | Umbra Dungeon Secret) — Dark violet cowl that trails smoke-like thread.
41. **Ice-Crystal Pendant** (`Epic` | Glacies Secret) — Frozen snowflake diamond that never melts.
42. **Harmonic Chime Collar** (`Epic` | Sona Sound Trial) — Miniature tuning forks that ring softly during movement.
43. **Singularity Pendant** (`Legendary` | Aether Rift Clear) — Miniature black-hole orb in a silver cage.
44. **Champion's Gold Medal** (`Legendary` | Weekend Siege Leaderboard) — Heavy gold medallion on a tricolor ribbon.
45. **Warden's Mantle Collar** (`Aetherial` | Raid Boss Trophy) — Feathered mantle taken from the Aether Warden.

#### Back Slot (15 Items)
46. **Traveler's Acorn Pack** (`Common` | Exploration) — Hollowed acorn backpack storing tiny maps.
47. **Seedling Cape** (`Common` | Exploration) — Green leaf cape pinned at shoulders.
48. **Beetle-Wing Shell** (`Rare` | Dungeon Reward) — Iridescent elytra shell that pops open during leaps.
49. **Emberhold Shield-Plank** (`Rare` | Forge Quest) — Miniature wooden buckler strapped to back.
50. **Kitehollow Glider Pack** (`Rare` | Traversal Milestone) — Folded cloth wings that open during gliding.
51. **Stonewarren Pack-Basket** (`Rare` | Stonewarren Quest) — Woven reed basket filled with shiny ore samples.
52. **Voltspire Battery Pack** (`Rare` | Voltspire Challenge) — Twin glass tubes with rising spark bubbles.
53. **Dawnvault Solar Mirror** (`Epic` | Dawnvault Shrine) — Polished gold disc reflecting sunlight rays.
54. **Umbral Shadow Wings** (`Epic` | Umbra Secret) — Wispy dark purple tendril wings.
55. **Glacial Ice-Pack** (`Epic` | Glacies Secret) — Cluster of glowing frost crystals strapped with leather.
56. **Soundwave Ribbon Banner** (`Epic` | Sona Challenge) — Twin floating satin ribbons that pulse with BGM.
57. **Aether Celestial Cape** (`Legendary` | Aether Rift) — Deep starry-night cape showing moving constellations.
58. **Feral Hunter Quiver** (`Legendary` | Boss Trophy) — Leather quiver holding glowing light arrows.
59. **Hero Collector Book-Bag** (`Legendary` | 100 Hero Cards Collected) — Leather tome pouch bursting with card edges.
60. **Freewing Mantle (Cosmetic Edition)** (`Aetherial` | Endgame Traversal Unlock) — Majestic 10-element feather mantle with prismatic glow.

#### Handheld Slot (15 Items)
61. **Dandelion Mop Broom** (`Common` | Starter Weapon-Cosmetic) — Fluffy dandelion head on a twig handle.
62. **Acorn Lantern Stick** (`Common` | Night Exploration) — Carved acorn with a glowing firefly inside.
63. **Twig Wand of Courage** (`Common` | Exploration) — Forked oak twig bound with red string.
64. **Sprout Tea Cup** (`Common` | Friendship Reward) — Tiny steaming teacup held carefully in both nubs.
65. **Emberhold Flame Torch** (`Rare` | Emberhold Quest) — Crackling miniature brass torch.
66. **Mirrorfen Lotus Parasol** (`Rare` | Mirrorfen Favor) — Waterproof lily leaf umbrella.
67. **Stonewarren Pick-Twig** (`Rare` | Mining Milestone) — Tiny wooden mining pick.
68. **Kitehollow Pinwheel** (`Rare` | Wind Race) — Spinning colorful paper pinwheel.
69. **Voltspire Speed-Baton** (`Rare` | Voltspire Record) — Glowing neon relay baton.
70. **Dawnvault Scepter of Light** (`Epic` | Dawnvault Ritual) — Gilded rod topped with a sun crystal.
71. **Umbral Candle of Shadows** (`Epic` | Catacomb Clearance) — Dark candle burning with purple flame.
72. **Glacial Icicle Wand** (`Epic` | Glacies Quest) — Perfectly clear icicle bound in silver wire.
73. **Harmonic Tuning Fork** (`Epic` | Sona Quest) — Brass tuning fork that hums musical pitches.
74. **Aether Gravity Orb Stick** (`Legendary` | Aether Rift) — Floating violet sphere spinning above a rod.
75. **Siege Commander Banner** (`Aetherial` | Weekend Siege Champion) — Miniature silk army war pennant.

#### Aura Slot (13 Items)
76. **Sparkle Dust** (`Common` | Exploration) — Occasional soft gold glitter motes around body.
77. **Autumn Leaf Swarm** (`Common` | Exploration) — Swirling red and orange dried leaves drifting down.
78. **Bioluminescent Motes** (`Rare` | Cave Exploration) — Soft cyan glowing spores floating upward.
79. **Ember Sparks** (`Rare` | Pyre Traversal) — Rising orange embers and faint heat shimmer.
80. **Aqua Dew-Rings** (`Rare` | Aqua Traversal) — Expanding water-ripple rings at feet.
81. **Terra Dust Clouds** (`Rare` | Terra Traversal) — Soft puffs of golden soil dust while walking.
82. **Ventus Wind Streamers** (`Rare` | Ventus Traversal) — Faint sky-blue speed ribbons drifting backward.
83. **Fulmen Static Arcs** (`Rare` | Fulmen Traversal) — Tiny crackling yellow lightning sparks on skin.
84. **Lux Radiance Rays** (`Epic` | Lux Traversal) — Gentle god-rays of golden light focusing on Moplet.
85. **Umbral Mist** (`Epic` | Umbra Traversal) — Ground-hugging dark purple fog wisps.
86. **Glacial Frost Motes** (`Epic` | Glacies Traversal) — Falling snowflake glitter and frost breath haze.
87. **Sona Musical Notes** (`Legendary` | Sona Traversal) — Translucent musical quarter-notes floating up on steps.
88. **Aether Stardust Galaxy** (`Aetherial` | Aether Traversal) — Swirling orbital galaxy ring of stars and cosmic dust.

#### Burrow Trail Slot (12 Items)
89. **Standard Earth Mound** (`Default` | Default Traversal) — Rich brown topsoil burrow mound.
90. **Flower Bloom Trail** (`Common` | Exploration) — Tiny wildflowers sprout and fade behind mound.
91. **Glowing Crystal Dust Trail** (`Rare` | Mining Milestone) — Sparkling ore dust mixed into earth trail.
92. **Volcanic Ash & Embers Trail** (`Rare` | Pyre Region Secret) — Smoldering black ash mound with orange glowing cracks.
93. **Muddy Bubble Splash Trail** (`Rare` | Aqua Region Secret) — Bubbling wet soil mound with popping bubbles.
94. **Sandy Dune Wave Trail** (`Rare` | Desert Exploration) — Fine golden sand mound leaving wave ripples.
95. **Snow Drift Trail** (`Rare` | Snow Region) — Crisp white snow ridge with ice glitter.
96. **Sparking Conduit Trail** (`Epic` | Voltspire Secret) — Electrified copper-colored soil line.
97. **Shadow Tendril Trench** (`Epic` | Umbra Secret) — Dark void trench that dissolves after 2 seconds.
98. **Frostbite Ice-Crust Trail** (`Epic` | Glacies Secret) — Frozen ice ridge that shatters with glass audio.
99. **Soundwave Ripple Soil** (`Legendary` | Sona Secret) — Soil mound pulses in rhythmic concentric waves.
100. **Cosmic Singularity Trench** (`Aetherial` | Aether Rift Master) — Swirling purple void trench leaving star clusters.

---

### Part 2: Reliquary Lantern Cosmetics (50 Items)

#### Lantern Body Slot (7 Items)
1. **Terracotta Urn** (`Common` | Exploration) — Rustic clay lantern body with warm earth tones.
2. **Emberhold Brass Cage** (`Rare` | Forge Favor) — Heavy riveted brass cylinder with flame vents.
3. **Mirrorfen Stained Glass Jar** (`Rare` | Fen Favor) — Rounded blue glass jar held in silver mesh.
4. **Stonewarren Carved Driftwood** (`Rare` | Warren Favor) — Petrified ancient rootwood carved into a shrine vessel.
5. **Voltspire Spire Steel** (`Epic` | Voltspire Record) — Sleek angular chrome chassis with energy vents.
6. **Dawnvault Gilded Shrine** (`Epic` | Dawnvault Favor) — Cathedral-like miniature golden vessel.
7. **Aetherial Void Sphere** (`Aetherial` | Aether Rift Clear) — Floating seamless dark crystal orb.

#### Lantern Frame Slot (7 Items)
8. **Petal Ribs** (`Common` | Exploration) — Curving leaf-shaped wooden frame ribs.
9. **Iron Gate Lattice** (`Common` | Dungeon Clear) — Sturdy black iron crosshatch frame.
10. **Sacred Geometric Grid** (`Rare` | Lux Shrine) — Symmetrical gold wireframe outer cage.
11. **Woven Vine Lattice** (`Rare` | Forest Exploration) — Living green ivy vines reinforcing the glass.
12. **Runed Bronze Bands** (`Epic` | Secret Dungeon) — Engraved bronze rings that rotate slowly in opposite directions.
13. **Shadow-Forged Filigree** (`Epic` | Umbra Dungeon) — Dark gothic filigree that casts spiderweb shadows.
14. **Prismatic Crystal Lattice** (`Aetherial` | Raid Boss Trophy) — Faceted diamond framework that splits light into rainbows.

#### Lantern Glass Slot (7 Items)
15. **Clear Amber Glass** (`Common` | Default) — Warm transparent yellow-tinted glass.
16. **Stained Rose Pane** (`Common` | Exploration) — Deep red stained glass with floral patterns.
17. **Frosted Glacier Glass** (`Rare` | Snow Region) — Opaque ice-cracked glass diffusing light softly.
18. **Oceanic Cobalt Glass** (`Rare` | Water Region) — Deep blue glass etched with wave motifs.
19. **Volcanic Obsidian Glass** (`Epic` | Pyre Region) — Semi-transparent dark glass with glowing fiery seams.
20. **Resonance Crystal Panes** (`Epic` | Sona Trial) — Violet glass that shifts color dynamically based on game BGM.
21. **Constellation Starlight Glass** (`Aetherial` | Night Achievement) — Pitch-black glass etched with real moving star maps.

#### Lantern Core Slot (7 Items)
22. **Soft Candle Core** (`Common` | Exploration) — Classic beeswax candle stub with flickering wick.
23. **Dewdrop Gem Core** (`Common` | Exploration) — Levitating water sphere refracting interior light.
24. **Ember Heart Core** (`Rare` | Pyre Quest) — Pulsing red magma stone suspended in air.
25. **Lightning Catalyst Core** (`Rare` | Fulmen Quest) — Miniature Tesla coil generating tiny arcs.
26. **Purified Sun Catalyst** (`Epic` | Lux Quest) — Blinding golden orb casting crisp shadows.
27. **Umbral Void Eye Core** (`Epic` | Umbra Quest) — Swirling dark purple eye that blinks periodically.
28. **Singularity Node Core** (`Aetherial` | Aether Rift Master) — Miniature spinning galaxy core with miniature orbiting moonlets.

#### Lantern Flame Slot (7 Items)
29. **Warm Hearth Flame** (`Common` | Default) — Gentle yellow candle flame with soft flicker.
30. **Spirit Willow Wisp** (`Rare` | Forest Exploration) — Ethereal green spirit flame hovering serenely.
31. **Plasma Arc Discharge** (`Rare` | Voltspire Challenge) — Electric blue plasma ball pulsing with energy.
32. **Celestial Stardust Swarm** (`Epic` | Night Exploration) — Cluster of 50 pinprick golden stars swirling in a vortex.
33. **Frostfire Flame** (`Epic` | Glacies Secret) — Burning pale blue flame that emits cold mist instead of heat.
34. **Resonance Sonic Pulse** (`Epic` | Sona Secret) — Concentric rings of pink light expanding outward in waves.
35. **Aether Phoenix Flame** (`Aetherial` | 100% Roster Unlock) — Fire shaped like a tiny soaring phoenix with trailing light tails.

#### Summon Effect Slot (7 Items)
36. **Petal Burst Bloom** (`Common` | Exploration) — Lantern opens like a lotus flower; pink petals burst out as hero spawns.
37. **Steam Vent Burst** (`Rare` | Emberhold Clear) — Brass vents pop open with a heavy steam hiss and orange spark explosion.
38. **Tidal Water Column** (`Rare` | Mirrorfen Clear) — Swirling water column erupts upward to reveal the hero card.
39. **Lightning Bolt Flash** (`Epic` | Voltspire Clear) — Vertical lightning strike hits the lantern, instantly spawning the hero.
40. **Shadow Rift Portal** (`Epic` | Umbra Clear) — Lantern opens into a black void tear; hero steps out from purple smoke.
41. **Radiant Sunburst Beam** (`Epic` | Dawnvault Clear) — Heavenly pillar of light descends from above during summon.
42. **Cosmic Supernova Bloom** (`Aetherial` | Raid Boss Trophy) — Lantern expands outward with planetary orbit rings, collapsing in a starburst explosion.

#### Idle Effect Slot (7 Items)
43. **Gentle Firefly Motes** (`Common` | Default) — 3-4 soft yellow fireflies orbiting the lantern lazily.
44. **Heat Shimmer Haze** (`Rare` | Emberhold Favor) — Visible thermal air distortion wavering around the lantern frame.
45. **Water Droplet Drip** (`Rare` | Mirrorfen Favor) — Periodically drips glowing blue water drops that vanish before hitting ground.
46. **Orbiting Rune Rings** (`Epic` | Ancient Dungeon) — Two glowing golden rune rings revolving around the lantern axis.
47. **Chime Sound Aura** (`Epic` | Sona Favor) — Soft musical note sparkles and gentle wind-chime audio on movement.
48. **Aurora Borealis Wisps** (`Epic` | Glacies Favor) — Shimmering ribbon of green and violet aurora light draping over the lantern.
49. **Event Horizon Orbit** (`Aetherial` | Aether Rift Clear) — Tiny dark gravity rings pulling surrounding light motes inward in a continuous vortex loop.

---

## Verification Plan

### Automated Architecture Verification
- Script syntax verification for GDScript data classes (`CosmeticItemData`, `WardrobeInventoryData`, `WardrobeManager`).
- Save/load roundtrip integration tests: Verify equipped cosmetics persist across save files without mutating base character stats.

### Manual Visual Verification
- Stance Toggle Test: Toggle between Upright Walk and Delve Stance in `aetherling_delve_demo.tscn` to confirm hat tilt, cape folding, and dirt trail emitter swaps work seamlessly.
- Wardrobe UI Test: Open Wardrobe Journal UI, verify 3D lantern inspect view, slot filtering, rarity tags, and acquisition lore displays.
