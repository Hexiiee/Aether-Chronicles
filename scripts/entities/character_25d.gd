class_name Character25D
extends CharacterBody3D

## Base class for every 2.5D character: a 3D body driving a billboarded
## AnimatedSprite3D. Owns the four things that were previously copy-pasted (and
## quietly wrong) in each entity script:
##
##   1. AnimatedSprite3D + SpriteFrames wiring          (deliverable 2)
##   2. pixel_size derived from a real world height      (deliverable 3)
##   3. alpha-cut rendering so sprites write depth       (deliverable 4)
##   4. the shared character shader + its effect API     (deliverable 5)
##
## SCALING MODEL
## -------------
## `pixel_size` is NEVER hand-authored. It is derived from a physical height:
##
##     pixels_per_meter = opaque_height_px(reference_animation) / world_height
##     pixel_size       = 1.0 / pixels_per_meter
##
## "opaque_height_px" is the height of the texture's non-transparent bounding
## box (Image.get_used_rect()), not the canvas height, so transparent padding
## around the art cannot silently shrink the character.
##
## By default every animation shares that one pixels-per-meter value, which is
## the correct rule when all frames are authored on a common canvas. Source art
## that is cropped per-pose (as the current Moplet placeholders are) can opt out
## per animation via `animation_heights`; see ARCHITECTURE_25D.md.
##
## GROUND ALIGNMENT
## ----------------
## The sprite node's local Y is computed so the BOTTOM OF THE OPAQUE PIXELS
## lands exactly on `ground_offset` (0.0 = the body's origin plane). This
## replaces per-stance magic numbers like `sprite.position.y = 0.85`.
##
## SHADER CONTRACT
## ---------------
## Assigning a `material_override` bypasses everything Sprite3D would normally
## do for us. Therefore this class, and not the node, is responsible for the
## frame texture, billboarding, alpha cut and modulate. Use `sprite_modulate`,
## `flash_amount`, `tint_amount` etc. below; do not touch `sprite.modulate`.

const CHARACTER_SHADER: Shader = preload("res://shaders/character_25d.gdshader")

## Opaque-bounds cache, keyed by texture resource path (or instance id for
## runtime-generated textures). Image.get_used_rect() decompresses the texture,
## so we pay that cost once per distinct texture rather than once per character.
static var _bounds_cache: Dictionary = {}

@export_group("Scale")
## Physical height in metres of the opaque silhouette in `reference_animation`.
@export var world_height: float = 1.8:
	set(value):
		world_height = maxf(0.01, value)
		if is_inside_tree():
			refresh_scale()

## Animation whose opaque height defines the character's pixels-per-metre.
@export var reference_animation: StringName = &"idle":
	set(value):
		reference_animation = value
		if is_inside_tree():
			refresh_scale()

## Optional per-animation world-height overrides, for source art that is not
## authored on a shared canvas. Key: animation name (String). Value: metres.
## Leave empty to keep one constant pixels-per-metre across all animations.
@export var animation_heights: Dictionary = {}

## Where the bottom of the opaque silhouette sits relative to the body origin.
## Negative values sink the character into the ground (used by Delve stance).
@export var ground_offset: float = 0.0:
	set(value):
		ground_offset = value
		if is_inside_tree():
			_align_to_ground()

@export_group("Rendering")
@export_range(0.0, 1.0, 0.01) var alpha_scissor: float = 0.5:
	set(value):
		alpha_scissor = value
		_push_param(&"alpha_scissor", value)
		# Keep the node's own threshold in sync so Godot's internal
		# opaque/transparent classification matches the shader (see _apply_sprite_flags).
		if sprite != null:
			sprite.alpha_scissor_threshold = value

@export_range(0.0, 1.0, 0.01) var ambient_lift: float = 0.35:
	set(value):
		ambient_lift = value
		_push_param(&"ambient_lift", value)

@export var billboard_y: bool = true:
	set(value):
		billboard_y = value
		_push_param(&"billboard_y", value)

## Scale the blob shadow to match the silhouette width, if a ShadowMesh exists.
@export var auto_scale_shadow: bool = true

@export_group("Effects")
## Replaces Sprite3D.modulate (inert under material_override). Tweenable, and
## `sprite_modulate:a` is the correct target for fade-outs.
@export var sprite_modulate: Color = Color.WHITE:
	set(value):
		sprite_modulate = value
		_push_param(&"modulate_color", value)

@export var flash_color: Color = Color.WHITE:
	set(value):
		flash_color = value
		_push_param(&"flash_color", value)

@export_range(0.0, 1.0, 0.01) var flash_amount: float = 0.0:
	set(value):
		flash_amount = value
		_push_param(&"flash_amount", value)

@export var tint_color: Color = Color.WHITE:
	set(value):
		tint_color = value
		_push_param(&"tint_color", value)

@export_range(0.0, 1.0, 0.01) var tint_amount: float = 0.0:
	set(value):
		tint_amount = value
		_push_param(&"tint_amount", value)

