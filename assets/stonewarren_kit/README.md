# Stonewarren Environment Kit

Low-poly 3D environment assets for the Stonewarren (Terra) region. Built for the
HD-2D 2.5D look: real 3D environments with flat sprite characters on top, so
silhouettes are readable and colors stay flat/warm so sprites pop.

**Scale rule:** the protagonist is **1.10 m** tall in-engine. Every prop here is
oversized so ordinary elements (roots, rocks, grass, mushrooms) loom over the
character — that's what makes a small handcrafted zone feel vast. All assets are
authored at that scale; place them with their base at y = 0.

## Files (33 GLBs in assets/stonewarren_kit/)

### Terrain
| File | Notes |
|---|---|
| `sw_terrain_loam_6x6.glb` | 6×6 m ground tile, gentle undulation, sunk pebbles, small tufts. Edges sit at y=0 so tiles meet. |
| `sw_rock_shale_cluster_a.glb` | 4 scattered shale rocks (1.2–2.0 m). |
| `sw_rock_shale_cluster_b.glb` | 4 rocks incl. a flat-top **step rock** (usable as a low climb). |

### Vertical traversal (Wall-Delve support)
| File | Notes |
|---|---|
| `sw_vertical_cliff_climbable.glb` | 9 m shale cliff, 4 protruding ledge handholds every 1.8 m, flat top landing. |
| `sw_vertical_root_wall.glb` | 7.4 m tangled root wall, 8 grip-knots as climb holds. |

### Root-Weave
| File | Notes |
|---|---|
| `sw_root_weave_arch.glb` | 5.8 m grand arch of interwoven roots (≈4.6 m clearance) — a natural gate. |
| `sw_root_weave_cluster.glb` | 3 m tangled root ball erupting from a mound. |

