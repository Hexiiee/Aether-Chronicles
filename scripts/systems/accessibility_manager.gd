extends Node

## =============================================================================
## AccessibilityManager — Autoload Singleton
## Implements colorblind modes, adjustable text scale, simplified controls,
## and high contrast mode. Settings persisted to user://accessibility.cfg
## =============================================================================

const SAVE_PATH := "user://accessibility.cfg"

const TEXT_SCALE_MIN := 0.75
const TEXT_SCALE_MAX := 2.0
const TEXT_SCALE_DEFAULT := 1.0

## Colorblind mode enum
enum ColorblindMode { NORMAL, PROTANOPIA, DEUTERANOPIA, TRITANOPIA, MONOCHROME }

## Element colour remapping tables per colorblind mode.
## Each table maps element int (0..9) to a Color that remains distinguishable
## in that mode — shapes and labels remain the primary discriminator; colour
## is a secondary cue that must not be the ONLY differentiator.
const ELEMENT_COLORS_NORMAL: Array = [
	Color("#FF4500"),  # 0 Pyre
	Color("#1E90FF"),  # 1 Aqua
	Color("#8B4513"),  # 2 Terra
	Color("#87CEEB"),  # 3 Ventus
	Color("#FFD700"),  # 4 Fulmen
	Color("#FFFACD"),  # 5 Lux
	Color("#4B0082"),  # 6 Umbra
	Color("#E0FFFF"),  # 7 Glacies
	Color("#DA70D6"),  # 8 Sona
	Color("#9400D3"),  # 9 Aether
]

## Protanopia (red-weak): shift red hues to amber/yellow
const ELEMENT_COLORS_PROTANOPIA: Array = [
	Color("#FFAA00"),  # Pyre  → golden amber
	Color("#005FFF"),  # Aqua  → vivid blue
	Color("#7A5500"),  # Terra → dark tan
	Color("#77BBEE"),  # Ventus → lighter blue
	Color("#FFE500"),  # Fulmen → bright yellow
	Color("#F0F0D0"),  # Lux   → pale cream
	Color("#330055"),  # Umbra → deep indigo
	Color("#CCFFFF"),  # Glacies → pale cyan
	Color("#CC66CC"),  # Sona  → soft purple-pink
	Color("#8800BB"),  # Aether → violet
]

## Deuteranopia (green-weak): shift green hues to blue/orange
const ELEMENT_COLORS_DEUTERANOPIA: Array = [
	Color("#FF6600"),  # Pyre  → vivid orange
	Color("#0055EE"),  # Aqua  → medium blue
	Color("#AA6600"),  # Terra → dark orange-brown
	Color("#99BBDD"),  # Ventus → steel blue
	Color("#FFD700"),  # Fulmen → gold
	Color("#EEEEBB"),  # Lux   → warm ivory
	Color("#440077"),  # Umbra → dark purple
	Color("#BBEEEE"),  # Glacies → powder blue
	Color("#DD77DD"),  # Sona  → pink-purple
	Color("#9911CC"),  # Aether → deep violet
]

## Tritanopia (blue-weak): shift blue hues to green/pink
const ELEMENT_COLORS_TRITANOPIA: Array = [
	Color("#FF2200"),  # Pyre  → pure red
	Color("#00BBAA"),  # Aqua  → teal-green
	Color("#664400"),  # Terra → dark brown
	Color("#88DDCC"),  # Ventus → aqua-mint
	Color("#DDCC00"),  # Fulmen → olive-gold
	Color("#FFFFAA"),  # Lux   → pale yellow
	Color("#220033"),  # Umbra → near-black purple
	Color("#99FFEE"),  # Glacies → mint
	Color("#FF88DD"),  # Sona  → hot pink
	Color("#AA00CC"),  # Aether → magenta
]

## Monochrome: visually distinct grey values (same relative lightness order)
const ELEMENT_COLORS_MONOCHROME: Array = [
	Color("#CC4444"),  # Pyre  — medium-dark
	Color("#4488CC"),  # Aqua  — medium-blue grey
	Color("#775533"),  # Terra — dark warm grey
	Color("#AABBCC"),  # Ventus — light cool grey
	Color("#CCAA00"),  # Fulmen — golden-grey
	Color("#F5F5E0"),  # Lux   — near-white
	Color("#221133"),  # Umbra — near-black
	Color("#CCEEFF"),  # Glacies — ice-white
	Color("#CC88CC"),  # Sona  — mid purple-grey
	Color("#880099"),  # Aether — dark violet
]

# ── State ─────────────────────────────────────────────────────────────────────

var colorblind_mode: int = ColorblindMode.NORMAL
var text_scale: float = TEXT_SCALE_DEFAULT
var simplified_controls: bool = false
var high_contrast: bool = false
# --- Combat juice (Section: polish pass) ---
# Master switch for hit-flash / damage numbers / camera kick. Subtle by
# default; players (and motion-sensitive users) can disable all juice here.
var juice_enabled: bool = true
# Independent gate for the camera kick specifically (the one juice effect that
# moves the whole view). Off by default so motion-sensitive users are not
# surprised; hit-flash and damage numbers remain available under juice_enabled.
var screen_shake_enabled: bool = false

## Emitted whenever any accessibility setting changes.
signal accessibility_changed

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_load_settings()
	_apply_text_scale()

# ── Colorblind API ────────────────────────────────────────────────────────────

func set_colorblind_mode(mode: int) -> void:
	colorblind_mode = int(clamp(mode, 0, ColorblindMode.MONOCHROME))
	_save_settings()
	accessibility_changed.emit()

func get_colorblind_mode() -> int:
	return colorblind_mode

## Returns the display colour for element integer 0..9 under the active mode.
func get_element_color(element_index: int) -> Color:
	var idx: int = int(clamp(element_index, 0, 9))
	match colorblind_mode:
		ColorblindMode.PROTANOPIA:
			return ELEMENT_COLORS_PROTANOPIA[idx]
		ColorblindMode.DEUTERANOPIA:
			return ELEMENT_COLORS_DEUTERANOPIA[idx]
		ColorblindMode.TRITANOPIA:
			return ELEMENT_COLORS_TRITANOPIA[idx]
		ColorblindMode.MONOCHROME:
			return ELEMENT_COLORS_MONOCHROME[idx]
		_:
			return ELEMENT_COLORS_NORMAL[idx]

# ── Text Scale API ─────────────────────────────────────────────────────────────

func set_text_scale(scale: float) -> void:
	text_scale = clamp(scale, TEXT_SCALE_MIN, TEXT_SCALE_MAX)
	_apply_text_scale()
	_save_settings()
	accessibility_changed.emit()

func get_text_scale() -> float:
	return text_scale

func _apply_text_scale() -> void:
	# ThemeDB.fallback_font_size scales all labels that do not explicitly
	# override their font size — the safest engine-wide text scaling hook
	# available in Godot 4.x without touching individual theme resources.
	var base_size: int = 16
	ThemeDB.fallback_font_size = int(round(base_size * text_scale))

# ── Simplified Controls API ───────────────────────────────────────────────────

func set_simplified_controls(enabled: bool) -> void:
	simplified_controls = enabled
	_save_settings()
	accessibility_changed.emit()

func get_simplified_controls() -> bool:
	return simplified_controls

# ── High Contrast API ─────────────────────────────────────────────────────────

func set_high_contrast(enabled: bool) -> void:
	high_contrast = enabled
	_save_settings()
	accessibility_changed.emit()

func get_high_contrast() -> bool:
	return high_contrast

# ── Combat Juice API ──────────────────────────────────────────────────────────

func set_juice_enabled(enabled: bool) -> void:
	juice_enabled = enabled
	_save_settings()
	accessibility_changed.emit()

func get_juice_enabled() -> bool:
	return juice_enabled

func set_screen_shake_enabled(enabled: bool) -> void:
	screen_shake_enabled = enabled
	_save_settings()
	accessibility_changed.emit()

func get_screen_shake_enabled() -> bool:
	return screen_shake_enabled

# ── Persistence ───────────────────────────────────────────────────────────────

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("accessibility", "colorblind_mode", colorblind_mode)
	cfg.set_value("accessibility", "text_scale", text_scale)
	cfg.set_value("accessibility", "simplified_controls", simplified_controls)
	cfg.set_value("accessibility", "high_contrast", high_contrast)
	cfg.set_value("accessibility", "juice_enabled", juice_enabled)
	cfg.set_value("accessibility", "screen_shake_enabled", screen_shake_enabled)
	cfg.save(SAVE_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return  # First run — keep defaults
	colorblind_mode = int(cfg.get_value("accessibility", "colorblind_mode", ColorblindMode.NORMAL))
	text_scale = float(cfg.get_value("accessibility", "text_scale", TEXT_SCALE_DEFAULT))
	simplified_controls = bool(cfg.get_value("accessibility", "simplified_controls", false))
	high_contrast = bool(cfg.get_value("accessibility", "high_contrast", false))
	juice_enabled = bool(cfg.get_value("accessibility", "juice_enabled", true))
	screen_shake_enabled = bool(cfg.get_value("accessibility", "screen_shake_enabled", false))
	# Clamp loaded values for safety
	colorblind_mode = int(clamp(colorblind_mode, 0, ColorblindMode.MONOCHROME))
	text_scale = clamp(text_scale, TEXT_SCALE_MIN, TEXT_SCALE_MAX)
