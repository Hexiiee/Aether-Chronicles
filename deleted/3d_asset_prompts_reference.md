# Aether & Steel — 3D Visual Asset Master Catalog & 3D AI Prompt Reference

> **Document Status:** Complete & Production-Ready  
> **Source Reference:** `00-game-design-master-reference.md`  
> **Target Engine & Pipeline:** Godot 4.x 3D (PBR materials, GLTF/GLB formats, optimized polycounts for rogue-survival action RPG)  
> **Target 3D AI Tools:** Meshy, Tripo3D, Rodin (HyperHuman), CSM (Common Sense Machines), Kaedim, Stable Fast 3D, and Substance/PBR Texture Generator AI.

---

## 1. Global Visual & Aesthetic Style Guide

To maintain visual cohesion across every AI-generated 3D model, material, and VFX mesh in *Aether & Steel*, all prompts utilize a shared art direction foundation.

### Art Style Keywords & Parameters
- **Style Archetype:** Stylized Dark Fantasy Action RPG (diablo IV meets Darksiders/Hades in 3D). Clean readable silhouettes, heroic proportions, slightly exaggerated hard edges for gameplay readability from top-down / isometric view.
- **Color Palette & Contrast:** Deep high-contrast dark tones base (slate, obsidian, steel, weathered bronze) accented by high-saturation elemental emissive glows (fire orange, glacial cyan, void violet, lightning teal, blood crimson, bio-toxic lime).
- **Surface & Material Specs (PBR):**
  - **Albedo / Base Color:** Hand-painted stylized gradients baked into PBR maps, rich color transitions.
  - **Roughness:** 0.2 (polished metals/crystals) to 0.85 (weathered stone/leather/cloth).
  - **Metallic:** Binary 0.0 (non-metals) or 0.9–1.0 (forged armor, weapons, shields).
  - **Emissive:** 2.0 to 5.0 intensity for elemental cores, runes, and skill visual channels.
  - **Normal / Height:** Crisp bevels, stylized scratch details, deep carved elemental runes.
- **3D AI Generation Parameters (Universal Defaults):**
  - Geometry: Closed manifold mesh, clean edge loops, UV unwrapped, no floating geometry.
  - Polycount Target: 5,000–15,000 tris for characters/structures; 1,000–4,000 tris for props/loot; 500–2,000 tris for VFX impact meshes.

---

## 2. Player Characters & Enemies

### 2.1 Player Hero — The Aether Knight / Elementalist
- **Asset ID:** `CHR_Player_Base`
- **Category:** Character
- **Role:** Main playable hero character capable of wielding 12 elements and switching gear across 12 slots.
- **Visual Description:** Heroic proportions, athletic build, wearing neutral metallic padded gambeson baseline under armor attachment points. Neutral slate-grey and steel finish with a central elemental core resonator on the chestplate.
- **3D AI Generation Prompt:**
  ```text
  Full-body 3D asset of a heroic dark fantasy elementalist warrior hero, stylized action RPG aesthetic. Clean readable silhouette, broad shoulders, athletic posture, game-ready topology. Wearing neutral dark slate-grey padded leather gambeson with steel trim and modular armor connection points on shoulders, chest, belt, and boots. A glowing circular magical resonator gem embedded in the center chestplate. High detail PBR materials, weathered steel (metallic 0.9, roughness 0.35), dark leather (roughness 0.75), emissive cyan core (emissive 3.0). Hand-painted stylized texture details, crisp edge bevels, 3D model, white background, T-pose, isolated, no floating geometry.
  ```

---

### 2.2 Standard Wave Enemies

#### 2.2.1 Lesser Void Fiend (Swarmer Enemy)
- **Asset ID:** `ENM_Void_Fiend_Swarmer`
- **Category:** Enemy (Swarmer)
- **Visual Description:** Small, agile four-legged shadowy quadruped with crystal-like void spines along its ridge and a glowing single optical sensor or gaping shadow maw.
- **3D AI Generation Prompt:**
  ```text
  3D model of a dark fantasy void swarmer creature, quadrupedal shadow beast, stylized action RPG enemy asset. Sharp angular silhouette, obsidian rock carapace with glowing purple void energy seeping through cracked armor plates. Low-to-mid poly game ready mesh. Dark obsidian stone texture (roughness 0.3, metallic 0.1), deep purple void emissive veins (emissive 4.0). Ferocious low crouching attack stance, T-pose/bind pose, isolated white background, clean manifold geometry, UV unwrapped.
  ```

