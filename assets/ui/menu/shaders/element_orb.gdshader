shader_type canvas_item;

// Element Orb — Aetherial Chronicles Main Menu
//
// Turns a plain Control rect into a glowing gem/orb that reads as lit from
// within, replacing the flat colour squares the element grid used to show.
// Fully procedural: no icon PNG required, so it works for all 10 elements and
// degrades gracefully when an element has no art on disk.
//
// Composition, inner to outer:
//   1. Inner core      — hot, near-white centre (the "lit from within" source)
//   2. Body            — element-coloured sphere with a soft radial falloff
//   3. Facets          — faint angular gem cuts, so it reads as a gem not a ball
//   4. Specular        — small offset highlight implying a light above-left
//   5. Rim light       — bright edge band giving the orb volume
//   6. Outer bloom     — soft halo bleeding past the orb's silhouette
//   7. Shimmer motes   — orbiting sparkle points for the subtle particle shimmer
//
// `locked` flips the orb to the silhouetted state used for undiscovered
// elements: the body collapses to a dark, desaturated shell keeping only a
// faint inner ember and rim, so the shape is still legible as "an orb, locked".

uniform vec4  element_color : source_color = vec4(0.12, 0.56, 1.0, 1.0);
uniform float glow_strength : hint_range(0.0, 3.0) = 1.15;
uniform float pulse_speed   : hint_range(0.0, 5.0) = 1.1;
uniform float pulse_amount  : hint_range(0.0, 0.5) = 0.09;
uniform float facet_amount  : hint_range(0.0, 1.0) = 0.30;
uniform float shimmer       : hint_range(0.0, 1.0) = 0.55;
uniform int   mote_count    : hint_range(0, 10) = 5;
uniform float orb_radius    : hint_range(0.10, 0.50) = 0.34;

// Locked/undiscovered silhouette mode (0.0 = revealed, 1.0 = locked).
uniform float locked : hint_range(0.0, 1.0) = 0.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	return fract(p * (p + p));
}

void fragment() {
	// Centre the UV and work in a square space so the orb stays circular.
	vec2  p = UV - 0.5;
	float d = length(p);

	// Breathing pulse — modulates the emitted light, not the geometry, so the
	// orb never appears to physically resize in the grid layout.
	float pulse = 1.0 + sin(TIME * pulse_speed * 6.2831) * pulse_amount;

	float r = orb_radius;

	// ── 2. Body mask ─────────────────────────────────────────────────────────
	float body = 1.0 - smoothstep(r * 0.92, r, d);

	// ── 1. Inner core ────────────────────────────────────────────────────────
	// Steep falloff concentrates brightness at the centre = internal light source.
	float core = pow(clamp(1.0 - d / r, 0.0, 1.0), 3.2);

	// ── 3. Gem facets ────────────────────────────────────────────────────────
	// Angular banding around the centre reads as cut faces catching the light.
	float ang    = atan(p.y, p.x);
	float facets = sin(ang * 6.0 + d * 9.0) * 0.5 + 0.5;
	facets = pow(facets, 2.4);

	// ── 4. Specular highlight ────────────────────────────────────────────────
	// Offset up-left, sized small, to imply a single key light above the orb.
	vec2  spec_off = vec2(-0.10, -0.12);
	float spec     = 1.0 - smoothstep(0.0, r * 0.42, length(p - spec_off));
	spec = pow(spec, 2.0);

	// ── 5. Rim light ─────────────────────────────────────────────────────────
	float rim = smoothstep(r * 0.62, r * 0.95, d) * body;

	// ── 6. Outer bloom ───────────────────────────────────────────────────────
	float bloom = 1.0 - smoothstep(r, r * 2.25, d);
	bloom = pow(bloom, 2.5);

	// ── Assemble the revealed orb ────────────────────────────────────────────
	vec3 ec = element_color.rgb;
	vec3 col = ec * 0.30;                          // base body tone
	col = mix(col, ec, body * 0.55);               // solid element colour
	col += ec * facets * facet_amount * body;      // gem cuts
	col += mix(ec, vec3(1.0), 0.75) * core * 0.95; // hot inner core
	col += vec3(1.0) * spec * 0.55;                // white specular
	col += ec * rim * 0.85;                        // rim volume

	float alpha = clamp(body + bloom * 0.55, 0.0, 1.0);
	col += ec * bloom * 0.40 * glow_strength;
	col *= pulse * glow_strength;

	// ── 7. Shimmer motes ─────────────────────────────────────────────────────
	// Small sparkles orbiting just inside/around the rim. Each mote has its own
	// radius, speed and phase so the ring never looks mechanically regular.
	if (shimmer > 0.001) {
		for (int i = 0; i < 10; i++) {
			if (i >= mote_count) { break; }
			float fi    = float(i);
			float seed  = hash11(fi * 12.9898);
			float speed = mix(0.35, 0.95, hash11(fi * 3.71));
			float orbit = r * mix(0.78, 1.45, hash11(fi * 7.13));
			float a     = TIME * speed + seed * 6.2831;
			vec2  mp    = vec2(cos(a), sin(a) * 0.62) * orbit;
			float md    = length(p - mp);
			// Twinkle: each mote fades in and out on its own cycle.
			float tw    = 0.55 + 0.45 * sin(TIME * (1.8 + seed * 2.4) + seed * 9.0);
			float m     = 1.0 - smoothstep(0.0, 0.032, md);
			m = pow(m, 1.6) * tw;
			col   += mix(ec, vec3(1.0), 0.6) * m * shimmer * 1.5;
			alpha  = clamp(alpha + m * shimmer * 0.9, 0.0, 1.0);
		}
	}

	// ── Locked silhouette ────────────────────────────────────────────────────
	// Collapse to a dark shell: keep the orb's shape and a faint ember + rim so
	// it still reads as a dormant, undiscovered element rather than an empty slot.
	if (locked > 0.001) {
		vec3  dark      = vec3(0.055, 0.050, 0.070);
		float ember     = core * 0.30;
		float slow      = 0.75 + 0.25 * sin(TIME * 0.9);
		vec3  locked_col = dark * body
			+ vec3(0.34, 0.30, 0.42) * rim * 0.85 * slow
			+ vec3(0.40, 0.34, 0.50) * ember * slow;
		float locked_a   = clamp(body + bloom * 0.22, 0.0, 1.0);

		col   = mix(col, locked_col, locked);
		alpha = mix(alpha, locked_a, locked);
	}

	COLOR = vec4(col, alpha * COLOR.a);
}
