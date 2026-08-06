extends Control

## =============================================================================
## HERO GIFT CEREMONY — Stonewarren opening story beat + first-hero choice
##
## A reusable, self-contained UI flow:
##   1. INTRO    — the Warden greets the player.
##   2. CHOICE   — "Trust the Lantern's fate, or choose with your own eyes?"
##                 -> Random (fate roll) | Choose (browse all 150)
##   3a. RANDOM  — animated Lantern roll, lands on one hero.
##   3b. CHOOSE  — scrollable, element-filterable codex browse (all 150).
##   4. DETAIL   — full hero card (reuses HeroCardView VFX) + Confirm / Cancel.
##                 Cancel returns to the path it came from (reroll / browse).
##   Confirm -> emits hero_chosen(hero); the hub adds the hero, lights the
##   beacon, and plays the existing Lantern-bloom.
##
## All decision rules come from HeroGiftLogic (unit-tested separately). This
## script is presentation + navigation only.
## =============================================================================

signal hero_chosen(hero: HeroData)
signal ceremony_cancelled()

enum State { INTRO, CHOICE, RANDOM, CHOOSE, DETAIL }

const HERO_CARD_SCENE := "res://scenes/ui/hero_card_view.tscn"

var _logic := HeroGiftLogic.new()
var _rng := RandomNumberGenerator.new()

var _origin: String = "random"          # which path the detail came from
var _current_hero: HeroData = null

# Panels (built in _ready, toggled per state)
var _intro_panel: PanelContainer = null
var _choice_panel: PanelContainer = null
var _random_panel: PanelContainer = null
var _browse_panel: PanelContainer = null
var _detail_panel: PanelContainer = null

var _roll_label: Label = null
var _browse_grid: GridContainer = null
var _browse_filter: OptionButton = null
var _detail_card: HeroCardView = null
var _detail_lore: Label = null
var _detail_title: Label = null

# Roll animation state
var _rolling: bool = false
var _roll_elapsed: float = 0.0
var _roll_accum: float = 0.0
var _roll_names: Array[String] = []


func _ready() -> void:
	_rng.randomize()
	_build_backdrop()
	_build_intro()
	_build_choice()
	_build_random()
	_build_browse()
	_build_detail()
	_show_state(State.INTRO)


# -----------------------------------------------------------------------------
# Layout
# -----------------------------------------------------------------------------

func _build_backdrop() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.05, 0.08, 0.82)
	add_child(bg)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(p)
	return p


func _build_intro() -> void:
	_intro_panel = _panel()
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_intro_panel.add_child(v)

	var title := Label.new()
	title.text = "Stonewarren — The Lantern's Gift"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	v.add_child(title)

	var body := Label.new()
	body.text = "A Warden of the buried folk finds you at the gate. \"The world above is wide and cold, little one. But every burrower who surfaces earns a hero of their own — chosen by fate, or by your own eyes.\""
	body.autowrap_mode = TextServer.AUTOWRAP_WORD
	body.custom_minimum_size = Vector2(680, 120)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(body)

	var btn := Button.new()
	btn.text = "Approach the Lantern"
	btn.custom_minimum_size = Vector2(280, 56)
	btn.pressed.connect(func(): _show_state(State.CHOICE))
	v.add_child(btn)


func _build_choice() -> void:
	_choice_panel = _panel()
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_panel.add_child(v)

	var q := Label.new()
	q.text = "Trust the Lantern's fate, or choose with your own eyes?"
	q.autowrap_mode = TextServer.AUTOWRAP_WORD
	q.custom_minimum_size = Vector2(640, 80)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.add_theme_font_size_override("font_size", 26)
	v.add_child(q)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)

	var random_btn := Button.new()
	random_btn.text = "Trust Fate (Random)"
	random_btn.custom_minimum_size = Vector2(280, 64)
	random_btn.pressed.connect(func(): _enter_random())
	h.add_child(random_btn)

	var choose_btn := Button.new()
	choose_btn.text = "Choose Myself (Browse All)"
	choose_btn.custom_minimum_size = Vector2(280, 64)
	choose_btn.pressed.connect(func(): _enter_choose())
	h.add_child(choose_btn)


func _build_random() -> void:
	_random_panel = _panel()
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_random_panel.add_child(v)

	var title := Label.new()
	title.text = "The Lantern is choosing..."
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	_roll_label = Label.new()
	_roll_label.text = "…"
	_roll_label.add_theme_font_size_override("font_size", 40)
	_roll_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roll_label.custom_minimum_size = Vector2(520, 90)
	v.add_child(_roll_label)


func _build_browse() -> void:
	_browse_panel = _panel()
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_browse_panel.add_child(h)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(220, 0)
	h.add_child(side)

	var flabel := Label.new()
	flabel.text = "Filter by element"
	flabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(flabel)

	_browse_filter = OptionButton.new()
	_browse_filter.custom_minimum_size = Vector2(200, 36)
	_browse_filter.add_item("All Elements", -1)
	for e in _logic.get_elements():
		_browse_filter.add_item(ElementData.get_element_name(e), int(e))
	_browse_filter.item_selected.connect(func(_i): _populate_browse(_browse_filter.get_selected_id()))
	side.add_child(_browse_filter)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(scroll)

	_browse_grid = GridContainer.new()
	_browse_grid.columns = 5
	_browse_grid.add_theme_constant_override("h_separation", 10)
	_browse_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_browse_grid)


