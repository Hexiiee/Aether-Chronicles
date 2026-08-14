# WORLD VISUAL AUDIT — ALL 3D REGIONS vs THE AETHERFALL BENCHMARK

**DATE:** 2026-08-14
**BASELINE:** GAME `a71f2b1` · BLENDER `7f8be8f` · regression 119 suites / 7,453 assertions / 0 fail / 0 timeout
**STATUS:** Audit + planning only. No environment was modified by this pass.

---

## 1. COMPLETE 3D REGION INVENTORY

| Region | Zone scene | Env scene | Generator | Kit | Kind | Weather | Audio bed | DiveGate → | Roamers |
|---|---|---|---|---|---|---|---|---|---|
| Stonewarren (hub) | stonewarren_hub.tscn | stonewarren_env.tscn | gen_env_scene.py | base | NATION safe | SUNNY+RAIN | safe_stonewarren | — (safe) | 0 |
| Voltspire (nation) | voltspire_hub.tscn | *(none — bare shell)* | — | — | NATION safe | default | safe_voltspire | — | 0 |
| Hollow Wilds | hollow_wilds.tscn | hollow_wilds_env.tscn | gen_hollow_wilds_scene.py | base | WILDS t2 | SUNNY+RAIN | wilds (shared) | delve_grassland | 5+ |
| Ash Reaches | ash_reaches.tscn | ash_reaches_env.tscn | gen_hollow_wilds_scene.py (param) | base | WILDS t3 | SUNNY+RAIN | ash | delve_snow | 5+ |
| Root Fen | root_fen.tscn | root_fen_env.tscn | gen_hollow_wilds_scene.py (param) | base | WILDS t2 | SUNNY+RAIN | fen | **delve_snow (shared!)** | 5+ |
| Aetherfall | aetherfall.tscn | aetherfall_env.tscn | gen_aetherfall_scene.py | base+ae+variety | WILDS t2 | SUNNY+RAIN | aetherfall | delve_aetherfall | 5 |
| Warden's Hold | wardens_hold_interior.tscn | in-scene | — | base | DUNGEON safe | default | safe (shared) | — | 0 |
| Delve Grassland | delve_grassland.tscn | delve_grassland_env.tscn | gen_delve_biomes.py | base | delve layer | SUNNY+RAIN | delve_grass | — | encounters |
| Delve Snow | delve_snow.tscn | delve_snow_env.tscn | gen_delve_biomes.py | base | delve layer | SUNNY+SNOW | delve_snow | — | encounters |
| Delve Aetherfall | delve_aetherfall.tscn | delve_aetherfall_env.tscn | gen_delve_biomes.py | base+ae | delve layer | SUNNY+RAIN | delve_aether | — | encounters |
| Guild Resource Zone | guild_resource_zone.tscn | in-scene | gen_guild_resource_zone.py | base | special map | default | safe | — | 0 |
| Guild District | guild_district_world.tscn | in-scene | — | base | special map | default | safe | — | 0 |

**Quantitative snapshot (env scenes):**

| Region | nodes | uniq GLBs | ground tiles | rock/walls | vegetation | trees | particles |
|---|---|---|---|---|---|---|---|
| Aetherfall | 459 | 33 | — (sculpted) | 22 static | 54 grass / 39 bush / 31 mush | 5 species | 6 |
| Hollow Wilds | 774 | 11 | 399 | 131 | 28 | **0** | 0 |
| Ash Reaches | 773 | 11 | 399 | 133 | 28 | **0** | 0 |
| Root Fen | 781 | 11 | 399 | 131 | 28 | **0** | 0 |
| Stonewarren hub | 290 | 19 | 90 | 20 | 18 grass / 7 mush | **0** | 0 |
| Delve Grassland | 69 | 7 | 54 | 2 | 9 | 0 | 0 |
| Delve Snow | 66 | 7 | 54 | 6 | 2 | 0 | 0 |
| Delve Aetherfall | 87 | 5 (+glow/crystal/water) | 54 | 2 | 6 roots | 0 | 0 |

