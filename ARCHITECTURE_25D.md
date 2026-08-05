# ARCHITECTURE_25D — 2.5D Character & Rendering Architecture

This document describes the 2.5D rendering architecture for *Aetherial Chronicles*
after **Phase A**. It is the contract for every billboarded character in the game
(the Aetherling protagonist, combat units, and any future NPC/enemy).

Phase A is **low-risk infrastructure**: it does not change game design, combat
math, networking, or persistence. It only changes *how 2.5D characters are drawn*
so every future character system is built on one correct foundation.

---

## 1. Goals (why this exists)

The original 2.5D code copy-pasted sprite setup into each entity and got several
things wrong:

- `pixel_size` was a hand-typed magic number that made the "tiny chibi" Moplet
  render **3.28 m tall** (3× too big) because it ignored the source art's canvas
  resolution.
- Sprites used `Sprite3D` (no animation); there was no shared animation pipeline.
- `modulate` (tint / flash / fade) silently did nothing once a `material_override`
  was assigned, because `Sprite3D` stops applying it.
- The Delve toggle was broken (held-key re-trigger + wrong button node paths +
  Space double-toggle via focused buttons).
- Character PNGs were imported with auto-3D compression + no mipmaps.

Phase A replaces all of that with one base class, one shader, one scaling model,
and one input scheme.

---

## 2. The Character25D base class  *(deliverable 1)*

`scripts/entities/character_25d.gd` — `extends CharacterBody3D`.

Every 2.5D character extends this instead of re-implementing sprite logic:

- Owns the `AnimatedSprite3D` child (named `Sprite`).
- Derives `pixel_size` from a real **world height** (see §4).
- Applies **alpha-cut** rendering (see §5) and the **shared shader** (see §6).
- Exposes a shader-driven effect API: `sprite_modulate`, `flash_amount`,
  `flash_color`, `tint_color`, `tint_amount`, `dissolve`, `ambient_lift`.

Subclasses:
- `Unit25D` (`scripts/entities/unit_25d.gd`) — combat hero/enemy.
- `AetherlingProtagonist25D` (`scripts/entities/aetherling_protagonist_25d.gd`) —
  the Moplet.

---

## 3. AnimatedSprite3D migration  *(deliverable 2)*

`Sprite3D` → `AnimatedSprite3D` everywhere a character is drawn.

- `Unit25D` builds its art as a real 2-frame `SpriteFrames` idle animation from
  `PlaceholderSpriteGenerator.create_hero_frames() / create_monster_frames()`
  (procedural, binary-alpha, mipmapped). The idle "bob" is a genuine second
  frame, not a scripted tween.
- `AetherlingProtagonist25D` uses two authored `SpriteFrames` resources
  (`data/assets/aetherling/moplet_male_frames.tres`, `..._female_frames.tres`),
  each with `idle / walk / delve / scared` animations wired to the eight source
  PNGs.
- `Character25D` pushes the **current frame texture** to the shader on
  `frame_changed` / `animation_changed` (a `material_override` does not forward
  it automatically).

Because the frame texture is re-pushed every frame change, the shared shader
always samples the correct pose without manual texture swapping in entity code.

---

## 4. Proper `pixel_size` scaling  *(deliverable 3)*

`pixel_size` is **never hand-authored**. It is derived from a physical height:

```
pixels_per_meter = opaque_height_px(reference_animation) / world_height
pixel_size       = 1.0 / pixels_per_meter
```

- `opaque_height_px` is the height of the texture's **non-transparent bounding
  box** (`Image.get_used_rect()`), not the canvas height, so transparent padding
  cannot shrink the character.
- `world_height` is the physical height in metres of the reference pose
  (Moplet idle = `1.10 m`; combat hero = `1.8 m`; enemy = `2.1 m`).
- **Ground alignment**: the sprite's local Y is computed so the *bottom of the
  opaque pixels* lands on `ground_offset` (0 = body origin). This replaces the
  old per-stance magic numbers like `sprite.position.y = 0.85`.
- **Per-animation overrides** (`animation_heights`) exist for source art that is
  cropped per pose (the Moplet's `walk`/`scared`/`delve` are different-resolution
  crops). Each such animation is sized against its own opaque height.

Measured result (before → after):
| Subject | before `world_h` | after `world_h` |
|---|---|---|
| Moplet (surface) | 3.280 m (broken) | 1.100 m |
| Moplet (delve)   | 2.480 m (broken) | 0.850 m |
| Combat hero      | invisible (tex_h=0) | 2.133 m |
| Combat enemy     | invisible (tex_h=0) | 2.422 m |

---

## 5. Alpha-cut rendering  *(deliverable 4)*

Characters render with **alpha-cut (alpha-scissor)** so they join the opaque
queue and **write depth**:

- `SpriteBase3D.ALPHA_CUT_DISCARD` + the shader's `ALPHA_SCISSOR_THRESHOLD`.
- The shipped character art has **fully binary alpha** (measured: 0.0% partial-
  alpha pixels across all 8 Moplet PNGs), so `alpha_scissor = 0.5` is **lossless** —
  no fringe, no bleed.
- Depth writes mean sprite-vs-sprite and sprite-vs-geometry intersections resolve
  per-pixel through the depth buffer instead of through unstable transparency
  sorting.
- Fades use a `dissolve` parameter (bottom-up erosion) rather than alpha blend,
  because blending is disabled in the opaque queue. Eroding from the feet upward
  reads as the character sinking into the earth — fitting for the Delve theme.

---

## 6. Shared character shader  *(deliverable 5)*

`shaders/character_25d.gdshader` — one shader for every character.

Assigning a `material_override` bypasses everything `Sprite3D` would normally do,
so the shader re-implements, and `Character25D` owns, the contract:

| Sprite3D feature | Shader equivalent |
|---|---|
| `texture` / frame | `albedo_texture` uniform (pushed per frame) |
| `billboard` | `billboard_y` + in-shader Y-billboard vertex block |
| `alpha_cut` | `alpha_scissor` + `ALPHA_SCISSOR_THRESHOLD` |
| `modulate` | `modulate_color` uniform |
| `shaded` | always lit; `ambient_lift` keeps sprites readable in dark scenes |

Effects available to all characters: `flash` (hit flash), `tint` (element tint),
`dissolve` (defeat), `sprite_modulate` (heal flash, etc.). The material is
per-instance (never shared), so a hit flash on one unit cannot bleed into another.

---

## 7. Texture import fixes  *(deliverable 6)*

The 8 Moplet character PNGs (`data/assets/aetherling/*.png`) were re-imported with:

- `compress/mode=2` (lossless) — no quality loss / alpha bleed on cut-out art.
- `compress/high_quality=true`.
- `mipmaps/generate=true` — clean minification on the 1920×1080 3D stage.
- `detect_3d/compress_to=0` — stop the importer auto-compressing to VRAM format
  and triggering re-imports; keeps alpha correct.
- `process/fix_alpha_border=true`, `process/premult_alpha=false`.

The procedural generator (`PlaceholderSpriteGenerator`) additionally generates
mipmaps and uses **binary alpha** so it is consistent with the cut-out pipeline.

---

## 8. Input map  *(deliverable 7)*

`project.godot` now defines a real Input Map (not raw keycodes scattered in code):

`char_left, char_right, char_forward, char_back, char_delve, char_interact,
char_sprint` — each bound to its WASD/arrow key **and** physical keycode, so the
layout is keyboard-independent.

`AetherlingProtagonist25D._physics_process` reads these actions via
`Input.get_axis(...)` / `Input.is_action_just_pressed(...)`. No entity script
hard-codes `KEY_W` etc. any more.

---

## 9. Delve toggle bug fix  *(deliverable 8)*

Three independent bugs made the Delve stance unreliable:

1. **Held-key re-trigger** — the old code toggled on `is_key_pressed(SPACE)` every
   frame, so holding Space flipped the stance ~60×/second. Fixed by using
   `is_action_just_pressed("char_delve")` (edge-triggered).
2. **Wrong button node paths** — `aetherling_delve_demo.gd` referenced
   `HUD/ControlsPanel/MaleBtn` etc., but the buttons live under an `HBoxContainer`
   (`HUD/ControlsPanel/HBoxContainer/MaleBtn`). The handlers never connected.
   Fixed the paths.
3. **Space double-toggle via focused button** — when a HUD button had focus,
   pressing Space fired both the action and the button's `ui_accept`. Fixed by
   setting the buttons' `focus_mode = FOCUS_NONE`.

---

## 10. Runtime verification

Captured with `tools/screenshot_runner.gd` (`tools/take_25d_screenshots.ps1`),
windowed engine, 1280×720:

- `docs/screenshots/before_*` and `docs/screenshots/after_*` — delve surface /
  burrowed / angled, arena wide / overlap. The `SHOT PROBE` lines in each capture
  log record per-character `pixel_size`, `tex_h`, `world_h`, `alpha_cut`,
  `billboard`, `mat_override` (see §4 table).
- `after_arena_overlap` demonstrates alpha-cut depth sorting: overlapping sprites
  resolve per-pixel instead of punching transparent holes through each other.

The combat-arena units were **invisible before** (the `PlaceholderSpriteGenerator`
failed to compile, so `create_hero_texture` did not exist) and render correctly
after.

> Note: the model/agent cannot visually inspect PNGs; the numeric `SHOT PROBE`
> output is the authoritative before/after evidence and is committed alongside the
> images.

---

## 11. Out of scope (Phase B)

Phase B may build on this foundation: real authored character art on a shared
canvas (retiring `animation_heights`), additional shader effects (rim light,
outline), and combat VFX that use the `flash` / `dissolve` hooks already present.
