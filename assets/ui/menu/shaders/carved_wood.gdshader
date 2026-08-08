shader_type canvas_item;

// Carved Wood Nav Button — Aetherial Chronicles Main Menu
//
// Gives the left nav buttons an aged, carved-plank surface instead of the flat
// grey bars the default theme draws. Procedural, so it stretches to any button
// size without tiling seams and needs no texture import.
//
// Layers:
//   1. Plank base      — warm wood-brown gradient
//   2. Grain rings     — stretched noise reading as long horizontal wood grain
//   3. Knots           — occasional darker swirl where a branch once was
//   4. Carved bevel    — light top/left, dark bottom/right = chiselled edge
//   5. Edge burn       — darkened perimeter, like sealed/scorched plank ends
//   6. Lantern warmth  — subtle warm wash matching the burrow lantern key light
//
// `hover_glow` is driven from GDScript so the plank warms under the cursor,
// matching the existing element-tinted hover feedback layer.

uniform vec3  wood_dark  : source_color = vec3(0.128, 0.082, 0.048);
uniform vec3  wood_mid   : source_color = vec3(0.225, 0.148, 0.086);
uniform vec3  wood_light : source_color = vec3(0.320, 0.216, 0.130);
uniform vec3  warm_tint  : source_color = vec3(1.000, 0.760, 0.400);

uniform float grain_amount : hint_range(0.0, 1.0) = 0.45;
uniform float knot_amount  : hint_range(0.0, 1.0) = 0.35;
uniform float bevel_amount : hint_range(0.0, 1.0) = 0.55;
uniform float edge_burn    : hint_range(0.0, 1.0) = 0.45;
uniform float hover_glow   : hint_range(0.0, 1.0) = 0.0;
uniform float seed         = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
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
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 s  = vec2(seed * 13.7, seed * 7.1);

	// ── 1. Plank base ────────────────────────────────────────────────────────
	// Slight vertical gradient so the plank isn't uniformly flat.
	vec3 col = mix(wood_mid, wood_dark, smoothstep(0.0, 1.0, uv.y) * 0.55);

	// ── 2. Grain rings ───────────────────────────────────────────────────────
	// Heavily stretched on X so noise elongates into directional wood grain.
	float g  = fbm(vec2(uv.x * 3.0, uv.y * 26.0) + s);
	// Ring-ify: sharp repeating bands rather than smooth blobs.
	float rings = fract(g * 5.5);
	rings = smoothstep(0.30, 0.62, rings) * (1.0 - smoothstep(0.62, 0.94, rings));
	col = mix(col, wood_light, rings * grain_amount * 0.75);
	// Fine secondary grain for tooth.
	float fine = fbm(vec2(uv.x * 8.0, uv.y * 60.0) + s * 1.7);
	col *= 0.86 + fine * 0.28;

	// ── 3. Knots ─────────────────────────────────────────────────────────────
	// One potential knot per plank, placed pseudo-randomly by seed.
	vec2  kpos = vec2(0.18 + hash21(s + 3.3) * 0.66, 0.30 + hash21(s + 9.1) * 0.40);
	float kd   = length((uv - kpos) * vec2(1.0, 2.4));
	if (kd < 0.16) {
		// Concentric swirl rings around the knot centre.
		float swirl = sin(kd * 68.0 - fbm(uv * 8.0 + s) * 4.0) * 0.5 + 0.5;
		float kmask = (1.0 - smoothstep(0.0, 0.16, kd));
		col = mix(col, wood_dark * 0.62, kmask * knot_amount * (0.55 + swirl * 0.45));
	}

	// ── 4. Carved bevel ──────────────────────────────────────────────────────
	// Light catches the top/left chamfer; bottom/right falls into shadow.
	float bw = 0.09;
	float top_l  = (1.0 - smoothstep(0.0, bw, uv.y)) + (1.0 - smoothstep(0.0, bw * 0.5, uv.x));
	float bot_r  = smoothstep(1.0 - bw, 1.0, uv.y)   + smoothstep(1.0 - bw * 0.5, 1.0, uv.x);
	col += wood_light * clamp(top_l, 0.0, 1.0) * bevel_amount * 0.42;
	col -= vec3(0.055, 0.038, 0.026) * clamp(bot_r, 0.0, 1.0) * bevel_amount * 1.25;

	// ── 5. Edge burn ─────────────────────────────────────────────────────────
	float ex = min(uv.x, 1.0 - uv.x);
	float ey = min(uv.y, 1.0 - uv.y);
	float edge = 1.0 - smoothstep(0.0, 0.055, min(ex * 2.2, ey));
	col *= 1.0 - edge * edge_burn;

	// ── 6. Lantern warmth + hover ────────────────────────────────────────────
	col = mix(col, col * warm_tint, 0.16);
	col += warm_tint * hover_glow * 0.22;

	COLOR = vec4(col, COLOR.a);
}