#### 2.2.2 Ironclad Vanguard (Brute Enemy)
- **Asset ID:** `ENM_Ironclad_Brute`
- **Category:** Enemy (Heavy Tank / Contact Damage)
- **Visual Description:** Massive hulking armored golem/knight with oversized spiked pauldrons and a heavy hammer or maul built directly into its right arm.
- **3D AI Generation Prompt:**
  ```text
  3D asset of a hulking armored brute golem, stylized dark fantasy enemy warrior, top-down game readable silhouette. Heavy cast-iron armor plates with rusted rivets, asymmetrical oversized spiked pauldrons, glowing red eye slits in a helm-like head. Rough forged dark iron (metallic 0.95, roughness 0.6), rust patches, emissive red core (emissive 3.5). Game ready 3D mesh, clean topology, neutral T-pose, white background, isolated.
  ```

#### 2.2.3 Eldritch Stalker (Agile Wave Striker)
- **Asset ID:** `ENM_Eldritch_Stalker`
- **Category:** Enemy (Fast Striker)
- **Visual Description:** Bipedal slender fiend made of twisted bone and crimson tendons, elongated claw arms, moving with aggressive speed (120 move speed baseline).
- **3D AI Generation Prompt:**
  ```text
  3D model of a slender dark fantasy bone demon stalker, stylized creature asset. Curved jagged bone arm blades, skeletal ribcage encasing a glowing crimson blood-magic heart. Bleached bone material (roughness 0.5), crimson dried blood textures, bright red emissive chest orb (emissive 4.0). Sharp clean silhouette, high detail PBR textures, game-ready bind pose, isolated on white background.
  ```

---

### 2.3 12 Elemental Elite & Boss Variants

*(Each corresponds to an elemental archetype from Section 4: Physical, Fire, Water, Earth, Air, Lightning, Ice, Light, Void, Toxic, Blood, Bleed)*

#### 2.3.1 Fire Elemental Boss — Pyre Lord
- **Asset ID:** `ENM_Boss_Fire`
- **Prompt:**
  ```text
  3D model of a colossal fire elemental lord demon, stylized dark fantasy boss. Body composed of dark cooled molten volcanic basalt rocks held together by blazing lava core energy. Flaming horned skull crown, floating lava shoulder rocks. Basalt rock texture (roughness 0.8), blazing orange lava channels (emissive 5.0). Game-ready mesh, T-pose, white background, clean PBR material maps.
  ```

#### 2.3.2 Water / Tidal Elemental Boss — Leviathan Sentinel
- **Asset ID:** `ENM_Boss_Water`
- **Prompt:**
  ```text
  3D model of a stylized water serpent-humanoid elemental boss. Translucent swirling deep ocean water body encased in iridescent nautilus shell armor and coral arm guards. Deep sea aqua hue, glowing cyan inner liquid core. Water gel shader setup, iridescent shell (roughness 0.2, metallic 0.4), emissive ocean blue energy (emissive 3.5). Game ready 3D asset, T-pose, white background.
  ```

#### 2.3.3 Earth Elemental Boss — Stone Sentinel
- **Asset ID:** `ENM_Boss_Earth`
- **Prompt:**
  ```text
  3D model of a massive granite rock elemental behemoth, stylized fantasy earth boss. Heavy moss-covered stone armor plates, crystalline emerald ore veins popping out of back and knees. Rough mossy stone texture (roughness 0.9), glowing green crystal ore (emissive 4.0). High impact silhouette, isolated 3D model, white background.
  ```

#### 2.3.4 Air / Storm Elemental Boss — Gale Phantom
- **Asset ID:** `ENM_Boss_Air`
- **Prompt:**
  ```text
  3D model of an air tornado phantom spirit, stylized storm elemental boss. Swirling mist vortex torso, floating silver wind armor plates, glowing white cyclone core. Translucent cloud textures, polished silver chrome trim (metallic 0.95, roughness 0.1). Floating bind pose, isolated white background, game ready mesh.
  ```