### Building kit (Stonewarren burrow architecture)
| File | Notes |
|---|---|
| `sw_burrow_door_arch.glb` | Stone arch, **1.1×1.35 m opening** — a threshold the 1.1 m creature ducks into. Keystone + recessed surround + dark interior. |
| `sw_burrow_door_plank.glb` | Round-topped wooden plank door with straps + ring handle; fits the arch. |
| `sw_tunnel_straight.glb` | 3 m arched tunnel segment (2.2 m wide, 2.35 m tall), stone ribs inside. |
| `sw_tunnel_corner.glb` | 90° arched corner, same cross-section. |
| `sw_warren_hut.glb` | Communal round hut: 12-sided stone wall, wooden door, 2 glowing round windows, thatch dome, chimney. |
| `sw_warren_hall.glb` | **Warren Hall** — the clan's great hall landmark (Phase 3, Option B): root-braced stone dome 5.8 m wide × 5.3 m tall, 6 root ribs + stone apex ring, two ring courses, a grand 1.9×2.85 m stone arch door, 4 ringed round windows with Ember glow, moss base. Sealed — **no interior, no NPC, no dialogue**; the grand door anchors the reserved `Interactable` slot (`gen_env_scene.py` → `Interactables/WarrenHallSlot`, `[E] Enter the Warren Hall`) that later content wires up. |
| `sw_guild_shrine.glb` | **Guild Portal Shrine** — the visual home for the hub's existing `GuildPortal` node (scripts/world/guild_portal.gd). A low stone-and-root **archway shrine**: twisted Root columns rise from stone jambs into a root-arch crown + stone keystone, a dark recessed portal disc (Ember-rimmed — the portal is weekend-gated) sits in the opening where the `GuildPortal` node lives, with hanging Ember root-lanterns and a moss base. The portal's scene-load logic is untouched — this is the shell. ~4.5 m wide × 3 m deep × 5 m tall; opening ~2.4 m for the 1.1 m Aetherling. Built by `build_guild_shrine.py` + `blender_guild_shrine.blend` (Blender workspace). |
| `sw_market_square.glb` | **Market / Gathering Square** — the settlement's social town center (separate prop, does NOT replace any other building). An open **packed-earth plaza** (Loam/LoamDark worn rings) ringed by three small **market stalls** (Wood counter + Root posts + Wood awning + WoodDark crates, reusing the trading-post language at smaller scale), two **root-wood benches**, four **hanging Ember lantern posts** (Root cages + Ember cores), and a central **ancestor-niche monument** (Stone base/shaft/cap + Ember niche + Root frame + moss). Moss scattered on the plaza edge. ~12 m diameter; reads as the hub's gathering space. Built by `build_market_square.py` + `blender_market_square.blend` (Blender workspace). |
| `sw_forge_hall.glb` | **Forge Hall** — a purposeful clan working hall (separate building, distinct from the Trading Post and Stronghold). Low, wide **stacked grey-shale courses**; a stone **chimney with a smoke crown** (RootLight wisp); a glowing **Ember forge-mouth** (dark arched recess + Ember disc + StoneDark hearth + anvil block) on the front; a **root-beam pitched roof** (eave/ridge beams + Root/RootLight rafters + Wood boards); two **exterior ancestor-niche alcoves** (arched DoorDark recesses + Ember + Root frames); warm Ember lanterns either side of the mouth; moss base. ~8.2 m wide × 7.3 m deep × 8.3 m tall (with chimney). Built by `build_forge_hall.py` + `blender_forge_hall.blend` (Blender workspace). |
| `sw_trade_post.glb` | **Stonewarren Trading Post** — a frontier market building (separate civilian prop, does NOT replace the Warren Hall or Stone Stronghold). Low, wide stacked grey-shale wall courses; an open-fronted stall with a **Wood** counter and a **Wood/WoodDark** awning roof pitched over the market face; **twisted Root/RootLight beams** (posts + front/back rafters) support the awning. Wares sit on external **Wood** shelves and **WoodDark** crates with StoneDark goods. Warm **Ember** lantern under the awning, an Ember **glow windows** on the back wall, and a hanging **WoodDark** sign bearing a simple carved Ember **symbol** (no readable text) on Root straps. Moss at the base. Muted earthy palette (Stone/Shale/Root/Wood/Moss/LoamDark/Ember). ~7.4 m wide × 8.2 m deep (awning reach) × 3.8 m tall — reads humble beside the 1.1 m Aetherling. Open-fronted sealed structure; a reserved `Interactables/TradePostSlot` hook can later wire a vendor. Built by `build_trade_post.py` + `blender_trade_post.blend` (Blender workspace). |
| `sw_stone_stronghold.glb` | **Stone Stronghold (castle)** — the First Nation's frontier *main hall*, built large like a castle (separate asset from Warren Hall, from the `Stone_stronghold_building_.jpeg` + `Fortified_stone_and_root_castle_.jpeg` concept refs). Now a genuinely **enclosed, enterable** shell: the four corner towers + two gatehouse towers are linked by **solid Stone curtain walls** (4.2 m, crenellated, including wall segments filling the gaps between all six towers on the +Y front line) so there is a contained interior volume. The **central Warden's Hold keep** sits on a raised stone dais inside: enclosed stacked-stone walls to a cornice, a **root-column gate** (two twisted Root columns to a crown knot), and a **SOLID woven root roof** — a dark-earth deck (no gap to sky) overlaid with a peaked ridge, eaves, rafters, crossing + diagonal root weavers and knots, with warm Ember glow set into wall windows. The **gatehouse** holds an actual **WOODEN DOOR**: a solid front wall spans between the two gate towers (broken only by the door opening), with a wooden double-door, a stone lintel beam, twisted root-columns framing the opening, warm Ember lanterns either side, moss softening the stone edges, and a hanging carved-symbol sign (no text). Muted earthy palette (Stone/Shale/Root/RootLight/Wood/WoodDark/Moss/LoamDark/DoorDark/Ember), flat-shaded. ~18.8 m wide × 14 m deep × 11 m tall; reads vast beside the 1.1 m Aetherling. **The front door is LIVE**: `gen_env_scene.py` DOOR_GATES wires `Interactables/StrongholdGate` (`[E] Enter the Stone Stronghold`, `wilds_gate` script, `target_region = "wardens_hold_interior"`) straight into the Warden's Hold interior Built by `build_stone_stronghold.py` + `blender_stone_stronghold.blend` (Blender workspace). |
| `sw_hold_interior.glb` | **Warden's Hold interior** - the great hall INSIDE the Stone Stronghold (`wardens_hold_interior` region, `scenes/world/wardens_hold_interior.tscn`). Stone floor (top at y=0), four walls with the real door opening on the +Z (Godot) face matching the exterior door, stone jambs + lintel + ajar wood door panels, a root-lattice roof (LoamDark ceiling + Root/RootLight beams), a two-step Shale **warden's dais** at the far end where Warden Cinder (the StonewarrenElder quest hub) stands, three **ancestor niches** with Ember candles in the back wall, two **Ember braziers**, and four hanging Ember root-lanterns. ~17 m wide x 12 m deep x 5.3 m tall, ~454 tris. The quest Elder moved IN here from the hub - single source of truth. Built by `build_hold_interior.py` + `blender_hold_interior.blend` (Blender workspace). |
| `sw_lamp_post.glb` | Stone post with a hanging reliquary-style lantern (amber emissive core). |
| `sw_ember_vent.glb` | **Ember Vent** — the zone's Vigor recharge point: a ~2 m stone ring of loam-fired blocks cradling a molten **Ember** pool, rim keystones, floating ember motes, grounded pebbles. Sits at y=0 with the pool at waist height; paired with the `EmberVent` Area3D (`scripts/world/ember_vent.gd`), which handles the recharge gameplay, rising plume and glow. |