---

## 2. THE AETHERFALL VISUAL STANDARD (extracted principles — reusable, not assets)

1. **Foreground/midground/background** in every major view (framing rocks + trees + horizon).
2. **Terrain variety** — sculpted slabs, ramps, stairs, cliffs, shelves, valley walls (never one flat floor).
3. **Vegetation density** — high but readable (459 nodes; undergrowth at every tree base).
4. **Ecological clustering** — dense cores, thinning edges, river banks, ruin overgrowth; never uniform scatter.
5. **Landmark hierarchy** — one primary (Aetherfall), several secondary (Great Oak, mountains, ruin), many micro.
6. **Path framing** — tree/rock pairs at bends; corridor stays clear; no UI arrows.
7. **Environmental storytelling** — camp, fallen statue, ruin overgrowth, cave traces; no text.
8. **Micro-discoveries** — mushroom circle, carved rock, strange flowers; sparse and intentional.
9. **Scenic viewpoints** — ≥3 authored places where the player naturally stops.
10. **Sub-zone transitions** — gradual ecological change (forest → meadow → river → basin → mountain approach).
11. **Atmospheric depth** — mist particles, far silhouettes, fog.
12. **Weather presentation** — shared WeatherManager; the environment must read in every state.
13. **Lighting composition** — warm/cool contrast, gradient darkening.
14. **Material consistency** — one palette family, shared across regions.
15. **Asset scale contrast** — landmark-scale pieces (1.8–2.6×) vs path-scale.
16. **Readability** — clear route, landmarks silhouetted, no visual noise.
17. **Exploration density** — a discovery or view change every 30–60 s.

---

## 3. REGION SCORES (0–5; 5 = Aetherfall reference)

| Dimension | Aeth | Hub | Hollow | Ash | Fen | DvGrass | DvSnow | DvAeth |
|---|---|---|---|---|---|---|---|---|
| Terrain | 4 | 3 | 3 | 3 | 3 | 1 | 1 | 1 |
| Vegetation | 5 | 2 | 1 | 1 | 1 | 2 | 1 | 2 |
| Asset variety | 5 | 3 | 1 | 1 | 1 | 1 | 1 | 3 |
| Landmarks | 5 | 3 | 2 | 2 | 2 | 0 | 0 | 1 |
| Path design | 4 | 3 | 1 | 1 | 1 | 0 | 0 | 1 |
| Foreground depth | 4 | 2 | 1 | 1 | 1 | 1 | 1 | 2 |
| Midground depth | 4 | 3 | 2 | 2 | 2 | 1 | 1 | 2 |
| Background depth | 4 | 2 | 1 | 1 | 1 | 0 | 0 | 1 |
| Storytelling | 4 | 3 | 1 | 1 | 1 | 0 | 0 | 1 |
| Micro-discoveries | 4 | 2 | 1 | 1 | 1 | 1 | 1 | 2 |
| Scenic viewpoints | 4 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| Weather presentation | 3 | 2 | 2 | 2 | 2 | 2 | 3 | 2 |
| Lighting | 4 | 3 | 2 | 2 | 2 | 2 | 2 | 3 |
| Atmosphere | 4 | 2 | 1 | 1 | 1 | 0 | 1 | 2 |
| Exploration density | 5 | 2 | 1 | 1 | 1 | 1 | 1 | 2 |
| Region identity | 4 | 4 | 3 | 3 | 3 | 2 | 3 | 3 |
| Delve connection | 4 | 0 | 2 | 1 | 1 | n/a | n/a | n/a |
| **AVERAGE** | **4.2** | **2.5** | **1.6** | **1.5** | **1.5** | **0.9** | **0.9** | **1.8** |

*Warden's Hold, Voltspire shell, Guild zones are special/interior maps — not scored against the open-world bar.*

---

## 4–10. RANKINGS

