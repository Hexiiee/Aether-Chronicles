# UI Element Icons, Banners & Animation Prompt Pack — Aetherial Chronicles

**Scope:** every non-hero UI art asset that is currently MISSING or only procedural,
plus animated variants. Use with picture-AI (static) and video-AI / shader (motion).

**Current on-disk status (verified 2026-08-11):**
- ✅ EXIST: `icon_element_<pyre|aqua|terra|ventus|fulmen|lux|umbra|glacies|sona|aether>.png`,
  `icon_sword.png`, `icon_shield.png`, `icon_boot.png`, `icon_star.png`, `card_ui_atlas.png`
  (all in `assets/ui/cards/icons/`).
- ❌ MISSING: card **backgrounds** (`bg_<element>.png` — dir empty),
  card **frames** (`frame_<element>_t<1-4>.png` — dir empty).
- ❌ MISSING: **animated** element icons (reveal flash), **element banners**
  (discovery / main-menu reveal), **nation banners**, any banner motion.

**Element palette (from §1.1 / §1.2 — use as exact hex):**
| Element | Symbol | Color | Hidden? |
|---------|--------|-------|---------|
| Pyre | Flame | `#FF4500` | core |
| Aqua | Droplet | `#1E90FF` | core |
| Terra | Boulder | `#8B4513` | core |
| Ventus | Gale | `#87CEEB` | core |
| Fulmen | Bolt | `#FFD700` | core |
| Lux | Sun | `#FFFACD` | core |
| Umbra | Crescent | `#4B0082` | hidden (Whispering Catacombs) |
| Glacies | Snowflake | `#E0FFFF` | hidden (Frozen Summit) |
| Sona | Soundwave | `#DA70D6` | hidden (10 multi-element wins) |
| Aether | Vortex | `#9400D3` | hidden (Philippines Typhoon) |

**Nations (Core 6 only — for nation banners):** Emberhold(Pyre), Mirrorfen(Aqua),
Stonewarren(Terra), Kitehollow(Ventus), Voltspire(Fulmen), Dawnvault(Lux).
Hidden elements have NO nation.

---

## A. STATIC ICONS (mostly exist — generate ONLY if regenerating)

The 10 `icon_element_*.png` already exist. If you want higher-fidelity replacements,
regenerate each at **256×256**, transparent bg, a clean glowing emblem of the symbol
(Flame/Droplet/Boulder/Gale/Bolt/Sun/Crescent/Snowflake/Soundwave/Vortex) in the element
color on transparent background. Keep the SAME filenames so `element_card.gd` /
`hero_card_view.gd` pick them up with no code change.

**Prompt template (per element):**
```
game ui icon, a glowing <SYMBOL> emblem, <ELEMENT> theme in <COLOR>, clean flat
vector-style fantasy symbol, transparent background, no text, crisp edges, 256x256.
```

---

## B. CARD BACKGROUNDS (MISSING — generate 10)

`assets/ui/cards/backgrounds/bg_<element>.png` — **280×400**, full-bleed (no alpha),
element-tinted gradient/pattern behind the hero portrait.

**Prompt template (per element):**
```
card background panel 280x400, vertical gradient from deep <COLOR> to near-black,
subtle <ELEMENT> motif pattern (embers / water ripples / cracked stone / wind lines /
lightning / sunrays / shadow mist / frost crystals / sound rings / star vortex),
dark fantasy game art, no characters, no text, seamless tileable vertical.
```
Generate: `bg_pyre`, `bg_aqua`, `bg_terra`, `bg_ventus`, `bg_fulmen`, `bg_lux`,
`bg_umbra`, `bg_glacies`, `bg_sona`, `bg_aether`.

---

## C. HERO-CARD FRAMES (MISSING — generate 10 × 4 tiers = 40)

`assets/ui/cards/frames/frame_<element>_t<tier>.png` — **280×400**, PNG with alpha
(transparent inner window).