### Hub intent (Phase 2 layout)
The `gen_env_scene.py` generator places 9 vents — at every cliff climb base
(NW, NE, E, W, S, S2), the plaza, the clay patch and the tunnel mouth — so
every route has a refill stop.

### Hub intent (Phase 3 — Warren Hall)
`sw_warren_hall.glb` stands at `(8.5, 0, -19)` east of the north gate, grand
door facing the plaza — the settlement's great-hall landmark realizing the
Stonewarren "deep tunnel-halls" architecture (GAME_DESIGN_SUMMARY §13.5). It
is deliberately **landmark-only**: sealed collision (no interior), no NPC, no
dialogue. The reserved interact slot (see the asset row) is the hook for the
future interior / quest work — connect to `WarrenHallSlot.interacted` or swap
the node for a dedicated script when that content ships.

### Giant flora (scale-flexing props)
| File | Notes |
|---|---|
| `sw_flora_grass_tuft.glb` | 2.6 m grass tuft — reads as a bush to the protagonist. |
| `sw_flora_mushroom_cluster.glb` | 3 mushrooms up to 2.4 m with amber glow dots. |
| `sw_flora_fallen_leaf.glb` | 5 m fallen leaf (folded spine) — a natural bridge/cover. |

## Palette (flat colors, no textures)
Loam `#7A5C3E` · LoamDark `#5E4630` · Stone `#9C8B7A` · StoneDark `#6E635A` ·
Shale `#8A7A6C` · Root `#4E3826` · RootLight `#6B4E33` · Moss `#7C7A4A` ·
Wood `#6B4A2F` · Thatch `#B08A5A` · Ember `#E8A33D` (emissive) · Grass `#8C8A52`.

Materials are named by color role (e.g. `Stone`, `Root`, `Ember`) so a palette
swap in-engine (StandardMaterial3D albedo overrides) re-tints the whole kit.

