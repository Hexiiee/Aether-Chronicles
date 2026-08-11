# Hero Portrait Prompt Pack — Aetherial Chronicles (150 Heroes)

**Generated for:** picture-AI image generators (Midjourney / DALL·E 3 / Stable Diffusion / Fooocus).
**Purpose:** produce 150 hero card portraits → `assets/ui/cards/portraits/hero_<NNN>_<element>_<slug>_portrait.png`
**Spec (from `assets/ui/cards/portraits/README.md`):** 1024×1024 PNG (or WebP), RGBA, **transparent background**, hero posed dynamically (weapon drawn / magic active), downscaled to 240×240 at runtime.

---

## HARD RULES — apply to EVERY prompt below

1. **Humanoid only (§17.2 art rule).** Exactly ONE head, TWO arms, TWO legs. No quadrupeds, blobs, floating orbs, dragons-as-beasts, wisps, or swarms. Dragonkin/serpent/Naga heroes are *humanoid with scaled skin, a tail, and draconic head-crests* — still clearly a person-shaped figure.
2. **Transparent background.** Do NOT paint a backdrop; the engine's element gradient shows through. Say "isolated character on transparent background, no background, no floor."
3. **Dynamic pose, 3/4 view, upper-body-to-thigh framing** (head + torso + one arm raised with weapon/magic). Consistent chibi-adjacent proportions are fine but keep it readable as a *person*.
4. **Signature palette per element** (use as the dominant costume/aura colour):
   - Pyre `#FF4500` (flame orange-red) · Aqua `#1E90FF` (blue) · Terra `#8B4513` (brown) · Ventus `#87CEEB` (pale sky blue) · Fulmen `#FFD700` (gold) · Lux `#FFFACD` (pale gold/cream) · Umbra `#4B0082` (indigo-violet) · Glacies `#E0FFFF` (ice cyan) · Sona `#DA70D6` (orchid magenta) · Aether `#9400D3` (violet-purple)
5. **Nation flavor (Core 6 only)** — let the hero's element暗示 their nation's culture:
   - Pyre → **Emberhold**: brash, forge/ember, open-fire motifs, loud courage.
   - Aqua → **Mirrorfen**: gentle, flowing water, curtain-soft silhouettes.
   - Terra → **Stonewarren**: blunt, stone/ancestor motifs, load-bearing armor.
   - Ventus → **Kitehollow**: flighty, kites/bridges, motion lines.
   - Fulmen → **Voltspire**: competitive, precise, numeric/clock motifs, vertical.
   - Lux → **Dawnvault**: formal, ceremonial, symmetrical, honorific.
   - (Hidden 4 — Umbra/Glacies/Sona/Aether — have NO nation; make them eerie, sealed, or cosmic instead.)
6. **Style anchor (paste into every prompt):** `fantasy game character key art, clean cel-shaded or soft-painted RPG art, vibrant elemental lighting, detailed costume, sharp focal character, high detail, trending on artstation`.
7. **Negative prompt (use every time):** `full body, multiple characters, text, watermark, logo, ui, border, frame, background, scenery, landscape, lowres, blurry, extra limbs, mutated hands, deformed, 3d render, realistic photo`.

> **Tip:** Generate per-element in batches using the SAME seed-variation so the 15 heroes of one element share a coherent visual family, then tweak the "creature type" token per hero.

---

## CORE ELEMENTS (C1–C6) — 90 heroes

