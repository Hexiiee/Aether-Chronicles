class_name Unit25D
extends Character25D

const GearScene := preload("res://scenes/entities/protagonist_gear_3d.tscn")

## 2.5D Combat Unit: a 3D body driving a billboarded AnimatedSprite3D.
##
## Rebuilt in Phase A on Character25D (deliverable 2). It no longer carries its
## own Sprite3D/setup_visuals code - billboarding, pixel_size scaling, alpha-cut
## and the shared shader all come from the base class. The procedural hero /
## monster art is generated as a real 2-frame idle animation.

signal unit_attacked(target: Unit25D)
signal unit_died(unit: Unit25D)

@export var unit_name: String = "Hero"
@export var element_name: String = "Pyre"
@export var is_enemy: bool = false
@export var max_hp: int = 100
@export var current_hp: int = 100
## Equipped gear tier (Section 27.3) shown as a floating tier-tinted primitive,
## matching the protagonist's gear visual. Set before add_child so _ready wires it.
@export var gear_tier: String = ""

@onready var name_label: Label3D = $NameLabel
@onready var hp_label: Label3D = $HPLabel

var base_position_3d: Vector3 = Vector3.ZERO
var is_animating: bool = false
var gear_visual = null

## Section: idle life. A tiny vertical sine bob so a waiting combatant reads as
## alive rather than a frozen billboard. Paused whenever an action tween owns the
## node's global_position (attack/hit/defeat all set is_animating), and resumes
## from base_position_3d afterwards, so it never fights the combat animations.
const IDLE_BOB_AMPLITUDE: float = 0.05
const IDLE_BOB_SPEED: float = 2.2
var _bob_phase: float = 0.0


func _ready() -> void:
	world_height = 2.1 if is_enemy else 1.8
	reference_animation = &"idle"
	configure_character25d()

	if sprite != null:
		var frames := PlaceholderSpriteGenerator.create_monster_frames(element_name) if is_enemy \
			else PlaceholderSpriteGenerator.create_hero_frames(element_name)
		set_sprite_frames(frames, &"idle")

	base_position_3d = global_position
	update_hp_display()
	if name_label:
		name_label.text = "%s (%s)" % [unit_name, element_name]
		name_label.modulate = PlaceholderSpriteGenerator.get_element_color(element_name)

	# Floating gear primitive (Section 27.3): show the hero's equipped tier on
	# the combat billboard, mirroring the protagonist's gear visual.
	if gear_visual == null:
		gear_visual = GearScene.instantiate()
		gear_visual.name = "GearVisual"
		add_child(gear_visual)
	if gear_visual != null:
		gear_visual.set_gear_tier(gear_tier)

	_bob_phase = randf() * TAU


func _process(_delta: float) -> void:
	if is_animating or not is_inside_tree():
		return
	_bob_phase += _delta * IDLE_BOB_SPEED
	global_position.y = base_position_3d.y + sin(_bob_phase) * IDLE_BOB_AMPLITUDE


func update_hp_display() -> void:
	if hp_label:
		hp_label.text = "HP: %d / %d" % [current_hp, max_hp]
		var ratio := float(current_hp) / float(max_hp) if max_hp > 0 else 0.0
		if ratio > 0.5:
			hp_label.modulate = Color.GREEN
		elif ratio > 0.2:
			hp_label.modulate = Color.YELLOW
		else:
			hp_label.modulate = Color.RED


func take_damage(amount: int, is_crit: bool = false) -> void:
	current_hp = max(0, current_hp - amount)
	update_hp_display()
	# Section: combat juice — hit-flash + damage-number pop-up are both gated by
	# AccessibilityManager.juice_enabled so motion/sensitivity users can switch
	# all juice off from one place. The damage-number itself is a short, subtle
	# rise-and-fade; no scaling or colour theatrics.
	var am := _get_accessibility()
	var juice: bool = (am == null) or am.get_juice_enabled()
	if juice:
		play_hit_animation(is_crit)
		_spawn_damage_number(amount)
	else:
		# Non-juice path still updates HP; keep a minimal, non-flashing feedback.
		play_hit_animation_no_flash()
	if current_hp <= 0:
		play_defeat_animation()


func _spawn_damage_number(amount: int) -> void:
	var lbl := Label3D.new()
	lbl.text = str(amount)
	lbl.font_size = 48
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.shadow_offset = Vector2(2, 2)
	lbl.modulate = Color(1.0, 0.95, 0.7) if not is_enemy else Color(1.0, 0.5, 0.45)
	lbl.position = Vector3(0, world_height + 0.6, 0)
	add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.9, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.5).set_delay(0.15)
	tw.tween_callback(func(): lbl.queue_free())


## Hit reaction without the white/red flash (used when juice is disabled).
func play_hit_animation_no_flash() -> void:
	is_animating = true
	var kick_dir := Vector3(1, 0, 0) if is_enemy else Vector3(-1, 0, 0)
	var tw := create_tween()
	tw.tween_property(self, "global_position", base_position_3d + kick_dir * 0.15, 0.1)
	tw.tween_property(self, "global_position", base_position_3d, 0.15)
	tw.finished.connect(func(): is_animating = false)


func heal(amount: int) -> void:
	current_hp = min(max_hp, current_hp + amount)
	update_hp_display()
	var tw := create_tween()
	tw.tween_property(self, "sprite_modulate", Color(0.3, 1.5, 0.3, 1.0), 0.15)
	tw.tween_property(self, "sprite_modulate", Color.WHITE, 0.2)


func _get_accessibility() -> AccessibilityManager:
	return get_node_or_null("/root/AccessibilityManager")


func play_attack_animation(target_pos: Vector3) -> void:
	if is_animating:
		return
	is_animating = true
	var dir := (target_pos - global_position).normalized()
	var lunge_pos := global_position + dir * 1.5
	var tw := create_tween()
	tw.tween_property(self, "global_position", lunge_pos, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position", base_position_3d, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.finished.connect(func(): is_animating = false)


func play_hit_animation(_is_crit: bool = false) -> void:
	is_animating = true
	flash(Color(2.0, 0.3, 0.3), 0.1, 0.15)
	var kick_dir := Vector3(1, 0, 0) if is_enemy else Vector3(-1, 0, 0)
	var tw := create_tween()
	tw.tween_property(self, "global_position", base_position_3d + kick_dir * 0.3, 0.1)
	tw.tween_property(self, "global_position", base_position_3d, 0.15)
	tw.finished.connect(func(): is_animating = false)


func play_defeat_animation() -> void:
	is_animating = true
	var tw := create_tween()
	# Alpha-cut-correct fade: erode upward from the feet and sink into the earth.
	tw.tween_property(self, "dissolve", 1.0, 0.5)
	tw.parallel().tween_property(self, "global_position:y", global_position.y - 0.5, 0.5)
	if shadow_mesh:
		tw.parallel().tween_property(shadow_mesh, "modulate:a", 0.0, 0.5)
	tw.finished.connect(func(): emit_signal("unit_died", self))
