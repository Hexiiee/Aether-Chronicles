shader_type spatial;

// =============================================================================
// Shared 2.5D character shader  (Phase A, deliverable 5)
// =============================================================================
// One shader for every billboarded character in the game: the Aetherling
// protagonist, combat units, and any future NPC/enemy built on Character25D.
//
// WHY A CUSTOM SHADER AND NOT THE Sprite3D BUILT-INS
// -------------------------------------------------
// Sprite3D / AnimatedSprite3D configure an *internally generated*
// StandardMaterial3D. The moment a `material_override` is assigned, that
// internal material is bypassed entirely. Concretely, these node properties
// STOP HAVING ANY EFFECT and must be re-implemented here:
//
//   node.texture / sprite_frames frame   -> `albedo_texture` uniform, pushed by
//                                           Character25D on every frame change
//   node.billboard                       -> `billboard_y` + the vertex() block
//   node.alpha_cut / alpha_scissor       -> `alpha_scissor` + ALPHA_SCISSOR_THRESHOLD
//   node.modulate                        -> `modulate_color` uniform
//   node.shaded                          -> this shader is always lit; use
//                                           `ambient_lift` to keep sprites
//                                           readable in dark scenes
//
// Character25D owns that contract. Do not assign `modulate` or `texture`
// directly on the sprite node - go through the Character25D API instead.
//
// NOTE ON ATLASES: `albedo_texture` is sampled with the quad's own UVs. Frames
// must therefore be whole Texture2D resources, not AtlasTexture regions.
// Character25D emits a warning if it detects an AtlasTexture frame.
// =============================================================================

// depth_draw_opaque + ALPHA_SCISSOR_THRESHOLD is the pairing that gives us real
// depth writes. That is the whole point of alpha-cut in a 2.5D game: sprites
// join the opaque queue, so sprite-vs-sprite and sprite-vs-geometry
// intersections resolve per-pixel through the depth buffer instead of through
// unstable per-object transparency sorting.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;

// Fragments with alpha below this are discarded. The shipped character art has
// fully binary alpha (measured: 0.0% partial-alpha pixels), so 0.5 is lossless.
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;

// Replaces Sprite3D.modulate. Alpha drives fades (e.g. the defeat dissolve).
uniform vec4 modulate_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// Hit flash: lerps the whole silhouette toward flash_color.
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

// Element tint: multiplicative, keeps luminance structure of the art.
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;

// Floor on apparent brightness so characters stay readable against dark 3D
// backdrops without going fully unshaded (they still receive real lighting).
uniform float ambient_lift : hint_range(0.0, 1.0) = 0.35;

// Bottom-up erosion, 0 = intact, 1 = fully gone.
//
// WHY NOT JUST FADE ALPHA: alpha-cut puts this material in the OPAQUE queue,
// where blending is disabled. A linear alpha fade therefore does nothing until
// it crosses `alpha_scissor`, at which point the sprite pops out in one frame.
// Dissolve is the correct fade for a cut-out sprite, and eroding from the feet
// upward reads as the character sinking into the earth - which is exactly the
// vocabulary of this game's Delve.
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;

uniform bool billboard_y = true;

void vertex() {
	if (billboard_y) {
		// Equivalent of BaseMaterial3D BILLBOARD_FIXED_Y with "keep scale":
		// yaw-only rotation toward the camera, pitch/roll locked so the
		// character never tips over when the camera looks down at it.
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]);
		// Re-apply the node's scale, which the matrix above threw away.
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);

	vec3 rgb = tex.rgb;
	rgb = mix(rgb, rgb * tint_color.rgb, tint_amount);
	rgb *= modulate_color.rgb;
	rgb = mix(rgb, flash_color.rgb, flash_amount);

	// Chunky value noise, quantised so the erosion reads as crumbling soil
	// rather than per-pixel static.
	float n = fract(sin(dot(floor(UV * 56.0), vec2(12.9898, 78.233))) * 43758.5453);
	// UV.y == 1.0 is the bottom of the sprite, so bias erosion to start there.
	float erode = clamp(dissolve * 1.4 - (1.0 - UV.y) * 0.4, 0.0, 1.0);

	ALBEDO = rgb;
	ALPHA = tex.a * modulate_color.a * step(erode, n);
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	EMISSION = rgb * ambient_lift;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
