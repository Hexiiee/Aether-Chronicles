# Aether & Steel — AI Image Generation Prompt Master Catalog & Visual Art Reference

> **Document Status:** Complete & Production-Ready (Dual-Gender System Enabled)  
> **Source Reference:** `3d_asset_prompts_reference.md` & `00-game-design-master-reference.md`  
> **Target AI Image Generators:** Midjourney v6, Flux.1 (Dev/Schnell), SDXL 1.0, DALL-E 3, and 2D-to-3D Image-to-Mesh Pipelines (Tripo3D, Meshy, Rodin, Kaedim).  
> **Purpose:** Detailed, high-quality, visually evocative image generation prompts optimized for AI image synthesis models to generate visual concept art, texture references, UI sprites, and input images for 2D-to-3D asset generation workflows. Formatted to support **dual-gender hero character models (Male & Female)** and modular equipment cross-compatibility.

---

## 1. Global Visual & Aesthetic Style Guide

To maintain unbroken visual cohesion across every generated concept art, character sheet, armor showcase, and environmental asset in *Aether & Steel*, all prompts enforce a unified dark fantasy art direction foundation.

### Art Style & Composition Principles
- **Style Archetype:** Stylized Dark Fantasy Action RPG (a blend of Diablo IV atmosphere with Darksiders / Hades 3D stylized character forms). Heroic proportions, clean readable silhouettes, exaggerated hard edges, and sculpted form language for high top-down / isometric gameplay readability.
- **Lighting & Optics:** Cinematic 3D studio lighting. Strong directional key light paired with vivid elemental rim light (cyan, magma orange, abyssal purple, electric teal) to separate subjects from background dark tones. Deep ambient occlusion and soft contact shadows.
- **Color Palette & Contrast:** Deep high-contrast base (slate grey, obsidian black, weathered dark iron, antique bronze) punctuated by ultra-vivid elemental emissive glows (fire orange, glacial cyan, void violet, lightning teal, blood crimson, bio-toxic lime).
- **Surface Optics & Rendering:** 3D digital concept art render, Octane Render style, Unreal Engine 5 high-fidelity hero asset preview, clean isolated studio background. Rich physical texture detail (weathered metal micro-scratches, hammered brass filigree, translucent subsurface scattering on ice/water/crystals, volumetric plasma embers).

### Dual-Gender Character & Equipment System Standards
To support both **Male** and **Female** hero models with 100% equipment cross-compatibility:
1. **Silhouette & Proportional Parity:** Male hero models feature broad heroic shoulders and a V-taper torso. Female hero models feature athletic posture with streamlined shoulders, a sculpted breastplate contour, and a tapered waist. Both share identical overall height ratios, armor plate thickness, and elemental glow channels.
2. **Modular Anchor Alignment:** All armor pieces (Pauldrons, Cuirass, Gauntlets, Greaves, Sabatons, Helm, Cape) maintain identical attachment origin points relative to the skeleton, allowing Godot 4 `MeshInstance3D` modular slot nodes to swap seamlessly between male (`Rig_Male`) and female (`Rig_Female`) character bases.
3. **Gender Parameterization Syntax:** Equipment prompts utilize dynamic variables:
   - `{GENDER_BASE}` = `male hero` | `female heroine`
   - `{FIT_SPEC}` = `masculine broad chest and heavy shoulder plating` | `feminine sculpted breastplate and tapered waist contour`

### AI Image Generator Prompt Formula Standard
Every asset prompt in this catalog follows a proven structured syntax for maximum fidelity across Midjourney, Flux, and SDXL:
```text
[Subject & Gender Category] + [Action Pose / Perspective] + [Equipment & Visual Details] + [Materials & Optics] + [Lighting & Elemental Effects] + [Rendering Style & Composition]
```

---

## 2. Player Characters & Enemies

### 2.1 Player Heroes — Dual Base Character Models

#### 2.1.1 Male Player Hero — The Aether Knight
- **Asset ID:** `CHR_Player_Male_Base`
- **Category:** Character (Male Base Hero)
- **Visual Concept:** Heroic male warrior in a neutral 3/4 hero stance. Broad-shouldered athletic build, wearing neutral dark slate-grey padded gambeson with polished steel trim and an unlit magical core resonator gem embedded in the center chestplate.
- **AI Image Generation Prompt:**
  ```text
  3D digital concept art render of a male heroic dark fantasy elemental warrior hero, stylized action RPG character design. Full-body hero shot in 3/4 standing pose on a neutral dark grey studio backdrop. Athletic masculine build, broad shoulders, wearing a dark slate-grey quilted leather gambeson with polished steel trim and modular armor attachment sockets on pauldrons, gauntlets, and boots. Embedded in the center of the steel breastplate is a circular unlit magical core resonator gem. High-detail 3D render style, octane render, stylized Darksiders art style, weathered steel plates with micro-scratch details, dark leather textures, strong cyan rim light highlighting the heroic silhouette, extremely detailed, crisp edges, high contrast. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.1.2 Female Player Hero — The Aether Knightess
- **Asset ID:** `CHR_Player_Female_Base`
- **Category:** Character (Female Base Hero)
- **Visual Concept:** Heroic female warrior in a neutral 3/4 hero stance. Athletic agile build, wearing neutral dark slate-grey padded gambeson with sculpted steel breastplate trim, tapered waist, and an unlit magical core resonator gem embedded in the center chest.
- **AI Image Generation Prompt:**
  ```text
  3D digital concept art render of a female heroic dark fantasy elemental warrior heroine, stylized action RPG character design. Full-body hero shot in 3/4 standing pose on a neutral dark grey studio backdrop. Athletic feminine build, streamlined shoulders, tapered waist, wearing a dark slate-grey quilted leather gambeson with sculpted steel armor plates and modular attachment sockets on shoulders, wrist vambraces, and boots. Embedded in the center of the steel cuirass is a circular unlit magical core resonator gem. High-detail 3D render style, octane render, stylized Darksiders art style, weathered steel plates with micro-scratch details, dark leather textures, strong cyan rim light highlighting the heroic silhouette, extremely detailed, crisp edges. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.1.3 Dual-Gender Base Hero Character Sheet
