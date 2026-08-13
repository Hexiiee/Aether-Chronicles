# AETHERFALL ASSET CONVENTIONS

Reusable conventions for AI-generated kit assets (Aetherfall prerequisite 6).
This is the *shared rules* doc: scale, proportions, materials, naming, pivots,
collision, textures, and the generator handoff for every piece class the
Aetherfall environment needs. It does **not** duplicate the tree/mountain
design — that lives in its own spec (below).

Related docs:

- `ASSET_SPEC_trees_mountains.md` (Blender workspace) — canonical TREE + MOUNTAIN
  species/silhouette spec (Pass 2). Status: **draft for approval**.
- `docs/guild_resource_zone_assets.md` (game project) — worked example of a
  completed asset pass (quarry strata wall, timber log pile) through this exact
  pipeline.
- `build_stonewarren_kit.py` (Blender workspace) — the builder that emits every
  `sw_*.glb`; `gen_*.py` scripts emit the `.tscn` scenes from those GLBs.

---

## 1. Shared rules (must match — proven by the existing kit)

| Rule | Convention |
|---|---|
| **Scale anchor** | The 1.1 m Moplet. One unit = 1 m (Y-up in-engine). Bodies/vehicles scale from it: bushes 0.6–1.2 m, trees 5–9 m, mountains 10–16 m. |
| **Build axis** | Blender Z-up build; glTF export flips to Godot Y-up automatically (the existing `build_stonewarren_kit.py` pipeline does this — never hand-flip in the .tscn). |
| **Materials** | Flat palette colors only, **no textures, no shaders**. Materials are named by **color role** so `wilds_gradient.gd`'s per-band albedo override darkens/desaturates them automatically (props under band groups get the tint for free). |
| **Palette** | Loam `#7A5C3E` · LoamDark `#5E4630` · Stone `#9C8B7A` · StoneDark `#6E635A` · Shale `#8A7A6C` · Root `#4E3826` · RootLight `#6B4E33` · Moss `#7C7A4A` · Wood `#6B4A2F` · Thatch `#B08A5A` · Ember `#E8A33D` (emissive) · Grass `#8C8A52`. |
| **Naming** | GLB: `sw_<category>_<name>.glb` (e.g. `sw_flora_grass_tuft.glb`, `sw_vertical_root_wall.glb`). Blender: one collection `A_<Name>` per asset in `stonewarren_kit.blend`. |
| **Pivots / origins** | Body origin at **ground contact** (y = 0 = the base of the piece). The generator scales/rotates for variety (`ts()` pattern) — one GLB per asset, no per-variant GLBs. |
| **Collision** | **Never baked into the GLB.** Environmental props are visual-only; real blocking comes from generator-emitted `StaticBody3D` + matching `CollisionShape3D` (terrain_pieces.py) or dedicated climb pieces (`sw_vertical_cliff_climbable` carries climb-zone logic in the scene, not the mesh). |
| **Textures / flow** | The only animated "texture" is `uv1_offset` on water materials (`WaterFlow`, `water_pieces.py`) — still no texture maps. |
| **UIDS maps** | Each `gen_*.py` keeps a `UIDS` map; a new GLB needs its uid added there (or `None` to omit the uid attribute) or the generated .tscn won't reference it. |
| **Build automation** | One `build_<asset>(col)` function per asset in `build_stonewarren_kit.py` (helpers: `mesh_obj`, `tube`, `rock`, `moss_patch`, `sweep_pts`). Exports land in `assets/stonewarren_kit/` in the Godot project. |
| **Performance** | Low-poly faceted geometry (no subdivision smoothing); silhouette-scale pieces are visual-only so draw cost is bounded; instancing/LOD is a later pass if a region exceeds ~150–200 nodes. |

---

## 2. Piece classes for Aetherfall

Status legend: **exists** (in `assets/stonewarren_kit/` today) · **spec'd**
(designed in `ASSET_SPEC_trees_mountains.md`) · **proposal** (needs a
`build_<asset>` + GLB, first real new kit work).

