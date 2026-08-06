shader_type canvas_item;

// Iridescent Holographic Foil Shader — Aetherial Chronicles Hero Card Spec
//
// Applies a rainbow specular highlight that shifts with UV position and time,
// simulating a physical holographic foil card surface. Used on Tier 3
// (Holographic / Hidden Element) and Tier 4 (Mythic / Dual-Aspect) frames.
//
// The effect is additive — it overlays on top of the existing card frame
// texture without replacing the underlying art.

// Primary and accent element colours injected by HeroCardView at runtime.
uniform vec4 element_color : source_color = vec4(1.0, 0.27, 0.0, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.84, 0.0, 1.0);

// Controls how intensely the foil rainbow appears (0 = invisible, 1 = vivid).
uniform float foil_intensity : hint_range(0.0, 1.0) = 0.45;

// Speed of the holographic sweep animation.
uniform float sweep_speed : hint_range(0.0, 5.0) = 1.2;

// How many rainbow bands are visible across the card width.
uniform float band_frequency : hint_range(1.0, 10.0) = 3.0;

// Normalised mouse position for glare tracking (set from GDScript).
uniform vec2 mouse_position = vec2(0.5, 0.5);

// Glare hotspot intensity — the bright specular highlight that follows the cursor.
uniform float glare_strength : hint_range(0.0, 2.0) = 0.8;
uniform float glare_radius : hint_range(0.05, 0.5) = 0.2;

void fragment() {
	vec4 base = texture(TEXTURE, UV);

	// ---- Holographic rainbow sweep ----
	// Phase shifts with time + UV to create the characteristic rolling rainbow.
	float phase = UV.x * band_frequency + UV.y * 1.5 + TIME * sweep_speed;
	// Generate RGB channels offset by 120 degrees (2π/3) for a smooth rainbow.
	vec3 rainbow;
	rainbow.r = sin(phase) * 0.5 + 0.5;
	rainbow.g = sin(phase + 2.094) * 0.5 + 0.5;  // +2π/3
	rainbow.b = sin(phase + 4.189) * 0.5 + 0.5;  // +4π/3

	// Tint the rainbow towards the element's colour palette so it feels
	// thematic rather than generic.
	vec3 tinted_rainbow = mix(rainbow, element_color.rgb, 0.3);
	tinted_rainbow = mix(tinted_rainbow, accent_color.rgb, 0.15);

	// ---- Glare hotspot (follows mouse) ----
	float dist_to_mouse = distance(UV, mouse_position);
	float glare = smoothstep(glare_radius, 0.0, dist_to_mouse) * glare_strength;

	// ---- Composite ----
	// Additive blend: foil sits on top of the card frame, not replacing it.
	vec3 foil = tinted_rainbow * foil_intensity + vec3(glare);
	// Only apply foil where the base texture is opaque (no foil on transparent
	// regions outside the frame).
	COLOR.rgb = base.rgb + foil * base.a;
	COLOR.a = base.a;
}