- **Asset ID:** `CHR_Player_Dual_Base_Sheet`
- **Category:** Character Sheet (Dual-Gender Comparison)
- **AI Image Generation Prompt:**
  ```text
  Full-body 3D character reference sheet showcasing both male and female dark fantasy elemental warrior heroes side by side, stylized action RPG art style. Standing in neutral 3/4 hero poses on a dark neutral studio background. Male hero on left with broad shoulders and V-taper gambeson, female heroine on right with athletic tapered posture and contoured cuirass. Both wearing matching dark slate-grey leather gambeson armor with polished steel trim and central circular magical gem resonators on chestplates. Unified art style, studio key lighting, cyan rim light, high contrast depth of field, octane render. --ar 16:9 --stylize 300 --v 6.0
  ```

---

## 2.2 Standard Wave Enemies

#### 2.2.1 Lesser Void Fiend (Swarmer Enemy)
- **Asset ID:** `ENM_Void_Fiend_Swarmer`
- **Category:** Enemy (Swarmer)
- **Visual Concept:** Ferocious, low-slung four-legged shadowy creature with sharp obsidian rock carapace plates seeping deep purple void energy through jagged cracks.
- **AI Image Generation Prompt:**
  ```text
  3D concept art of a dark fantasy void swarmer beast, low-slung quadrupedal shadow creature, stylized action RPG enemy render. Isolated full-body shot on a dark neutral background, high isometric angle. Sharp angular silhouette, jagged carapace made of pitch-black obsidian stone armor plates with luminous violet void magic seeping through deep glowing cracks. A single glowing purple eye slit in its facetless helmet head. Dramatic key light, bright purple emissive bloom effect, sharp edge shadows, Unreal Engine 5 character showcase render, ultra-detailed textures. --ar 1:1 --stylize 200 --v 6.0
  ```

#### 2.2.2 Ironclad Vanguard (Brute Enemy)
- **Asset ID:** `ENM_Ironclad_Brute`
- **Category:** Enemy (Heavy Tank / Contact Damage)
- **Visual Concept:** Massive hulking armored golem knight with oversized spiked pauldrons, heavy forged cast-iron plates with rusted rivets, and a colossal iron war maul fused to its right arm.
- **AI Image Generation Prompt:**
  ```text
  3D hero render of a colossal ironclad vanguard brute golem, heavy dark fantasy knight monster, stylized top-down action RPG enemy design. Full-body standing stance, isolated on dark neutral background. Hulking asymmetrical proportions, massive spiked cast-iron pauldrons, rusted rivets, dark forged iron armor plates, glowing crimson red eye visor slits inside a sunken iron helm. A massive iron sledgehammer integrated into its right arm forearm. Rough forged iron surface textures with rust patches and pitted metal, intense red furnace glow radiating from armor gaps, volumetric atmospheric lighting, cinematic 3D digital art. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.2.3 Eldritch Stalker (Agile Wave Striker)
- **Asset ID:** `ENM_Eldritch_Stalker`
- **Category:** Enemy (Fast Striker)
- **Visual Concept:** Slender, lethal bipedal fiend formed from twisted bleached bone and crimson sinew, with elongated curved bone arm blades and a pulsating blood-magic chest orb.
- **AI Image Generation Prompt:**
  ```text
  3D digital art of a tall slender eldritch bone stalker demon, dark fantasy agile assassin creature, stylized action RPG enemy model. Full-body combat posture, isolated on dark background. Jagged curved bone scythe blades extending from forearms, exposed skeletal ribcage encasing a pulsating crimson blood-crystal core. Bleached bone textures with dried blood stains, vivid red glowing chest orb emitting volumetric light trails. Sharp clean silhouette, rim lighting, Octane render, ultra-sharp detail, dark horror fantasy aesthetic. --ar 1:1 --stylize 200 --v 6.0
  ```

---

## 2.3 12 Elemental Elite & Boss Variants

#### 2.3.1 Fire Elemental Boss — Pyre Lord
- **Asset ID:** `ENM_Boss_Fire`
- **Category:** Boss (Fire Element)
- **AI Image Generation Prompt:**
  ```text
  Full-body 3D render of a colossal fire elemental lord demon, majestic dark fantasy boss character art. Constructed of dark cooled basalt volcanic rock armor plates floating around a core of intense blazing orange lava and liquid flame. Flaming horned skull crown, floating molten shoulders, cracks radiating fierce orange light. Basalt rock texture, hyper-realistic lava bloom, dramatic embers floating around body, isolated studio lighting on dark backdrop, Unreal Engine 5 cinematic asset render. --ar 1:1 --stylize 300 --v 6.0
  ```

#### 2.3.2 Water Elemental Boss — Leviathan Sentinel
- **Asset ID:** `ENM_Boss_Water`
- **Category:** Boss (Water Element)
- **AI Image Generation Prompt:**
  ```text
  3D concept art of a majestic aquatic leviathan sentinel boss, stylized dark fantasy elemental creature. Humanoid serpent form composed of translucent swirling deep sea liquid encased in iridescent nautilus shell armor plates and aquamarine coral guards. Glowing cyan liquid core inside torso, caustic light reflections, volumetric ocean blue rim light, isolated studio background, hyper-detailed fluid dynamics and iridescent shell optics. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.3.3 Earth Elemental Boss — Stone Sentinel