- **Strongest:** Aetherfall (4.2). **Second:** Stonewarren hub (2.5).
- **Weakest:** Delve Grassland & Delve Snow (0.9, tied).
- **Most repetitive:** Hollow Wilds / Ash Reaches / Root Fen — same generator, same 11 GLBs, same flat radial field; only tints/water differ.
- **Flattest:** the delve biomes (flat tinted fields, no ceiling, no relief) and the wilds (flat tile grids).
- **Weakest landmarks:** delve biomes (none at all).
- **Weakest storytelling:** delve biomes; the wilds' scar lore is only implied.
- **Weakest Delve relationship:** Root Fen → delve_snow and Ash Reaches → delve_snow — a volcanic zone and a mire both dive into a *frozen* underlayer with no geographic logic; the fen's roots and the ash's strata are unrepresented.

---

## 11–15. GAP ANALYSIS

**Asset variety gaps (true geometric variety, not scale/rotation):**
- Wilds + hub: **zero trees**; no bushes, no flowers, no standing stones. One grass tuft, one mushroom cluster, two shale rocks carry all three zones.
- Volcanic identity: no ash/ember vegetation or magma rock (ember_vent is the only ash prop).
- Mire identity: no reeds, no swamp trees, no submerged-root props.
- Underground: one mushroom cluster and two shale rocks for all biomes; no fungi variety, no ice/crystal pillar for snow, no tunnel/ceiling pieces (tunnel_straight exists but is unused in delve biomes).

**Terrain gaps:**
- Wilds: flat radial tile grids — no internal elevation, no ridges, no ravines, no interior cliffs (only the boundary walls are vertical).
- Delve: completely flat fields; no chambers, no walls, no vertical shafts.
- Hub: no elevation variety.

**Path/exploration gaps:** wilds have no authored paths (implicit ring-walking); delve biomes have none at all; only Aetherfall has a designed route hierarchy (main/secondary/secret).

**Weather presentation gaps:** ash_reaches has no ash/ember presentation; root_fen has no mist; delve biomes have no atmospheric reaction; no region besides Aetherfall has authored weather-composition (silhouettes, mist, water response).

**Delve visual gaps:** grassland/snow biomes are tinted empty fields (no water despite the documented "spring"/"frozen pool", no ceiling, no landmarks, no encounter staging); the ash→snow / fen→snow routing is geographically incoherent; underground scenic composition does not exist.

---

## 16. REUSABLE WORLD-BUILDING TOOLS (already proven in Aetherfall)

1. Ecological cluster scatter (dense core / thinning edge / river-bank rules) → extract to a shared `ecology.py` with density-by-zone.
2. Path framing pairs (tree/rock flanks at bends).
3. Landmark framing (pool-lip rocks, flanking trees).
4. Horizon silhouette generation (`tp.silhouette` — already shared; wilds/hub should use it beyond the boundary walls).
5. Mist / particle presets (CPUParticles3D fog, drift sparkles).
6. Generator-emitted flower/stem system (sub-resource based, tintable — used for meadow + aether flowers).
7. DiveGate → underlayer mirror pattern (surface feature → delve feature mapping).

---

## 17. TREE-LIFE TECHNICAL PLAN (planning only — not implemented)

- **Goal:** gentle leaf/branch sway + weather reaction across all tree species with ONE shared approach, no per-tree rigs or animation players.
- **Technical approach:** a single shared vertex-displacement **ShaderMaterial** family (one shader file; per-species instance = albedo + wind uniforms). Displacement weighted by vertex height (canopy sway > trunk), driven by `TIME`, with uniforms `wind_strength` / `wind_frequency`.
- **Compatibility:** current trees are flat-color StandardMaterial3D with band-gradient per-instance overrides. The shader must preserve the flat palette and accept the gradient tint (pass the tint as an instance uniform or bake per-species albedo + a global darkening uniform) so the wilds gradient still darkens distant trees.
- **Performance:** vertex-shader cost is negligible at 124–268 tris/tree and shared materials keep draw calls flat.
- **Weather interaction:** WeatherManager raises `wind_strength` and lowers `wind_frequency` under RAIN (and wetter ambience), reduces sway under SNOW (cold stillness), keeps a calm default under SUNNY. No new weather states.
- **Blender requirements:** none — the mesh is unchanged; the height-weighting works on any current tree GLB.
- **Regions benefiting most:** all outdoor regions (wilds, Aetherfall, hub), then delve biomes (slow drift, not wind).

