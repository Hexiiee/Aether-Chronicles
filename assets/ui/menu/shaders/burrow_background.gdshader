shader_type canvas_item;

// Underground Burrow Background — Aetherial Chronicles Main Menu
//
// Procedurally renders the layered burrow the Aetherlings live in, so the menu
// reads as "tiny creatures underground with a magic lantern" rather than a flat
// navy panel. Everything is generated in-shader — no texture assets to import,
// and it resolution-independently fills any viewport.
//
// Layers, painted back to front:
//   1. Depth gradient   — cool packed earth up top, warmer soil toward the floor
//   2. Soil grain       — two octaves of value noise for a dirt/sediment tooth
//   3. Sediment strata  — slow horizontal banding, like dug-through rock layers
//   4. Pebbles          — sparse darker specks embedded in the soil
//   5. Roots            — sinuous vertical tendrils threading down the walls
//   6. Lantern glow     — warm radial pool of light with a gentle breathing flicker
//   7. Vignette         — darkens the corners so UI content stays legible
//
// The lantern is the key light: `lantern_pos` drives both the glow pool AND the
// warm/cool split on the soil, so the dirt genuinely looks lit from that point.

// ── Palette ──────────────────────────────────────────────────────────────────
uniform vec3 soil_deep   : source_color = vec3(0.055, 0.040, 0.032);
uniform vec3 soil_mid    : source_color = vec3(0.135, 0.088, 0.058);
uniform vec3 soil_warm   : source_color = vec3(0.235, 0.150, 0.088);
uniform vec3 root_color  : source_color = vec3(0.088, 0.062, 0.040);
uniform vec3 lantern_col : source_color = vec3(1.000, 0.760, 0.380);

// ── Lantern ──────────────────────────────────────────────────────────────────
// Normalised viewport position of the lantern. Default sits over the element
// grid so the centre panel is the brightest, most readable region.
uniform vec2  lantern_pos       = vec2(0.52, 0.44);
uniform float lantern_radius    : hint_range(0.05, 1.50) = 0.62;
uniform float lantern_intensity : hint_range(0.00, 3.00) = 1.05;
uniform float flicker_speed     : hint_range(0.00, 6.00) = 1.35;
uniform float flicker_amount    : hint_range(0.00, 0.50) = 0.055;

// ── Detail amounts ───────────────────────────────────────────────────────────
uniform float grain_amount  : hint_range(0.0, 1.0) = 0.28;
uniform float strata_amount : hint_range(0.0, 1.0) = 0.20;
uniform float root_amount   : hint_range(0.0, 1.0) = 0.55;
uniform float pebble_amount : hint_range(0.0, 1.0) = 0.30;
uniform float vignette      : hint_range(0.0, 2.0) = 0.85;

// Aspect ratio (width / height), so radial math stays circular on wide screens.
uniform float aspect = 1.777;

// ── Noise helpers ────────────────────────────────────────────────────────────
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	// Smoothstep interpolation avoids the blocky look of raw lerped value noise.
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += value_noise(p) * amp;
		p *= 2.02;
		amp *= 0.5;
	}
	return v;
}

// Sinuous vertical root tendrils. Each root is a sine-warped vertical line;
// `id` decorrelates the phase, thickness and horizontal drift per strand.
float root_strand(vec2 uv, float id) {
	float seed = hash21(vec2(id, 7.3));
	// Base x position of this strand, spread across the screen.
	float base_x = fract(seed * 3.71);
	// Two summed sines give an organic, non-repeating wander.
	float wander = sin(uv.y * 3.1 + seed * 18.0) * 0.055
	             + sin(uv.y * 7.7 + seed * 31.0) * 0.022;
	float x = base_x + wander;
	// Thickness tapers toward the bottom, like a root thinning as it descends.
	float thickness = mix(0.0035, 0.0115, seed) * (1.0 - uv.y * 0.45);
	float d = abs(uv.x - x);
	return smoothstep(thickness, 0.0, d);
}

void fragment() {
	vec2 uv = UV;
	// Aspect-corrected coordinates for radial (circular) falloff.
	vec2 auv = vec2(uv.x * aspect, uv.y);
	vec2 alp = vec2(lantern_pos.x * aspect, lantern_pos.y);

	// ── 1. Vertical depth gradient ───────────────────────────────────────────
	// Deeper = warmer, as if approaching the burrow floor near the lantern.
	float depth = smoothstep(0.0, 1.0, uv.y);
	vec3 col = mix(soil_deep, soil_mid, depth);

	// ── 2. Soil grain ────────────────────────────────────────────────────────
	float grain = fbm(uv * vec2(9.0 * aspect, 14.0));
	col = mix(col, col * (0.62 + grain * 0.85), grain_amount);

	// ── 3. Sediment strata ───────────────────────────────────────────────────
	// Low-frequency horizontal banding, warped by noise so it isn't ruler-straight.
	float warp  = fbm(uv * vec2(2.2, 3.0)) * 0.12;
	float bands = sin((uv.y + warp) * 34.0);
	bands = smoothstep(-0.25, 0.85, bands);
	col = mix(col, col * (0.80 + bands * 0.42), strata_amount);

	// ── 4. Pebbles ───────────────────────────────────────────────────────────
	vec2  pcell = floor(uv * vec2(46.0 * aspect, 46.0));
	float pr    = hash21(pcell);
	if (pr > 0.955) {
		vec2  pf = fract(uv * vec2(46.0 * aspect, 46.0)) - 0.5;
		float pd = length(pf);
		float pm = smoothstep(0.30, 0.06, pd);
		col = mix(col, col * 0.52, pm * pebble_amount);
	}

	// ── 5. Roots ─────────────────────────────────────────────────────────────
	float roots = 0.0;
	for (int i = 0; i < 9; i++) {
		roots = max(roots, root_strand(uv, float(i)));
	}
	col = mix(col, root_color, roots * root_amount);

	// ── 6. Lantern glow ──────────────────────────────────────────────────────
	// Breathing flicker: two detuned sines so it never reads as a clean loop.
	float flick = 1.0
		+ sin(TIME * flicker_speed)        * flicker_amount
		+ sin(TIME * flicker_speed * 2.37) * flicker_amount * 0.45;

	float ld = length(auv - alp);
	// Inverse-square-ish core plus a wide soft halo.
	float core = 1.0 - smoothstep(0.0, lantern_radius, ld);
	core = pow(core, 1.9);
	float halo = 1.0 - smoothstep(0.0, lantern_radius * 2.15, ld);
	halo = pow(halo, 2.6) * 0.42;
	float light = (core + halo) * lantern_intensity * flick;

	// Warm the soil where the lantern reaches, then add the glow itself.
	col = mix(col, soil_warm, clamp(light * 0.55, 0.0, 0.85));
	col += lantern_col * light * 0.30;

	// ── 7. Vignette ──────────────────────────────────────────────────────────
	float vd = length((uv - 0.5) * vec2(aspect, 1.0));
	float vig = 1.0 - smoothstep(0.42, 1.02, vd) * vignette;
	col *= vig;

	COLOR = vec4(col, 1.0);
}