## Hollow Wilds (the first hunting ground)
The Hollow Wilds (`scenes/world/hollow_wilds.tscn` + `hollow_wilds_env.tscn`)
is the walkable hostile zone surrounding Stonewarren — the first real
MapSystem `HUNTING_GROUND` scene, using **this kit only**, pushed darker/wilder.
Two more zones use the same generator and system: the **Ash Reaches**
(`ash_reaches.tscn`, tier 3, entered through the wilds' BreachScar) and the
**Root Fen** (`root_fen.tscn`, tier 2, entered through the wilds' west
fringe) — see the ZONES config in the generator; each zone is a config dict,
never a copy-pasted file, so fixes to the shared layout apply everywhere.
- Generated by `gen_hollow_wilds_scene.py` (Blender workspace, `ZONES`
  config) into a RADIAL ring — four directional fringes (N/S/E/W, one per
  hub gate) → Mid ring → Deep ring → the central BreachScar eye (dying
  Ember vent).
  `scripts/world/wilds_gradient.gd` darkens each band per-instance
  (LoamDark/ShaleDark/near-black Root tones) so the same palette escalates
  toward the center — no new art style, no new GLBs.
- Obstacles & water: a tainted watercourse (inline PlaneMesh, no GLB) runs
  from the south fringe spring through the Mid ring to a solid corrupted pool
  in the Deep ring — the gradient darkens each water segment with its band.
  The pool is crossed by a weave-through stepping-stone ford; fallen
  root-logs (kit root clusters pitched flat) and scaled shale boulders add
  real StaticBody3D collision for cover / patrol-blocking.
- Boundary: root walls (N/S) + climbable cliffs (E/W); `wilds_gate.gd`
  Interactables at all four walls swap regions
  (`WorldManager.enter_region("hollow_wilds")` from any Stonewarren wall,
  landing in the matching fringe; return gates sit in each fringe).
- Enemies: `feral_roamer.gd` patrols FeralData from `data/ferals/` and hands
  off to the delve demo's exact combat path (combat_arena + EnemyLevelScaler —
  wilds band caps at 250 vs Stonewarren's 100).

## Notes
- All assets are Z-up authored; GLBs export glTF Y-up and stand upright in Godot.
- Re-import: drop files into `assets/stonewarren_kit/` and let the editor import
  (verified by `res://tests/test_stonewarren_kit.gd`).
- Sources: `build_stonewarren_kit.py` + `stonewarren_kit.blend` live in the
  Blender workspace; `sw_ember_vent.glb` is built by `build_ember_vent.py` +
  `ember_vent.blend`. Re-run `blender --background --python build_<name>.py`
  then copy the GLBs here.

## Aetherling protagonist (3D model)
`data/assets/aetherling/aetherling.glb` is the 3D protagonist that replaces the
2D billboard (and the male/female concept split) with ONE customizable model —
the same soft chibi Aetherling that walks the Stonewarren loam tiles.
- Decimated from the Meshy sculpt to 55,000 tris; 1.10 m tall, feet on Y = 0
  (glTF Y-up), so it drops onto the kit tiles like any kit asset.
- Rigged with the game's cutout bone names (body/head/eyes/ear_l+r/arm_l+r/
  leg_l+r/foot_l+r/tail); ships **13 clips** covering the protagonist's full
  action set. **Loops:** `idle` (its own loop), `walk`, `run`, `delve`, `climb`
  (hand-over-hand wall-delve), `scared`, `emote_happy` (bounce + wave).
  **One-shots (auto-return to idle via `play_action()`):** `jump`, `attack`
  (a defensive swat/ward — Aetherlings can't fight directly), `skill_cast`
  (Reliquary Lantern summon raise), `hurt` (recoil), `death` (crumple),
  `emote_surprised` (back-jump shock). walk/delve/scared are adapted from the
  Moplet presets with the ear-curl tracks dropped (the Aetherling rig has no
  curl bones). The Godot-side controller (`aetherling_protagonist_25d.gd`,
  `use_3d_model` toggle) drives the same clip names the 2D billboard path uses,
  re-authoring the per-bone tracks at load because the glTF export only keeps
  body/arm tracks.
- TF2-style paint zones named after the 2D rig's wardrobe pieces — body, head,
  ear_l/r, arm_l/r, eyes, tail — plus the forehead sigil and cheek blush, each
  an independent material slot (`Mat_Ae_*`). Face zones are probed at build
  time: raised geometry becomes a mesh split, shallow detail becomes a decal
  color layer; both tint like the flat pieces in the 2D rig.
- Source: `build_aetherling.py` + `aetherling.blend` in the Blender workspace;
  rebuild with `blender --background --python build_aetherling.py` and copy
  the GLB here.
- In-engine: the Aetherling controller (`aetherling_protagonist_25d.gd`) has a
  **`use_3d_model` toggle (default off)** that swaps the 2D billboard/Skeleton2D
  rig for this GLB at runtime — same idle/walk/run/delve/scared/climb/
  emote_happy clip names plus the `play_action()` one-shots, rotation-based
  left/right facing (never negative scale), and wardrobe colours
  routed via `set_part_modulate()` → `Mat_Ae_*` with per-instance material
  duplication so tints never bleed between Aetherlings. Verified by
  `res://tests/test_aetherling_3d_model.gd`.

## Feral Roamer (enemy creature)
`feral_roamer.glb` is the true-3D body for the Hollow Wilds' first open-world
enemy (`feral_roamer.gd`) — replacing the placeholder primitive creature with a
real animated quadruped. It lives in this kit folder (not `data/assets/`) because
the wilds and its biome scenes only use this kit's assets.
- Low-poly quarry quadruped, **393 tris**, feet on Y = 0 (glTF Y-up), ~0.88 m
  tall at the spine tips and ~1.2 m long — hunched and wide so the 1.1 m
  Aetherling towers over it. Faces **glTF −Z** (matches `feral_roamer._face()`
  yaw, same as the old placeholder eyes).
- Rigged with a **12-bone** skeleton (`body_bone` root → head/jaw/arm_l+r/
  foot_l+r/leg_l+r/hfoot_l+r/tail) and ships **6 clips**: **loops** `idle`,
  `walk`, `run`; **one-shots** `attack` (phased lunge+snap per the combat
  animation timing doc), `hurt` (recoil), `death` (crumple). Every bone is
  keyed in every clip (the aetherling's export once dropped bone tracks — this
  build exports with force-sampling + NLA strips so the GLB carries all 12
  bones × TRS per clip; verified by `verify_feral_roamer.py`).
- Palette is the kit's flat roles with a creature suffix: `Mat_Fr_Body` (Root),
  `Mat_Fr_Under` (LoamDark), `Mat_Fr_Spine` (StoneDark quills), `Mat_Fr_Claw`,
  `Mat_Fr_Maw`/`Mat_Fr_Fang`, `Mat_Fr_Eyes` (Ember, emissive). `feral_roamer.gd`
  element-tints Body darkened 0.25 + Spine darkened 0.45 per feral, with
  per-instance material duplication so two roamers never bleed into each other.
- In-engine: `feral_roamer.gd` instantiates the GLB under `Model`, drives
  idle/walk/run from the movement state (patrol → walk, chase → run, pause →
  idle), and exposes `play_action(&"attack"/"hurt"/"death")` one-shots that
  auto-return to idle on finish.
- Source: `build_feral_roamer.py` + `feral_roamer.blend` in the Blender
  workspace; rebuild with `blender --background --python build_feral_roamer.py`
  and copy the GLB here.

## Kin NPC (shared Aetherling body)
`sw_kin_npc.glb` is the true-3D body for EVERY Kin NPC (The Six Kin, Phase 3 /
2026-08 NPC-animation slice) — Warden Cinder's Elder, Rill the Mirrorfen trader,
Wisp the Kitehollow scout, and any future nation NPC. It replaces the static
procedural billboard with a rigged, animated 1.10 m Aetherling so hub/interior
dialogue reads as alive. The `Npc25D` class (scripts/entities/npc_25d.gd) swaps
renderers at runtime (`use_3d_model`, default ON): the billboard stays hidden,
never freed, so the species-height contract (1.10 m) survives both paths.
- Chibi Aetherling cut-out, **236 tris**, feet on Y = 0 (glTF Y-up), ~1.09 m
  tall — the same proportions and silhouette as the protagonist but no
  wardrobe (nation palettes are tints, not texture packs). Faces **glTF −Z**.
- Rigged with an **11-bone** skeleton (`body_bone` root → head/ear_l+r/arm_l+r/
  leg_l+r/foot_l+r/tail) and ships **4 clips**: **loops** `idle` (2.0 s),
  `talk` (2.0 s); **one-shots** `happy` (1.4 s quest accept/reward bounce),
  `wave` (1.4 s greeting). `_LOOP_CLIPS` in Npc25D marks the loops; one-shots
  auto-return to idle on finish via `play_action()`.
- Palette is the kit's flat roles: `Mat_Kin_Body` (Loam), `Mat_Kin_Ear`
  (Root), `Mat_Kin_Eye`, `Mat_Kin_Sigil` (the nation element colour — never
  authored, read through the AccessibilityManager palette). `Npc25D` duplicates
  all four per instance and routes `set_part_modulate()` slots to the right
  zones, so two NPCs can never bleed tints into each other.
- EXPORT QUIRK (verified): the Blender 5.2 glTF exporter collapses every
  quaternion rotation channel to 2 static rest keys regardless of export config
  (raw, force-sampled, or NLA strips). The GLB ships as a rest-pose + timing
  source; `Npc25D._rebuild_glb_clips()` re-authors ALL bone tracks on load from
  the same keyframe math as `build_kin_npc.py`. Verified by
  `verify_kin_npc.py` (Blender workspace) + `tests/test_kin_npc_3d.gd`.
- In-engine: `Npc25D.speak()`/`stop_speaking()` drive the talk loop around
  dialogue; `emote_happy()` fires on First Roamer accept/reward;
  `face_direction()` yaws the model (never negative scale) toward the player on
  approach — wired in `wardens_hold_interior.gd` (Elder) and
  `stonewarren_hub.gd` (trader/scout). `StonewarrenElder` forwards the verbs to
  its Npc25D child.
- Source: `build_kin_npc.py` + `sw_kin_npc.blend` in the Blender workspace;
  rebuild with `blender --background --python build_kin_npc.py` and copy the
  GLB here.
