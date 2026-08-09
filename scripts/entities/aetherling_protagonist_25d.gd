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
signal eruption(encounter_data: Dictionary)   ## ferals erupt from the Delve (§14.7)
signal encounter_meter_changed(ratio: float)  ## 0..1, for HUD binding
signal delve_depth_changed(depth: int)        ## §14.3 depth stance changed

const ENCOUNTER_MEDIUM := "loam"  ## §14.4: demo plays over baseline loam

## §14.3 depth-stance speed scaler (Skim fastest/loudest -> Deep slowest/quietest).
## Mirrors the §14.7 DEPTH_MODIFIER ordering so depth trades speed for silence.
const DEPTH_SPEED_MULT := {
	EncounterMeter.Depth.SKIM: 1.25,
	EncounterMeter.Depth.MID: 1.0,
	EncounterMeter.Depth.DEEP: 0.6,
}

enum Gender { MALE, FEMALE }

## Locomotion state resolved every physics frame. Attack is intentionally out
## of scope (the protagonist summons heroes, it does not fight directly).
enum MoveState { IDLE, WALK, RUN, INTERACT, SCARED }

const MALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_male_frames.tres")
const FEMALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_female_frames.tres")

## The protagonist ships with the authored Moplet art (MALE_FRAMES/FEMALE_FRAMES),
## which is a single fixed facing driven by walk/idle + flip_h for left/right.
## The direction-aware placeholder resolver (front/back/side facings + RUN state)
## was a verified migration path, but real directional character art is still
## on hold, so that code was removed rather than kept as dead/placeholder-only
## logic. When real multi-facing art lands, re-introduce the resolver and point
## MALE_FRAMES/FEMALE_FRAMES at the new resources.

@export var current_gender: Gender = Gender.MALE
@export var surface_speed: float = 5.0
@export var delve_speed: float = 8.5
@export var is_delving: bool = false

## §14.3 depth stance (player-controlled risk/reward dial). Drives the
## Encounter Meter's depth modifier and the delve movement speed.
@export var delve_depth: EncounterMeter.Depth = EncounterMeter.Depth.MID

## §14.7 Encounter Meter: feeds on delving distance and erupts ferals when full.
## Null in unit tests where the protagonist is instanced without a world.
var encounter_meter: EncounterMeter = null
var _last_position: Vector3 = Vector3.ZERO

@onready var dirt_particles: GPUParticles3D = $DirtParticles3D
@onready var lantern_light: OmniLight3D = $LanternLight
@onready var label_3d: Label3D = $Label3D
@onready var reliquary_lantern: ReliquaryLantern3D = get_node_or_null("ReliquaryLantern3D") as ReliquaryLantern3D

# Paperdoll worn-cosmetic renderers (§20.2). One PaperdollSlot3D per slot.
# Head is the first/template slot; further slots reuse the same node class.
@onready var head_slot: PaperdollSlot3D = get_node_or_null("PaperdollHead") as PaperdollSlot3D
@onready var feet_slot: PaperdollSlot3D = get_node_or_null("PaperdollFeet") as PaperdollSlot3D
@onready var face_slot: PaperdollSlot3D = get_node_or_null("PaperdollFace") as PaperdollSlot3D

## Per-part Moplet colour slots (§20.2 free customizer). Each is stored as its
## own wardrobe slot key so the parts never share a value.
const MOPLET_COLOR_SLOTS := [
	"moplet_body_color", "moplet_ear_color", "moplet_sigil_color",
	"moplet_eye_color", "moplet_blush_color",
]

var _trail_timer: float = 0.0
var _parent: Node = null

# Per-part cosmetic colours (§20.2). Each part is its OWN field so changing one
# can never mutate another; the old single `moplet_color` mapped to body only.
var body_color: Color = Color(0.118, 0.565, 1.0)    # #1E90FF
var ear_color: Color = Color(0.118, 0.565, 1.0)
var sigil_color: Color = Color(0.62, 0.45, 0.95)
var eye_color: Color = Color(0.25, 0.35, 0.55)
var blush_color: Color = Color(1.0, 0.62, 0.66)


## Resolved per frame. Delve keeps a single facing (its animation is authored
## that way). Surface movement uses the authored walk/idle animations, mirrored
## left/right via flip_h.
var _current_state: MoveState = MoveState.IDLE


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

	# Face slot mirrors the Head slot exactly (§20.2 template reuse). Rides the
	# head anchor, so no extra offset is needed.
	if face_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			face_slot = slot_scene.instantiate() as PaperdollSlot3D
			face_slot.name = "PaperdollFace"
			face_slot.slot_name = "Face"
			add_child(face_slot)

	# Connect Wardrobe equipment changes
	var wardrobe = get_node_or_null("/root/WardrobeManager")
	if wardrobe:
		if not wardrobe.is_connected("equipment_changed", Callable(self, "_on_equipment_changed")):
			wardrobe.connect("equipment_changed", Callable(self, "_on_equipment_changed"))
		var equipped_lantern: String = wardrobe.get_equipped_cosmetic("lantern")
		if equipped_lantern != "" and reliquary_lantern != null:
			reliquary_lantern.apply_skin_by_id(equipped_lantern)
		# Paperdoll (§20.2): equip whatever Head/Feet/Face cosmetics are stored.
		if head_slot != null:
			var equipped_head: String = wardrobe.get_equipped_cosmetic("Head")
			head_slot.equip(equipped_head)
		if feet_slot != null:
			var equipped_feet: String = wardrobe.get_equipped_cosmetic("Feet")
			feet_slot.equip(equipped_feet)
		if face_slot != null:
			face_slot.blush_enabled = wardrobe.get_equipped_cosmetic("moplet_blush") == "on"
			var equipped_face: String = wardrobe.get_equipped_cosmetic("Face")
			face_slot.equip(equipped_face)
		# Re-apply each stored per-part colour independently.
		for slot_key in MOPLET_COLOR_SLOTS:
			var hex: String = wardrobe.get_equipped_cosmetic(slot_key)
			if hex != "":
				apply_part_color(slot_key, Color(hex))

	update_visuals()

	# §14.7 — spin up the Encounter Meter and forward its HUD/eruption signals
	# so the demo (and any caller) can react without knowing the meter internals.
	encounter_meter = EncounterMeter.new()
	encounter_meter.medium = ENCOUNTER_MEDIUM
	encounter_meter.eruption.connect(func(data: Dictionary):
		if is_instance_valid(self):
			eruption.emit(data))
	encounter_meter.meter_changed.connect(func(ratio: float):
		if is_instance_valid(self):
			encounter_meter_changed.emit(ratio))


