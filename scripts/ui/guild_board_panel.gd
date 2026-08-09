extends Control

# =============================================================================
# GUILD MESSAGE BOARD PANEL (Feature 3, UI pass)
#
# Shows the active guild's board: member notes + automated system posts. The
# board is scoped to guild members (GuildBoardManager.get_posts(guild_id,
# viewer_is_member)); non-members see nothing. Members can leave a note from
# this panel.
#
# CONSISTENCY RULE (same as location messages / whispers): note text is
# LIST-SELECTED from a curated set — there is NO free-text field. Even though
# the board is guild-scoped today, the project's social layer is deliberately
# free-text-free (the §27.10 "no free-text method exists" principle), and a
# guild is only ever formed among connected peers — so there is no realistic
# stranger-injection path, but the preset pattern is used anyway to keep one
# consistent, moderation-free social API across every feature.
# =============================================================================

const GuildBoardManager = preload("res://scripts/systems/guild_board_manager.gd")

# Curated guild-board note phrases. No free-text input anywhere.
const GUILD_NOTE_PRESETS: Array[String] = [
	"Raid at midnight — bring your best team!",
	"Guild Battle this weekend, sign up!",
	"Saving treasury for the Enclave Banner.",
	"Congrats on the recent level milestone!",
	"Need two more for the resonance squad.",
	"Defense vote cast — see you Saturday.",
	"Welcome to the guild, new member!",
	"Dungeon rotation looks brutal this week.",
]

@onready var title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var posts_box: VBoxContainer = $Panel/VBox/PostsScroll/PostsBox
@onready var note_list: ItemList = $Panel/VBox/NoteRow/NoteList
@onready var note_btn: Button = $Panel/VBox/NoteRow/PostNoteButton
@onready var hint_label: Label = $Panel/VBox/HintLabel

var manager: RefCounted = null
var guild_id: String = ""
var author_id: String = ""
var is_member: bool = false


func _ready() -> void:
	if close_btn != null:
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.pressed.connect(_on_close)
	if note_btn != null:
		note_btn.focus_mode = Control.FOCUS_NONE
		note_btn.pressed.connect(_on_post_note)
	_build_note_list()
	_refresh()


## Open the board. `mgr` is the GuildBoardManager, `gid` the active guild, and
## `viewer_member` gates the scoped read.
func open(mgr: RefCounted, gid: String, author: String, viewer_member: bool) -> void:
	manager = mgr
	guild_id = gid
	author_id = author
	is_member = viewer_member
	visible = true
	_refresh()


func _build_note_list() -> void:
	if note_list == null:
		return
	note_list.clear()
	for i in range(GUILD_NOTE_PRESETS.size()):
		note_list.add_item("%d.  %s" % [i + 1, GUILD_NOTE_PRESETS[i]])


func _refresh() -> void:
	if manager == null or posts_box == null:
		return
	for c in posts_box.get_children():
		c.queue_free()

	var posts: Array = manager.get_posts(guild_id, is_member)
	if title_label != null:
		title_label.text = "Guild Board — %s" % guild_id if guild_id != "" else "Guild Board"
	if not is_member:
		var lbl := Label.new()
		lbl.text = "You are not a member of this guild — board hidden."
		posts_box.add_child(lbl)
		if note_list != null:
			note_list.visible = false
		if note_btn != null:
			note_btn.disabled = true
		if hint_label != null:
			hint_label.text = "Join the guild to read and post."
		return
	if note_list != null:
		note_list.visible = true
	if note_btn != null:
		note_btn.disabled = false
	if hint_label != null:
		hint_label.text = "%d post(s) · member notes + system updates" % posts.size()

	if posts.is_empty():
		var empty := Label.new()
		empty.text = "No posts yet. Leave the first note!"
		posts_box.add_child(empty)
		return

	for p in posts:
		posts_box.add_child(_make_post_row(p))


func _make_post_row(p: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var kind_lbl := Label.new()
	kind_lbl.custom_minimum_size = Vector2(64, 0)
	kind_lbl.text = "[SYS]" if p.get("kind", "") == "system" else "[note]"
	var text_lbl := Label.new()
	text_lbl.custom_minimum_size = Vector2(360, 0)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.text = str(p.get("text", ""))
	text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if p.get("kind", "") == "system":
		kind_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	row.add_child(kind_lbl)
	row.add_child(text_lbl)
	return row


func _selected_note_id() -> int:
	if note_list == null:
		return -1
	var sel: Array = note_list.get_selected_items()
	return sel[0] if sel.size() > 0 else -1


func _on_post_note() -> void:
	if manager == null or not is_member:
		return
	var idx: int = _selected_note_id()
	if idx < 0 or idx >= GUILD_NOTE_PRESETS.size():
		return
	manager.add_member_post(guild_id, author_id, GUILD_NOTE_PRESETS[idx])
	_refresh()


func _on_close() -> void:
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close()
