shader_type canvas_item;

// Card Parallax Shader — Aetherial Chronicles Hero Card Design Spec
//
// Creates a 2.5D depth effect by shifting UV coordinates based on a normalised
// mouse/touch position. Different layers (background, character cutout, frame)
// pass different `parallax_depth` values so they move at different rates,
// producing a convincing tilt illusion within a 2D viewport.
//
// Usage: Assign to each SubViewport or TextureRect layer of the card and set
// `parallax_depth` to control how much that layer shifts. Foreground = higher,
// background = lower.

uniform float parallax_depth : hint_range(-0.1, 0.1) = 0.02;
uniform vec2 mouse_position = vec2(0.5, 0.5); // normalised 0..1
uniform float tilt_smoothing : hint_range(0.01, 1.0) = 0.15;

// Subtle rotation applied to the card corners to sell the 3D tilt.
uniform float rotation_strength : hint_range(0.0, 0.05) = 0.02;

varying vec2 shifted_uv;

void vertex() {
	// Offset from centre in normalised space.
	vec2 offset = mouse_position - vec2(0.5);

	// Shift vertex positions to create the parallax translation.
	VERTEX.xy += offset * parallax_depth * 500.0;

	// Slight perspective rotation — scale the y offset into a vertical squeeze
	// so the card appears to tilt away from the cursor.
	float tilt_x = offset.x * rotation_strength;
	float tilt_y = offset.y * rotation_strength;
	VERTEX.x += VERTEX.y * tilt_x;
	VERTEX.y += VERTEX.x * tilt_y;
}

void fragment() {
	// UV shift for the texture itself (the vertex shift handles positioning,
	// this adds a subtle texture-space drift for extra depth perception).
	vec2 offset = mouse_position - vec2(0.5);
	vec2 uv = UV - offset * parallax_depth;

	// Clamp to avoid sampling outside the texture on extreme offsets.
	uv = clamp(uv, vec2(0.0), vec2(1.0));

	COLOR = texture(TEXTURE, uv);
}