#### 2.3.5 Lightning Elemental Boss — Spark Sovereign
- **Asset ID:** `ENM_Boss_Lightning`
- **Prompt:**
  ```text
  3D model of a lightning spark arch-demon, stylized energy elemental boss. Body of conductive bronze mechanical armor pieces floating around a blinding electric plasma sphere core. Electric arc trails, bright blue plasma emissive lines (emissive 5.0). Stylized high contrast PBR textures, T-pose, white background.
  ```

#### 2.3.6 Ice Elemental Boss — Rime Colossus
- **Asset ID:** `ENM_Boss_Ice`
- **Prompt:**
  ```text
  3D model of a glacial ice giant colossus, stylized dark fantasy boss. Body made of sharp translucent blue ice crystals and frosted tundra rock. Glacial spikes on shoulders, frozen helm with glowing frost blue eyes. Subsurface scattering ice material, white frost accents (roughness 0.15), emissive cyan ice core (emissive 4.0). Isolated 3D model, T-pose.
  ```

#### 2.3.7 Light Elemental Boss — Solar Archon
- **Asset ID:** `ENM_Boss_Light`
- **Prompt:**
  ```text
  3D asset of a solar archon angelic avatar, stylized cosmic light boss. Polished golden plate armor with radiant geometric halo wheel floating behind back. Blinding golden-white light core radiating from chest cavity. Gold leaf metallic armor (metallic 1.0, roughness 0.2), bright sun emissive rays (emissive 4.5). Game-ready T-pose, white background.
  ```

#### 2.3.8 Void Elemental Boss — Nether Abyssal
- **Asset ID:** `ENM_Boss_Void`
- **Prompt:**
  ```text
  3D model of a void abyssal singularity beast, stylized cosmic darkness boss. Floating body composed of pitch-black dark matter tentacles wrapped in violet void crystal armor. Event horizon center orb absorbing light with glowing magenta accretion ring. Black void texture (roughness 0.1), intense magenta emissive glow (emissive 5.0). Bind pose, white background.
  ```

#### 2.3.9 Toxic Elemental Boss — Bio-Venom Horror
- **Asset ID:** `ENM_Boss_Toxic`
- **Prompt:**
  ```text
  3D model of a bio-hazard toxic slime abomination, stylized eldritch boss. Mutated chitinous shell oozing glowing neon lime venom pools, multiple acid-spitting pod glands on shoulders. Chitin armor (roughness 0.4), neon green acid glow (emissive 4.5). Stylized 3D asset, T-pose, white background.
  ```

#### 2.3.10 Blood Elemental Boss — Hemomancer Lord
- **Asset ID:** `ENM_Boss_Blood`
- **Prompt:**
  ```text
  3D asset of a crimson hemomancer blood demon, stylized eldritch boss. Wearing jagged blood-stained gothic armor with a floating sphere of ruby blood liquid between clawed hands. Dark iron plates (metallic 0.8), glossy red liquid blood (roughness 0.1, emissive 3.0). Game ready bind pose, white background.
  ```

---

## 3. Base-Building Structures (5 Core + 1 Deferred Tower)

Each structure includes prompts for its visual upgrade tiers as specified in Section 9.

### 3.1 Defensive Wall
- **Asset ID:** `STR_Wall`
- **Category:** Environment / Base-Building Structure
- **Visual Description:** Modular stone and iron fortified barrier.

#### Prompts by Tier:
- **Tier 1 (Base Wall):**
  ```text
  3D model of a fortified stone wall segment, stylized dark fantasy base-building structure. Rough masonry stone blocks with iron-reinforced wooden stakes along top ridge. Weathered stone texture (roughness 0.85), iron brackets (metallic 0.8). Isometric game ready low-poly asset, white background, isolated.
  ```
- **Tier 2 (Reinforced Wall):**
  ```text
  3D model of a reinforced fortress stone wall with heavy iron plating and spiked battlements. Stylized dark fantasy architecture. Heavy dark granite blocks, forged iron spikes, glowing blue defensive rune carved into center face. High detail PBR materials, isolated white background.
  ```