- **Asset ID:** `ENM_Boss_Earth`
- **Category:** Boss (Earth Element)
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a massive granite rock behemoth elemental boss, stylized fantasy earth monster. Heavy moss-covered granite stone slabs forming armor plates, raw emerald crystal clusters protruding from spine and knees. Weathered granite stone textures, vibrant green emerald crystal glow, floating dust motes, studio lighting on dark neutral backdrop, 3D character design art. --ar 1:1 --stylize 200 --v 6.0
  ```

#### 2.3.4 Air Elemental Boss — Gale Phantom
- **Asset ID:** `ENM_Boss_Air`
- **Category:** Boss (Air Element)
- **AI Image Generation Prompt:**
  ```text
  3D render of an air cyclone phantom spirit, stylized storm elemental boss. Swirling translucent mist wind vortex lower body, floating polished chrome wind plate armor pieces, bright white whirlwind energy orb in chest. Mirrored chrome armor reflections, wispy volumetric wind trails, isolated dark backdrop, dynamic floating pose, high contrast render. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.3.5 Lightning Elemental Boss — Spark Sovereign
- **Asset ID:** `ENM_Boss_Lightning`
- **Category:** Boss (Lightning Element)
- **AI Image Generation Prompt:**
  ```text
  3D concept art of a lightning spark arch-demon, stylized electric elemental boss character. Conductive ancient bronze mechanical armor plates hovering around a blinding blue plasma orb core. Electric arc trails branching from fingers and horns, intense electric teal lighting bloom, dark metallic brass optics, isolated background render. --ar 1:1 --stylize 300 --v 6.0
  ```

#### 2.3.6 Ice Elemental Boss — Rime Colossus
- **Asset ID:** `ENM_Boss_Ice`
- **Category:** Boss (Ice Element)
- **AI Image Generation Prompt:**
  ```text
  3D digital art of a glacial ice giant colossus boss, dark fantasy frost monster. Formed from jagged translucent blue ice crystals and frosted tundra rock, white frost trim, glowing cyan ice eye slits inside a frozen crown. Subsurface scattering ice material, sharp faceted ice optics, volumetric frost mist, isolated render on dark studio backdrop. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.3.7 Light Elemental Boss — Solar Archon
- **Asset ID:** `ENM_Boss_Light`
- **Category:** Boss (Light Element)
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a solar archon angelic avatar, cosmic light boss character. Polished mirror-gold plate armor with a glowing radiant geometric sun-wheel halo floating behind its back. Blinding golden-white light core radiating through chest filigree, heroic posture, isolated dark studio background, hyper-detailed gold metallic specular highlights. --ar 1:1 --stylize 300 --v 6.0
  ```

#### 2.3.8 Void Elemental Boss — Nether Abyssal
- **Asset ID:** `ENM_Boss_Void`
- **Category:** Boss (Void Element)
- **AI Image Generation Prompt:**
  ```text
  3D concept art of a void abyssal singularity beast, cosmic darkness boss. Floating body composed of pitch-black dark matter tentacles wrapped in violent magenta void crystal armor plates. Event horizon black hole core with a bright glowing magenta accretion disk, deep violet ambient light bloom, isolated dark studio shot. --ar 1:1 --stylize 300 --v 6.0
  ```

#### 2.3.9 Toxic Elemental Boss — Bio-Venom Horror
- **Asset ID:** `ENM_Boss_Toxic`
- **Category:** Boss (Toxic Element)
- **AI Image Generation Prompt:**
  ```text
  3D render of a bio-hazard toxic slime abomination, eldritch toxic boss. Mutated insectoid chitin shell oozing glowing neon lime venom pools, acid-spitting pod glands on shoulders. Dark green chitin textures, intense neon green acid emissive bloom, glossy fluid droplets, isolated backdrop. --ar 1:1 --stylize 200 --v 6.0
  ```

#### 2.3.10 Blood Elemental Boss — Hemomancer Lord
- **Asset ID:** `ENM_Boss_Blood`
- **Category:** Boss (Blood Element)
- **AI Image Generation Prompt:**
  ```text
  3D digital hero render of a crimson hemomancer blood lord demon, gothic fantasy boss character. Dark iron plate armor stained in blood, jagged bone trim, levitating sphere of glossy liquid ruby blood suspended between clawed hands. Dark iron textures, intense blood red liquid specular highlights, dramatic red rim lighting, isolated dark background. --ar 1:1 --stylize 250 --v 6.0
  ```

#### 2.3.11 Physical Elemental Boss — Iron Tyrant
- **Asset ID:** `ENM_Boss_Physical`
- **Category:** Boss (Physical Element)
- **AI Image Generation Prompt:**
  ```text
  3D asset render of an Iron Tyrant warlord titan, heavy physical armor boss. Colossal dark steel plate armor reinforced with heavy iron rivets, battered war shield, spiked crown helm. Raw forged steel texture, combat dent scratches, dramatic grey studio key light, high contrast depth of field, isolated asset render. --ar 1:1 --stylize 200 --v 6.0
  ```

#### 2.3.12 Bleed Elemental Boss — Flesh Carver
- **Asset ID:** `ENM_Boss_Bleed`
- **Category:** Boss (Bleed Element)
- **AI Image Generation Prompt:**
  ```text
  3D concept art of a grotesque flesh carver fiend, bleed elemental boss. Jagged bone blades fused to arms, crimson flayed leather wraps, glowing red blood-gut veins running along spine. Raw flesh and obsidian bone materials, dark gothic horror render, intense crimson lighting accents, isolated background. --ar 1:1 --stylize 250 --v 6.0
  ```

