extends Control
class_name TeamBuilder

@onready var hero_list: GridContainer = $ScrollContainer/GridContainer
@onready var selected_panel: Control = $SelectedPanel
@onready var start_button: Button = $StartButton
@onready var back_button: Button = get_node_or_null("TopHBox/BackButton") as Button
@onready var title_label: Label = get_node_or_null("TopHBox/TitleLabel") as Label

var selected_heroes: Array[HeroData] = []
var max_team_size: int = 3
var all_heroes: Array[HeroData] = []

signal team_confirmed(team: Array[HeroData])

func _ready() -> void:
	if back_button:
		back_button.focus_mode = Control.FOCUS_NONE
		back_button.pressed.connect(_on_back_pressed)
	if start_button:
		start_button.focus_mode = Control.FOCUS_NONE
		start_button.pressed.connect(_on_start_pressed)
	_load_all_heroes()
	_render_hero_list()
	_render_selected()

func _on_back_pressed() -> void:
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _load_all_heroes() -> void:
	all_heroes.clear()
	var dir = DirAccess.open("res://data/heroes/")
	if dir:
		dir.list_dir_begin()
		var file = dir.get_next()
		while file != "":
			if file.ends_with(".tres"):
				var path = "res://data/heroes/" + file
				var resource = load(path)
				if resource is HeroData:
					all_heroes.append(resource)
			file = dir.get_next()

func _render_hero_list() -> void:
	if not hero_list:
		return
	for child in hero_list.get_children():
		child.queue_free()
	for hero in all_heroes:
		var card = preload("res://scenes/ui/hero_card.tscn").instantiate()
		if card.has_method("set_hero"):
			card.set_hero(hero)
			card.selected.connect(_on_hero_selected)
			card.deselected.connect(_on_hero_deselected)
			if selected_heroes.has(hero):
				card.set_selected(true)
		hero_list.add_child(card)

func _on_hero_selected(hero: HeroData) -> void:
	if selected_heroes.size() >= max_team_size:
		_render_hero_list()
		return
	if not selected_heroes.has(hero):
		selected_heroes.append(hero)
		_render_selected()
		_render_hero_list()

func _on_hero_deselected(hero: HeroData) -> void:
	selected_heroes.erase(hero)
	_render_selected()
	_render_hero_list()

func _render_selected() -> void:
	if not selected_panel:
		return
	var selected_label = selected_panel.get_node_or_null("SelectedLabel") as Label
	if selected_label:
		selected_label.text = "Selected Heroes (%d / %d):" % [selected_heroes.size(), max_team_size]
	for child in selected_panel.get_children():
		if child != selected_label:
			child.queue_free()
	for hero in selected_heroes:
		var label = Label.new()
		label.text = "• " + hero.display_name
		selected_panel.add_child(label)

func _on_start_pressed() -> void:
	if selected_heroes.size() < 1:
		return
	# Hand the team to MainMenu (which starts combat), then remove this overlay.
	# We intentionally do NOT change_scene_to_file here: MainMenu._start_combat
	# already instantiated and started the arena as a child of the current scene,
	# and swapping the scene would discard that running combat instance.
	team_confirmed.emit(selected_heroes)
	queue_free()