- **Tier 3 (Rune-Shielded Bastion Wall):**
  ```text
  3D asset of a legendary rune-shielded magic bastion wall, stylized dark fantasy structure. Heavy obsidian stone wall encased in glowing magical blue barrier energy frames, silver filigree trim, lion head iron gargoyles. Intense cyan rune emissive glow (emissive 4.0), high detail 3D model, white background.
  ```

---

### 3.2 Economic Barracks
- **Asset ID:** `STR_Barracks`
- **Category:** Environment / Base-Building Structure

#### Prompts by Tier:
- **Tier 1 (Scout Tent & Supply Hub):**
  ```text
  3D model of a military scout encampment hut, stylized fantasy barracks structure. Heavy canvas tent with wooden support beams, weapons rack outside, gold coin chest by entrance. Fabric texture (roughness 0.9), wood grain, metallic gold coins. Game ready asset, white background.
  ```
- **Tier 2 (Garrison Outpost):**
  ```text
  3D asset of a stone and timber garrison barracks tower, stylized fantasy architecture. Tiled roof, banner flags hanging from walls, blacksmith forge chimney smoking at side. Rough stone, timber wood, cloth banner. Isometric game view, white background.
  ```
- **Tier 3 (Treasury Command Citadel):**
  ```text
  3D model of a grand treasury command citadel barracks, stylized dark fantasy building. Reinforced stone keep with golden eagle roof crests, gilded banners, glowing gold coin chests spilling out of open vaults. Metallic gold accents, polished stone, game ready 3D mesh, white background.
  ```

---

### 3.3 Skill Sanctuary (Cooldown Reduction Structure)
- **Asset ID:** `STR_Skill_Sanctuary`
- **Category:** Environment / Base-Building Structure

#### Prompts by Tier:
- **Tier 1 (Arcane Obelisk):**
  ```text
  3D asset of a floating arcane stone obelisk shrine, stylized fantasy base structure. Carved rune pillar levitating above a stone pedestal, surrounding blue aura energy rings. Slate stone (roughness 0.7), cyan magical rune emissive lines (emissive 3.5). Game ready 3D model, white background.
  ```
- **Tier 2 (Grand Chrono-Shrine):**
  ```text
  3D model of an ornate celestial chrono-sanctuary shrine. Dual rotating orb rings floating around a central glowing sapphire hourglass monolith, stone temple steps below. Marble stone, sapphire crystal, intense blue emissive aura (emissive 4.5). Isolated 3D model, white background.
  ```

---

### 3.4 Forge & Armory (Flat Damage Structure)
- **Asset ID:** `STR_Forge_Armory`
- **Category:** Environment / Base-Building Structure

#### Prompts by Tier:
- **Tier 1 (Blacksmith Hearth):**
  ```text
  3D model of a medieval blacksmith hearth forge, stylized fantasy building. Stone furnace with glowing red embers, iron anvil with a hammer, cooling water trough beside furnace. Brick texture, red hot glowing coals (emissive 3.5), cast iron anvil (metallic 0.9, roughness 0.4). White background, game ready.
  ```
- **Tier 2 (Grand Volcanic Armory):**
  ```text
  3D asset of a massive volcanic iron armory foundry building, stylized dark fantasy. Molten lava channels flowing into giant mechanical stamping presses, rack of glowing enchanted swords on display. Dark iron foundry, bright orange lava emissive (emissive 4.5), high detail game asset, white background.
  ```

---

### 3.5 Sanctuary of Vigor (Max HP Structure)
- **Asset ID:** `STR_Sanctuary_Vigor`
- **Category:** Environment / Base-Building Structure

#### Prompts by Tier:
- **Tier 1 (Life Altar):**
  ```text
  3D model of a sacred life altar shrine, stylized fantasy structure. Carved stone basin filled with glowing green healing liquid pool, ancient vine plants wrapping around stone pillars. Mossy stone (roughness 0.8), neon green life liquid emissive (emissive 3.5). Game ready 3D model, white background.
  ```
- **Tier 2 (World Tree Monolith):**
  ```text
  3D asset of a towering world tree monolith sanctuary, stylized dark fantasy base building. Glowing emerald crystal heart embedded inside an ancient petrified tree trunk, surrounded by glowing green spirit motes. Wood bark texture, bright emerald emissive crystal (emissive 4.5). White background, isolated.
  ```

---

