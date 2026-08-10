extends Control
class_name HeroCardView

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")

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

## DEBUG (additive): reports each population step so a silent failure in the
## set_hero chain surfaces on the main-menu debug label instead of leaving a
## blank card. step = phase name; ok = post-condition met; detail = why/what.
signal card_debug(step: String, ok: bool, detail: String)

# ---- Scene node references ----
@onready var card_root: PanelContainer = $CardRoot
@onready var card_background: ColorRect = $CardRoot/Layers/CardBackground
@onready var background_texture: TextureRect = $CardRoot/Layers/BackgroundTexture
@onready var portrait_rect: TextureRect = $CardRoot/Layers/PortraitLayer
@onready var frame_overlay: TextureRect = $CardRoot/Layers/FrameOverlay
@onready var rim_glow_overlay: ColorRect = $CardRoot/Layers/RimGlowOverlay
@onready var particle_layer: GPUParticles2D = $CardRoot/Layers/ParticleLayer

# Info panel nodes
@onready var name_label: Label = $CardRoot/InfoPanel/NameLabel
@onready var element_badge: Label = $CardRoot/InfoPanel/ElementBadge
@onready var element_icon: TextureRect = $CardRoot/InfoPanel/ElementIcon
@onready var tier_label: Label = $CardRoot/InfoPanel/TierLabel
@onready var rarity_stars: Label = $CardRoot/InfoPanel/RarityStars
@onready var gear_swatch: ColorRect = $CardRoot/InfoPanel/GearRow/GearSwatch as ColorRect
@onready var gear_tier_label: Label = $CardRoot/InfoPanel/GearRow/GearTierLabel as Label
@onready var stat_hp: Label = $CardRoot/InfoPanel/Stats/HP/HP_Label
@onready var stat_atk: Label = $CardRoot/InfoPanel/Stats/ATK/ATK_Label
@onready var stat_def: Label = $CardRoot/InfoPanel/Stats/DEF/DEF_Label
@onready var stat_spd: Label = $CardRoot/InfoPanel/Stats/SPD/SPD_Label
@onready var stat_hp_icon: TextureRect = $CardRoot/InfoPanel/Stats/HP/HP_Icon
@onready var stat_atk_icon: TextureRect = $CardRoot/InfoPanel/Stats/ATK/ATK_Icon
@onready var stat_def_icon: TextureRect = $CardRoot/InfoPanel/Stats/DEF/DEF_Icon
@onready var stat_spd_icon: TextureRect = $CardRoot/InfoPanel/Stats/SPD/SPD_Icon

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
	card_debug.emit("set_hero:start", true, "hero=%s" % (hero.display_name if hero != null else "null"))
	if not is_node_ready():
		await ready
		# If the node still isn't ready after awaiting, the coroutine likely
		# stalled — report it so the blank card points here.
		if not is_node_ready():
			card_debug.emit("set_hero:await_ready", false, "node never became ready; population aborted")
			return
	_apply_element_theme()
	card_debug.emit("apply_element_theme", true, "rim/foil params set (guarded)")
	_apply_frame_tier()
	card_debug.emit("apply_frame_tier", true, "tier label set")
	_apply_portrait()
	var portrait_ok := portrait_rect != null and portrait_rect.texture != null
	card_debug.emit("apply_portrait", portrait_ok, "texture=%s" % (portrait_rect.texture if portrait_ok else "null (procedural may have failed)"))
	_apply_info_panel(level)
	var info_ok := name_label != null and name_label.text == hero.display_name
	card_debug.emit("apply_info_panel", info_ok, "name='%s' (expected '%s')" % [name_label.text if name_label != null else "?", hero.display_name])
	_apply_gear_badge()
	card_debug.emit("apply_gear_badge", true, "gear badge set")
	_apply_particles()
	card_debug.emit("apply_particles", true, "emitting=%s" % (particle_layer.emitting if particle_layer else false))
	card_debug.emit("set_hero:done", true, "card populated")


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

	# Background gradient tint (procedural fallback behind the baked texture)
	if card_background:
		var bg_color := primary.darkened(0.7)
		bg_color.a = 0.9
		card_background.color = bg_color

	# Baked element backdrop (bg_<element>.png). Drawn behind the ColorRect; the
	# opaque PNG covers the procedural tint when present, and the ColorRect shows
	# through as a fallback if the asset is missing.
	if background_texture and _ELEMENT_KEYS.has(hero.primary_element):
		var bp := "res://assets/ui/cards/backgrounds/bg_%s.png" % _ELEMENT_KEYS[hero.primary_element]
		background_texture.texture = _load_baked_texture(bp)

	# Rim glow colour
	if _rim_material:
		_rim_material.set_shader_parameter("rim_color", primary)

	# Foil shader element tint (Tier 3/4 only, but set unconditionally —
	# the shader is only assigned to frame_overlay on high tiers).
	if _foil_material:
		_foil_material.set_shader_parameter("element_color", primary)
		_foil_material.set_shader_parameter("accent_color", accent)


