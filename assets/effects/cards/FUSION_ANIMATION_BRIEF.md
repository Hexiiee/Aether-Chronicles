# Fusion & Reveal Animation Brief — Aetherial Chronicles

**Purpose:** the "Collect → Fuse → Prepare → Combat" juice moment. Drives the
**Fuse** step (3 matching element shards → 1 new hero at ★1, `progression_manager.gd::fuse_hero`)
and the **"hero obtained"** drop. This is the spec for VIDEO-AI generation AND the
in-engine recreation plan (Godot Tween + existing `GPUParticles2D`).

**Design anchors (from GAME_DESIGN_SUMMARY.md):**
- Heroes are humanoid cards summoned via the Reliquary Lantern (§1, §15.4).
- Hidden elements reveal with a **"holographic"** effect (line 148).
- Element palette: Pyre `#FF4500`, Aqua `#1E90FF`, Terra `#8B4513`, Ventus `#87CEEB`,
  Fulmen `#FFD700`, Lux `#FFFACD`, Umbra `#4B0082`, Glacies `#E0FFFF`, Sona `#DA70D6`,
  Aether `#9400D3`.
- 10 element particle presets already exist (ember_drift, caustic_ripple, rock_debris,
  wind_ribbon, electric_arc, solar_flare, shadow_fog, frost_crystallize, soundwave_pulse,
  gravity_vortex) — `assets/effects/cards/particles/README.md`.

---

## 1. THE FUSION SEQUENCE (core cinematic — ~2.0s)

**Story beat:** three shard-lights of one element are drawn from the Lantern, swirl
into a coalescing card, the card **cracks open**, and the humanoid hero is revealed
standing in the card frame (the "transforms into a humanoid" moment you described).

### Shot breakdown (video-AI reference + in-engine equivalent)

| # | Beat | Duration | Video-AI reference (what to film) | In-engine recreation (Godot) |
|---|------|----------|-----------------------------------|------------------------------|
| 1 | **Shard pull-in** | 0.0–0.5s | 3 glowing element shards fly inward from off-screen edges toward center, trailing their element colour | 3 `TextureRect` shard sprites tween from screen edges → center (Tween, `TRANS_BACK`/`EASE_IN) |
| 2 | **Swirl / converge** | 0.5–1.1s | shards orbit a growing point of light, faster, forming a spinning element-coloured vortex | center `GPUParticles2D` burst using the element preset; a small `Sprite2D` spins & scales up (Tween `TRANS_CIRC`/`EASE_OUT) |
| 3 | **Card condense** | 1.1–1.5s | the light collapses into a blank, unlit hero card silhouette (card back / frame only) | a `HeroCardView` instance scales 0.2→1.0 with `TRANS_CUBIC`, `element_rim` shader `active` ramps 0→1 |
| 4 | **Crack-open / reveal** | 1.5–1.9s | card splits down the middle like a shell; the humanoid hero **rises/out of the card**, element aura flaring | call `HeroCardView.play_reveal()` (flip + rim-glow + portrait swap procedural→humanoid PNG), particle flash |
| 5 | **Settle** | 1.9–2.0s | hero holds a confident 3/4 pose, name + ★1 stamps in | `name_label` / `rarity_stars` tween-in; `card_selected` glow pulse once |

**Element variation:** only the COLOUR + particle preset changes per element. One
master video clip per element (10 clips) is enough; OR generate ONE neutral clip and
tint it in-engine. Recommended: generate **10 element-tinted clips** for max fidelity.

**Video-AI prompt template (reference only — do NOT ship the video, recreate in-engine):**
```
cinematic macro shot, three glowing <ELEMENT> shards flying inward and orbiting into a
spinning <ELEMENT_COLOR> vortex, collapsing into a blank hero card that cracks open to
reveal a humanoid fantasy champion rising from the card, element aura flare, dark
background, volumetric light, 2 seconds, seamless loop-friendly, game key art, no text. (use the attached hero image at the end and animated it.)(add a short voice line base on a image features)
```

---

## 2. THE "HERO OBTAINED" FLY-IN (drop reward — ~1.2s)