func _build_detail() -> void:
	_detail_panel = _panel()
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail_panel.add_child(h)

	var card_holder := MarginContainer.new()
	card_holder.custom_minimum_size = Vector2(440, 620)
	h.add_child(card_holder)

	var card_scene = load(HERO_CARD_SCENE)
	if card_scene != null:
		_detail_card = card_scene.instantiate()
		_detail_card.custom_minimum_size = Vector2(420, 600)
		card_holder.add_child(_detail_card)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(360, 0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(right)

	_detail_title = Label.new()
	_detail_title.add_theme_font_size_override("font_size", 30)
	_detail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_detail_title)

	_detail_lore = Label.new()
	_detail_lore.autowrap_mode = TextServer.AUTOWRAP_WORD
	_detail_lore.custom_minimum_size = Vector2(340, 120)
	_detail_lore.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_detail_lore)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(btn_row)

	var confirm := Button.new()
	confirm.text = "Accept This Hero"
	confirm.custom_minimum_size = Vector2(180, 60)
	confirm.pressed.connect(_on_confirm)
	btn_row.add_child(confirm)

	var cancel := Button.new()
	cancel.text = "Go Back"
	cancel.custom_minimum_size = Vector2(180, 60)
	cancel.pressed.connect(_on_cancel)
	btn_row.add_child(cancel)


# -----------------------------------------------------------------------------
# State machine
# -----------------------------------------------------------------------------

func _show_state(s: State) -> void:
	for p in [_intro_panel, _choice_panel, _random_panel, _browse_panel, _detail_panel]:
		if p != null:
			p.visible = false
	match s:
		State.INTRO: _intro_panel.visible = true
		State.CHOICE: _choice_panel.visible = true
		State.RANDOM: _random_panel.visible = true
		State.CHOOSE:
			_populate_browse(-1)
			_browse_panel.visible = true
		State.DETAIL: _detail_panel.visible = true


func _enter_random() -> void:
	_rolling = true
	_roll_elapsed = 0.0
	_roll_accum = 0.0
	_roll_names.clear()
	for h in _logic.get_random_pool():
		_roll_names.append(h.display_name)
	if _roll_names.is_empty():
		_roll_names.append("?")
	_show_state(State.RANDOM)


func _enter_choose() -> void:
	_origin = "choose"
	_show_state(State.CHOOSE)


func _open_detail(hero: HeroData, origin: String) -> void:
	_origin = origin
	_current_hero = hero
	if _detail_card != null and hero != null:
		_detail_card.set_hero(hero)
	if _detail_title != null and hero != null:
		_detail_title.text = "%s  [%s]" % [hero.display_name, ElementData.get_element_name(hero.primary_element)]
	if _detail_lore != null:
		_detail_lore.text = HeroGiftLogic.lore_snippet(hero)
	_show_state(State.DETAIL)


func _populate_browse(filter_element: int) -> void:
	if _browse_grid == null:
		return
	for child in _browse_grid.get_children():
		child.queue_free()
	var pool := _logic.filter_by_element(_logic.get_browse_pool(), filter_element)
	for hero in pool:
		_browse_grid.add_child(_make_codex_card(hero))


## Lightweight codex card mirroring the Wardrobe Journal skin grid format
## (icon, tier badge, element, lore snippet) — NOT the heavy HeroCardView, so
## 150 of them stay cheap.
func _make_codex_card(hero: HeroData) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(140, 200)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(0, 84)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = HeroGiftLogic.hero_icon(hero)
	vbox.add_child(portrait)

	var name_lbl := Label.new()
	name_lbl.text = hero.display_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(name_lbl)

	var tier_lbl := Label.new()
	tier_lbl.text = HeroGiftLogic.tier_label(hero.card_frame_tier)
	tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tier_lbl.modulate = HeroGiftLogic.tier_color(hero.card_frame_tier)
	vbox.add_child(tier_lbl)

	var elem_lbl := Label.new()
	elem_lbl.text = ElementData.get_element_name(hero.primary_element)
	elem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(elem_lbl)

	var btn := Button.new()
	btn.text = "Select"
	btn.custom_minimum_size = Vector2(0, 28)
	btn.pressed.connect(func(): _open_detail(hero, "choose"))
	vbox.add_child(btn)
	return card


# -----------------------------------------------------------------------------
# Confirm / Cancel
# -----------------------------------------------------------------------------

func _on_confirm() -> void:
	if _current_hero != null:
		hero_chosen.emit(_current_hero)


func _on_cancel() -> void:
	# Return to the path this detail came from.
	if _origin == "random":
		_enter_random()        # reroll
	else:
		_enter_choose()         # browse again


# -----------------------------------------------------------------------------
# Roll animation
# -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _rolling:
		return
	_roll_elapsed += delta
	_roll_accum += delta
	if _roll_accum >= 0.07:
		_roll_accum = 0.0
		if _roll_label != null and not _roll_names.is_empty():
			_roll_label.text = _roll_names[_rng.randi_range(0, _roll_names.size() - 1)]
	if _roll_elapsed >= 1.3:
		_rolling = false
		var hero := _logic.roll_random_hero(_rng)
		if hero == null:
			# Fallback: should not happen (pool is non-empty).
			var all := _logic.get_browse_pool()
			hero = all[0] if not all.is_empty() else null
		_open_detail(hero, "random")
