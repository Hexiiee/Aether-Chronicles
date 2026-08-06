extends Control
class_name HeroCardView

## Interactive 2.5D Hero Card View — Aetherial Chronicles
##
## A rich, multi-layered card component that renders any HeroData as a visually
## distinct hero card with element-specific theming, frame tier rendering,
## mouse-driven parallax tilt, rim glow animation, and foil shader integration.
##
## This is the "collection / deck-building" card — the full art showcase.
## The simpler HeroCard and UnitCard remain for team-builder lists and in-battle
## HUDs respectively.
##
## Layer stack (back to front):
##   0. CardBackground   — element-tinted gradient backdrop
##   1. PortraitLayer    — hero character art/cutout (parallax-shifted)
##   2. FrameOverlay     — element frame border (foil shader on Tier 3/4)
##   3. InfoPanel        — nameplate, element badge, rarity stars, stats
##   4. RimGlowOverlay   — element-coloured pulsing rim (shader-driven)
##   5. ParticleLayer    — GPUParticles2D for element ambient VFX

signal card_selected(hero: HeroData)
signal card_deselected(hero: HeroData)
signal card_hovered(hero: HeroData)

# ---- Scene node references ----
@onready var card_root: PanelContainer = $CardRoot
@onready var card_background: ColorRect = $CardRoot/Layers/CardBackground
@onready var portrait_rect: TextureRect = $CardRoot/Layers/PortraitLayer
@onready var frame_overlay: TextureRect = $CardRoot/Layers/FrameOverlay
@onready var rim_glow_overlay: ColorRect = $CardRoot/Layers/RimGlowOverlay
@onready var particle_layer: GPUParticles2D = $CardRoot/Layers/ParticleLayer

# Info panel nodes
@onready var name_label: Label = $CardRoot/InfoPanel/NameLabel
@onready var element_badge: Label = $CardRoot/InfoPanel/ElementBadge
@onready var tier_label: Label = $CardRoot/InfoPanel/TierLabel
@onready var rarity_stars: Label = $CardRoot/InfoPanel/RarityStars
@onready var stat_hp: Label = $CardRoot/InfoPanel/Stats/HP
@onready var stat_atk: Label = $CardRoot/InfoPanel/Stats/ATK
@onready var stat_def: Label = $CardRoot/InfoPanel/Stats/DEF
@onready var stat_spd: Label = $CardRoot/InfoPanel/Stats/SPD

# ---- State ----
var hero: HeroData = null
var is_selected: bool = false
var is_hovered: bool = false
var _parallax_material: ShaderMaterial = null
var _foil_material: ShaderMaterial = null
var _rim_material: ShaderMaterial = null
var _hover_tween: Tween = null


# =============================================================================
# Lifecycle
# =============================================================================

func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_setup_shaders()


func _process(_delta: float) -> void:
	if is_hovered and hero != null:
		_update_parallax_self()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_toggle_selection()


# =============================================================================
# Public API
# =============================================================================

var current_hero: HeroData:
	get:
		return hero

## Configure the card to display a specific hero.
func set_hero(hero_data: HeroData, level: int = 1) -> void:
	hero = hero_data
	if not is_node_ready():
		await ready
	_apply_element_theme()
	_apply_frame_tier()
	_apply_portrait()
	_apply_info_panel(level)
	_apply_particles()


## Convenience alias for set_hero.
func setup_card(hero_data: HeroData, level: int = 1) -> void:
	set_hero(hero_data, level)



## Programmatic selection (e.g. from team builder).
func set_selected(selected: bool) -> void:
	is_selected = selected
	_animate_rim_glow(1.0 if selected else 0.0)
	if selected:
		card_selected.emit(hero)
	else:
		card_deselected.emit(hero)


# =============================================================================
# Element Theming
# =============================================================================

func _apply_element_theme() -> void:
	if hero == null:
		return

	var colors := CardDesignData.get_color_pair(hero.primary_element)
	var primary: Color = colors[0]
	var accent: Color = colors[1]

	# Background gradient tint
	if card_background:
		var bg_color := primary.darkened(0.7)
		bg_color.a = 0.9
		card_background.color = bg_color

	# Rim glow colour
	if _rim_material:
		_rim_material.set_shader_parameter("rim_color", primary)

	# Foil shader element tint (Tier 3/4 only, but set unconditionally —
	# the shader is only assigned to frame_overlay on high tiers).
	if _foil_material:
		_foil_material.set_shader_parameter("element_color", primary)
		_foil_material.set_shader_parameter("accent_color", accent)


