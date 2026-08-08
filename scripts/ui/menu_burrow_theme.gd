extends RefCounted
class_name MenuBurrowTheme

## =============================================================================
## MENU BURROW THEME — Aetherial Chronicles main-menu visual pass
## =============================================================================
## Purely presentational helper. Builds the underground/burrow look for the main
## menu: layered dirt-and-roots background, warm lantern key light, glowing orb
## element icons, carved-wood nav buttons and the rustic display font.
##
## DESIGN CONSTRAINTS honoured here:
##   * No logic change. Nothing in this file connects, disconnects or re-routes a
##     button signal, and nothing touches navigation, stats or save data. It only
##     assigns styleboxes, shaders, fonts and colours.
##   * Additive + null-guarded. Every lookup degrades to a no-op when a node is
##     missing, so the headless test harness and any trimmed scene still run.
##   * Palette derives from the existing element system where element colour is
##     involved (via ElementData / AccessibilityManager) — the wood/soil browns
##     are the only new values, and they are the burrow set the brief asked for.
## =============================================================================

const SHADER_BURROW := "res://assets/ui/menu/shaders/burrow_background.gdshader"
const SHADER_ORB    := "res://assets/ui/menu/shaders/element_orb.gdshader"
const SHADER_WOOD   := "res://assets/ui/menu/shaders/carved_wood.gdshader"

const FONT_DISPLAY := "res://assets/fonts/Georgia-Bold.ttf"
const FONT_BODY    := "res://assets/fonts/Georgia.ttf"
const FONT_HAND    := "res://assets/fonts/SegoePrint.ttf"

# Burrow palette — warm earth tones replacing the old flat navy/black.
const PARCHMENT   := Color(0.902, 0.835, 0.690)
const PARCHMENT_D := Color(0.760, 0.680, 0.530)
const LANTERN     := Color(1.000, 0.780, 0.420)
const SOIL_EDGE   := Color(0.180, 0.120, 0.072)

# ── Fonts ─────────────────────────────────────────────────────────────────────

static func load_font(path: String) -> FontFile:
	if not ResourceLoader.exists(path):
		return null
	var f = load(path)
	return f as FontFile

## Warm rustic serif used for the title and section headers.
static func display_font() -> FontFile:
	return load_font(FONT_DISPLAY)

## Regular-weight companion to the display face, for body copy.
static func body_font() -> FontFile:
	return load_font(FONT_BODY)

## Hand-lettered face, used for the subtitle so it reads as a scrawled note.
static func hand_font() -> FontFile:
	return load_font(FONT_HAND)

# ── Background ────────────────────────────────────────────────────────────────

## Swap a flat ColorRect for the procedural burrow scene. Returns the material so
## the caller can keep animating the lantern, or null if the shader is missing.
static func apply_burrow_background(rect: ColorRect, viewport_size: Vector2) -> ShaderMaterial:
	if rect == null or not is_instance_valid(rect):
		return null
	if not ResourceLoader.exists(SHADER_BURROW):
		return null
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_BURROW)
	var aspect: float = 1.777
	if viewport_size.y > 0.0:
		aspect = viewport_size.x / viewport_size.y
	mat.set_shader_parameter("aspect", aspect)
	rect.material = mat
	# The shader paints every pixel, so the underlying colour just needs to be
	# opaque; leaving it white would tint through on any unlit fragment.
	rect.color = Color(1, 1, 1, 1)
	return mat

# ── Element orbs ──────────────────────────────────────────────────────────────

## Build an orb material for one element. `locked` renders the silhouetted,
## softly-glowing dormant orb used for undiscovered elements.
static func make_orb_material(elem_color: Color, locked: bool) -> ShaderMaterial:
	if not ResourceLoader.exists(SHADER_ORB):
		return null
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ORB)
	mat.set_shader_parameter("element_color", elem_color)
	mat.set_shader_parameter("locked", 1.0 if locked else 0.0)
	if locked:
		# Dormant: dimmer, slower breathing, minimal shimmer.
		mat.set_shader_parameter("glow_strength", 0.55)
		mat.set_shader_parameter("pulse_speed", 0.55)
		mat.set_shader_parameter("shimmer", 0.12)
		mat.set_shader_parameter("mote_count", 2)
	else:
		mat.set_shader_parameter("glow_strength", 1.15)
		mat.set_shader_parameter("pulse_speed", 1.05)
		mat.set_shader_parameter("shimmer", 0.55)
		mat.set_shader_parameter("mote_count", 5)
	return mat

# ── Carved wood buttons ───────────────────────────────────────────────────────

## Carved-plank material for one nav button. `seed` decorrelates grain and knot
## placement so the column doesn't look like six identical stamped planks.
static func make_wood_material(seed: float) -> ShaderMaterial:
	if not ResourceLoader.exists(SHADER_WOOD):
		return null
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_WOOD)
	mat.set_shader_parameter("seed", seed)
	return mat

## Transparent styleboxes so the wood shader is what actually reads as the
## button surface. The stylebox still supplies the corner radius, border and
## content margins; only the fill is handed to the shader.
static func wood_stylebox(state: String, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	# Near-transparent: the shader material draws the plank underneath.
	match state:
		"hover":
			sb.bg_color = Color(1.0, 0.86, 0.60, 0.16)
		"pressed":
			sb.bg_color = Color(0.0, 0.0, 0.0, 0.26)
		"focus":
			sb.bg_color = Color(1.0, 0.86, 0.60, 0.10)
		_:
			sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(7)
	sb.set_border_width_all(2)
	sb.border_color = SOIL_EDGE.lerp(accent, 0.35)
	if state == "hover" or state == "focus":
		sb.border_color = accent.lerp(LANTERN, 0.45)
		sb.shadow_color = Color(LANTERN.r, LANTERN.g, LANTERN.b, 0.28)
		sb.shadow_size = 8
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

## Aged-parchment plate used behind grouped content (stats panel, element panel).
static func parchment_stylebox() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.130, 0.098, 0.070, 0.88)
	sb.border_color = Color(0.360, 0.260, 0.160, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb
