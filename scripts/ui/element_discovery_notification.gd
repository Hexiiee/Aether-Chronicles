extends Control
class_name ElementDiscoveryNotification

## Hidden-element discovery popup.
##
## LAYOUT NOTE: the content nodes live under Panel/Margin/VBox, NOT directly
## under Panel. A PanelContainer lays out a single child across its whole rect,
## so parenting Icon/NameLabel/DescLabel directly to it stacked all three in the
## same space and rendered as an unreadable near-blank panel. The
## MarginContainer -> VBoxContainer chain is what actually stacks them.
##
## TINT NOTE: the element colour is applied to `panel.self_modulate` (the panel's
## own StyleBox only), never `panel.modulate` — `modulate` propagates to every
## descendant and washed the label text out into the element colour against a
## light background. `modulate.a` is still the animation's fade channel, so the
## reveal clip drives it from 0 -> 1 without touching the tint.

@onready var icon: TextureRect = $Panel/Margin/VBox/Icon
@onready var name_label: Label = $Panel/Margin/VBox/NameLabel
@onready var desc_label: Label = $Panel/Margin/VBox/DescLabel
@onready var stats_label: Label = $Panel/Margin/VBox/StatsLabel
@onready var panel: PanelContainer = $Panel
@onready var animation: AnimationPlayer = $AnimationPlayer
# Full-screen key-art backdrop shown behind the popup during a discovery. The
# reveal animation fades Banner + Scrim in (see element_discovery_notification.tscn).
@onready var banner: TextureRect = $Banner
@onready var scrim: ColorRect = $Scrim

## Fallback glyph size when an element has no icon PNG on disk. Keeps the panel
## from collapsing to a text-only strip.
const FALLBACK_ICON_SIZE := 96

func show_notification(element: ElementData.Element) -> void:
	var elem_color: Color = ElementData.get_color(element)

	if icon:
		var icon_path: String = ElementData.get_icon_path(element)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path)
		else:
			# No art on disk for this element — synthesise a soft orb so the
			# panel still reads as "an element was revealed" instead of blank.
			icon.texture = _make_orb_texture(elem_color)
		icon.modulate = Color.WHITE

	if name_label:
		name_label.text = "Hidden Element Discovered: %s" % ElementData.get_element_name(element)
		name_label.add_theme_font_size_override("font_size", 28)
		name_label.add_theme_color_override("font_color", elem_color.lightened(0.45))

	if desc_label:
		desc_label.text = ElementData.UNLOCK_CONDITIONS.get(element, "")
		desc_label.add_theme_font_size_override("font_size", 18)
		desc_label.add_theme_color_override("font_color", Color(0.88, 0.85, 0.80))

	if stats_label:
		stats_label.text = _format_stats(element)
		stats_label.add_theme_font_size_override("font_size", 16)
		stats_label.add_theme_color_override("font_color", Color(0.72, 0.68, 0.62))

	if banner:
		# Full-screen element key-art behind the popup. KEEP_ASPECT_CENTERED
		# letterboxes the 16:9 banner so it is never cropped; alpha is driven 0->1
		# by the reveal animation. Loaded via Image so it works without a cached
		# import (headless / first run); falls back silently if the art is missing.
		var banner_path: String = ElementData.get_banner_path(element)
		if banner_path != "" and FileAccess.file_exists(banner_path):
			var img := Image.load_from_file(banner_path)
			if img != null:
				banner.texture = ImageTexture.create_from_image(img)
		banner.modulate = Color(1, 1, 1, 0)

	if panel:
		# Give the popup a real backing plate instead of the default theme panel,
		# so the content sits on a dark, element-trimmed surface rather than the
		# flat white rect this used to render as.
		panel.add_theme_stylebox_override("panel", _make_panel_style(elem_color))
		# self_modulate: tints the panel's own StyleBox WITHOUT dragging every
		# child label along with it (which is what modulate would do).
		panel.self_modulate = Color.WHITE
		panel.modulate = Color(1, 1, 1, 0)

	if animation:
		animation.play("reveal")
		await animation.animation_finished
	queue_free()

## Compact stat readout so the panel carries real content, not just a name.
func _format_stats(element: ElementData.Element) -> String:
	var s: Dictionary = ElementData.get_base_stats(element)
	if s.is_empty():
		return ""
	return "HP %d   ATK %d   DEF %d   SPD %d\nEVA %d   CRT %d   LCK %d" % [
		int(s.get("HP", 0)), int(s.get("ATK", 0)), int(s.get("DEF", 0)),
		int(s.get("SPD", 0)), int(s.get("EVA", 0)), int(s.get("CRT", 0)),
		int(s.get("LCK", 0)),
	]

## Dark backing plate with an element-coloured border + soft glow.
func _make_panel_style(elem_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.06, 0.97)
	sb.border_color = elem_color
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(elem_color.r, elem_color.g, elem_color.b, 0.35)
	sb.shadow_size = 18
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

## Radial-falloff orb used when an element has no icon PNG. Generated in-engine
## so a missing art file degrades to a themed glow rather than an empty slot.
func _make_orb_texture(elem_color: Color) -> ImageTexture:
	var dim := FALLBACK_ICON_SIZE
	var img := Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := float(dim) * 0.5
	for y in dim:
		for x in dim:
			var d := Vector2(x - center, y - center).length() / center
			if d > 1.0:
				continue
			var core: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.6)
			var c := elem_color.lightened(core * 0.55)
			c.a = clampf(core * 1.4, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)