**IMPORTANT — hero-card frames are capped at T4 (Mythic).** `CardDesignData` defines
only `TIER_STANDARD=1, TIER_RARE=2, TIER_HOLOGRAPHIC=3, TIER_MYTHIC=4`. The F→SSS+
ladder is a SEPARATE system used ONLY for Reliquary Lantern SKINS (§18), NOT hero
cards. Do NOT generate F→SSS+ hero-card frames — that would violate the doc's rule
to keep the two rarity systems separate (§18 note: "hero rarity uses the star system;
the F→SSS+ ladder is items only").

| Tier | Look |
|------|------|
| T1 | Opaque metallic border, element-tinted |
| T2 | Heavier border, gem corners |
| T3 | Semi-transparent glassmorphic edge (for foil shader) |
| T4 | Dual-gradient gold filigree + unison emblem slot |

**Prompt template (T1 example, Pyre):**
```
card frame border 280x400, thick opaque metallic <ELEMENT> border in <COLOR>, dark
inner window transparent, fantasy game frame, no text, transparent center, sharp.
```
Loop over all 10 elements × 4 tiers → `frame_pyre_t1..t4`, … `frame_aether_t4`.

### C.1 Concrete frame prompt set (40 images)

Format: `frame_<element>_t<tier>.png`, 280×400, transparent inner window.
Elements: pyre `#FF4500`, aqua `#1E90FF`, terra `#8B4513`, ventus `#87CEEB`,
fulmen `#FFD700`, lux `#FFFACD`, umbra `#4B0082`, glacies `#E0FFFF`, sona `#DA70D6`,
aether `#9400D3`.

- **T1 Standard** (opaque metallic border, element-tinted):
  `frame_pyre_t1` … `frame_aether_t1` — "thick opaque metallic <COLOR> border, simple, sturdy, no gems".
- **T2 Rare** (heavier border, gem corners):
  `frame_pyre_t2` … `frame_aether_t2` — "heavier <COLOR> border with glowing gem corners".
- **T3 Holographic** (semi-transparent glassmorphic edge for foil shader):
  `frame_pyre_t3` … `frame_aether_t3` — "glassmorphic translucent <COLOR> edge, refractive, no solid fill".
- **T4 Mythic** (dual-gradient gold filigree + unison emblem slot):
  `frame_pyre_t4` … `frame_aether_t4` — "dual-gradient gold filigree + <COLOR> accents, central emblem slot, ornate".

Negative (all): `text, character, filled center, logo, lowres, blurry, 3d render`.

---

## C2. RELIQUARY LANTERN-SKIN FRAMES — the REAL F→SSS+ borders (MISSING — 10 tiers)

This is where F→SSS+ actually lives (`ReliquaryLanternSkinData.Tier`, §18). These are
**lantern cosmetic frames**, zero-stat, one per rarity tier. Colors are exact from
`TIER_INFO`:

| Tier | Label | Color | File |
|------|-------|-------|------|
| F | Scrap | `#808080` | `lantern_frame_f.png` |
| E | Common | `#4A7C59` | `lantern_frame_e.png` |
| D | Sturdy | `#2ECC71` | `lantern_frame_d.png` |
| C | Fine | `#3498DB` | `lantern_frame_c.png` |
| B | Superior | `#1F4E79` | `lantern_frame_b.png` |
| A | Rare | `#9B59B6` | `lantern_frame_a.png` |
| S | Epic | `#E91E63` | `lantern_frame_s.png` |
| SS | Mythic | `#F1C40F` | `lantern_frame_ss.png` |
| SSS | Legendary | `#FF9900` | `lantern_frame_sss.png` |
| SSS+ | Aetherial | `#FF6EFF` | `lantern_frame_sss_plus.png` |

**Spec:** 512×512, transparent background, a circular/oval lantern-rim frame (the
Reliquary Lantern's outer ring), metallic, in the tier color, escalating ornamentation.
SSS+ is "prismatic / animated" — generate a prismatic rainbow-shift rim.

**Prompt template (per tier, fill <COLOR> / <LABEL>):**
```
relinquary lantern outer frame ring, 512x512, transparent background, ornate metallic
rim in <COLOR>, fantasy game cosmetic, <LABEL> rarity tier, escalating filigree,
glowing, no text, sharp.
```
SSS+ variant: `…prismatic iridescent rim shifting through rainbow, animated shimmer feel…`.

**Note:** these lantern frames are a different asset family from hero-card frames (§C);
they are named `lantern_frame_*` (not `frame_*`) to avoid collision and match the
lantern-skin system. Drop into `assets/ui/lantern/frames/` (create if absent).

---

## D. ANIMATED ELEMENT ICONS (MISSING — reveal flash)

Design note (§1.2): *"When unlocked, the element icon flashes with a unique animation
and the hero card is 'reveiled' with a holographic effect."* Currently `element_card.gd`
renders a procedural glowing gem-orb (shader) — there is no sprite animation.

**Two options (pick one or both):**
1. **Video-AI loop (reference):** 10 short seamless loops (1s) of each element symbol
   pulsing/glowing/flashing in its color on transparent bg. Recreated in-engine as a
   `TextureRect` + `Tween` (modulate pulse) or a shader `time` uniform.
2. **In-engine only (recommended):** extend the existing `element_card.gd` shader
   (the gem-orb material) with a `time`-driven pulse + a one-shot "flash" on discovery.

**Video-AI prompt (reference, per element):**
```
seamless loop, a <SYMBOL> emblem glowing and flashing in <COLOR>, elemental particles
rising, transparent background, fantasy ui vfx, 1 second, no text.
```

---

## E. ELEMENT BANNERS (MISSING — discovery / main-menu reveal)

A **banner** = a wide hero-discovery reveal graphic (full element identity moment).
Used when an element is first discovered (Whispering Catacombs, Frozen Summit, etc.)
and on the main-menu ElementGrid reveal.

**Spec:** 1024×384 (or 16:6), transparent or dark bg, big element symbol + name plate
area, element color. Hidden elements should feel "sealed/cosmic".

**Prompt template (per element):**
```
epic fantasy reveal banner 16:6, a massive glowing <SYMBOL> emblem in <COLOR> at center,
element energy radiating, dark cinematic background, ornate frame, no text, game key art,
dramatic lighting.
```
Generate 10 (`banner_pyre` … `banner_aether`). For hidden elements add "sealed/forbidden
arcane" mood; for Aether add "cosmic gravity vortex".

---

## F. NATION BANNONS (MISSING — world/hub signage)

Six nation banners for hub signage / world map. **1024×256**, element-colored, nation
personality flavor (Emberhold=forge/loud, Mirrorfen=soft water, Stonewarren=stone/ancestor,
Kitehollow=kites/motion, Voltspire=vertical/sparks, Dawnvault=symmetrical/ceremonial).

**Prompt template (Emberhold example):**
```
fantasy nation banner 4:1, Emberhold Pyre heraldry, roaring forge emblem in #FF4500,
stone and ember motif, dark background, no text, game ui key art.
```
Generate: `nation_emberhold`, `nation_mirrorfen`, `nation_stonewarren`,
`nation_kitehollow`, `nation_voltspire`, `nation_dawnvault`.

---

## G. BANNER / ICON ANIMATION (motion)

- **Discovery flash:** on first unlock, play the §D animated icon + a one-shot banner
  sweep (banner scales/slides in + rim-glow). Drive with `Tween` + the existing
  `element_rim.gdshader` `active` ramp (same technique as `HeroCardView._animate_rim_glow`).
- **Idle banner loop:** subtle `modulate` pulse or shader `time` scroll — cheap, no video.
- **Recommendation:** do NOT ship video files for UI; recreate motion in-engine with
  Tweens + shaders (video-in-UI is heavy and non-interactive). Use video-AI output only
  as a visual reference.

---

## H. DELIVERABLE CHECKLIST
- [ ] 10 card backgrounds (`bg_*.png`) — §B
- [ ] 40 hero-card frames (`frame_<element>_t1..t4.png`) — §C (capped at T4 Mythic; NO F→SSS+ hero frames)
- [ ] 10 lantern-skin F→SSS+ frames (`lantern_frame_<f..sss_plus>.png`) — §C2 (the real F→SSS+ borders)
- [ ] (optional) 10 higher-fi element icons — §A
- [ ] 10 animated element-icon loops (reference) — §D
- [ ] 10 element banners — §E
- [ ] 6 nation banners — §F
- [ ] Code: extend `element_card.gd` shader with discovery flash; add banner reveal
      tween on first discovery.

**Filename discipline:** match the paths above exactly — `HeroCardView`,
`element_card.gd`, and `CardDesignData` load hero frames by convention, so dropping the
PNGs in makes them appear with zero code changes (procedural fallbacks cover any gaps).
Lantern frames use `lantern_frame_*` under `assets/ui/lantern/frames/` to match the
lantern-skin system (separate from hero frames, per §18's "keep systems separate" rule).