### 3.6 Defensive Turret Tower (Deferred Feature Asset)
- **Asset ID:** `STR_Tower_Sentry`
- **Category:** Environment / Base-Building Structure
- **Prompt:**
  ```text
  3D model of an automated defensive spire tower, stylized dark fantasy defense turret. Tall stone watchtower topped with a floating brass orb weapon core with glowing red eye lens. Rough granite stone, polished brass metal (metallic 0.85, roughness 0.25), red laser emissive lens (emissive 4.0). Game ready isometric asset, white background.
  ```

---

## 4. Equipment Sets & 12 Equipment Slots

### 4.1 The 6 Named Equipment Sets (Complete Visual Sets)

#### 4.1.1 Ashen Juggernaut Set (Fire Element Theme)
- **Set ID:** `SET_Ashen_Juggernaut`
- **Visual Palette:** Obsidian plate, smoldering ember veins, lava orange glow, heavy horned flame motif.
- **3D AI Generation Prompt (Full Set Armor Render):**
  ```text
  Full 3D armor set showcase of Ashen Juggernaut plate armor, stylized dark fantasy warrior gear. Obsidian black heavy plate armor with smoldering magma cracks, massive horned volcanic helmet, flaming bull crest shield, spiked lava pauldrons. Obsidian stone texture (roughness 0.3), dark steel metal trim (metallic 0.9), intense orange lava emissive channels (emissive 4.5). Game-ready armor set display on mannequin silhouette, isolated white background.
  ```

#### 4.1.2 Frost-Guard Titan Set (Ice Element Theme)
- **Set ID:** `SET_Frost_Guard_Titan`
- **Visual Palette:** Glacial blue plate armor, rime frost trim, crystalline ice shield, white fur mantle.
- **3D AI Generation Prompt:**
  ```text
  Full 3D armor set showcase of Frost-Guard Titan heavy plate armor, stylized dark fantasy defender gear. Deep blue steel plate reinforced with translucent glacial ice crystals, frosted knight helm with visor slits, massive ice-crusted tower shield, white pelt collar. Polished blue steel (metallic 0.9, roughness 0.2), crystalline ice SSS material, emissive cyan frost runes (emissive 4.0). Game-ready armor set, white background.
  ```

#### 4.1.3 Vortex Saboteur Set (Void Element Theme)
- **Set ID:** `SET_Vortex_Saboteur`
- **Visual Palette:** Dark matter cloak, violet void rift trim, shadow-forged assassin mask and leather/plate hybrid.
- **3D AI Generation Prompt:**
  ```text
  Full 3D armor set showcase of Vortex Saboteur shadow armor, stylized dark fantasy rogue gear. Dark midnight violet leather cowl with faceless void rift mask, obsidian shoulder blades, glowing purple event horizon chest symbol, shredded shadow cape. Dark leather (roughness 0.7), metallic dark iron trim, glowing purple void emissive (emissive 4.5). Game-ready silhouette display, isolated white background.
  ```

#### 4.1.4 Bio-Electric Plague Mage Set (Lightning Element Theme)
- **Set ID:** `SET_Bio_Electric_Plague_Mage`
- **Visual Palette:** Conductive copper/bronze plate, lightning storm capacitor back-spires, teal electric arc aura.
- **3D AI Generation Prompt:**
  ```text
  Full 3D armor set showcase of Bio-Electric Plague Mage gear, stylized dark fantasy mage-warrior set. Weathered bronze plate armor with glass lightning capacitor tubes on back emitting electric arcs, metallic gas-mask helm, conductive copper wire trim. Aged bronze (metallic 0.85, roughness 0.4), bright teal electric arc emissive (emissive 5.0). Game ready 3D armor set, white background.
  ```

#### 4.1.5 Blood Burn Set (Bleed / Blood Element Theme)
- **Set ID:** `SET_Blood_Burn`
- **Visual Palette:** Crimson steel armor, jagged bone trim, blood-gem shoulder inlays, vampiric crest.
- **3D AI Generation Prompt:**
  ```text
  Full 3D armor set showcase of Blood Burn knight armor, stylized dark fantasy hemomancer set. Crimson stained steel plate armor with jagged white bone trim, skull faceplate helm, blood gem embedded chestplate, crimson spiked shield. Crimson metal (metallic 0.9, roughness 0.3), bone material (roughness 0.6), bright red blood gem emissive (emissive 4.0). Isolated 3D model display, white background.
  ```