---

## 3. Base-Building Structures

### 3.1 Defensive Wall (`STR_Wall`)

#### Tier 1 — Wooden Stake Masonry Wall
- **Asset ID:** `STR_Wall_T1`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a fortified stone wall segment, Tier 1 fantasy base-building structure. Rough grey masonry blocks reinforced with iron-strapped timber wooden stakes along top ridge. 3/4 isometric perspective, isolated on neutral dark studio backdrop. Weathered stone texture, dark wood grain, soft contact shadows, stylized dark fantasy 3D model style. --ar 1:1 --stylize 200 --v 6.0
  ```

#### Tier 2 — Ironclad Fortress Wall
- **Asset ID:** `STR_Wall_T2`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a heavy ironclad fortress stone wall, Tier 2 fantasy base defense structure. Heavy dark granite blocks encased in forged iron plates with spiked battlements, glowing cyan rune carved in center stone face. 3/4 isometric view, isolated background, dark iron metal textures, subtle blue magical light glow. --ar 1:1 --stylize 250 --v 6.0
  ```

#### Tier 3 — Rune-Shielded Bastion Wall
- **Asset ID:** `STR_Wall_T3`
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a legendary rune-shielded magic bastion wall, Tier 3 dark fantasy structure. Heavy obsidian stone wall wrapped in glowing magical blue barrier energy frames, silver filigree trim, carved lion head gargoyles. 3/4 isometric angle, intense cyan rune emissive bloom, cinematic studio lighting, dark backdrop. --ar 1:1 --stylize 300 --v 6.0
  ```

---

### 3.2 Economic Barracks (`STR_Barracks`)

#### Tier 1 — Scout Encampment Hut
- **Asset ID:** `STR_Barracks_T1`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a military scout encampment hut, Tier 1 fantasy economic building. Heavy canvas tent on wooden support beams, weapons rack outside, wooden gold coin chest by entrance. 3/4 isometric view, isolated backdrop, realistic cloth weave texture, weathered wood, stylized game art render. --ar 1:1 --stylize 200 --v 6.0
  ```

#### Tier 2 — Garrison Outpost Tower
- **Asset ID:** `STR_Barracks_T2`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a stone and timber garrison barracks tower, Tier 2 base building. Slate tiled roof, guild banners hanging from walls, smoking blacksmith chimney forge at side. 3/4 isometric perspective, isolated dark backdrop, detailed stone masonry and timber textures. --ar 1:1 --stylize 200 --v 6.0
  ```

#### Tier 3 — Treasury Command Citadel
- **Asset ID:** `STR_Barracks_T3`
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a grand treasury command citadel barracks, Tier 3 fantasy building. Reinforced stone fortress keep with golden eagle roof crests, gilded banners, glowing gold coin chests spilling from open stone vaults. 3/4 isometric view, metallic gold accents, polished granite, studio lighting. --ar 1:1 --stylize 250 --v 6.0
  ```

---

### 3.3 Skill Sanctuary (`STR_Skill_Sanctuary`)

#### Tier 1 — Arcane Obelisk Shrine
- **Asset ID:** `STR_Skill_Sanctuary_T1`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a floating arcane obelisk shrine, Tier 1 fantasy magic structure. Carved rune pillar levitating above a stone pedestal, concentric blue energy rings hovering around stone base. 3/4 isometric view, isolated background, dark slate stone texture, cyan emissive rune glow. --ar 1:1 --stylize 250 --v 6.0
  ```

#### Tier 2 — Grand Chrono-Shrine Monolith
- **Asset ID:** `STR_Skill_Sanctuary_T2`
- **AI Image Generation Prompt:**
  ```text
  3D hero render of an ornate celestial chrono-sanctuary shrine, Tier 2 magical structure. Dual rotating brass gear rings floating around a glowing sapphire hourglass monolith, marble stone temple steps below. 3/4 isometric angle, white marble textures, sapphire crystal light bloom, isolated dark backdrop. --ar 1:1 --stylize 300 --v 6.0
  ```

---

### 3.4 Forge & Armory (`STR_Forge_Armory`)

#### Tier 1 — Blacksmith Hearth Forge
- **Asset ID:** `STR_Forge_Armory_T1`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a medieval blacksmith hearth forge, Tier 1 base structure. Heavy stone furnace filled with glowing red embers, iron anvil with hammer, water cooling trough beside forge. 3/4 isometric view, isolated backdrop, red hot glowing coals, dark iron specular highlights. --ar 1:1 --stylize 200 --v 6.0
  ```

#### Tier 2 — Grand Volcanic Armory Foundry
- **Asset ID:** `STR_Forge_Armory_T2`
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a volcanic iron armory foundry building, Tier 2 dark fantasy structure. Molten orange lava channels flowing into giant mechanical press stamps, display rack of glowing enchanted swords. 3/4 isometric view, dark foundry iron, vivid orange lava light bloom, studio background. --ar 1:1 --stylize 250 --v 6.0
  ```

---

### 3.5 Sanctuary of Vigor (`STR_Sanctuary_Vigor`)

#### Tier 1 — Life Altar Basin
- **Asset ID:** `STR_Sanctuary_Vigor_T1`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a sacred life altar shrine, Tier 1 healing structure. Carved stone basin filled with a glowing green healing liquid pool, ancient vine plants wrapping around mossy stone pillars. 3/4 isometric view, isolated dark backdrop, mossy stone textures, green fluid light glow. --ar 1:1 --stylize 200 --v 6.0
  ```

