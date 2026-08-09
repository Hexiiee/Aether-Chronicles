extends Control

# =============================================================================
# VOLTSPIRE LEADERBOARD PANEL (UI for the in-world billboard)
#
# Five tabs, one per category. Each tab shows the top 10 PLUS the viewing
# player's own rank pinned at the bottom — never a bare top-10 with nothing for
# the player. When the player is already inside the top 10 their row is
# highlighted in place and the pinned footer says so instead of duplicating the
# line.
#
# All reads come from the LeaderboardBoard snapshot cache, so switching tabs is
# free: no backend contact unless a snapshot has aged past 15 minutes.
# =============================================================================

const LeaderboardBoardScript = preload("res://scripts/systems/leaderboard_board.gd")

const VOLT_ACCENT := Color(1.0, 0.72, 0.15)
const OWN_ROW_COLOR := Color(0.45, 0.95, 1.0)

@onready var tab_bar: TabBar = $Panel/VBox/TabBar
@onready var rows_box: VBoxContainer = $Panel/VBox/Scroll/RowsBox
@onready var own_row_label: RichTextLabel = $Panel/VBox/OwnRowPanel/OwnRowLabel
@onready var footer_label: Label = $Panel/VBox/FooterLabel
@onready var close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var scope_bar: OptionButton = $Panel/VBox/ScopeBar

var board: RefCounted = null
var _category: int = LeaderboardBoardScript.Category.ARENA_RANK
var _scope: String = ""

## Per-dungeon scopes for the Fastest Dungeon Clears tab.
var dungeon_scopes: Array = ["sunken_causeway", "emberfall_deep", "voltspire_ascent"]


func _ready() -> void:
	if close_btn != null:
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.pressed.connect(_on_close)
	if tab_bar != null:
		tab_bar.clear_tabs()
		for i in range(LeaderboardBoardScript.CATEGORY_NAMES.size()):
			tab_bar.add_tab(LeaderboardBoardScript.CATEGORY_NAMES[i])
		tab_bar.tab_changed.connect(_on_tab_changed)
	if scope_bar != null:
		scope_bar.item_selected.connect(_on_scope_selected)
	_rebuild()


## Called by the billboard. `b` is the shared LeaderboardBoard.
func open(b: RefCounted) -> void:
	board = b
	visible = true
	_rebuild()


func _on_close() -> void:
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close()


func _on_tab_changed(idx: int) -> void:
	_category = idx
	if _category == LeaderboardBoardScript.Category.FASTEST_DUNGEON:
		if _scope == "" and not dungeon_scopes.is_empty():
			_scope = dungeon_scopes[0]
	else:
		_scope = ""
	_rebuild()


func _on_scope_selected(idx: int) -> void:
	if idx >= 0 and idx < dungeon_scopes.size():
		_scope = dungeon_scopes[idx]
		_rebuild()


func _rebuild() -> void:
	if board == null or rows_box == null:
		return

	# Per-dungeon selector only matters on the dungeon tab.
	var is_dungeon: bool = _category == LeaderboardBoardScript.Category.FASTEST_DUNGEON
	if scope_bar != null:
		scope_bar.visible = is_dungeon
		if is_dungeon and scope_bar.item_count != dungeon_scopes.size():
			scope_bar.clear()
			for d in dungeon_scopes:
				scope_bar.add_item(str(d).capitalize().replace("_", " "))

	var view: Dictionary = board.get_view(_category, -1, _scope)

	if title_label != null:
		title_label.text = "VOLTSPIRE RECORDS — %s" % view["category_name"]

	for c in rows_box.get_children():
		c.queue_free()

	var top: Array = view["top"]
	if top.is_empty():
		var empty := Label.new()
		empty.text = "No records set. Be the first."
		rows_box.add_child(empty)
	else:
		for row in top:
			rows_box.add_child(_make_row(row, view, str(row.get("id", "")) == board.self_id))

	_rebuild_own_row(view)
	_rebuild_footer(view)


func _make_row(row: Dictionary, view: Dictionary, is_self: bool) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)

	var rank := Label.new()
	rank.custom_minimum_size = Vector2(70, 0)
	rank.text = "#%d" % int(row.get("rank", 0))

	var name_lbl := Label.new()
	name_lbl.custom_minimum_size = Vector2(320, 0)
	name_lbl.text = str(row.get("name", "—"))

	var score := Label.new()
	score.custom_minimum_size = Vector2(160, 0)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score.text = LeaderboardBoardScript.format_score(
		int(view["category"]), float(row.get("score", 0.0))
	)

	if is_self:
		for l in [rank, name_lbl, score]:
			l.add_theme_color_override("font_color", OWN_ROW_COLOR)

	line.add_child(rank)
	line.add_child(name_lbl)
	line.add_child(score)
	return line


## The pinned own-rank footer — shown even when the player is thousands of
## places outside the top 10.
func _rebuild_own_row(view: Dictionary) -> void:
	if own_row_label == null:
		return
	var own: Dictionary = view["own"]
	if own.is_empty():
		own_row_label.text = "[color=#888888]You are unranked in this category — set a record to appear.[/color]"
		return
	var score_text := LeaderboardBoardScript.format_score(
		int(view["category"]), float(own.get("score", 0.0))
	)
	if view["own_in_top"]:
		own_row_label.text = "[color=#73f2ff]▸ YOU — #%d of %d · %s (shown above)[/color]" % [
			int(own.get("rank", 0)), int(view["total"]), score_text
		]
	else:
		own_row_label.text = "[color=#73f2ff]▸ YOU — #%d of %d · %s[/color]" % [
			int(own.get("rank", 0)), int(view["total"]), score_text
		]


func _rebuild_footer(view: Dictionary) -> void:
	if footer_label == null:
		return
	var parts: Array = []
	parts.append("Synced %s ago" % LeaderboardBoardScript.format_countdown(
		LeaderboardBoardScript.REFRESH_INTERVAL_SEC - int(view["next_refresh_sec"])
	))
	parts.append("next sync in %s" % LeaderboardBoardScript.format_countdown(int(view["next_refresh_sec"])))
	if view["weekly"]:
		var now: int = board.now_unix()
		parts.append("weekly reset in %s" % LeaderboardBoardScript.format_countdown(
			int(view["next_weekly_reset"]) - now
		))
	else:
		parts.append("all-time")
	footer_label.text = " · ".join(parts)
