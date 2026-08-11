extends Control

const TipData := preload("res://scripts/systems/tip_data.gd")

# =============================================================================
# AETHERWALKER'S CODEX — Codex Menu
#
# A permanent, always-available compendium of every UNLOCKED tip. Reachable from
# the main menu at all times. Players can search by text and filter by category
# (Progression / Cosmetics / Social / Combat / Economy). Locked tips are NEVER
# shown — only what the player has actually encountered. The Codex stays
# available even when contextual tips are disabled in settings.
# =============================================================================

signal closed

@onready var title_label: Label = $Panel/VBox/Header/Title
@onready var close_button: Button = $Panel/VBox/Header/Close
@onready var search_box: LineEdit = $Panel/VBox/Search
@onready var category_row: HBoxContainer = $Panel/VBox/Categories
@onready var list_container: ScrollContainer = $Panel/VBox/List
@onready var list_vbox: VBoxContainer = $Panel/VBox/List/ListVBox
@onready var empty_hint: Label = $Panel/VBox/EmptyHint

# Currently selected category filter; null = All.
var _selected_category: int = -1
var _all_unlocked: Array[TipData] = []


func _ready() -> void:
	_build_category_buttons()
	_populate()
	search_box.text_changed.connect(_on_search_changed)
	close_button.pressed.connect(_on_close)
	_unhandled_input_connect()


func _unhandled_input_connect() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_close()
		get_viewport().set_input_as_handled()


func _build_category_buttons() -> void:
	# "All" first.
	var all := Button.new()
	all.text = "All"
	all.pressed.connect(func(): _select_category(-1, all))
	category_row.add_child(all)
	for cat in [TipData.Category.PROGRESSION, TipData.Category.COSMETICS,
			TipData.Category.SOCIAL, TipData.Category.COMBAT, TipData.Category.ECONOMY]:
		var b := Button.new()
		b.text = TipData.label_for_category(cat)
		b.pressed.connect(func(): _select_category(cat, b))
		category_row.add_child(b)
	_select_category(-1, all)


func _select_category(cat: int, btn: Button) -> void:
	_selected_category = cat
	for child in category_row.get_children():
		if child is Button:
			child.button_pressed = (child == btn)
	_populate()


func _on_search_changed(_new_text: String) -> void:
	_populate()


func _populate() -> void:
	var tm = get_node_or_null("/root/TutorialManager")
	_all_unlocked = tm.get_unlocked_tips() if tm != null else []
	var query := search_box.text.strip_edges().to_lower() if search_box else ""
	# Clear list.
	for child in list_vbox.get_children():
		child.queue_free()

	var shown := 0
	var sorted := _all_unlocked.duplicate()
	sorted.sort_custom(func(a: TipData, b: TipData): return a.title < b.title)

	for tip in sorted:
		if _selected_category != -1 and int(tip.category) != _selected_category:
			continue
		if query != "" and not (tip.title.to_lower().contains(query) or tip.explanation.to_lower().contains(query)):
			continue
		list_vbox.add_child(_make_row(tip))
		shown += 1

	if empty_hint:
		empty_hint.visible = (shown == 0)


func _make_row(tip: TipData) -> Control:
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.11, 0.18, 0.9)
	sb.set_corner_radius_all(8)
	row.add_theme_stylebox_override("panel", sb)
	var vbox := VBoxContainer.new()
	row.add_child(vbox)
	var head := HBoxContainer.new()
	vbox.add_child(head)
	var cat_label := Label.new()
	cat_label.text = "[%s]" % tip.category_label()
	cat_label.modulate = _category_color(tip.category)
	head.add_child(cat_label)
	var title := Label.new()
	title.text = tip.title
	title.add_theme_font_size_override("font_size", 18)
	title.size_flags_horizontal = 3
	head.add_child(title)
	var body := Label.new()
	body.text = tip.explanation
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(body)
	return row


func _category_color(cat: int) -> Color:
	match cat:
		TipData.Category.PROGRESSION:
			return Color("#9B59B6")
		TipData.Category.COSMETICS:
			return Color("#DA70D6")
		TipData.Category.SOCIAL:
			return Color("#1E90FF")
		TipData.Category.COMBAT:
			return Color("#FF4500")
		TipData.Category.ECONOMY:
			return Color("#F1C40F")
		_:
			return Color("#9B59B6")


func _on_close() -> void:
	closed.emit()
	queue_free()