#### Tier 2 — World Tree Monolith
- **Asset ID:** `STR_Sanctuary_Vigor_T2`
- **AI Image Generation Prompt:**
  ```text
  3D hero asset render of a towering world tree monolith sanctuary, Tier 2 base building. Glowing emerald crystal heart embedded inside an ancient petrified tree trunk, glowing green spirit motes floating around base. 3/4 isometric view, petrified bark textures, bright emerald crystal bloom, studio dark background. --ar 1:1 --stylize 250 --v 6.0
  ```

---

### 3.6 Defensive Turret Tower (`STR_Tower_Sentry`)
- **Asset ID:** `STR_Tower_Sentry`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of an automated defensive spire tower, dark fantasy defense turret. Tall stone watchtower topped with a floating brass orb weapon core with a glowing red lens eye. 3/4 isometric perspective, granite stone masonry, polished brass optics, bright red laser eye glow, isolated dark neutral background. --ar 1:1 --stylize 250 --v 6.0
  ```

---

## 4. Equipment Sets & 12 Equipment Slots

### 4.1 6 Named Equipment Sets (Dual-Gender Fitted Armor Displays)

Every equipment set includes prompts for both **Male Fitted Armor** and **Female Fitted Armor** variations to maintain complete visual parity across both hero models.

#### 4.1.1 Ashen Juggernaut Set (Fire Theme)
- **Set ID:** `SET_Ashen_Juggernaut`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Ashen Juggernaut plate armor fitted on a male warrior silhouette, stylized dark fantasy gear. Obsidian black heavy plate armor with smoldering magma cracks, massive horned volcanic helmet, flaming bull crest shield, spiked lava pauldrons over broad male shoulders and chestplate. Displayed on a male mannequin silhouette, isolated dark studio background. Obsidian stone textures, dark steel trim, intense orange lava emissive bloom, dramatic rim lighting. --ar 1:1 --stylize 300 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Ashen Juggernaut plate armor fitted on a female heroine silhouette, stylized dark fantasy gear. Obsidian black plate armor with smoldering magma cracks, contoured volcanic breastplate with tapered waist, sleek horned helmet, flaming bull crest shield, sculpted lava pauldrons. Displayed on a female mannequin silhouette, isolated dark studio backdrop, obsidian stone textures, dark steel trim, intense orange lava emissive bloom, dramatic rim lighting. --ar 1:1 --stylize 300 --v 6.0
  ```

---

#### 4.1.2 Frost-Guard Titan Set (Ice Theme)
- **Set ID:** `SET_Frost_Guard_Titan`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Frost-Guard Titan heavy plate armor fitted on a male warrior silhouette, stylized dark fantasy gear. Deep blue steel plate reinforced with translucent glacial ice crystals, broad-chested knight helm visor, massive ice-crusted tower shield, heavy white fur collar mantle over broad pauldrons. Displayed on male mannequin, isolated dark background, blue steel metallic optics, cyan frost rune light glow. --ar 1:1 --stylize 250 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Frost-Guard Titan heavy plate armor fitted on a female heroine silhouette, stylized dark fantasy gear. Deep blue steel plate reinforced with translucent glacial ice crystals, sculpted knight breastplate with fitted waist, ice-crusted tower shield, white fur collar mantle over streamlined pauldrons. Displayed on female mannequin, isolated dark background, blue steel metallic optics, cyan frost rune light glow. --ar 1:1 --stylize 250 --v 6.0
  ```

---

#### 4.1.3 Vortex Saboteur Set (Void Theme)
- **Set ID:** `SET_Vortex_Saboteur`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Vortex Saboteur shadow armor fitted on a male rogue silhouette, stylized dark fantasy gear. Dark midnight violet leather cowl with faceless void rift mask, broad obsidian shoulder blades, glowing purple event horizon chest symbol on broad cuirass, tattered shadow cape. Male mannequin display, dark background, violet void emissive bloom, dark iron accents. --ar 1:1 --stylize 250 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Vortex Saboteur shadow armor fitted on a female assassin silhouette, stylized dark fantasy gear. Dark midnight violet leather cowl with faceless void rift mask, sleek obsidian shoulder blades, glowing purple event horizon symbol on fitted leather corslet, tattered shadow cape. Female mannequin display, dark background, violet void emissive bloom, dark iron accents. --ar 1:1 --stylize 250 --v 6.0
  ```

---

#### 4.1.4 Bio-Electric Plague Mage Set (Lightning Theme)
- **Set ID:** `SET_Bio_Electric_Plague_Mage`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Bio-Electric Plague Mage gear fitted on a male mage-warrior silhouette, stylized fantasy armor suit. Weathered bronze plate armor with glass lightning capacitor tubes on back emitting electric arcs, metallic gas-mask helm, copper wire trim over broad chestplate. Male mannequin showcase, dark studio backdrop, bright electric teal lightning bloom. --ar 1:1 --stylize 300 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Bio-Electric Plague Mage gear fitted on a female mage-warrior silhouette, stylized fantasy armor suit. Weathered bronze plate armor with glass lightning capacitor tubes on back emitting electric arcs, sleek metallic gas-mask helm, copper wire trim over contoured cuirass and tapered waist. Female mannequin showcase, dark studio backdrop, bright electric teal lightning bloom. --ar 1:1 --stylize 300 --v 6.0
  ```

---

#### 4.1.5 Blood Burn Set (Bleed / Blood Theme)
- **Set ID:** `SET_Blood_Burn`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Blood Burn knight armor fitted on a male warrior silhouette, stylized hemomancer set. Crimson stained steel plate armor with jagged white bone trim, skull faceplate helm, blood gem embedded in broad breastplate, crimson spiked shield. Male mannequin display, dark backdrop, glossy red blood optics, vivid red gem glow. --ar 1:1 --stylize 250 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Blood Burn knight armor fitted on a female heroine silhouette, stylized hemomancer set. Crimson stained steel plate armor with jagged white bone trim, skull faceplate helm, blood gem embedded in contoured corslet with tapered waist, crimson spiked shield. Female mannequin display, dark backdrop, glossy red blood optics, vivid red gem glow. --ar 1:1 --stylize 250 --v 6.0
  ```