## Bottom-up erosion, 0 = intact, 1 = gone. Use this instead of fading
## `sprite_modulate.a`: alpha-cut renders in the opaque queue, where blending is
## disabled, so an alpha fade would pop instead of fading. See the shader header.
@export_range(0.0, 1.0, 0.01) var dissolve: float = 0.0:
	set(value):
		dissolve = value
		_push_param(&"dissolve", value)

## The billboarded sprite. Named "Sprite" in scenes derived from this class.
var sprite: AnimatedSprite3D = null
## Optional flat blob shadow (a MeshInstance3D child called "ShadowMesh").
var shadow_mesh: MeshInstance3D = null
## Derived from world_height; exposed for tests and tooling.
var pixels_per_meter: float = 0.0

var _shader_material: ShaderMaterial = null
var _configured: bool = false


func _ready() -> void:
	configure_character25d()


## Idempotent. Safe to call from a subclass _ready() before its own setup, and
## safe to call again after swapping SpriteFrames at runtime.
func configure_character25d() -> void:
	sprite = _resolve_sprite()
	if sprite == null:
		push_warning("Character25D '%s' has no AnimatedSprite3D child; 2.5D rendering disabled." % name)
		return

	shadow_mesh = get_node_or_null(^"ShadowMesh") as MeshInstance3D

	if not _configured:
		_build_material()
		_apply_sprite_flags()
		if not sprite.frame_changed.is_connected(_on_sprite_frame_changed):
			sprite.frame_changed.connect(_on_sprite_frame_changed)
		if not sprite.animation_changed.is_connected(_on_sprite_animation_changed):
			sprite.animation_changed.connect(_on_sprite_animation_changed)
		if not sprite.sprite_frames_changed.is_connected(_on_sprite_frames_changed):
			sprite.sprite_frames_changed.connect(_on_sprite_frames_changed)
		_configured = true

	refresh_scale()


# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------

## Assign the animation library and (re)derive scale.
func set_sprite_frames(frames: SpriteFrames, start_animation: StringName = &"") -> void:
	if sprite == null:
		configure_character25d()
	if sprite == null:
		return
	sprite.sprite_frames = frames
	var target: StringName = start_animation if start_animation != &"" else reference_animation
	if frames != null and frames.has_animation(target):
		sprite.play(target)
	refresh_scale()


## Play an animation, falling back to the reference animation when missing so a
## typo degrades into a visible-but-wrong pose instead of an invisible character.
func play_animation(anim: StringName, restart: bool = false) -> bool:
	if sprite == null or sprite.sprite_frames == null:
		return false
	if not sprite.sprite_frames.has_animation(anim):
		push_warning("Character25D '%s': no animation '%s'." % [name, anim])
		if sprite.sprite_frames.has_animation(reference_animation):
			sprite.play(reference_animation)
			refresh_scale()
		return false
	if restart or sprite.animation != anim:
		sprite.play(anim)
	elif not sprite.is_playing():
		sprite.play(anim)
	refresh_scale()
	return true


## Recompute pixels-per-metre, pixel_size and ground alignment. Cheap; call it
## whenever the frame, animation or world_height changes.
func refresh_scale() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return

	var anim: StringName = sprite.animation
	var target_height: float = world_height
	var basis_anim: StringName = reference_animation

	# Per-animation override: this animation is measured against its own height
	# rather than inheriting the reference pixels-per-metre.
	if animation_heights.has(String(anim)):
		target_height = float(animation_heights[String(anim)])
		basis_anim = anim

	var basis_px: int = _opaque_height_px(basis_anim)
	if basis_px <= 0:
		# Reference animation missing or empty: fall back to the live frame so
		# the character is still visible at a sane size.
		basis_px = _opaque_height_px(anim)
		basis_anim = anim
		if basis_px <= 0:
			return

	pixels_per_meter = float(basis_px) / maxf(0.01, target_height)
	sprite.pixel_size = 1.0 / pixels_per_meter

	_align_to_ground()
	_sync_shader_texture()
	_update_shadow_scale()


## Height in metres actually occupied on screen by the current frame's opaque
## pixels. Equals `world_height` while showing the reference animation.
func get_current_world_height() -> float:
	if sprite == null:
		return 0.0
	return float(_opaque_height_px(sprite.animation)) * sprite.pixel_size


## Mirror the sprite horizontally from a signed X direction (0 = keep facing).
func face_direction(dir_x: float) -> void:
	if sprite == null or is_zero_approx(dir_x):
		return
	sprite.flip_h = dir_x < 0.0


## One-shot hit flash driven entirely through the shared shader.
func flash(color: Color = Color(1.0, 0.35, 0.35), attack: float = 0.06, decay: float = 0.18) -> void:
	flash_color = color
	var tw := create_tween()
	tw.tween_property(self, "flash_amount", 1.0, attack)
	tw.tween_property(self, "flash_amount", 0.0, decay)


## Per-instance shader material. Never shared between characters, so a hit
## flash on one unit cannot bleed into another.
func get_shader_material() -> ShaderMaterial:
	return _shader_material


