# Asset Directory: Element Art

Real art for the 10 elements (6 core + 4 hidden). Replaces the temporary
solid-color placeholders at `res://data/elements/<element>.png`.

## Folder layout

```
assets/elements/
  icons/     # element badge emblems (HUD, element grid, hero cards, damage popups)
  banners/   # 1920x1080 key-art / discovery-reveal splash art
  video/     # element reveal trailer (store page / social / "element discovered" cinematic)
```

## icons/  (badge emblems)
- Size: 512x512, RGBA, transparent background.
- Filename: `<element>.png`  (or `.svg` if vector)
  - `pyre.png` `aqua.png` `terra.png` `ventus.png` `fulmen.png` `lux.png`
  - `umbra.png` `glacies.png` `sona.png` `aether.png`
- Wired into the game via `scripts/systems/element_data.gd` `ICONS` map.
  Point each entry at `res://assets/elements/icons/<element>.png`.

## banners/  (key-art)
- Size: 1920x1080 (16:9), opaque. Shipped as JPEG.
- Filename: `<element>_banner.jpeg`
  - `pyre_banner.jpeg` ... `aether_banner.jpeg`
- Used full-screen behind the discovery-reveal popup (letterboxed, never cropped).
- Wired via `ElementData.get_banner_path()` + `element_discovery_notification.gd`.

## video/  (reveal trailer)
- Filename: `element_reveal.<ext>`  (e.g. `element_reveal.mp4`)
- 16:9, ~15-30s, all 10 elements igniting in order then converging into the
  element wheel around the Aetherling + lantern.

## Palette (from GAME_DESIGN_SUMMARY.md / element_data.gd)
| Element | Color     | Symbol    |
|---------|-----------|-----------|
| Pyre    | #FF4500   | Flame     |
| Aqua    | #1E90FF   | Droplet   |
| Terra   | #8B4513   | Boulder   |
| Ventus  | #87CEEB   | Gale      |
| Fulmen  | #FFD700   | Bolt      |
| Lux     | #FFFACD   | Sun       |
| Umbra   | #4B0082   | Crescent  |
| Glacies | #E0FFFF   | Snowflake |
| Sona    | #DA70D6   | Soundwave |
| Aether  | #9400D3   | Vortex    |
