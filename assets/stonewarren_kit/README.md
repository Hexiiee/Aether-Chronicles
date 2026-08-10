# Stonewarren Environment Kit

Low-poly 3D environment assets for the Stonewarren (Terra) region. Built for the
HD-2D 2.5D look: real 3D environments with flat sprite characters on top, so
silhouettes are readable and colors stay flat/warm so sprites pop.

**Scale rule:** the protagonist is **1.10 m** tall in-engine. Every prop here is
oversized so ordinary elements (roots, rocks, grass, mushrooms) loom over the
character — that's what makes a small handcrafted zone feel vast. All assets are
authored at that scale; place them with their base at y = 0.

## Files (16 GLBs, ~4,100 tris total, 440 KB)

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
| `sw_lamp_post.glb` | Stone post with a hanging reliquary-style lantern (amber emissive core). |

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

## Notes
- All assets are Z-up authored; GLBs export glTF Y-up and stand upright in Godot.
- Re-import: drop files into `assets/stonewarren_kit/` and let the editor import
  (verified by `res://tests/test_stonewarren_kit.gd`).
- Sources: `build_stonewarren_kit.py` + `stonewarren_kit.blend` live in the
  Blender workspace; re-run `blender --background --python build_stonewarren_kit.py`
  then copy the GLBs here.