#### 4.1.6 Storm-Tide Siren Set (Water Element Theme)
- **Set ID:** `SET_Storm_Tide_Siren`
- **Visual Palette:** Oceanic mail, pearl & coral crests, aquamarine scale mail, wave-shaped shield.
- **3D AI Generation Prompt:**
  ```text
  Full 3D armor set showcase of Storm-Tide Siren oceanic armor, stylized dark fantasy set. Deep sea aquamarine scale mail with white pearl trim, coral crown helmet, wave-curved sea shield, bioluminescent jellyfish cape. Iridescent scale armor (metallic 0.7, roughness 0.25), cyan sea-glow emissive (emissive 3.5). Game-ready armor display on mannequin, white background.
  ```

---

### 4.2 Individual Modular Props for the 12 Equipment Slots

*(Used for inventory previews, loot drops, and character mesh modular attachment)*

| Slot | Asset ID | 3D AI Generation Prompt |
|---|---|---|
| **Headgear** | `EQP_Headgear_Helm` | `3D model of a stylized dark fantasy knight helm prop, forged steel with aggressive eye slits and elemental rune slot on brow. Steel metal (metallic 0.9, roughness 0.3), isolated product view, white background, game ready prop.` |
| **Torso** | `EQP_Torso_Cuirass` | `3D asset of a stylized fantasy chest cuirass armor plate, sculpted steel breastplate with gold trim and leather side straps. Metallic 0.85, roughness 0.35, game ready inventory item, white background.` |
| **Hands** | `EQP_Hands_Gauntlets` | `3D model of a pair of stylized heavy armored gauntlets, articulated steel finger joints with spiked knuckles. Dark iron finish, game ready 3D prop, isolated white background.` |
| **Legs** | `EQP_Legs_Greaves` | `3D asset of armored greaves and poleyns leg armor, stylized fantasy plate leg guards with leather buckles. Polished metal, game ready mesh, white background.` |
| **Feet** | `EQP_Feet_Sabatons` | `3D model of a pair of heavy knight sabatons footwear armor, stylized dark fantasy boots with treaded soles and steel toe caps. Metallic steel and leather, white background.` |
| **Shield** | `EQP_Shield_Kite` | `3D asset of a stylized heraldic kite shield, heavy iron rim with central boss dragon crest and grip handle on back. Iron metallic 0.9, painted emblem, game ready 3D model, white background.` |
| **Ring** | `EQP_Ring_Signet` | `3D model of a fantasy signet ring prop, heavy gold band holding a glowing oval ruby elemental gem. Polished gold (metallic 1.0, roughness 0.1), emissive red gem (emissive 3.5), high detail prop, white background.` |
| **Amulet** | `EQP_Amulet_Pendant` | `3D asset of an ancient magical amulet necklace prop, silver chain supporting a floating blue crystal star medallion. Sterling silver metal, glowing sapphire crystal, white background.` |
| **Cape** | `EQP_Cape_Mantle` | `3D model of a tattered fantasy hero cape cloak, heavy crimson wool fabric with fur collar mantle and gold clasp. Cloth weave texture (roughness 0.85), soft physics mesh, white background.` |
| **Belt** | `EQP_Belt_Girdle` | `3D asset of a heavy leather war belt girdle, thick studded leather band with large brass buckle plate and potion pouch attachment. Brown leather (roughness 0.7), brass buckle (metallic 0.8), white background.` |
| **Bracer** | `EQP_Bracer_Vambrace` | `3D model of a fantasy leather and steel bracer arm guard prop, wrapped leather straps with engraved metal top guard. Game ready inventory item, white background.` |
| **Trinket** | `EQP_Trinket_Relic` | `3D asset of a mysterious eldritch relic trinket prop, carved pocket stone orb with floating golden inner gyro rings and glowing runes. Ancient slate rock, gold rings, purple emissive rune, white background.` |

---

## 5. Skill Effects, Status Effects & Proc VFX Meshes

*(Designed as 3D mesh primitives, particle emitter shapes, and impact billboards for Godot 4 VFX Nodes)*

### 5.1 Player Core Skills VFX Meshes

