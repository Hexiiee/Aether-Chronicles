shader_type canvas_item;

// Element Rim Glow Shader — Aetherial Chronicles Hero Card Spec
//
// Pulse-animates a glowing rim (border outline) around the card edge using
// the hero's element colour. Activated during selection, skill readiness,
// or hover states. The glow extends inward from the edges of the texture's
// opaque region.
//
// Works on any rectangular Control node — uses UV distance-from-edge to
// determine glow region without needing an alpha mask.

// Primary element colour — set from GDScript via CardDesignData.
uniform vec4 rim_color : source_color = vec4(1.0, 0.27, 0.0, 1.0);

// How thick the rim glow band is (fraction of card width).
uniform float rim_width : hint_range(0.01, 0.15) = 0.05;

// Peak brightness of the glow.
uniform float glow_intensity : hint_range(0.0, 3.0) = 1.5;

// Pulse speed in Hz.
uniform float pulse_speed : hint_range(0.0, 5.0) = 2.0;

// Whether the rim is currently active (0.0 = off, 1.0 = on).
// Animated from GDScript via Tween for smooth fade-in/out.
uniform float active : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 base = texture(TEXTURE, UV);

	// Compute distance from each edge (0 at edge, 0.5 at centre).
	float dx = min(UV.x, 1.0 - UV.x);
	float dy = min(UV.y, 1.0 - UV.y);
	float edge_dist = min(dx, dy);

	// Smooth falloff from rim_width to zero.
	float rim_mask = smoothstep(rim_width, 0.0, edge_dist);

	// Pulse animation — breathes between 60% and 100% intensity.
	float pulse = 0.6 + 0.4 * sin(TIME * pulse_speed * 6.283);

	// Final glow contribution.
	float glow = rim_mask * glow_intensity * pulse * active;

	// Additive blend of the rim glow.
	COLOR.rgb = base.rgb + rim_color.rgb * glow * base.a;
	COLOR.a = base.a;
}