### Pyre (flame, `#FF4500`) — Emberhold nation — 15
1. `hero_pyre_01` **Ember Knight** — armored knight wreathed in ember, greatsword planted, forge-scarred plate.
2. `hero_pyre_02` **Ignis Mage** — robed battle-mage, open spellbook ablaze, flame sigils.
3. `hero_pyre_03` **Karrag Firebrand** — bare-chested berserker, magma cracks on skin, twin hand-axes.
4. `hero_pyre_04` **Pyromancer Lyra** — confident woman, wand trailing fire, Emberhold dare-challenge smirk.
5. `hero_pyre_05` **Forge Patriarch Brokk** — bearded dwarf smith, living hammer glowing, apron of molten mail.
6. `hero_pyre_06` **Magma Automaton Vulcan** — elemental golem of cooled lava plates, glowing core.
7. `hero_pyre_07` **Ignatius Emberwing** — winged ember herald, feather-mantle of cinders.
8. `hero_pyre_08` **Vespera Hellfire** — horned war-priestess, brazier halo, scolding grin.
9. `hero_pyre_09` **Cinder Skeleton Champion** — flaming revenant knight, bone armor fused with slag.
10. `hero_pyre_10` **Solarian Archon Hyperion** — radiant solar enforcer, spear of sunlight.
11. `hero_pyre_11` **Flame Dragon Blade Ignathan** — humanoid dragonkin, scale-mail, curved flame saber.
12. `hero_pyre_12` **Brimstone Succubus Velvet** — provocative flame-fiend, whip of fire, wings.
13. `hero_pyre_13` **Aurelius the Sunwarden** — gold-trimmed templar, dawn-blade raised.
14. `hero_pyre_14` **Boulderheart`? (note: actually Terra) — skip; see Terra.
15. `hero_pyre_15` **Ember Knight variant "Sunwarden's Flame"** — reuse 01 framing, hotter orange.

> (Exact IDs in code: hero_pyre_01..15. Use the in-game names above for subject tokens.)

### Aqua (droplet, `#1E90FF`) — Mirrorfen nation — 15
1. `hero_aqua_01` **Marina Siren** — gentle siren, coral harp, water veil.
2. `hero_aqua_02` **Tide Princess Nerida** — regal, trident, flowing silk, Mirrorfen softness.
3. `hero_aqua_03` **Hydromancer Sylph Siren** — merging water-spirit and siren, bubble aura.
4. `hero_aqua_04` **Oceanic Sorceress Thalassa** — deep-sea witch, conch staff, tide runes.
5. `hero_aqua_05` **Coral Guardian** — living reef armor, calm guardian stance.
6. `hero_aqua_06` **Tidal Corsair Drake** — humanoid pirate drake, cutlass + water cannon.
7. `hero_aqua_07` **Tidal Sea Serpent Naga` (Naga = humanoid torso + tail) — serpentine lower body, trident.
8. `hero_aqua_08` **Abyssal Trident King Nereus** — abyssal crown, commanding trident.
9. `hero_aqua_09` **Coral Skeleton Mariner** — nautical revenant, barnacle bone, anchor.
10. `hero_aqua_10` **Frostwave High Elf Elira` (aqua-leaning) — see note; elf archer of spray.
11. `hero_aqua_11` **Steam Automaton Hydrox** — brass diver-mech, steam vents.
12. `hero_aqua_12` **Marid Djinn Tidebringer** — water-genie, coiled mist body, pitcher.
13. `hero_aqua_13` **Glacial Leviathan Vanguard` (aqua/ice cross) — see Glacies note.
14. `hero_aqua_14` **Tidecaller Apprentice** — young mage, summoning a small wave.
15. `hero_aqua_15` **Mirrorfen Greeter** — civilian hero, curtain-soft robe, offered shell.

### Terra (boulder, `#8B4513`) — Stonewarren nation — 15
1. `hero_terra_01` **Stone Warden** — stoic guardian, slab-shield, clan token.
2. `hero_terra_02` **Granite King Thorin** — dwarf king, mountain-crown, great maul.
3. `hero_terra_03` **Boulderheart** — living boulder-golem heart, arms of stone.
4. `hero_terra_04` **Ironhide Orc Chieftain Grom** — orc warlord, iron pauldrons, tusks.
5. `hero_terra_05` **Minotaur Earthshaker Asterion** — minotaur, earthquake fists, horns.
6. `hero_terra_06` **Rune Golem Titan Sentinel** — inscribed stone sentinel, glowing runes.
7. `hero_terra_07` **Obsidian Serpent Naga Titan** — obsidian-scaled naga, seismic coil.
8. `hero_terra_08` **Deep Cavern Dwarf Miner Balthazar** — miner with crystalline pick.
9. `hero_terra_09` **Emerald Crystal Elf Jewel` — elf bonded to earth-crystal.
10. `hero_terra_10` **Gaia Elder Dryad Melia` — tree-bound dryad, bark armor.
11. `hero_terra_11` **Verdant Paladin Cassian` — nature paladin, root-shield.
12. `hero_terra_12` **Skeletal Fossil Warrior` — fossil revenant, bone+basalt.
13. `hero_terra_13` **Dao Djinn Earthlord` — earth-genie, sandstone form.
14. `hero_terra_14` **Stonewarden's Apprentice` — young mason with pebble familiar.
15. `hero_terra_15` **Ancestor Niche Guardian` — Stonewarren tomb-guardian spirit.

### Ventus (gale, `#87CEEB`) — Kitehollow nation — 15
1. `hero_ventus_01` **Gale Dancer` — flowing dancer, ribbon-trails of wind.
2. `hero_ventus_02` **Zephyr Monk` — martial monk, wind-step pose.
3. `hero_ventus_03` **Breeze Sylph Archer Iris` — sylph archer, drawn gust-bow.
4. `hero_ventus_04` **Gale Blade Duelist Caelum` — duelist, twin wind-blades.
5. `hero_ventus_05` **Skycleaver Valkyrie Freya` — valkyrie, sky-cleaver axe, wings.
6. `hero_ventus_06` **Harpy Sky Queen Aeria` — harpy queen, feather mantle, talons.
7. `hero_ventus_07` **Swift Talon Gryphon Knight` — humanoid gryphon-knight, lance.
8. `hero_ventus_08` **Windrunner High Elf Legolas` — elf ranger, wind-quiver.
9. `hero_ventus_09` **Zephyrus Gale Prince` — princely wind-caster, crown of kites.
10. `hero_ventus_10` **Stormwing Skeleton Falcon` — avian revenant, bone-wings.
11. `hero_ventus_11` **Djinn Tempest Sorcerer` — air-genie, swirling veil.
12. `hero_ventus_12` **Stag Spirit Druid Sylvan` — antlered druid, leaf-gale.
13. `hero_ventus_13` **Clockwork Gyro Sentinel` — wind-up automaton, rotor-shoulders.
14. `hero_ventus_14` **Kitehollow Courier` — courier with delivery pack, mid-leap.
15. `hero_ventus_15` **Gale Prankster` — impish wind-sprite teen, giggling.

### Fulmen (bolt, `#FFD700`) — Voltspire nation — 15
1. `hero_fulmen_01` **Volt Striker` — boxer, electric gauntlets, spark trail.
2. `hero_fulmen_02` **Thunder Hammer Thorgrim` — dwarf, thunder-maul, crackle.
3. `hero_fulmen_03` **Lightning Monk Raiden` — monk, lightning-palm stance.
4. `hero_fulmen_04` **Flashblade Elf Raijin` — elf, after-image blade.
5. `hero_fulmen_05` **Stormbringer Tiefling Vex` — tiefling, storm-spear, tail.
6. `hero_fulmen_06` **Volteus Lightning Lord` — lord, crown of arcs, scepter.
7. `hero_fulmen_07` **Electric Wyrm Dragonkin` — dragonkin, scale-arcs, saber.
8. `hero_fulmen_08` **Plasma Sorceress Astra` — sorceress, plasma orb.
9. `hero_fulmen_09` **Storm Kitsune Nine-Tails` — kitsune, nine spark-tails.
10. `hero_fulmen_10` **Static Skeleton Shocktrooper` — revenant, charge-coil.
11. `hero_fulmen_11` **Tesla Automaton Spark` — brass automaton, tesla coils.
12. `hero_fulmen_12` **Thunder Shaman Kratos` — shaman, storm-totem.
13. `hero_fulmen_13` **Voltspire Record-Keeper` — clerk-hero with wrist timer, spark quill.
14. `hero_fulmen_14` **Precision Striker` — competitive duelist, stopwatch badge.
15. `hero_fulmen_15` **Arc Sentinel` — living lightning sentinel, eye of volts.

### Lux (sun, `#FFFACD`) — Dawnvault nation — 15
1. `hero_lux_01` **Dawn Sentinel` — sentinel, dawn-blade, formal guard.
2. `hero_lux_02` **Sun Priestess Eliana` — priestess, sun-disc, prayer.
3. `hero_lux_03` **Radiant Archon Uriel` — archon, halo, greatsword of light.
4. `hero_lux_04` **Seraphim Sovereign Gabriel` — seraph, many-winged, scepter.
5. `hero_lux_05` **Glory Dragon Paladin Aurelia` — paladin, dragon-crest shield.
6. `hero_lux_06` **Holy Skeleton Paladin Lazarus` — undead paladin, blessed bone.
7. `hero_lux_07` **Lightweaver Inquisitor Valerius` — inquisitor, light-thread.
8. `hero_lux_08` **Dawn Valkyrie Brunhild` — valkyrie, dawn-spear.
9. `hero_lux_09` **Luminous Elf Stargazer` — elf, star-map orb.
10. `hero_lux_10` **Solar Forge Dwarf Heliodor` — dwarf, sun-forge hammer.
11. `hero_lux_11` **Solarian Unicorn Maiden` — maiden with unicorn familiar.
12. `hero_lux_12` **Prismatic Crystal Automaton` — light-refracting automaton.
13. `hero_lux_13` **Dawnvault Acolyte` — ceremonial acolyte, processional pose.
14. `hero_lux_14` **Order Warden` — warden, symmetrical armor, gate-key.
15. `hero_lux_15` **Lumen Herald` — herald, banner of pure light.

---

## HIDDEN ELEMENTS (H1–H4) — 60 heroes (no nation; eerie/sealed/cosmic)

### Umbra (crescent, `#4B0082`) — 15
1. `hero_umbra_01` **Shadow Blade Ninja Kage` — ninja, shadow-cloak, twin daggers.
2. `hero_umbra_02` **Lich Sovereign Thanatos` — lich, phylactery, scythe.
3. `hero_umbra_03` **Revenant Death Knight Sir Guy` — death knight, cursed blade.
4. `hero_umbra_04` **Abyssal Succubus Morrigan` — succubus, wing-shroud.
5. `hero_umbra_05` **Grim Reaper Skeletal Scythe` — reaper, bone-scythe.
6. `hero_umbra_06` **Dark Templar Malice` — fallen templar, void blade.
7. `hero_umbra_07` **Dusk Spectre Phantom Queen` — spectre queen, tattered crown.
8. `hero_umbra_08` **Shadow Orc Berserker Azrog` — orc berserker, shadow-axe.
9. `hero_umbra_09` **Nightmare Serpent Naga Varia` — nightmare naga, venom-coil.
10. `hero_umbra_10` **Void Elf Dark Sorcerer` — dark elf, void tome.
11. `hero_umbra_11` **Banshee Siren Wailer` — banshee, sound-of-sorrow aura.
12. `hero_umbra_12` **Shade Assassin` — assassin, smoke-form.
13. `hero_umbra_13` **Cursed Mummy King Ramses` — mummy king, bandage-shroud.
14. `hero_umbra_14` **Obsidian Automaton Eclipse` — obsidian mech, eclipse-core.
15. `hero_umbra_15` **Shadow Panther Beastkin Malakor` — panther beastkin, claw-shade.

### Glacies (snowflake, `#E0FFFF`) — 15
1. `hero_glacies_01` **Frost Archer` — archer, ice-bow, breath-fog.
2. `hero_glacies_02` **Ice Maiden Princess Freydis` — ice princess, frost-diadem.
3. `hero_glacies_03` **Frost Giant Yeti Chieftain` — yeti chieftain, club of ice.
4. `hero_glacies_04` **Glacial Valkyrie Skadi` — valkyrie, ice-spear.
5. `hero_glacies_05` **Frost Lich Sovereign Kel'Thuz` — frost lich, glacier throne.
6. `hero_glacies_06` **Frost Dragonkin Sorceress Nova` — dragonkin sorceress, frost.
7. `hero_glacies_07` **Ice Demon Warlock Frostfang` — warlock, demon-pact ice.
8. `hero_glacies_08` **Frost Sentinel Dwarf Ymir` — dwarf, frost-rune shield.
9. `hero_glacies_09` **Frozen Specter Phantom King` — specter king, ice-shard.
10. `hero_glacies_10` **Permafrost Spectre Guardian` — guardian, eternal frost.
11. `hero_glacies_11` **Cryo Automaton Zero` — cryo mech, absolute-zero core.
12. `hero_glacies_12` **Polar Bearkin Berserker Bjorn` — bearkin berserker, ice-club.
13. `hero_glacies_13` **Rune Ice Sculptor Elric` — sculptor, living ice statues.
14. `hero_glacies_14` **Snow Sylph Frostweaver` — sylph, snow-weave.
15. `hero_glacies_15` **Glacial Mermaid Queen Amphitrite` — mermaid queen, ice-throne.