func _apply_frame_tier() -> void:
	if hero == null:
		return

	var tier := hero.card_frame_tier
	# If the hero hasn't been explicitly assigned a tier, use the recommended
	# default based on element / dual-aspect status.
	if tier <= 0:
		tier = CardDesignData.get_recommended_tier(hero)

	if tier_label:
		match tier:
			CardDesignData.TIER_STANDARD:
				tier_label.text = "Standard"
			CardDesignData.TIER_RARE:
				tier_label.text = "Rare"
			CardDesignData.TIER_HOLOGRAPHIC:
				tier_label.text = "Holographic"
			CardDesignData.TIER_MYTHIC:
				tier_label.text = "Mythic"

	# Apply foil shader to frame overlay for Tier 3 and 4.
	if frame_overlay and tier >= CardDesignData.TIER_HOLOGRAPHIC:
		frame_overlay.material = _foil_material

	# Dual-aspect gradient for Tier 4.
	if tier == CardDesignData.TIER_MYTHIC and hero.unison_aspect_id != "":
		var aspect = CardDesignData.get_dual_aspect(hero.unison_aspect_id)
		if aspect != null and _foil_material:
			_foil_material.set_shader_parameter("element_color", aspect["primary_color"])
			_foil_material.set_shader_parameter("accent_color", aspect["secondary_color"])


func _apply_portrait() -> void:
	if hero == null or portrait_rect == null:
		return

	# Use the hero's card art texture if available, otherwise fall back to
	# portrait, otherwise generate a procedural placeholder.
	if hero.card_art_texture:
		portrait_rect.texture = hero.card_art_texture
	elif hero.portrait_texture:
		portrait_rect.texture = hero.portrait_texture
	else:
		# Procedural 256x256 card portrait with element silhouette and patterns.
		portrait_rect.texture = CardPortraitGenerator.get_portrait(hero)


	# Apply parallax shader to portrait.
	if _parallax_material:
		portrait_rect.material = _parallax_material


func _apply_info_panel(level: int) -> void:
	if hero == null:
		return

	var elem_color := _element_color(hero.primary_element)

	if name_label:
		name_label.text = hero.display_name

	if element_badge:
		var is_hidden := ElementData.is_hidden(hero.primary_element)
		var discovered := true
		var gm = get_node_or_null("/root/GameManager")
		if is_hidden and gm != null and gm.element_discovery != null:
			discovered = gm.element_discovery.is_discovered(hero.primary_element)

		if not discovered:
			element_badge.text = "???"
			element_badge.modulate = Color(0.5, 0.5, 0.5, 1)
		else:
			element_badge.text = ElementData.get_element_name(hero.primary_element)
			element_badge.modulate = elem_color

	if rarity_stars:
		rarity_stars.text = "★".repeat(mini(hero.card_frame_tier, 4))

	# Stat display at the given level.
	var stats := hero.get_total_stats(level)
	if stat_hp:
		stat_hp.text = "HP %d" % stats.get("HP", 0)
	if stat_atk:
		stat_atk.text = "ATK %d" % stats.get("ATK", 0)
	if stat_def:
		stat_def.text = "DEF %d" % stats.get("DEF", 0)
	if stat_spd:
		stat_spd.text = "SPD %d" % stats.get("SPD", 0)


func _apply_particles() -> void:
	if hero == null or particle_layer == null:
		return

	var vfx_preset := CardDesignData.get_vfx_preset(hero)
	var colors := CardDesignData.get_color_pair(hero.primary_element)

	# Configure particles — create a minimal process material with element
	# colour. Real particle presets will be loaded from disk when available;
	# this procedural setup ensures every card has working particles even
	# before final art assets are produced.
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 45.0
	mat.initial_velocity_min = 15.0
	mat.initial_velocity_max = 30.0
	mat.gravity = Vector3(0, -20, 0)
	mat.color = colors[0]

	# Element-specific particle behaviour overrides.
	match hero.primary_element:
		ElementData.Element.PYRE:
			mat.direction = Vector3(0, -1, 0)
			mat.gravity = Vector3(0, -40, 0)
			mat.color = Color(1.0, 0.5, 0.1, 0.8)
		ElementData.Element.AQUA:
			mat.direction = Vector3(0, 1, 0)
			mat.gravity = Vector3(0, 10, 0)
			mat.color = Color(0.2, 0.7, 1.0, 0.6)
		ElementData.Element.TERRA:
			mat.direction = Vector3(1, 0, 0)
			mat.spread = 180.0
			mat.gravity = Vector3(0, 50, 0)
			mat.color = Color(0.6, 0.4, 0.2, 0.7)
		ElementData.Element.VENTUS:
			mat.direction = Vector3(1, -0.5, 0)
			mat.spread = 60.0
			mat.initial_velocity_min = 40.0
			mat.initial_velocity_max = 80.0
			mat.gravity = Vector3(0, 0, 0)
			mat.color = Color(0.8, 0.95, 1.0, 0.5)
		ElementData.Element.FULMEN:
			mat.direction = Vector3(0, -1, 0)
			mat.spread = 10.0
			mat.initial_velocity_min = 60.0
			mat.initial_velocity_max = 120.0
			mat.gravity = Vector3(0, 0, 0)
			mat.color = Color(1.0, 0.9, 0.3, 0.9)
		ElementData.Element.LUX:
			mat.direction = Vector3(0, -1, 0)
			mat.spread = 180.0
			mat.gravity = Vector3(0, -5, 0)
			mat.color = Color(1.0, 0.98, 0.8, 0.6)
		ElementData.Element.UMBRA:
			mat.direction = Vector3(0, 1, 0)
			mat.spread = 120.0
			mat.gravity = Vector3(0, 5, 0)
			mat.color = Color(0.3, 0.0, 0.5, 0.5)
		ElementData.Element.GLACIES:
			mat.direction = Vector3(0, 1, 0)
			mat.spread = 90.0
			mat.initial_velocity_min = 5.0
			mat.initial_velocity_max = 15.0
			mat.gravity = Vector3(0, 20, 0)
			mat.color = Color(0.85, 1.0, 1.0, 0.7)
		ElementData.Element.SONA:
			mat.direction = Vector3(1, 0, 0)
			mat.spread = 360.0
			mat.gravity = Vector3(0, 0, 0)
			mat.color = Color(0.85, 0.44, 0.84, 0.6)
		ElementData.Element.AETHER:
			mat.direction = Vector3(0, 0, 0)
			mat.spread = 360.0
			mat.initial_velocity_min = 10.0
			mat.initial_velocity_max = 25.0
			mat.gravity = Vector3(0, 0, 0)
			mat.color = Color(0.58, 0.0, 0.83, 0.7)

	particle_layer.process_material = mat
	particle_layer.amount = 12
	particle_layer.lifetime = 2.0
	particle_layer.emitting = true


