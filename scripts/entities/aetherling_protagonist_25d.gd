class_name AetherlingProtagonist25D
extends Character25D

## 2.5D Aetherling Protagonist Controller (Moplet)
## Handles 2.5D movement, gender selection (Male/Female), and the Delve Burrowing
## Stance with subterranean dirt trails and particle effects.
##
## Rebuilt in Phase A on Character25D (deliverable 2): the Sprite3D + manual
## texture swapping is replaced by an AnimatedSprite3D driven by pre-authored
## SpriteFrames, and billboarding / pixel_size / alpha-cut / shader all come from
## the base class. Input now goes through the Input Map (deliverable 7) and the
## delve-toggle bug is fixed (deliverable 8).

signal stance_changed(is_delving: bool)
signal gender_changed(is_female: bool)

enum Gender { MALE, FEMALE }

const MALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_male_frames.tres")
const FEMALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_female_frames.tres")

@export var current_gender: Gender = Gender.MALE
@export var surface_speed: float = 5.0
@export var delve_speed: float = 8.5
@export var is_delving: bool = false

@onready var dirt_particles: GPUParticles3D = $DirtParticles3D
@onready var lantern_light: OmniLight3D = $LanternLight
@onready var label_3d: Label3D = $Label3D

var _trail_timer: float = 0.0
var _parent: Node = null


func _ready() -> void:
	world_height = 1.1
	# The Moplet source art is cropped per pose, so each animation is sized
	# against its own opaque height rather than inheriting idle's pixels/m.
	animation_heights = {
		"idle": 1.10,
		"walk": 1.10,
		"scared": 1.02,
		"delve": 0.85,
	}
	reference_animation = &"idle"
	configure_character25d()

	if sprite != null:
		apply_gender_frames()

	_parent = get_parent()
	update_visuals()


func apply_gender_frames() -> void:
	var frames := FEMALE_FRAMES if current_gender == Gender.FEMALE else MALE_FRAMES
	var anim: StringName = &"delve" if is_delving else &"idle"
	set_sprite_frames(frames, anim)


func set_gender(gender: Gender) -> void:
	current_gender = gender
	apply_gender_frames()
	update_visuals()
	emit_signal("gender_changed", current_gender == Gender.FEMALE)


func toggle_delve() -> void:
	is_delving = not is_delving
	update_visuals()
	emit_signal("stance_changed", is_delving)


func update_visuals() -> void:
	if sprite == null:
		return

	if is_delving:
		play_animation(&"delve")
		ground_offset = -0.1
		if shadow_mesh:
			shadow_mesh.visible = false
		if dirt_particles:
			dirt_particles.emitting = true
		if label_3d:
			label_3d.text = "Aetherling (Delve Stance)"
			label_3d.modulate = Color(0.8, 0.6, 0.4)
	else:
		play_animation(&"idle")
		ground_offset = 0.0
		if shadow_mesh:
			shadow_mesh.visible = true
		if dirt_particles:
			dirt_particles.emitting = false
		if label_3d:
			var gender_name := "Female" if current_gender == Gender.FEMALE else "Male"
			label_3d.text = "Moplet (%s Aetherling)" % gender_name
			label_3d.modulate = Color(0.75, 0.6, 0.95)


func _physics_process(delta: float) -> void:
	var move_dir := Vector3.ZERO
	move_dir.x = Input.get_axis("char_left", "char_right")
	move_dir.z = Input.get_axis("char_forward", "char_back")

	# Delve toggle: edge-triggered (just_pressed) so holding the key cannot
	# re-fire every frame. (deliverable 8)
	if Input.is_action_just_pressed("char_delve"):
		toggle_delve()
	if Input.is_action_just_pressed("char_interact"):
		# Small flavour: interacting while on the surface plays the scared pose.
		if not is_delving:
			play_animation(&"scared")
			get_tree().create_timer(0.8).timeout.connect(func():
				if is_instance_valid(self) and not is_delving:
					play_animation(&"idle"))

	move_dir = move_dir.normalized()
	var current_speed := delve_speed if is_delving else surface_speed
	velocity = move_dir * current_speed

	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	if sprite != null and not is_delving:
		if move_dir.length() > 0.1:
			if sprite.animation != &"walk":
				play_animation(&"walk")
			face_direction(move_dir.x)
		elif sprite.animation == &"walk":
			play_animation(&"idle")

	if move_dir.x < 0:
		sprite.flip_h = true
	elif move_dir.x > 0:
		sprite.flip_h = false

	if is_delving and move_dir.length() > 0.1:
		_trail_timer += delta
		if _trail_timer >= 0.15:
			_trail_timer = 0.0
			spawn_dirt_trail_mound()


func spawn_dirt_trail_mound() -> void:
	if _parent == null:
		_parent = get_parent()
	if _parent == null:
		return
	var mound := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.18
	mound.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.26, 0.15)
	mat.roughness = 0.9
	mound.material_override = mat

	_parent.add_child(mound)
	mound.global_position = global_position - Vector3(0, 0.05, 0)

	var tw := create_tween()
	tw.tween_interval(1.8)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
	tw.tween_callback(mound.queue_free)