func _on_equipment_changed(slot: String, cosmetic_id: String) -> void:
	if slot == "lantern" and reliquary_lantern != null:
		reliquary_lantern.apply_skin_by_id(cosmetic_id)
	elif slot == "Head" and head_slot != null:
		head_slot.equip(cosmetic_id)
	elif slot == "Feet" and feet_slot != null:
		feet_slot.equip(cosmetic_id)
	elif slot == "Face" and face_slot != null:
		face_slot.equip(cosmetic_id)
	elif slot == "moplet_blush" and face_slot != null:
		face_slot.blush_enabled = cosmetic_id == "on"
	elif slot in MOPLET_COLOR_SLOTS and cosmetic_id != "":
		apply_part_color(slot, Color(cosmetic_id))


## Apply ONE per-part colour. Each part writes to its own target and never
## touches another part's colour, so the five pickers are fully independent.
func apply_part_color(slot_key: String, color: Color) -> void:
	match slot_key:
		"moplet_body_color":
			body_color = color
			# Go through the shared shader API (sprite_modulate), not the node's
			# modulate property, which is inert under material_override.
			if sprite != null:
				sprite_modulate = color
		"moplet_ear_color":
			ear_color = color
		"moplet_sigil_color":
			sigil_color = color
			if lantern_light != null:
				lantern_light.light_color = color
		"moplet_eye_color":
			eye_color = color
			if face_slot != null:
				face_slot.set_part_color("iris", color)
		"moplet_blush_color":
			blush_color = color
			if face_slot != null:
				face_slot.set_part_color("blush", color)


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


## §14.3 — cycle the depth stance (Skim -> Mid -> Deep -> Skim). Depth trades
## speed for silence, so it is the player's core risk/reward dial while delving.
func cycle_delve_depth() -> void:
	delve_depth = (delve_depth + 1) % 3
	emit_signal("delve_depth_changed", delve_depth)
	_update_encounter_context()


## Push the current §14.3 depth stance and the active world region (§14.4
## medium + §14.7 zone danger tier) into the Encounter Meter. Called on depth
## change and every physics frame so the meter always reflects where/when the
## Aetherling is burrowing. `region_id_override` forces a region (used by tests
## and future explicit region transitions); when empty the active GameManager
## region is read.
func _update_encounter_context(region_id_override: String = "") -> void:
	if encounter_meter == null:
		return
	encounter_meter.depth = delve_depth
	var region_id := region_id_override
	if region_id == "":
		var gm := get_node_or_null("/root/GameManager")
		if gm != null and gm.world_manager != null:
			region_id = gm.world_manager.current_region_id
	encounter_meter.apply_region_context(region_id)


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
	if Input.is_action_just_pressed("char_depth"):
		cycle_delve_depth()
	if Input.is_action_just_pressed("char_interact"):
		# Small flavour: interacting while on the surface plays the scared pose.
		if not is_delving:
			_current_state = MoveState.SCARED
			play_animation(&"scared")
		get_tree().create_timer(0.8).timeout.connect(func():
			if is_instance_valid(self) and not is_delving:
				_current_state = MoveState.IDLE
				play_animation(&"idle"))

	move_dir = move_dir.normalized()
	var current_speed := surface_speed
	if is_delving:
		# §14.3 — depth stance scales delve speed (Skim fastest, Deep slowest).
		current_speed = delve_speed * float(DEPTH_SPEED_MULT.get(delve_depth, 1.0))
	velocity = move_dir * current_speed

	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# Authored Moplet art path: walk/idle only, flip_h for left/right. Delve
	# stays single-facing (its art is authored that way).
	if not is_delving and sprite != null:
		if move_dir.length() > 0.1:
			if sprite.animation != &"walk":
				play_animation(&"walk")
			face_direction(move_dir.x)
		elif sprite.animation == &"walk":
			play_animation(&"idle")

	if is_delving and move_dir.length() > 0.1:
		_trail_timer += delta
		if _trail_timer >= 0.15:
			_trail_timer = 0.0
			spawn_dirt_trail_mound()

	# §14.7 — every meter delved fills the Encounter Meter. Only horizontal
	# travel counts (burrowing forward, not bobbing in place); surface walking
	# never fills it.
	if encounter_meter != null:
		_update_encounter_context()
		if is_delving:
			var moved := Vector2(global_position.x - _last_position.x,
				global_position.z - _last_position.z).length()
			if moved > 0.0:
				encounter_meter.add_distance(moved, delta)
		_last_position = global_position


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