# =============================================================================
# Shader Setup
# =============================================================================

func _setup_shaders() -> void:
	# Parallax shader — loaded from disk.
	var parallax_shader := load("res://assets/effects/cards/shaders/card_parallax.gdshader") as Shader
	if parallax_shader:
		_parallax_material = ShaderMaterial.new()
		_parallax_material.shader = parallax_shader

	# Foil shader — loaded from disk.
	var foil_shader := load("res://assets/effects/cards/shaders/card_foil.gdshader") as Shader
	if foil_shader:
		_foil_material = ShaderMaterial.new()
		_foil_material.shader = foil_shader

	# Rim glow shader — loaded from disk and applied to the rim overlay.
	var rim_shader := load("res://assets/effects/cards/shaders/element_rim.gdshader") as Shader
	if rim_shader:
		_rim_material = ShaderMaterial.new()
		_rim_material.shader = rim_shader
		_rim_material.set_shader_parameter("active", 0.0)
		if rim_glow_overlay:
			rim_glow_overlay.material = _rim_material


# =============================================================================
# Mouse Interaction
# =============================================================================

func _on_mouse_entered() -> void:
	is_hovered = true
	if hero:
		card_hovered.emit(hero)
	_animate_hover(true)


func _on_mouse_exited() -> void:
	is_hovered = false
	_animate_hover(false)
	_reset_parallax()


## Public parallax hook — reused by the main-menu Featured Hero showcase so the
## card leans toward the cursor even when the cursor is tracked by an external
## (parent) control. Pure reuse of the existing parallax/foil shader parameters.
func set_parallax(norm: Vector2) -> void:
	if _parallax_material == null:
		return
	_parallax_material.set_shader_parameter("mouse_position", norm)
	if _foil_material:
		_foil_material.set_shader_parameter("mouse_position", norm)

## Self-driven parallax when the cursor is directly over this card (in-card hover).
func _update_parallax_self() -> void:
	if _parallax_material == null:
		return
	var local_pos := get_local_mouse_position()
	var norm := Vector2(
		clampf(local_pos.x / size.x, 0.0, 1.0),
		clampf(local_pos.y / size.y, 0.0, 1.0)
	)
	set_parallax(norm)


func _reset_parallax() -> void:
	if _parallax_material:
		_parallax_material.set_shader_parameter("mouse_position", Vector2(0.5, 0.5))
	if _foil_material:
		_foil_material.set_shader_parameter("mouse_position", Vector2(0.5, 0.5))


func _animate_hover(entering: bool) -> void:
	if _hover_tween and _hover_tween.is_running():
		_hover_tween.kill()
	_hover_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if entering:
		_hover_tween.tween_property(self, "position:y", position.y - 15.0, 0.2)
		_hover_tween.parallel().tween_property(self, "scale", Vector2(1.05, 1.05), 0.2)
		# Subtle rim glow on hover (even when not selected).
		if not is_selected and _rim_material:
			_hover_tween.parallel().tween_method(_set_rim_active, 0.0, 0.4, 0.2)
	else:
		_hover_tween.tween_property(self, "position:y", position.y + 15.0, 0.25)
		_hover_tween.parallel().tween_property(self, "scale", Vector2(1.0, 1.0), 0.25)
		if not is_selected and _rim_material:
			_hover_tween.parallel().tween_method(_set_rim_active, 0.4, 0.0, 0.25)


func _animate_rim_glow(target: float) -> void:
	if _rim_material == null:
		return
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var current: float = _rim_material.get_shader_parameter("active")
	tw.tween_method(_set_rim_active, current, target, 0.3)


func _set_rim_active(value: float) -> void:
	if _rim_material:
		_rim_material.set_shader_parameter("active", value)


func _toggle_selection() -> void:
	if hero == null:
		return
	set_selected(not is_selected)


# Helper — route element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am:
		return am.get_element_color(int(element))
	return ElementData.get_color(element)
