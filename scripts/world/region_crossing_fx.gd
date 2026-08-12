class_name RegionCrossingFx
extends RefCounted

## =============================================================================
## REGION CROSSING FX — shared threshold-moment visuals (2026-08-12 wall pass).
##
## Both sides of a gate crossing reuse these so the boundary reads as a real
## threshold, not a silent scene swap:
##   * The departing gate calls `fade_to_dark()` (full-screen fade to near-black
##     over ~0.35 s) while playing the gust sting.
##   * The destination controller calls `fade_in_and_banner()` in _ready (fade
##     back up) with the crossing banner text set by the gate via
##     GameManager.crossing_banner.
##
## Everything is defensively null-guarded and skips itself on headless runs so
## the test harness (which never renders) can't crash. The overlay is a
## CanvasLayer + full-rect ColorRect, so it draws over the world AND the HUD.
## =============================================================================

const FADE_OUT_SECONDS := 0.35
const FADE_IN_SECONDS := 0.5
const BANNER_HOLD_SECONDS := 2.2
const OVERLAY_COLOR := Color(0.02, 0.015, 0.03, 0.0)


## Fade the whole screen to dark. Returns the ColorRect (or null headless);
## caller is free to ignore it. The overlay frees itself after the tween.
static func fade_to_dark(root: Node, seconds: float = FADE_OUT_SECONDS) -> ColorRect:
	if root == null or DisplayServer.get_name() == "headless":
		return null
	var layer := CanvasLayer.new()
	layer.name = "RegionCrossingOut"
	layer.layer = 100
	root.add_child(layer)
	var rect := ColorRect.new()
	rect.name = "FadeOut"
	rect.color = OVERLAY_COLOR
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.modulate = Color(1, 1, 1, 0)
	var tween := rect.create_tween()
	tween.tween_property(rect, "modulate", Color(1, 1, 1, 1), seconds)
	tween.tween_callback(layer.queue_free)
	return rect


## Fade in from dark and, if `banner_text` is non-empty, flash it mid-screen
## in the lantern-gold style (same palette as the world-map burrow panel).
static func fade_in_and_banner(root: Node, banner_text: String, seconds: float = FADE_IN_SECONDS) -> void:
	if root == null or DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.name = "RegionCrossingIn"
	layer.layer = 100
	root.add_child(layer)
	var rect := ColorRect.new()
	rect.name = "FadeIn"
	rect.color = OVERLAY_COLOR
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.modulate = Color(1, 1, 1, 1)

	var label: Label = null
	if banner_text != "":
		label = Label.new()
		label.name = "CrossingBanner"
		label.text = banner_text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.add_theme_color_override("font_color", Color(0.91, 0.64, 0.24))
		label.add_theme_font_size_override("font_size", 30)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(label)
		label.modulate = Color(1, 1, 1, 0)

	var tween := layer.create_tween()
	tween.tween_property(rect, "modulate", Color(1, 1, 1, 0), seconds)
	if label != null:
		tween.parallel().tween_property(label, "modulate", Color(1, 1, 1, 1), 0.45)
		tween.chain().tween_interval(BANNER_HOLD_SECONDS)
		tween.tween_property(label, "modulate", Color(1, 1, 1, 0), 0.5)
	tween.tween_callback(layer.queue_free)