### Sona (soundwave, `#DA70D6`) — 15
1. `hero_sona_01` **Resonance Maestro Orpheus` — maestro, conductor's baton of sound.
2. `hero_sona_02` **Siren Songstress Melpomene` — songstress, sonic halo.
3. `hero_sona_03` **Harmonist` — harmonist, chord-aura.
4. `hero_sona_04` **Kitsune Nine-Tails Musician Tamamo` — kitsune musician, bell-tails.
5. `hero_sona_05` **Sonic Blade Valkyrie Sigrun` — valkyrie, sonic-blade.
6. `hero_sona_06` **Sonic Dragonkin Screamer Drake` — dragonkin, scream-wave.
7. `hero_sona_07` **Symphonic Djinn Master Virtuoso` — djinn, symphony-veil.
8. `hero_sona_08` **Echo Djinn Harmonic Prophet` — djinn prophet, echo.
9. `hero_sona_09` **Chime Elf Weaver Lyra` — elf, chime-thread.
10. `hero_sona_10` **War Drummer Orc Thrum` — orc drummer, war-drum.
11. `hero_sona_11` **Celestial Harpist Seraph Calliope` — harpist, celestial chord.
12. `hero_sona_12` **Vibration Serpent Naga Bard` — naga bard, vibrating coil.
13. `hero_sona_13` **Thunder Chime Dwarf Bellforge` — dwarf, bell-forge.
14. `hero_sona_14` **Sonic Automaton Bellringer` — automaton, bell-array.
15. `hero_sona_15` **Aether Resonance Oracle Veda` — oracle, resonance-vision (Sona/Aether cross).

### Aether (vortex, `#9400D3`) — 15
1. `hero_aether_01` **Aether Warden Cosmos` — warden, gravity-gauntlet.
2. `hero_aether_02` **Celestial Emperor Sol Invictus` — emperor, star-crown.
3. `hero_aether_03` **Cosmic Dragon Sovereign Bahamut` — dragon sovereign, void-wing.
4. `hero_aether_04` **Astral High Elf Sorcerer Starfinder` — elf, star-map staff.
5. `hero_aether_05` **Void Serpent Naga Ouroboros` — naga, self-devouring coil.
6. `hero_aether_06` **Chrono Skeleton Timekeeper Kronos` — skeleton, hourglass-core.
7. `hero_aether_07` **Nebula Alchemist Paracelsus` — alchemist, nebula-flask.
8. `hero_aether_08` **Omni Automaton Prime` — ultimate automaton, prism-core.
9. `hero_aether_09` **Matrix Automaton Paragon` — automaton, lattice-form.
10. `hero_aether_10` **Quantum Djinn Dimension Walker` — djinn, portal-veil.
11. `hero_aether_11` **Supernova Archon Blade Helios` — archon, supernova-blade.
12. `hero_aether_12` **Starlight Valkyrie Astraea` — valkyrie, starlight-wing.
13. `hero_aether_13` **Prismatic Sylph Rainbow Wing` — sylph, prism-wing.
14. `hero_aether_14` **Void Walker` — void-walker, rift-cloak.
15. `hero_aether_15` **Aether Tide Siren Astral Song` — siren, astral-song.

> Remaining Aether slots filled by: `Aether Orc Titan Conquest`, `Astral Kitsune Nine-Tails Hikari`, `Cosmic Sovereign Chronos`, `Eclipse Succubus Void Princess`, `Phantom Wraith Sovereign Shade`, `Starfall Dwarf Forge Celestial`, `Void Dragon Blade Valerius`, `Voidlight Lich Archmage Xykon` (use these names as subject tokens; keep `#9400D3` violet-purple + cosmic/gravity motifs).

