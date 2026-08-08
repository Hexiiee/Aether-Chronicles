extends Control
class_name ElementCard

## Element tile shown in the main-menu grid.
##
## VISUAL PASS: the icon slot renders a procedural glowing gem-orb
## (element_orb.gdshader) instead of a flat colour square, and undiscovered
## elements render a silhouetted, softly-glowing dormant orb instead of the old
## magenta "???" text. Styling is applied through `apply_burrow_style()` so the
## grid can opt in; without it the card falls back to its original flat look and
## every existing test keeps passing.

@onready var panel: PanelContainer = _get_node_by_name("Panel") as PanelContainer
@onready var icon: TextureRect = _get_node_by_name("Icon") as TextureRect
@onready var name_label: Label = _get_node_by_name("NameLabel") as Label
@onready var type_label: Label = _get_node_by_name("TypeLabel") as Label

## Set by the grid when the burrow visual pass is active.
var _burrow_styled: bool = false
## Cached so a re-render (e.g. after a discovery) re-applies the orb.
var _last_element: int = -1
var _last_locked: bool = false

func _get_node_by_name(node_name: String) -> Node:
	if node_name == "Panel":
		return get_node_or_null("Panel")
	var res = get_node_or_null("Panel/Margin/VBox/" + node_name)
	if not res: res = get_node_or_null("Panel/VBox/" + node_name)
	if not res: res = find_child(node_name, true, false)
	return res

# Helper — route all element colours through AccessibilityManager when available
func _element_color(element: ElementData.Element) -> Color:
	if is_inside_tree():
		var am = get_node_or_null("/root/AccessibilityManager")
		if am:
			return am.get_element_color(int(element))
	return ElementData.get_color(element)

func set_element(element: ElementData.Element) -> void:
	var is_hidden = ElementData.is_hidden(element)
	var discovered = true
	if is_hidden and is_inside_tree():
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and "element_discovery" in gm and gm.element_discovery != null:
			discovered = gm.element_discovery.is_discovered(element)

	_last_element = int(element)
	_last_locked = not discovered

	if not discovered:
		_set_locked_state()
	else:
		_set_revealed_state(element, is_hidden)

	if _burrow_styled:
		_refresh_orb()

func _set_locked_state() -> void:
	if icon:
		icon.texture = null
		# Under the burrow pass the dormant-orb shader supplies the silhouette,
		# so the node must stay untinted; the flat fallback keeps the old grey.
		icon.modulate = Color.WHITE if _burrow_styled else Color(0.3, 0.3, 0.3, 1)
	if name_label:
		# The silhouetted locked orb carries the "undiscovered" read visually, so
		# the label no longer needs the magenta "???" shout.
		name_label.text = "Undiscovered" if _burrow_styled else "???"
	if type_label:
		type_label.text = "Locked"
		type_label.modulate = Color(0.62, 0.58, 0.72) if _burrow_styled else Color(1, 0.3, 1, 1)

func _set_revealed_state(element: ElementData.Element, is_hidden: bool) -> void:
	var elem_color := _element_color(element)
	if icon:
		var icon_path = ElementData.get_icon_path(element)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path)
			# The orb shader paints its own colour, so leave the node neutral
			# when styled — tinting it would double-apply the element hue.
			icon.modulate = Color.WHITE if _burrow_styled else elem_color
		else:
			icon.modulate = Color.WHITE if _burrow_styled else elem_color
			icon.texture = null
	if name_label:
		name_label.text = ElementData.get_element_name(element)
	if type_label:
		if is_hidden:
			type_label.text = "Hidden Element"
			type_label.modulate = elem_color.lightened(0.3)
		else:
			type_label.text = "Core Element"
			type_label.modulate = elem_color.lightened(0.2)

# ── Burrow visual pass (additive, presentational only) ────────────────────────

## Apply the glowing-orb / carved-tile look. Safe to call before or after
## set_element; the orb is (re)built from the cached element state.
func apply_burrow_style() -> void:
	_burrow_styled = true

	# Carved soil-tile plate behind each element.
	if panel != null and is_instance_valid(panel):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.118, 0.086, 0.062, 0.82)
		sb.border_color = Color(0.320, 0.230, 0.145, 0.90)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		sb.shadow_color = Color(0, 0, 0, 0.40)
		sb.shadow_size = 7
		panel.add_theme_stylebox_override("panel", sb)

	# Rustic typography to match the rest of the menu.
	var display := MenuBurrowTheme.display_font()
	var body := MenuBurrowTheme.body_font()
	if name_label != null and is_instance_valid(name_label):
		if display != null:
			name_label.add_theme_font_override("font", display)
		name_label.add_theme_font_size_override("font_size", 19)
		name_label.add_theme_color_override("font_color", MenuBurrowTheme.PARCHMENT)
		name_label.add_theme_color_override("font_outline_color", Color(0.07, 0.04, 0.02, 0.9))
		name_label.add_theme_constant_override("outline_size", 4)
	if type_label != null and is_instance_valid(type_label):
		if body != null:
			type_label.add_theme_font_override("font", body)
		type_label.add_theme_font_size_override("font_size", 14)

	# Give the orb room to breathe inside the tile.
	if icon != null and is_instance_valid(icon):
		icon.custom_minimum_size = Vector2(0, 84)

	# Re-run the element pass if one already happened. The grid renders its cards
	# in _ready(), before the menu opts the grid into this style, so the first
	# set_element() ran with _burrow_styled == false and left the old flat
	# treatment (notably the magenta "???" locked text) on the labels.
	if _last_element >= 0:
		if _last_locked:
			_set_locked_state()
		else:
			_set_revealed_state(_last_element as ElementData.Element,
				ElementData.is_hidden(_last_element as ElementData.Element))

	_refresh_orb()

## Build/refresh the orb material from the cached element + locked state.
func _refresh_orb() -> void:
	if icon == null or not is_instance_valid(icon):
		return
	if _last_element < 0:
		return
	var elem_color := _element_color(_last_element as ElementData.Element)
	var mat := MenuBurrowTheme.make_orb_material(elem_color, _last_locked)
	if mat == null:
		return
	# The shader paints the whole rect procedurally, so it needs a non-null
	# texture to have UVs to sample. A 1x1 white pixel is the cheapest carrier
	# and keeps the element PNGs optional.
	if icon.texture == null:
		icon.texture = _white_pixel()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.material = mat

static var _white_px: ImageTexture = null

## 1x1 opaque white texture shared by every card — a UV carrier for the shader.
static func _white_pixel() -> ImageTexture:
	if _white_px != null:
		return _white_px
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color.WHITE)
	_white_px = ImageTexture.create_from_image(img)
	return _white_px