## Resolve the res:// path of the baked frame/border PNG for an element + tier.
## Mirrors scripts/tools/generate_card_art.gd naming (frame_<element>_t<tier>.png).
## Returns "" when the element key is unknown so callers can fall back.
const _ELEMENT_KEYS := {
	ElementData.Element.PYRE: "pyre",
	ElementData.Element.AQUA: "aqua",
	ElementData.Element.TERRA: "terra",
	ElementData.Element.VENTUS: "ventus",
	ElementData.Element.FULMEN: "fulmen",
	ElementData.Element.LUX: "lux",
	ElementData.Element.UMBRA: "umbra",
	ElementData.Element.GLACIES: "glacies",
	ElementData.Element.SONA: "sona",
	ElementData.Element.AETHER: "aether",
}

static func _frame_texture_path(element: ElementData.Element, tier: int) -> String:
	if not _ELEMENT_KEYS.has(element):
		return ""
	var key: String = _ELEMENT_KEYS[element]
	var t := clampi(tier, 1, 4)
	return "res://assets/ui/cards/frames/frame_%s_t%d.png" % [key, t]


## Load a baked PNG asset. Prefers the imported resource (res:// path, which
## Godot's editor import turns into a CompressedTexture2D). The asset generator
## (scripts/tools/generate_card_art.gd) bakes these at build/asset-prep time and
## `godot --headless --import` registers them; this call is then a plain load().
static func _load_baked_texture(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if ResourceLoader.exists(res_path):
		return load(res_path) as Texture2D
	return null


func _apply_frame_tier() -> void:
	if hero == null:
		return

	var tier := hero.card_frame_tier
	# If hero has an equipped skin from WardrobeManager, check skin tier
	if hero.id != "":
		var wm = get_node_or_null("/root/WardrobeManager")
		if wm:
			var skin_id: String = wm.get_equipped_hero_skin(hero.id)
			if skin_id != "":
				var skin_path := "res://data/hero_skins/%s.tres" % skin_id
				if ResourceLoader.exists(skin_path):
					var skin = load(skin_path)
					if skin is HeroSkinData:
						# Map skin tier enum (0..4) to card frame tier
						var skin_frame_tier: int = int(skin.tier) + 1
						if skin_frame_tier > tier:
							tier = skin_frame_tier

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

	# Apply the baked frame/border texture (generated by
	# scripts/tools/generate_card_art.gd) when present; falls back silently to
	# the procedural tint if the asset is missing. The foil shader (below) still
	# overlays on Tier 3/4 for the holographic/Mythic effect.
	if frame_overlay:
		var frame_path := _frame_texture_path(hero.primary_element, tier)
		var tex := _load_baked_texture(frame_path)
		if tex != null:
			frame_overlay.texture = tex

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

	# --- Skin resolution order ---
	# 1. Equipped skin's card_art_texture  (WardrobeManager → HeroSkinData)
	# 2. Equipped skin's portrait_texture
	# 3. Hero's own card_art_texture       (set directly on HeroData resource)
	# 4. Hero's own portrait_texture
	# 5. Procedural CardPortraitGenerator  (element silhouette — always succeeds)
	var resolved_texture: Texture2D = null

	# Look up the currently equipped skin from WardrobeManager.
	if hero.id != "":
		var wm = get_node_or_null("/root/WardrobeManager")
		if wm:
			var skin_id: String = wm.get_equipped_hero_skin(hero.id)
			if skin_id != "":
				var skin_path := "res://data/hero_skins/%s.tres" % skin_id
				if ResourceLoader.exists(skin_path):
					var skin = load(skin_path)
					if skin is HeroSkinData:
						if skin.card_art_texture:
							resolved_texture = skin.card_art_texture
						elif skin.portrait_texture:
							resolved_texture = skin.portrait_texture

	# Fallback to textures stored directly on the HeroData resource.
	if resolved_texture == null:
		if hero.card_art_texture:
			resolved_texture = hero.card_art_texture
		elif hero.portrait_texture:
			resolved_texture = hero.portrait_texture

	# Final fallback: procedural 256×256 element-themed portrait.
	if resolved_texture == null:
		resolved_texture = CardPortraitGenerator.get_portrait(hero)

	portrait_rect.texture = resolved_texture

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
			if element_icon:
				element_icon.texture = null
		else:
			element_badge.text = ElementData.get_element_name(hero.primary_element)
			element_badge.modulate = elem_color
			# Baked element badge icon (icon_element_<element>.png).
			if element_icon and _ELEMENT_KEYS.has(hero.primary_element):
				var ip := "res://assets/ui/cards/icons/icon_element_%s.png" % _ELEMENT_KEYS[hero.primary_element]
				element_icon.texture = _load_baked_texture(ip)

	if rarity_stars:
		rarity_stars.text = "★".repeat(mini(hero.card_frame_tier, 4))

	# Stat display at the given level, each preceded by its baked stat icon.
	var stats := hero.get_total_stats(level)
	var stat_icons := {
		"HP": [stat_hp, stat_hp_icon, "star"],
		"ATK": [stat_atk, stat_atk_icon, "sword"],
		"DEF": [stat_def, stat_def_icon, "shield"],
		"SPD": [stat_spd, stat_spd_icon, "boot"],
	}
	for key in stat_icons.keys():
		var entry: Array = stat_icons[key]
		var label: Label = entry[0]
		var icon: TextureRect = entry[1]
		var icon_name: String = entry[2]
		if label:
			label.text = "%s %d" % [key, stats.get(key, 0)]
		if icon:
			var ip := "res://assets/ui/cards/icons/icon_%s.png" % icon_name
			icon.texture = _load_baked_texture(ip)


func _apply_gear_badge() -> void:
	if hero == null:
		return
	var tier := ""
	if hero.id != "":
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and gm.get("progression") != null:
			tier = gm.progression.get_equipped_gear(hero.id)
	set_gear_tier(tier)


## tier: "" = none (badge hidden); else a GearPassiveData tier string. Safe to
## call directly (tests / external drivers) without a live GameManager.
func set_gear_tier(tier: String) -> void:
	if gear_swatch == null or gear_tier_label == null:
		return
	if tier == "" or not GearPassiveDataClass.TIER_COLOR.has(tier):
		gear_swatch.visible = false
		gear_tier_label.visible = false
		return
	gear_swatch.visible = true
	gear_tier_label.visible = true
	var col: Color = GearPassiveDataClass.tier_color(tier)
	gear_swatch.color = col
	gear_tier_label.text = "Gear %s" % tier
	gear_tier_label.modulate = col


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
