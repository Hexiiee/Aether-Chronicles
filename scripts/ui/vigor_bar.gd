class_name VigorBar
extends Control

## =============================================================================
## PHASE 1 — DELVE VIGOR: Genshin-style segmented amber Vigor bar
##
## Small bar near the character in the kit's ember amber, one section per 10
## units of max Vigor, auto-hidden while full. While the exhaustion lock is on
## it shows the teaching line: "find an Ember Vent to delve again".
## Bound to a VigorPool via bind_pool(); the pool's `changed`/`exhausted`/
## `refilled` signals drive the redraw.
## =============================================================================

const AMBER := Color(1.0, 0.6, 0.25)                # kit ember
const AMBER_DIM := Color(1.0, 0.6, 0.25, 0.22)      # unlit section
const TRACK_BG := Color(0.16, 0.11, 0.06, 0.82)
const MSG_EXHAUSTED := "Find an Ember Vent to delve again"

@export var units_per_section: float = 10.0
@export var bar_size := Vector2(180.0, 12.0)
@export var auto_hide_when_full: bool = true

var pool: VigorPool = null
var _label: Label = null


func _init() -> void:
	custom_minimum_size = bar_size + Vector2(0.0, 26.0)
	_label = Label.new()
	_label.name = "MessageLabel"
	_label.add_theme_font_size_override("font_size", 15)
	_label.modulate = AMBER
	_label.text = ""
	add_child(_label)
	_label.position = Vector2(0.0, bar_size.y + 5.0)


func bind_pool(p: VigorPool) -> void:
	if pool != null and pool.is_connected("changed", _on_pool_changed):
		pool.changed.disconnect(_on_pool_changed)
	if pool != null and pool.is_connected("exhausted", _on_pool_exhausted):
		pool.exhausted.disconnect(_on_pool_exhausted)
	if pool != null and pool.is_connected("refilled", _on_pool_refilled):
		pool.refilled.disconnect(_on_pool_refilled)
	pool = p
	if pool != null:
		pool.changed.connect(_on_pool_changed)
		pool.exhausted.connect(_on_pool_exhausted)
		pool.refilled.connect(_on_pool_refilled)
	_refresh()


func _on_pool_changed(_current: float, _max_value: float) -> void:
	_refresh()


func _on_pool_exhausted() -> void:
	_refresh()


func _on_pool_refilled() -> void:
	_refresh()


func _refresh() -> void:
	if pool == null:
		visible = false
		return
	var full := pool.is_full()
	visible = not (auto_hide_when_full and full)
	if _label != null:
		_label.text = MSG_EXHAUSTED if pool.is_exhausted() else ""
	queue_redraw()


func _draw() -> void:
	if pool == null:
		return
	var max_value := pool.effective_max()
	var sections := maxi(1, int(ceil(max_value / units_per_section)))
	var seg_w := bar_size.x / sections
	var fill_float := pool.current / units_per_section   # fractional sections filled
	var gap := 1.5
	for i in sections:
		var x := seg_w * i
		var seg := Rect2(x, 0.0, seg_w - gap, bar_size.y)
		draw_rect(seg, TRACK_BG)
		var fill := clampf(fill_float - i, 0.0, 1.0)
		if fill > 0.0:
			draw_rect(Rect2(x, 0.0, (seg_w - gap) * fill, bar_size.y), AMBER)
	# Full-pool subtle border so the hidden-at-full state never reads as broken.
	if pool.is_exhausted():
		draw_rect(Rect2(0, 0, bar_size.x, bar_size.y), AMBER, false, 1.0)