#### 5.1.1 Lightning Skill VFX Mesh
- **Asset ID:** `VFX_Skill_Lightning_Bolt`
- **3D AI Generation Prompt:**
  ```text
  3D mesh asset of a jagged lightning bolt projectile effect, stylized arc magic. Angular jagged electricity crystal trail mesh with glowing cyan aura spikes. Pure emissive bright cyan material (emissive 5.0), low poly game effect mesh, isolated white background, transparent background ready.
  ```

#### 5.1.2 Water Skill VFX Mesh (Slow Effect)
- **Asset ID:** `VFX_Skill_Water_Orb`
- **3D AI Generation Prompt:**
  ```text
  3D mesh asset of a swirling water splash projectile sphere, stylized ocean magic effect. Concentric liquid wave rings around a translucent blue fluid orb core. Water gel shader material, refractive blue, cyan emissive highlights (emissive 3.0). Game ready VFX model, white background.
  ```

#### 5.1.3 Earth Skill VFX Mesh
- **Asset ID:** `VFX_Skill_Earth_Spire`
- **3D AI Generation Prompt:**
  ```text
  3D model of a sharp ground earth spike cluster rising from cracked terrain, stylized earth magic impact effect. Angular brown rock slabs with glowing yellow amber crystal core lines. Rough granite stone, emissive amber glow (emissive 3.5). Game ready 3D mesh, white background.
  ```

---

### 5.2 Status Effect Visual Overlays (5 Confirmed Effects)

| Status | Asset ID | Visual Overlay Description | 3D AI Generation Prompt |
|---|---|---|---|
| **Burn** | `VFX_Status_Burn` | Floating flame crown ring above entity head | `3D mesh asset of a swirling flame ring halo, stylized fire effect overlay. Bright orange flame tongue geometry in a circular ring. Emissive orange fire material (emissive 5.0), low poly VFX prop, white background.` |
| **Poison** | `VFX_Status_Poison` | Bubbling toxic green mist cloud pod | `3D model of a stylized toxic poison gas pod mesh, floating cluster of smooth green slime bubbles and dripping acid droplets. Neon lime emissive gel material (emissive 4.0), game ready VFX asset, white background.` |
| **Bleed** | `VFX_Status_Bleed` | Dropping blood droplet splatter ring | `3D asset of stylized dripping blood droplet meshes, crimson red liquid splatters suspended in mid-air. High gloss red liquid texture (roughness 0.05, emissive 2.5), game ready VFX mesh, white background.` |
| **Slow** | `VFX_Status_Slow` | Frost icy sludge chains around feet | `3D model of heavy slushy ice shackles mesh wrapping around ankle bounds, stylized frost constraint. Translucent dull ice block geometry with frost dust. Rough icy slush texture (roughness 0.4), white background.` |
| **Freeze** | `VFX_Status_Freeze` | Full solid glacial crystal block encased | `3D asset of a jagged hollow glacial ice cube prism encasing a humanoid shape silhouette. Sharp icy facets, light blue translucent crystal material with intense SSS frost highlights (emissive 3.5), white background.` |

---

### 5.3 Set Proc Special Effects VFX

#### 5.3.1 Void Explosion & Void Link (Vortex Set)
- **Asset ID:** `VFX_Proc_Void_Explosion`
- **3D AI Generation Prompt:**
  ```text
  3D mesh asset of a shockwave void explosion ring and singularity dome, stylized cosmic magic effect. Outer expanding purple shockwave ring with inner black hole sphere. Intense magenta emissive energy edges (emissive 5.0), low-poly game VFX mesh, white background.
  ```

#### 5.3.2 Chain Lightning Arc (Bio-Electric Set)
- **Asset ID:** `VFX_Proc_Chain_Lightning`
- **3D AI Generation Prompt:**
  ```text
  3D mesh of a horizontal electric chain spark bridge, stylized lightning bolt connector stretching between two points. Jagged electrical arc geometry. Emissive electric teal blue (emissive 5.0), clean game ready VFX mesh, white background.
  ```

