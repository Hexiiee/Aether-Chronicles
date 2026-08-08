# Asset Directory: Hero Portraits

150 hero character cutouts (one per hero) for HeroCardView portrait layer.

## Naming Convention

`hero_<001-150>_<element>_<slug>_portrait.png`

## Dimensions

- Source: 1024 × 1024 PNG (or WebP), RGBA
- Runtime: downscaled to 240 × 240 in HeroCardView's PortraitLayer TextureRect

## Production Notes

- Characters should be posed dynamically (weapon drawn, magic active)
- Transparent background — the element backdrop shows through
- Until final art is produced, CardPortraitGenerator creates procedural
  256×256 placeholders automatically

