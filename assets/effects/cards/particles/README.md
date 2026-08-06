# Asset Directory: Card Particle Presets

GPUParticles2D process material presets for element-specific ambient VFX.

## Naming Convention

`particles_<preset_name>.tres` (Godot ParticleProcessMaterial resource)

## Presets (from CardDesignData.DEFAULT_VFX_PRESETS)

| Preset Name | Element | Visual |
| --- | --- | --- |
| ember_drift | Pyre | Floating embers rising, heat shimmer |
| caustic_ripple | Aqua | Water caustic reflections, bubbles |
| rock_debris | Terra | Small rock fragments falling |
| wind_ribbon | Ventus | Trailing wind streaks, feather wisps |
| electric_arc | Fulmen | Spark snaps, plasma dots |
| solar_flare | Lux | Soft golden sparkle motes |
| shadow_fog | Umbra | Dark purple fog tendrils |
| frost_crystallize | Glacies | Snowflakes, ice crystal growth |
| soundwave_pulse | Sona | Expanding concentric pulse rings |
| gravity_vortex | Aether | Spiral star dust, rift distortion |

## Production Notes

Until final presets are created, HeroCardView._apply_particles() generates
a procedural ParticleProcessMaterial per element with correct colour and
behaviour. These .tres presets will override that fallback when present.