# --------------------------------------------------------------------------
# Internals
# --------------------------------------------------------------------------

func _resolve_sprite() -> AnimatedSprite3D:
	if sprite != null and is_instance_valid(sprite):
		return sprite
	var named := get_node_or_null(^"Sprite")
	if named is AnimatedSprite3D:
		return named
	for child in get_children():
		if child is AnimatedSprite3D:
			return child
	return null


func _build_material() -> void:
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = CHARACTER_SHADER
	sprite.material_override = _shader_material
	# Push the current inspector values into the fresh material.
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
	# These configure the node's own generated material. It is bypassed while a
	# material_override is set, but keeping them correct means the character
	# still renders sanely if the override is ever cleared, and it keeps Godot's
	# internal opaque/transparent classification consistent with the shader.
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = alpha_scissor
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if billboard_y else BaseMaterial3D.BILLBOARD_DISABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.double_sided = true
	sprite.shaded = true
	sprite.modulate = Color.WHITE
	# A yaw-billboarded quad casts a nonsense shadow (it rotates with the
	# camera). The flat ShadowMesh blob is the intentional stand-in.
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _push_param(param: StringName, value: Variant) -> void:
	if _shader_material != null:
		_shader_material.set_shader_parameter(param, value)


## Sprite3D does not forward its frame texture to a material_override, so the
## shader would sample nothing without this.
func _sync_shader_texture() -> void:
	if _shader_material == null or sprite == null:
		return
	var tex := _current_texture()
	if tex is AtlasTexture:
		push_warning("Character25D '%s': AtlasTexture frames are not supported by the shared shader (UVs will not match). Use whole textures." % name)
	_shader_material.set_shader_parameter(&"albedo_texture", tex)


func _current_texture() -> Texture2D:
	if sprite == null or sprite.sprite_frames == null:
		return null
	var anim := sprite.animation
	if not sprite.sprite_frames.has_animation(anim):
		return null
	var count := sprite.sprite_frames.get_frame_count(anim)
	if count <= 0:
		return null
	return sprite.sprite_frames.get_frame_texture(anim, clampi(sprite.frame, 0, count - 1))


## Position the sprite so the bottom row of opaque pixels sits on ground_offset.
func _align_to_ground() -> void:
	if sprite == null:
		return
	var tex := _current_texture()
	if tex == null:
		return
	var bounds := _opaque_bounds(tex)
	var ps := sprite.pixel_size
	var tex_h := tex.get_height()
	# Transparent rows below the silhouette, in pixels.
	var pad_bottom := tex_h - (bounds.position.y + bounds.size.y)
	# centered quad: texture centre is at sprite.position.y.
	sprite.position.y = ground_offset + (float(tex_h) * ps * 0.5) - (float(pad_bottom) * ps)


func _update_shadow_scale() -> void:
	if not auto_scale_shadow or shadow_mesh == null or sprite == null:
		return
	var tex := _current_texture()
	if tex == null:
		return
	var bounds := _opaque_bounds(tex)
	var silhouette_w := float(bounds.size.x) * sprite.pixel_size
	var base_radius := 0.5
	if shadow_mesh.mesh is CylinderMesh:
		base_radius = maxf(0.01, (shadow_mesh.mesh as CylinderMesh).bottom_radius)
	var desired_radius := maxf(0.05, silhouette_w * 0.42)
	var factor := desired_radius / base_radius
	shadow_mesh.scale = Vector3(factor, 1.0, factor)


func _opaque_height_px(anim: StringName) -> int:
	if sprite == null or sprite.sprite_frames == null:
		return 0
	if not sprite.sprite_frames.has_animation(anim):
		return 0
	if sprite.sprite_frames.get_frame_count(anim) <= 0:
		return 0
	var tex := sprite.sprite_frames.get_frame_texture(anim, 0)
	if tex == null:
		return 0
	return _opaque_bounds(tex).size.y


## Non-transparent bounding box of a texture, cached per texture.
static func _opaque_bounds(tex: Texture2D) -> Rect2i:
	if tex == null:
		return Rect2i()
	var key: String = tex.resource_path
	if key.is_empty():
		key = "iid:%d" % tex.get_instance_id()
	if _bounds_cache.has(key):
		return _bounds_cache[key]

	var rect := Rect2i(Vector2i.ZERO, Vector2i(tex.get_width(), tex.get_height()))
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			# Best-effort: a VRAM-compressed texture cannot be scanned cheaply.
			# Import settings for character art keep these lossless (see
			# ARCHITECTURE_25D.md, deliverable 6) so this branch should not hit.
			push_warning("Character25D: '%s' is VRAM-compressed; falling back to full-canvas bounds." % key)
		else:
			var used := img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				rect = used
	_bounds_cache[key] = rect
	return rect


func _on_sprite_frame_changed() -> void:
	_sync_shader_texture()
	_align_to_ground()


func _on_sprite_animation_changed() -> void:
	refresh_scale()


func _on_sprite_frames_changed() -> void:
	refresh_scale()