#### 5.3.3 Tidal Wave AOE (Storm-Tide Set)
- **Asset ID:** `VFX_Proc_Tidal_Wave`
- **3D AI Generation Prompt:**
  ```text
  3D model of a circular expanding 360-degree tidal wave splash crest ring, stylized water blast effect. Cresting ocean wave foam ring with blue liquid base. Translucent blue water material, white foam highlights, emissive sea blue (emissive 3.5), game ready VFX mesh, white background.
  ```

#### 5.3.4 Execute Burst Slash (Blood Burn 6pc)
- **Asset ID:** `VFX_Proc_Execute_Slash`
- **3D AI Generation Prompt:**
  ```text
  3D mesh asset of a massive X-shaped crimson slash arc burst, stylized execute kill effect. Sharp angular blood slash blade geometry with flying blood spark shards. Emissive blood red material (emissive 5.0), dramatic combat VFX mesh, white background.
  ```

---

## 6. Maps, Arena Environments & Loot Pickups

### 6.1 3D Rogue-Survival Arena Map
- **Asset ID:** `ENV_Arena_Main`
- **Category:** Environment / Level Kit
- **Visual Description:** Modular 3D dark fantasy battleground arena kit with ground terrain textures, crumbling ruins, boundary walls, and atmospheric props.
- **3D AI Generation Prompt:**
  ```text
  3D modular environment tilekit of a dark fantasy battle arena, stylized action RPG environment asset. Includes cracked stone paving floor tiles, crumbling gothic rune pillars, weathered iron braziers with fire, mossy stone boundary walls, and dark soil patches. Stylized PBR textures, dark basalt stone (roughness 0.75), glowing braziers (emissive 4.0), mossy rock accents. Top-down game ready modular kit, clean UV unwrapped geometry, white background.
  ```

### 6.2 Environmental Skybox & Atmosphere Map
- **Asset ID:** `ENV_Skybox_Cosmic_Storm`
- **Category:** Environment / Skybox Texture
- **Prompt:**
  ```text
  360-degree panoramic skybox texture map of a dark fantasy storm sky over a cosmic void rift. Swirling purple nebulas, dark thunder clouds with teal lightning flashes, distant glowing ruined citadel silhouette on horizon. 8K resolution panorama, game skybox environment texture map.
  ```

---

### 6.3 Loot Pickups & Drops

#### 6.3.1 Gold Coin Pile Pickup
- **Asset ID:** `DRO_Gold_Coins`
- **3D AI Generation Prompt:**
  ```text
  3D model of a mound of shiny golden coins on ground drop, stylized loot prop. Stack of embossed gold coins with sparkling golden glow aura. Polished metallic gold (metallic 1.0, roughness 0.15), emissive gold light (emissive 3.0), game ready drop item, white background.
  ```

#### 6.3.2 XP Orb / Aether Essence
- **Asset ID:** `DRO_XP_Orb`
- **3D AI Generation Prompt:**
  ```text
  3D asset of a floating glowing XP essence orb drop, stylized fantasy loot item. Faceted translucent cyan orb floating above a spiral energy trail. Bright emissive cyan core (emissive 4.5), game ready 3D drop model, white background.
  ```

#### 6.3.3 Equipment Drop Loot Chest / Beam Pillar
- **Asset ID:** `DRO_Loot_Chest_Rarity`
- **3D AI Generation Prompt:**
  ```text
  3D model of a dark fantasy loot chest prop with an upward glowing light beam pillar. Iron-bound wooden treasure chest open slightly, emitting a vertical purple S-tier legendary light beam shaft. Weathered wood, iron straps (metallic 0.8), intense purple emissive beam (emissive 5.0), game ready drop asset, white background.
  ```

---

## 7. Pipeline Integration & Usage Guide for Godot 4.x

1. **Generation:** Input the exact prompts above into 3D AI generator tools (e.g., Meshy / Tripo3D / Rodin).
2. **Export Format:** Export as **GLTF 2.0 (.glb)** with embedded PBR textures (Albedo, Roughness, Metallic, Normal, Emissive).
3. **Godot Import Setup:**
   - Place models in `res://assets/models/` categorized into `/characters`, `/structures`, `/equipment`, `/vfx`, `/environment`.
   - Set Material Override on Godot `MeshInstance3D` to enable custom shaders where necessary (e.g. status effect overlays or SSS ice).
   - Add `Area3D` or `CollisionShape3D` nodes matching the generated mesh bounds.