---

#### 4.1.6 Storm-Tide Siren Set (Water Theme)
- **Set ID:** `SET_Storm_Tide_Siren`

##### Male Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Storm-Tide Siren oceanic armor fitted on a male defender silhouette, stylized dark fantasy gear. Broad aquamarine scale mail armor with white pearl trim, coral crown helmet, wave-curved sea shield, bioluminescent jellyfish mantle over broad shoulders. Male mannequin display, dark background, iridescent scale optics, cyan ocean glow. --ar 1:1 --stylize 250 --v 6.0
  ```

##### Female Fitted Armor Showcase:
  ```text
  Full 3D armor set showcase of Storm-Tide Siren oceanic armor fitted on a female defender silhouette, stylized dark fantasy gear. Aquamarine scale mail armor with white pearl trim, coral crown helmet, wave-curved sea shield, bioluminescent jellyfish mantle over contoured scale cuirass and tapered waist. Female mannequin display, dark background, iridescent scale optics, cyan ocean glow. --ar 1:1 --stylize 250 --v 6.0
  ```

---

### 4.2 Individual Modular Props for 12 Equipment Slots (Dual-Gender Fitting Standard)

Equipment slot items exist in two prompt formats:
1. **Unmounted Inventory Prop (Neutral):** Standard isolated asset for UI inventory icons and world ground loot drops.
2. **Body-Fitted Modular Attachment:** Appends `{GENDER_FIT: Male Broad-Shouldered Rig | Female Contoured Rig}` for generating equipment worn directly on character models.

| Slot | Asset ID | Unmounted UI Prop Prompt | Dual-Gender Worn Attachment Modifier |
|---|---|---|---|
| **Headgear** | `EQP_Headgear_Helm` | `3D studio icon render of a stylized dark fantasy knight helm prop, forged steel with aggressive eye visor slits and unlit elemental rune slot on brow. Isolated product shot on dark grey studio background, polished steel textures. --ar 1:1` | Add `fitted on {GENDER_BASE} character head, maintaining identical visor proportion and neck ring diameter for rig alignment.` |
| **Torso** | `EQP_Torso_Cuirass` | `3D studio icon render of a fantasy steel cuirass breastplate prop, sculpted metal plate with gold filigree trim and leather side straps. Isolated on dark neutral background, high specular metallic highlights. --ar 1:1` | Add `fitted to {GENDER_BASE} torso, adapting {FIT_SPEC} while matching standard shoulder and belt anchor points.` |
| **Hands** | `EQP_Hands_Gauntlets` | `3D game icon render of a pair of heavy knight gauntlets, articulated steel finger joints with spiked knuckles. Dark iron finish, isolated on dark backdrop. --ar 1:1` | Add `fitted to {GENDER_BASE} forearms and hands, maintaining wrist joint pivot placement for animation retargeting.` |
| **Legs** | `EQP_Legs_Greaves` | `3D game asset render of armored greaves leg guards prop, stylized fantasy plate leg guards with leather buckles. Polished steel, isolated dark background. --ar 1:1` | Add `fitted to {GENDER_BASE} legs, matching thigh-to-knee length ratio and hip socket alignment.` |
| **Feet** | `EQP_Feet_Sabatons` | `3D game asset render of heavy knight sabatons footwear armor prop, stylized fantasy boots with treaded metal soles and steel toe caps. Steel and leather textures. --ar 1:1` | Add `fitted to {GENDER_BASE} feet armor sockets, keeping ankle joint height identical across rigs.` |
| **Shield** | `EQP_Shield_Kite` | `3D studio render of a stylized heraldic kite shield prop, heavy iron rim with central boss dragon crest and leather grip. Isolated dark background, weathered iron metal textures. --ar 1:1` | Universal scaling, mounted to left forearm gauntlet anchor point on both male and female character models. |
| **Ring** | `EQP_Ring_Signet` | `3D product hero shot of a fantasy signet ring prop, heavy gold band holding a glowing oval ruby elemental gem. Polished gold specular highlights, vivid red gem emissive bloom. --ar 1:1` | Universal inventory item & UI icon asset. |
| **Amulet** | `EQP_Amulet_Pendant` | `3D product hero shot of an ancient magical amulet necklace prop, silver chain supporting a floating blue crystal star medallion. Sterling silver textures, sapphire light bloom. --ar 1:1` | Universal neck attachment, resting on chestplate center of both male and female cuirass models. |
| **Cape** | `EQP_Cape_Mantle` | `3D game prop render of a tattered fantasy hero cape cloak, heavy crimson wool fabric with fur collar mantle and gold clasp. Cloth weave texture, dark backdrop. --ar 1:1` | Add `fitted across {GENDER_BASE} shoulder line, clasping over collarbone anchors.` |
| **Belt** | `EQP_Belt_Girdle` | `3D game prop render of a heavy leather war belt girdle, thick studded leather band with large brass buckle plate and potion pouch attachment. Brown leather textures. --ar 1:1` | Add `fitted around {GENDER_BASE} waistline, adapting to waist taper while preserving hip pouch attachment points.` |
| **Bracer** | `EQP_Bracer_Vambrace` | `3D game asset render of a leather and steel vambrace arm guard prop, wrapped leather straps with engraved steel guard plate. Studio dark background. --ar 1:1` | Add `fitted onto {GENDER_BASE} forearm wrist joint.` |
| **Trinket** | `EQP_Trinket_Relic` | `3D product render of an eldritch relic trinket prop, carved pocket stone orb with floating golden gyro rings and glowing purple runes. Slate stone texture, purple emissive bloom. --ar 1:1` | Universal inventory item & UI icon asset. |

---

## 5. Skill Effects, Status Effects & Proc VFX

### 5.1 Player Core Skills VFX

#### 5.1.1 Lightning Skill VFX
- **Asset ID:** `VFX_Skill_Lightning_Bolt`
- **AI Image Generation Prompt:**
  ```text
  3D visual effect asset render of a jagged lightning bolt projectile, stylized electrical magic arc. Angular electric crystal trail geometry with luminous cyan plasma aura spikes. Bright cyan emissive bloom (emissive 5.0), isolated dark studio background, game VFX sprite style. --ar 1:1 --stylize 200
  ```

#### 5.1.2 Water Skill VFX (Slow Effect)
- **Asset ID:** `VFX_Skill_Water_Orb`
- **AI Image Generation Prompt:**
  ```text
  3D visual effect render of a swirling water splash projectile sphere, ocean magic splash effect. Concentric blue fluid wave rings around a translucent blue liquid orb core. Refractive water optics, bright cyan specular highlights, isolated on dark backdrop. --ar 1:1 --stylize 200
  ```

#### 5.1.3 Earth Skill VFX
- **Asset ID:** `VFX_Skill_Earth_Spire`
- **AI Image Generation Prompt:**
  ```text
  3D game effect asset render of a sharp earth spike cluster bursting upward, stylized stone magic impact. Angular granite rock slabs with glowing yellow amber crystal veins. Rough rock textures, amber emissive bloom, isolated dark background render. --ar 1:1 --stylize 200
  ```

---

### 5.2 Status Effect Visual Overlays (5 Confirmed Effects)

| Status | Asset ID | AI Image Generation Prompt |
|---|---|---|
| **Burn** | `VFX_Status_Burn` | `3D visual effect overlay render of a swirling flame ring halo, stylized fire crown effect. Bright orange flame tongue geometry in a circular ring. Vivid orange emissive fire bloom, isolated dark studio backdrop. --ar 1:1` |
| **Poison** | `VFX_Status_Poison` | `3D visual effect render of a toxic poison gas cloud pod, floating cluster of smooth green slime bubbles and dripping acid droplets. Neon lime emissive gel optics, isolated dark backdrop. --ar 1:1` |
| **Bleed** | `VFX_Status_Bleed` | `3D visual effect asset render of dripping blood droplet meshes, crimson liquid splatters suspended in mid-air. High gloss red liquid specular highlights, dark studio background. --ar 1:1` |
| **Slow** | `VFX_Status_Slow` | `3D visual effect render of slushy ice shackles wrapping in a ring, stylized frost constraint. Translucent dull ice block geometry with frost dust, isolated dark background. --ar 1:1` |
| **Freeze** | `VFX_Status_Freeze` | `3D asset render of a jagged glacial ice crystal block prism encasing a dark silhouette. Sharp ice facets, light blue translucent crystal optics with frost highlights, dark studio backdrop. --ar 1:1` |

---

### 5.3 Set Proc Special Effects VFX

#### 5.3.1 Void Explosion (Vortex Set)
- **Asset ID:** `VFX_Proc_Void_Explosion`
- **AI Image Generation Prompt:**
  ```text
  3D game effect render of a shockwave void explosion ring and singularity dome, cosmic magic effect. Outer expanding purple shockwave ring with an inner pitch-black hole sphere core. Vivid magenta emissive energy edges, isolated dark backdrop. --ar 1:1 --stylize 250
  ```

#### 5.3.2 Chain Lightning Arc (Bio-Electric Set)
- **Asset ID:** `VFX_Proc_Chain_Lightning`
- **AI Image Generation Prompt:**
  ```text
  3D visual effect render of a horizontal electric chain spark bridge, stylized lightning arc connector. Jagged electrical arc line geometry with bright teal plasma bloom, isolated dark background render. --ar 1:1 --stylize 200
  ```

#### 5.3.3 Tidal Wave AOE (Storm-Tide Set)
- **Asset ID:** `VFX_Proc_Tidal_Wave`
- **AI Image Generation Prompt:**
  ```text
  3D game effect asset render of a 360-degree expanding tidal wave splash ring, water blast effect. Cresting ocean wave foam ring with translucent deep blue water base, sea blue emissive light bloom, dark backdrop. --ar 1:1 --stylize 200
  ```

#### 5.3.4 Execute Burst Slash (Blood Burn 6pc)
- **Asset ID:** `VFX_Proc_Execute_Slash`
- **AI Image Generation Prompt:**
  ```text
  3D visual effect render of a massive X-shaped crimson slash arc burst, stylized execute kill effect. Sharp blade slash geometry with flying crimson blood sparks, bright red emissive bloom, isolated dark studio background. --ar 1:1 --stylize 250
  ```

---

## 6. Maps, Arena Environments & Loot Pickups

### 6.1 3D Rogue-Survival Arena Map
- **Asset ID:** `ENV_Arena_Main`
- **AI Image Generation Prompt:**
  ```text
  3D environment concept art render of a dark fantasy battle arena, stylized action RPG game environment. High 3/4 top-down isometric view of a sprawling stone colosseum floor with cracked basalt paving tiles, crumbling gothic rune pillars, weathered iron braziers glowing with fire, mossy stone walls, and dark soil patches. High contrast atmospheric lighting, dark basalt stone textures, vivid brazier embers, Unreal Engine 5 level showcase render. --ar 16:9 --stylize 300 --v 6.0
  ```

### 6.2 Environmental Skybox & Atmosphere Map
- **Asset ID:** `ENV_Skybox_Cosmic_Storm`
- **AI Image Generation Prompt:**
  ```text
  Equirectangular 360 panoramic skybox texture painting of a dark fantasy cosmic storm sky. Swirling deep purple nebula rift, dark thunder clouds with electric cyan lightning strikes, distant glowing ruined dark citadel silhouette on horizon. Cinematic dramatic environmental skybox background art, hyper-detailed volumetric clouds. --ar 2:1 --stylize 250 --v 6.0
  ```

---

### 6.3 Loot Pickups & Drops

#### 6.3.1 Gold Coin Pile Pickup
- **Asset ID:** `DRO_Gold_Coins`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a small mound of shiny embossed golden coins on dark ground, loot drop prop. Sparkling golden aura glow, polished metallic gold specular highlights, isolated on dark neutral background. --ar 1:1 --stylize 200
  ```

