# Guild Resource Zone — Flagged Asset Spec

Scope: the **two new assets** flagged during the Guild Resource Zone
environment pass (quarry-and-grove redesign). Both are *future* builds —
the pass shipped without them using existing kit pieces as stand-ins.
This spec exists so the eventual build matches `build_stonewarren_kit.py`
conventions exactly (Blender, Z-up, flat-color palette, `rock()`/`box()`/
`mesh_obj()` primitives, GLB Y-up export).

Conventions reference: `build_stonewarren_kit.py` — palette `PAL`,
`col()`/`make_mat()`/`new_col()`/`mesh_obj()`/`box()`/`rock()` helpers,
the `ASSETS` manifest list, and the per-asset `build_*` function shape.

---

## 1. `sw_quarry_strata_wall.glb` — quarry face / strata wall

**Why.** The redesign reuses `sw_vertical_cliff_climbable` (a 9 m
climbable cliff) as the quarry face. It works but reads as *cliff*, not
*excavated strata* — no bench lines, no exposed layers, no worked faces.
The dedicated wall is the honest version.

**Design** (kit-feasible replacement already in scene: `QuarryFace` node
at `(46, 0, 10)`, rot −90°).

- **Footprint**: a long low wall, not a tall cliff — the quarry is a
  *cut*, not a precipice. Suggest **14 m wide × 4.5 m tall × 2.5 m
  deep**, resting at y=0, so a 1.10 m protagonist stands dwarfed next
  to it but can see over into the pit.
- **Strata benches**: 2–3 horizontal ledge steps (like the cliff's
  `Ledge*` boxes but wider and flatter — ~0.35 m tread, 1.2 m rise),
  giving the "worked face" silhouette. Each bench in `ShaleDark`; the
  bench faces themselves in `Shale`.
- **Layer striping**: the front face should read as horizontal strata —
  3 alternating material bands (`Shale` / `ShaleDark` / `Shale`) with
  slight per-band depth jitter (±0.05 m), so it looks layered, not
  striped flat.
- **Worked corner blocks**: one end (or both) gets a few inset
  rectangular block faces (`ShaleDark`, 0.8 × 0.5 m, inset 0.12 m) —
  the "cut stone" tell that this is excavated, not natural.
- **Base talus**: 3–4 small `rock()` pieces (mat `ShaleDark`, size
  ~0.5–0.7 m) dumped at the base, mat `ShaleDark`, matching the
  `QuarryRubble*` clusters already in the scene.
- **Moss**: one or two `moss_patch()` at the top lip (`Moss`, squash
  ~0.16), so it still belongs to the Stonewarren kit, not a sterile
  mine.
- **Collision**: full static box along the wall (the scene adds the
  StaticBody3D, same as `GroundCollision` — the GLB itself carries no
  collision, consistent with the kit).
- **Tri budget**: ~800–1,200 tris (the climbable cliff is ~1,100).

**Manifest entry** (append to `ASSETS`):
```python
("A_QuarryStrataWall", "sw_quarry_strata_wall.glb", build_quarry_strata_wall),
```
Function `build_quarry_strata_wall(col)` follows the `build_cliff(col)`
shape (face grid + back slab + side fans + benches), reusing
`mesh_obj`/`box`/`rock`/`moss_patch`.

**Scene swap** (later): replace `QuarryFace` instance in
`gen_guild_resource_zone.py` `QUARRY` with the new asset, drop the
rubble-only base clusters by one, keep the two `QuarryLamp*` posts.

---

## 2. `sw_timber_log_pile.glb` — timber log pile

**Why.** Timber nodes are re-tinted `CylinderMesh` trunks with a root
cluster base + grass skirt. It reads as "tree" but not as *harvested
timber*. A small stacked-log pile gives the grove its "worked timber"
identity.

**Design** (kit-feasible replacement already in scene: the `TimberNode*`
root-base + grass-skirt combos).

- **Footprint**: compact **2.6 m × 1.8 m × 0.9 m** pile — 4 logs wide,
  2 deep, 2 stacked.
- **Logs**: `tube()` segments, radius 0.16–0.2 m, length 1.4–1.8 m,
  mat `Wood` (kit `Wood` `#6B4A2F`) with **one log per visible face**
  in `Root` (`#4E3826`) for bark contrast — no end-grain caps needed
  (flat ends read fine at this scale, consistent with the kit's flat
  shading).
- **Stack pattern**: bottom layer 4 logs (axis-aligned, slight random
  yaw ±6°), second layer 3 logs rotated ~90° on top (the classic
  crib stack), cap with 2 shorter logs. Ends roughly aligned ±0.1 m so
  it reads as a stack, not a scatter.
- **Moss**: one small `moss_patch()` (`Moss`, squash 0.12) tucked
  between bottom logs — "cut and left to season."
- **Collision**: none needed if the pile is low and sits beside the
  path; if it must block, scene-side StaticBody3D box (kit GLBs carry
  no collision).
- **Tri budget**: ~500–700 tris.

**Manifest entry**:
```python
("A_TimberLogPile", "sw_timber_log_pile.glb", build_timber_log_pile),
```

**Scene swap** (later): in `gen_guild_resource_zone.py`, instance the
pile beside each `TimberNode*` (offset ~1.2 m) and keep the root-base +
grass skirt as the undergrowth skirt.

---

## Out of scope (recap)

- Real canopy trees (flagged with the tree-variety pass) — the grove's
  trunk-cylinders stay until then.
- Walk-on-top stepping stones + climb-over gate trigger (separate
  fast-follows, tracked elsewhere).
- Nothing in this spec touches `guild_resource_node.gd`,
  `dig_harvest_handler`, `GuildData.resources`, or any harvest/build
  logic — both assets are purely visual kit additions.