| Class | Asset(s) | Status | Scale / proportions | Notes |
|---|---|---|---|---|
| **MOUNTAIN** | `sw_ridge_loam`, `sw_peak_shale`, `sw_crag_root` | spec'd | 10–16 m wide ridge / jagged peak / root-crowned crag | Visual-only skyline silhouettes, band-grouped so the gradient tints them; replaces Pass-1 scaled root-wall/cliff stand-ins. Bases below y=0 or at the far horizon. |
| **CLIFF** | `sw_rock_shale_cluster_a/b`, `sw_vertical_cliff_climbable` | exists | clusters 2–4 m; climbable wall 6–8 m | Cluster pieces double as small boulders and silhouette blocks (scale up 3–5× for backdrop use). The climbable variant gets its climb-zone in the scene. |
| **TREE** | `sw_tree_burrow_oak`, `sw_tree_root_pine`, `sw_tree_ember_ash` | spec'd | 5–9 m; trunk tapers 0.25 → 0.1 m | One species per danger tier (fringe oak / mid pine / deep+ash ember-ash); silhouette + palette, no new materials. 2–3 placements per species via scale/rotation. |
| **BUSH** | `sw_flora_bush_round` | proposal | 0.6–1.2 m round clump | Root + Moss materials, flattened icosphere clump; visual-only undergrowth for mid/deep bands. Until built, reuse `sw_flora_mushroom_cluster` / grass tufts scaled up. |
| **GRASS** | `sw_flora_grass_tuft`, `sw_flora_mushroom_cluster`, `sw_flora_fallen_leaf` | exists | 0.3–0.6 m | Undergrowth detail; band-tinted by the gradient; generator-scattered in clusters, not one-per-node. |
| **WATERFALL** | none needed — `water_pieces.waterfall()` | exists (code) | configurable width × height sheet | Vertical `QuadMesh` + `WaterFlow` (downward uv scroll) + optional `CPUParticles3D` mist at the base. No GLB, no shader. |
| **RIVER** | none needed — `water_pieces.river()` | exists (code) | configurable length × width strip | Flat `PlaneMesh` + `WaterFlow`; optional shallow wade collision (top flush at surface) for real fords. Clear vs pooled-taint tints via the kit water palette. |
| **RUIN** | `sw_ruin_pillar_fallen`, `sw_ruin_wall_stub`, `sw_ruin_arch_frag` | proposal | 2–4 m fragments | Stone/StoneDark/Shale palette, broken silhouettes (angled pillar, half wall, arch remnant) for the Aetherfall ruins/village areas; visual-only + generator collision where blocking is wanted. |

---

## 3. What to build first (recommended order)

1. **Ruin set** (`sw_ruin_*`) — the only piece class with **no** existing or
   spec'd asset; villages/ruins are the Aetherfall centerpiece. Three GLBs via
   `build_ruin_pillar_fallen` / `build_ruin_wall_stub` / `build_ruin_arch_frag`
   following the builder conventions above.
2. **Bush** (`sw_flora_bush_round`) — small, cheap, completes the flora
   silhouette between grass and trees.
3. **Trees + mountains** — execute `ASSET_SPEC_trees_mountains.md` as written
   (already spec'd; generators + tests already assert the silhouette rules).

## 4. Rules of thumb for AI-assisted production

- Reuse before building: flora exists, water is code, cliffs/rocks exist,
  terrain is generated `terrain_pieces` slabs. Only MOUNTAIN/TREE/RUIN/BUSH
  need new mesh work.
- Every new GLB goes through `build_stonewarren_kit.py` → `assets/stonewarren_kit/`
  → `UIDS` map entry → `gen_*.py` placement. No hand-authored `.tscn` meshes.
- Visual-only by default; add generator collision only where gameplay demands
  blocking (walls, boulders, wadeable fords).