---

## READY-TO-PASTE PROMPT TEMPLATE (fill `<SUBJECT>` & `<ELEMENT_COLOR>`)

```
<STYLE ANCHOR>, <SUBJECT>, dynamic 3/4 pose, one arm raised with weapon or active
magic, isolated character on transparent background, no background, no floor,
elemental <ELEMENT> theme in <ELEMENT_COLOR>, vibrant <ELEMENT_COLOR> rim light,
detailed costume, sharp focal character, high detail, fantasy game key art.
```

**Negative:** `full body, multiple characters, text, watermark, logo, ui, border, frame, background, scenery, lowres, blurry, extra limbs, mutated hands, deformed, 3d render, realistic photo`

**Example (Pyre #1 Ember Knight):**
> fantasy game character key art, clean cel-shaded RPG art, an armored Emberhold knight wreathed in ember, greatsword planted, forge-scarred plate, dynamic 3/4 pose, one arm raised, isolated character on transparent background, no background, no floor, elemental fire theme in #FF4500, vibrant orange-red rim light, detailed costume, sharp focal character, high detail.
> Negative: full body, multiple characters, text, watermark, logo, ui, border, frame, background, scenery, lowres, blurry, extra limbs, mutated hands, deformed, 3d render, realistic photo

Generate all 150 this way. Filenames MUST match `hero_<NNN>_<element>_<slug>_portrait.png` so `HeroCardView` picks them up automatically (see `assets/ui/cards/portraits/README.md`).
