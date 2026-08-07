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
@onready var reliquary_lantern: ReliquaryLantern3D = get_node_or_null("ReliquaryLantern3D") as ReliquaryLantern3D

# Paperdoll worn-cosmetic renderers (§20.2). One PaperdollSlot3D per slot.
# Head is the first/template slot; further slots reuse the same node class.
@onready var head_slot: PaperdollSlot3D = get_node_or_null("PaperdollHead") as PaperdollSlot3D
@onready var feet_slot: PaperdollSlot3D = get_node_or_null("PaperdollFeet") as PaperdollSlot3D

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

	# Ensure ReliquaryLantern3D node exists
	if reliquary_lantern == null:
		var lantern_scene = load("res://scenes/entities/reliquary_lantern_3d.tscn")
		if lantern_scene:
			reliquary_lantern = lantern_scene.instantiate() as ReliquaryLantern3D
			add_child(reliquary_lantern)

	# Ensure PaperdollSlot3D nodes exist (one per worn-cosmetic slot).
	if head_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			head_slot = slot_scene.instantiate() as PaperdollSlot3D
			head_slot.name = "PaperdollHead"
			head_slot.slot_name = "Head"
			add_child(head_slot)

	# Feet slot mirrors the Head slot exactly (§20.2 template reuse).
	if feet_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			feet_slot = slot_scene.instantiate() as PaperdollSlot3D
			feet_slot.name = "PaperdollFeet"
			feet_slot.slot_name = "Feet"
			# Anchor at the Moplet's feet (bottom of the ~1.1m body).
			feet_slot.position = Vector3(0.0, 0.05, 0.0)
			add_child(feet_slot)

	# Connect Wardrobe equipment changes
	var wardrobe = get_node_or_null("/root/WardrobeManager")
	if wardrobe:
		if not wardrobe.is_connected("equipment_changed", Callable(self, "_on_equipment_changed")):
			wardrobe.connect("equipment_changed", Callable(self, "_on_equipment_changed"))
		var equipped_lantern: String = wardrobe.get_equipped_cosmetic("lantern")
		if equipped_lantern != "" and reliquary_lantern != null:
			reliquary_lantern.apply_skin_by_id(equipped_lantern)
		# Paperdoll (§20.2): equip whatever Head/Feet cosmetics are stored.
		if head_slot != null:
			var equipped_head: String = wardrobe.get_equipped_cosmetic("Head")
			head_slot.equip(equipped_head)
		if feet_slot != null:
			var equipped_feet: String = wardrobe.get_equipped_cosmetic("Feet")
			feet_slot.equip(equipped_feet)

	update_visuals()


func _on_equipment_changed(slot: String, cosmetic_id: String) -> void:
	if slot == "lantern" and reliquary_lantern != null:
		reliquary_lantern.apply_skin_by_id(cosmetic_id)
	elif slot == "Head" and head_slot != null:
		head_slot.equip(cosmetic_id)
	elif slot == "Feet" and feet_slot != null:
		feet_slot.equip(cosmetic_id)


func summon_hero(hero_data = null) -> void:
	if reliquary_lantern != null:
		reliquary_lantern.summon_bloom()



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
	if reliquary_lantern != null:
		reliquary_lantern.set_delve_stance(is_delving)
	if head_slot != null:
		head_slot.is_delving = is_delving
	if feet_slot != null:
		feet_slot.is_delving = is_delving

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
