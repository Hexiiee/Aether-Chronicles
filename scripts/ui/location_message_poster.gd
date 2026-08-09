extends Control

# =============================================================================
# LOCATION MESSAGE POSTER PANEL (Feature 2 / 2a, UI pass)
#
# The drop UI. It shows ONLY the curated preset phrases from
# LocationMessageManager.PRESET_MESSAGES — there is no free-text field anywhere,
# so moderation infra is never needed. A whisper toggle switches the post to a
# Mirrorfen "secret": the whisper's allowed audience (guild members + the
# player's bond-partner) is RESOLVED HERE by the caller from GuildManager and
# BondManager. The panel never reaches into those managers itself to *decide*
# the audience — it asks an injected resolver — keeping LocationMessageManager
# dependency-free (per the deliberate design: allowed_ids is caller-resolved).
#
# Scope contract enforced on submit:
#   - public  -> drop_message(preset_id, region, author)
#   - whisper -> drop_whisper(preset_id, region, author, allowed_ids) where
#                allowed_ids is non-empty (the resolver supplies it)
# =============================================================================

const LocationMessageManager = preload("res://scripts/systems/location_message_manager.gd")

@onready var title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var scope_toggle: CheckButton = $Panel/VBox/ScopeRow/WhisperToggle
@onready var scope_hint: Label = $Panel/VBox/ScopeRow/ScopeHint
@onready var phrase_list: ItemList = $Panel/VBox/PhraseScroll/PhraseList
@onready var audience_label: Label = $Panel/VBox/AudienceLabel
@onready var post_btn: Button = $Panel/VBox/PostButton

var manager: RefCounted = null
var region_id: String = ""
var author_id: String = ""

## Injectable resolver: (out is Array) -> Array[String] of allowed viewer ids
## for a whisper. The host wires this to read GuildManager.current.members.keys()
## + the active bond-partner id from BondManager. When null/empty, the whisper
## toggle is disabled (you cannot whisper to nobody).
var whisper_audience_resolver: Callable = Callable()


func _ready() -> void:
	if close_btn != null:
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.pressed.connect(_on_close)
	if post_btn != null:
		post_btn.focus_mode = Control.FOCUS_NONE
		post_btn.pressed.connect(_on_post)
	if scope_toggle != null:
		scope_toggle.toggled.connect(_on_scope_toggled)
	_build_phrase_list()
	_refresh_scope_ui()


## Open the panel for a (region, author). `mgr` is the live LocationMessageManager.
func open(mgr: RefCounted, region: String, author: String) -> void:
	manager = mgr
	region_id = region
	author_id = author
	visible = true
	_refresh_scope_ui()


func _build_phrase_list() -> void:
	if phrase_list == null:
		return
	phrase_list.clear()
	for i in range(LocationMessageManager.PRESET_MESSAGES.size()):
		phrase_list.add_item("%d.  %s" % [i + 1, LocationMessageManager.PRESET_MESSAGES[i]])


func _on_scope_toggled(_on: bool) -> void:
	_refresh_scope_ui()


func _refresh_scope_ui() -> void:
	if scope_toggle == null:
		return
	var can_whisper: bool = _whisper_audience().size() > 0
	if not can_whisper:
		scope_toggle.button_pressed = false
		scope_toggle.disabled = true
	if scope_hint != null:
		scope_hint.text = "Whisper (guild + bond only)" if can_whisper else "Whisper locked — join a guild or bond first"
	var is_whisper: bool = scope_toggle.button_pressed and can_whisper
	if audience_label != null:
		if is_whisper:
			audience_label.text = "Audience: %d allowed (guild/bond)" % _whisper_audience().size()
		else:
			audience_label.text = "Audience: Public (everyone in region)"


## Resolve the whisper audience from the injected resolver. Returns [] when no
## resolver is wired or it yields nothing — a whisper must never proceed.
func _whisper_audience() -> Array:
	if not whisper_audience_resolver.is_valid():
		return []
	var res = whisper_audience_resolver.call()
	return res if res is Array else []


func _selected_preset_id() -> int:
	if phrase_list == null:
		return -1
	var idx: int = phrase_list.get_selected_items()[0] if phrase_list.get_selected_items().size() > 0 else -1
	return idx


func _on_post() -> void:
	var pid: int = _selected_preset_id()
	if pid < 0 or manager == null:
		return
	var is_whisper: bool = scope_toggle != null and scope_toggle.button_pressed and _whisper_audience().size() > 0
	var msg: Variant
	if is_whisper:
		# allowed_ids is resolved HERE by the caller; it is NOT derived inside
		# LocationMessageManager. A whisper with an empty audience is rejected.
		msg = manager.drop_whisper(pid, region_id, author_id, _whisper_audience())
	else:
		msg = manager.drop_message(pid, region_id, author_id)
	if msg != null:
		_on_close()


func _on_close() -> void:
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close()