---

## 18. DELVE VISUAL-VARIETY PLAN (planning only — not implemented)

- **Visual language per biome** (identity, not tint-only):
  - *Grassland:* living soil — roots, glowing fungi, buried stone, warm light; surface trees → root ceiling.
  - *Snow:* still pale ice — crystalline rock, ice pillars, quiet blue-white light; frozen water.
  - *Aetherfall:* (already the strongest) root/ruin mirror — keep, deepen chambers.
  - *Future Ash delve:* strata walls + ember veins (volcanic logic).
- **Surface→delve geography rule:** every surface feature mirrors underground (trees→roots, river→under-river, ruin→buried foundation, shrine→crystal veins). Aetherfall already demonstrates this; the wilds should follow (scar→buried scar, fen→submerged roots).
- **Modular needs (small batch):** underground tunnel/chamber pieces (reuse `sw_tunnel_straight`), a root-ceiling kit, glow-fungi variety, ice pillar (snow), crystal cluster master GLB (currently generated shards).
- **Reusable tools:** delve chamber generator (walls + ceiling + props), glow-orb emitter (exists), crystal scatter (exists).
- **Encounter staging:** encounter pockets marked visually (glow rings / disturbed soil / rustling roots) so eruptions are anticipated, not teleported.
- **Scenic composition underground:** a central chamber landmark, under-river crossings, one "root cathedral" moment per biome.

---

## 19. PRIORITIZED UPGRADE ROADMAP (impact vs cost)

| # | Task | Regions | Impact | Cost | Why |
|---|---|---|---|---|---|
| 1 | **Wilds forest pass** — 2–3 wilds tree masters (twisted wild oak / ash-bare tree / fen weeping-root tree) + bush + undergrowth, ecological scatter via shared generator | Hollow, Ash, Fen | **High** | Med | Biggest gap: 28 veg instances, 0 trees, 3 repetitive zones fixed by ONE generator change |
| 2 | **Delve biome composition** — chamber walls/ceiling, fungi/crystal props, water (grassland spring, snow frozen pool), per-biome ambience | DvGrass, DvSnow | **High** | Low-Med | The weakest visuals in the game; no new GLBs strictly required (reuse tunnel/root/rock + emitter) |
| 3 | **Delve routing identity** — dedicated ash/fen underlayers (or at minimum a fen-root delve); fix ash→snow / fen→snow incoherence | Ash, Fen | Med | Med | The signature Delve system currently violates its own geographic logic |
| 4 | **Wilds atmosphere** — mist particles + far silhouettes + fog per zone (copy Aetherfall mist + tp.silhouette) | Hollow, Ash, Fen | Med | Low | Cheap depth: the zones currently have zero atmosphere |
| 5 | **Tree-life pass** (Section 17 shader wind) | all outdoor | Med | Med | The next Aetherfall polish item; cross-region payoff |
| 6 | **Hub vegetation + atmosphere** — trees around the settlement, mist, distant silhouettes | Stonewarren | Low-Med | Low | Hub is architecture-strong, nature-weak |
| 7 | **Wilds path authoring** — band transitions read as routes | Hollow, Ash, Fen | Med | Med | Turns ring-walking into exploration |

## 20. RECOMMENDED FIRST IMPLEMENTATION TASK

**Task 1 — Wilds forest pass** (per roadmap #1): add a small wilds tree family + undergrowth to the three zones through `gen_hollow_wilds_scene.py` with ecological clustering (denser near the Deep ring, sparser at the fringes), reusing the Aetherfall scatter pattern. One generator change upgrades three regions and directly attacks the "most repetitive / weakest vegetation" findings, before any delve or tree-life work.

*Do not begin Task 1 automatically — this document is the audit deliverable.*