#### 6.3.2 XP Orb / Aether Essence
- **Asset ID:** `DRO_XP_Orb`
- **AI Image Generation Prompt:**
  ```text
  3D loot item render of a floating XP essence orb drop, stylized fantasy pickup. Faceted translucent cyan crystal sphere floating over a swirling spiral energy trail, bright cyan emissive bloom, isolated dark backdrop. --ar 1:1 --stylize 200
  ```

#### 6.3.3 Equipment Drop Loot Chest / Beam Pillar
- **Asset ID:** `DRO_Loot_Chest_Rarity`
- **AI Image Generation Prompt:**
  ```text
  3D game asset render of a dark fantasy treasure chest drop emitting a vertical legendary light beam. Heavy iron-bound wooden chest slightly open, radiating a powerful upward purple S-tier light pillar. Dark wood textures, iron straps, intense purple emissive beam, isolated dark background render. --ar 1:1 --stylize 250 --v 6.0
  ```

---

## 7. Pipeline Integration & Usage Guide for AI Image Generators

### 7.1 Model Tuning Parameters & Command Reference

#### 1. Midjourney v6
- Use `--ar 1:1` for characters, props, gear, and VFX icons.
- Use `--ar 16:9` for arena environments and level visual overviews.
- Use `--stylize 200` to `--stylize 300` for rich dark fantasy stylized art emphasis.
- Append `--v 6.0` to ensure execution on Midjourney Model Version 6.