**Story beat:** after a kill/drop, the hero card flies from the kill point / Lantern
into the collection, then plays the reveal.

| # | Beat | Duration | Reference | In-engine |
|---|------|----------|-----------|-----------|
| 1 | **Spawn + arc** | 0.0–0.7s | a card bursts from a point of light and arcs toward camera/collection slot | `HeroCardView` tween from offset position + scale 0.3→1.0 along an arc (Tween, 2 keyframes) |
| 2 | **Snap + glow** | 0.7–1.0s | card lands, rim-glow pulse, "NEW" sparkle | `set_selected(true)` pulse + particle ping |
| 3 | **Reveal** | 1.0–1.2s | hero portrait resolves | `play_reveal()` portrait swap |

**Video-AI prompt (reference):**
```
a single fantasy hero card bursting from a point of light and arcing toward the viewer,
element glow trail, dark background, 4 second, game ui key art, no text, no number, no border.(use the attached hero image at the end)
```

---

## 3. ELEMENT SKILL-BURST (per skill use in combat — ~0.6s, 10 variants)

Replaces bespoke 300 skill clips. Fired on `CombatManager` signals `attack_started` /
`cadence_feedback` / `damage_dealt`, keyed to `skill.element`.

| Element | Burst reference (video-AI, short loop) | In-engine particle preset |
|---------|------------------------------------------|----------------------------|
| Pyre | embers erupting upward, heat shimmer | `ember_drift` |
| Aqua | water caustics + bubbles rising | `caustic_ripple` |
| Terra | rock fragments falling / shield ring | `rock_debris` |
| Ventus | wind streaks + feather wisps | `wind_ribbon` |
| Fulmen | spark snaps / plasma bolts | `electric_arc` |
| Lux | golden sparkle motes | `solar_flare` |
| Umbra | dark purple fog tendrils | `shadow_fog` |
| Glacies | snowflakes / ice crystal growth | `frost_crystallize` |
| Sona | expanding concentric pulse rings | `soundwave_pulse` |
| Aether | spiral star dust / rift distortion | `gravity_vortex` |

**Video-AI prompt (reference):**
```
short seamless loop, <ELEMENT> elemental burst effect, <ELEMENT_COLOR> particles on
transparent background, fantasy game vfx, 4 seconds, no text, no character.
```

---

## 4. ENGINEERING NOTES (where the code hooks are)

- **Fusion logic already exists:** `scripts/systems/progression_manager.gd::fuse_hero(element, ...)`
  consumes `FUSION_SHARD_COST` shards and marks the hero owned at ★1. Add a signal
  `fusion_completed(hero: HeroData, element: int)` there; the Fusion UI plays the §1 sequence.
- **Card reveal infra exists:** `HeroCardView` already has `element_rim.gdshader`,
  `card_foil.gdshader`, parallax, and `GPUParticles2D` (`_apply_particles`). Add a
  `play_reveal()` method (scale-flip + rim ramp + portrait swap procedural→humanoid PNG).
- **Combat hooks exist:** `CombatManager` emits `hero_summoned`, `attack_started`,
  `damage_dealt`, `cadence_feedback`, `evasion_occurred` — bind §3 bursts + §2 summon-in
  to these without touching combat math.
- **Portrait fallback:** until the 150 PNGs from `HERO_PORTRAIT_PROMPTS.md` exist,
  `CardPortraitGenerator` draws a procedural chibi silhouette, so the reveal still works.

## 5. DELIVERABLE CHECKLIST
- [ ] 150 hero portraits (`HERO_PORTRAIT_PROMPTS.md`) → `assets/ui/cards/portraits/`
- [ ] 10 element fusion clips (§1) as reference → recreated in-engine with Tween + particles
- [ ] 1 hero-obtained fly-in clip (§2) as reference
- [ ] 10 element skill-burst clips (§3) as reference (or use existing presets as-is)
- [ ] Code: `HeroCardView.play_reveal()`, `FusionPanel` consuming `fuse_hero` signal,
      combat signal → skill-burst bindings
