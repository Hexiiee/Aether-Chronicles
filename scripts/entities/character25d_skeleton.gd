class_name Character25DSkeleton
extends Character25D

# =============================================================================
# CHARACTER25D -> SKELETON2D CUTOUT-RIG ADAPTER
#
# Reuses Character25D's billboard + shared shader + ground-alignment + flash /
# dissolve pipeline, but instead of an AnimatedSprite3D fed by SpriteFrames it
# shows a LIVE Skeleton2D cutout rig rendered into a SubViewport. The SubViewport
# texture is assigned to a Sprite3D "Sprite" node exactly like the old
# AnimatedSprite3D, so everything downstream (billboard, shader, shadow, scale)
# is unchanged.
#
# KEY DIFFERENCE: pixel_size is derived from the SubViewport's FIXED pixel
# height, not from per-frame opaque-bounds scanning (character_25d.gd does the
# latter for SpriteFrames). The rig silhouette changes size as bones move, so
# deriving from a fixed canvas keeps the character from jitter-scaling.
#
# Animations are forwarded to the rig's AnimationPlayer (idle / walk / ...), not
# to a SpriteFrames play(). The base class's `sprite` (AnimatedSprite3D) field is
# left null; this adapter uses its own `billboard_sprite` (Sprite3D) and
# overrides the handful of base helpers that touch `sprite`.
# =============================================================================

var billboard_sprite: Sprite3D = null
var rig_viewport: SubViewport = null
var rig_player: AnimationPlayer = null
var rig = null  # MopletRig instance (untyped to avoid class-registration coupling)


func configure_character25d() -> void:
	billboard_sprite = _resolve_sprite3d()
	if billboard_sprite == null:
		push_warning("Character25DSkeleton '%s': no Sprite3D child 'Sprite'; rig disabled." % name)
		return

	shadow_mesh = get_node_or_null(^"ShadowMesh")

	rig_viewport = get_node_or_null("RigViewport")
	if rig_viewport == null:
		push_warning("Character25DSkeleton '%s': no RigViewport child; rig disabled." % name)
		return
	# Keep the offscreen rig rendering every frame so the billboard texture is live.
	rig_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	rig_player = rig_viewport.find_child("AnimationPlayer", true, false) as AnimationPlayer
	rig = rig_viewport.find_child("Skeleton2D", true, false)

	if not _configured:
		_build_material()
		_apply_sprite_flags()
		_configured = true

	refresh_scale()


func _resolve_sprite3d() -> Sprite3D:
	var named = get_node_or_null(^"Sprite")
	if named is Sprite3D:
		return named
	for c in get_children():
		if c is Sprite3D:
			return c
	return null


# ── Overrides of the base helpers (base versions reference the AnimatedSprite3D
#    `sprite`; these use `billboard_sprite` instead). ──────────────────────────

func _build_material() -> void:
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = CHARACTER_SHADER
	billboard_sprite.material_override = _shader_material
	_push_param(&"alpha_scissor", alpha_scissor)
	_push_param(&"ambient_lift", ambient_lift)
	_push_param(&"billboard_y", billboard_y)
	_push_param(&"modulate_color", sprite_modulate)
	_push_param(&"flash_color", flash_color)
	_push_param(&"flash_amount", flash_amount)
	_push_param(&"tint_color", tint_color)
	_push_param(&"tint_amount", tint_amount)
	_push_param(&"dissolve", dissolve)


func _apply_sprite_flags() -> void:
	billboard_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	billboard_sprite.alpha_scissor_threshold = alpha_scissor
	billboard_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if billboard_y else BaseMaterial3D.BILLBOARD_DISABLED
	billboard_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	billboard_sprite.double_sided = true
	billboard_sprite.shaded = true
	billboard_sprite.modulate = Color.WHITE
	billboard_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _sync_shader_texture() -> void:
	if _shader_material == null or billboard_sprite == null:
		return
	var tex := _current_texture()
	billboard_sprite.texture = tex
	if tex is AtlasTexture:
		push_warning("Character25DSkeleton '%s': AtlasTexture rig frames unsupported by shader." % name)
	_shader_material.set_shader_parameter(&"albedo_texture", tex)


func _current_texture() -> Texture2D:
	if rig_viewport == null:
		return null
	return rig_viewport.get_texture()


func _align_to_ground() -> void:
	if billboard_sprite == null or rig_viewport == null:
		return
	var h := float(rig_viewport.size.y)
	var ps := billboard_sprite.pixel_size
	# Center the (fixed-size) viewport quad so its bottom edge sits on ground_offset.
	billboard_sprite.position.y = ground_offset + (h * ps * 0.5)


func _update_shadow_scale() -> void:
	if not auto_scale_shadow or shadow_mesh == null or billboard_sprite == null or rig_viewport == null:
		return
	var silhouette_w := float(rig_viewport.size.x) * 0.45 * billboard_sprite.pixel_size
	var base_radius := 0.5
	if shadow_mesh.mesh is CylinderMesh:
		base_radius = maxf(0.01, (shadow_mesh.mesh as CylinderMesh).bottom_radius)
	var desired_radius := maxf(0.05, silhouette_w * 0.42)
	var factor := desired_radius / base_radius
	shadow_mesh.scale = Vector3(factor, 1.0, factor)


func refresh_scale() -> void:
	if billboard_sprite == null or rig_viewport == null:
		return
	var vh := float(rig_viewport.size.y)
	pixels_per_meter = vh / maxf(0.01, world_height)
	billboard_sprite.pixel_size = 1.0 / pixels_per_meter
	_align_to_ground()
	_sync_shader_texture()
	_update_shadow_scale()


func get_current_world_height() -> float:
	if billboard_sprite == null or rig_viewport == null:
		return 0.0
	return float(rig_viewport.size.y) * billboard_sprite.pixel_size


## Forwards to the rig's AnimationPlayer. Falls back to the reference animation
## when a clip is missing, so a typo degrades to a visible pose, not invisibility.
func play_animation(anim: StringName, restart: bool = false) -> bool:
	if rig_player == null:
		return false
	if not rig_player.has_animation(anim):
		push_warning("Character25DSkeleton '%s': no rig animation '%s'." % [name, anim])
		if rig_player.has_animation(reference_animation):
			rig_player.play(reference_animation)
			refresh_scale()
		return false
	if restart or rig_player.current_animation != anim:
		rig_player.play(anim)
	elif not rig_player.is_playing():
		rig_player.play(anim)
	refresh_scale()
	return true


func face_direction(dir_x: float) -> void:
	if billboard_sprite == null or is_zero_approx(dir_x):
		return
	billboard_sprite.flip_h = dir_x < 0.0