#### 2. Flux.1 (Dev / Schnell)
- Guidance Scale: `3.5` to `4.5`.
- Inference Steps: `28–50` (Dev) or `4–8` (Schnell).
- Prompt phrasing should prioritize concise descriptive visual cues over tag lists.

#### 3. Stable Diffusion XL (SDXL 1.0) & ControlNet
- **Negative Prompt Template:** `photorealism, real life photo, blurry, low resolution, extra limbs, messy background, noise, draft, out of frame, distorted geometry`.
- **ControlNet 2D-to-3D Workflow:** Input generated concept images into ControlNet (Depth or Canny processor) as reference images for 3D AI generators (Meshy, Tripo3D, Rodin) to produce clean 3D meshes matching the exact concept art silhouette.

---

### 7.2 Dual-Gender Character Switching & Item Fitting Workflow

When synthesizing visual assets for a dual-gender hero system, follow this automated 3-step image pipeline:

```mermaid
graph TD
    A["1. Base Gender Render<br>(CHR_Player_Male_Base / CHR_Player_Female_Base)"] --> B["2. Equipment Concept Generation<br>(Unmounted UI Prop Render)"]
    B --> C["3. Image-to-Image / Inpainting Retargeting"]
    C --> D["Male Fitted Mesh<br>(Broad Pauldrons / V-Taper)"]
    C --> E["Female Fitted Mesh<br>(Contoured Breastplate / Tapered Waist)"]
    D --> F["Godot 4 Rig_Male Attachment Node"]
    E --> G["Godot 4 Rig_Female Attachment Node"]
```

1. **Step 1 — Neutral Base Generation:** Generate unmounted UI item renders (`EQP_*`) first to establish the baseline material textures, color palette, and elemental emissive glow.
2. **Step 2 — Gender Fitting Retargeting:** Input the base hero model image (`CHR_Player_Male_Base` or `CHR_Player_Female_Base`) as an Image-to-Image / ControlNet depth reference in SDXL or Flux, applying the corresponding Male or Female Fitted Armor Showcase prompt.
3. **Step 3 — Godot 4 Skeleton Integration:** Export the generated concept art into 2D-to-3D image-to-mesh converters (Tripo3D / Meshy / Rodin). Ensure that the resulting 3D meshes are exported as `.glb` files with standardized bone anchor naming:
   - `Attachment_Head` (Helm)
   - `Attachment_Chest` (Cuirass)
   - `Attachment_L_Shoulder` / `Attachment_R_Shoulder` (Pauldrons)
   - `Attachment_L_Wrist` / `Attachment_R_Wrist` (Gauntlets/Bracers)
   - `Attachment_Waist` (Belt)
   - `Attachment_L_Leg` / `Attachment_R_Leg` (Greaves/Sabatons)

This workflow guarantees that every equipment piece generates matching male and female visual variations that align 100% with the game's equipment attachment nodes in Godot 4.x.
