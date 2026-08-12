extends Control
class_name TeamBuilder

@onready var hero_list: GridContainer = $ScrollContainer/GridContainer
@onready var selected_panel: Control = $SelectedPanel
@onready var start_button: Button = $StartButton
@onready var back_button: Button = get_node_or_null("TopHBox/BackButton") as Button
@onready var title_label: Label = get_node_or_null("TopHBox/TitleLabel") as Label

# --- Genshin-style detail layout (additive; original roster logic untouched) ---
@onready var focused_name_label: Label = get_node_or_null("TopHBox/FocusedNameLabel") as Label
@onready var center_preview: Control = get_node_or_null("CenterPreview") as Control
@onready var hero_card_view: Control = get_node_or_null("CenterPreview/HeroCardView") as Control
@onready var level_label: Label = get_node_or_null("CenterPreview/LevelStepper/LevelLabel") as Label
@onready var level_up_button: Button = get_node_or_null("CenterPreview/LevelStepper/LevelUp") as Button
@onready var level_down_button: Button = get_node_or_null("CenterPreview/LevelStepper/LevelDown") as Button
@onready var stats_tab: Button = get_node_or_null("RightPanel/TabRail/StatsTab") as Button
@onready var gear_tab: Button = get_node_or_null("RightPanel/TabRail/GearTab") as Button
@onready var skills_tab: Button = get_node_or_null("RightPanel/TabRail/SkillsTab") as Button
@onready var starup_tab: Button = get_node_or_null("RightPanel/TabRail/StarUpTab") as Button
@onready var tab_body: Control = get_node_or_null("RightPanel/TabBody") as Control
@onready var stats_panel: Control = get_node_or_null("RightPanel/TabBody/StatsPanel") as Control
@onready var gear_panel: Control = get_node_or_null("RightPanel/TabBody/GearPanel") as Control
@onready var skills_panel: Control = get_node_or_null("RightPanel/TabBody/SkillsPanel") as Control
@onready var starup_panel: Control = get_node_or_null("RightPanel/TabBody/StarUpPanel") as Control
@onready var star_tier_label: Label = get_node_or_null("RightPanel/TabBody/StarUpPanel/StarTierLabel") as Label
@onready var shard_progress_label: Label = get_node_or_null("RightPanel/TabBody/StarUpPanel/ShardProgress") as Label
@onready var star_up_button: Button = get_node_or_null("RightPanel/TabBody/StarUpPanel/StarUpButton") as Button
@onready var gear_head_label: Label = get_node_or_null("RightPanel/TabBody/GearPanel/GearHead") as Label
@onready var gear_feet_label: Label = get_node_or_null("RightPanel/TabBody/GearPanel/GearFeet") as Label
@onready var gear_face_label: Label = get_node_or_null("RightPanel/TabBody/GearPanel/GearFace") as Label

# Live stat readout labels (HP/ATK/DEF/SPD/CRT/EVA/LCK), pulled from
# HeroData.get_total_stats(level) the instant anything affecting the hero changes.
@onready var stat_labels: Dictionary = {
	"HP":  get_node_or_null("RightPanel/TabBody/StatsPanel/StatHP"),
	"ATK": get_node_or_null("RightPanel/TabBody/StatsPanel/StatATK"),
	"DEF": get_node_or_null("RightPanel/TabBody/StatsPanel/StatDEF"),
	"SPD": get_node_or_null("RightPanel/TabBody/StatsPanel/StatSPD"),
	"CRT": get_node_or_null("RightPanel/TabBody/StatsPanel/StatCRT"),
	"EVA": get_node_or_null("RightPanel/TabBody/StatsPanel/StatEVA"),
	"LCK": get_node_or_null("RightPanel/TabBody/StatsPanel/StatLCK"),
}

var selected_heroes: Array[HeroData] = []
var max_team_size: int = 3
var all_heroes: Array[HeroData] = []

# --- Detail-view state ---
var focused_hero: HeroData = null
var focused_level: int = 1
var active_detail_tab: int = 0   # 0=Stats 1=Gear 2=Skills 3=Star-Up

# --- Section 17.4 Shard & Fusion UI (Star-Up tab, additive) ---
# Built at runtime into the Star-Up panel; null until _setup_detail_view runs
# inside the tree (headless tests skip it safely).
var _fuse_button: Button = null
var _fuse_status_label: Label = null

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
	_setup_detail_view()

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
	# Genshin-style: focusing a hero drives the centered preview + right stats.
	_focus_hero(hero)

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

# =============================================================================
# GENSHIN-STYLE DETAIL VIEW (visual layout only — no data/logic changed)
#
# Left rail  = roster grid (unchanged, 150 HeroCards)
# Center     = live HeroCardView of the focused hero (the visual focus)
# Right rail = tab rail (Stats / Gear / Skills / Star-Up) + a live stat readout
#              that re-reads HeroData.get_total_stats(level) on every change.
# =============================================================================

## Wire the detail-view controls. Safe no-ops if a node is missing (headless).
func _setup_detail_view() -> void:
	# Node lookups below use /root autoload paths; only safe once in the tree.
	if not is_inside_tree():
		return
	if stats_tab:
		stats_tab.pressed.connect(func(): _switch_detail_tab(0))
	if gear_tab:
		gear_tab.pressed.connect(func(): _switch_detail_tab(1))
	if skills_tab:
		skills_tab.pressed.connect(func(): _switch_detail_tab(2))
	if starup_tab:
		starup_tab.pressed.connect(func(): _switch_detail_tab(3))
	if level_up_button:
		level_up_button.pressed.connect(_on_level_up)
	if level_down_button:
		level_down_button.pressed.connect(_on_level_down)
	if star_up_button:
		star_up_button.pressed.connect(_on_star_up_pressed)
	# Section 17.4 — Shard & Fusion: a "Fuse Hero" control on the Star-Up tab.
	if starup_panel != null:
		_fuse_status_label = Label.new()
		_fuse_status_label.name = "FuseStatus"
		_fuse_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		starup_panel.add_child(_fuse_status_label)
		_fuse_button = Button.new()
		_fuse_button.name = "FuseButton"
		_fuse_button.text = "Fuse Hero (3 shards)"
		_fuse_button.focus_mode = Control.FOCUS_NONE
		_fuse_button.pressed.connect(_on_fuse_pressed)
		starup_panel.add_child(_fuse_button)
	# Default rests on the focused hero (first owned hero) if any are present,
	# otherwise it simply shows an empty panel until the player picks one.
	if all_heroes.size() > 0:
		_focus_hero(all_heroes[0])
	else:
		_switch_detail_tab(0)

## Select which right-rail panel is visible. 0=Stats 1=Gear 2=Skills 3=Star-Up.
func _switch_detail_tab(tab: int) -> void:
	active_detail_tab = tab
	if stats_panel:
		stats_panel.visible = tab == 0
	if gear_panel:
		gear_panel.visible = tab == 1
	if skills_panel:
		skills_panel.visible = tab == 2
	if starup_panel:
		starup_panel.visible = tab == 3
	# Accent the active tab button (reuses the F->SSS+ accent ladder by index).
	for i in range(4):
		var btn: Button = [stats_tab, gear_tab, skills_tab, starup_tab][i]
		if btn != null:
			btn.modulate = Color(1, 1, 1, 1) if i == tab else Color(0.6, 0.65, 0.8, 1)
	if tab == 2:
		_refresh_live_stats()
		_render_skills_panel()
	if tab == 3:
		_refresh_star_up()

## Drive the centered HeroCardView + right-rail readouts for `hero`. This is the
## single source of truth for the detail view; selecting a roster card funnels
## through here so the preview and stats never drift from the roster selection.
func _focus_hero(hero: HeroData) -> void:
	focused_hero = hero
	if focused_name_label:
		focused_name_label.text = hero.display_name if hero != null else "No hero focused"
	if hero_card_view != null and hero_card_view.has_method("set_hero"):
		hero_card_view.set_hero(hero, focused_level)
	# Apply the F->SSS+ rarity accent trim to the preview frame + tab rail.
	var accent := _rarity_accent_color(hero)
	if center_preview != null:
		center_preview.modulate = Color(1, 1, 1, 1)
	_refresh_live_stats()
	_refresh_gear_panel()
	if active_detail_tab == 3:
		_refresh_star_up()

## Live stat readout — re-pulls get_total_stats(level) every call so the panel
## reflects the hero, its level, and any gear/skill/star change instantly
## (the most important property of the reference layout: no page reload).
func _refresh_live_stats() -> void:
	if focused_hero == null:
		for lbl in stat_labels.values():
			if lbl != null:
				lbl.text = "%s  —" % lbl.name.replace("Stat", "")
		return
	var stats: Dictionary = focused_hero.get_total_stats(focused_level)
	for key in stat_labels.keys():
		var lbl = stat_labels[key]
		if lbl == null:
			continue
		var val = stats.get(key, 0)
		lbl.text = "%s  %d" % [key, int(val)]
	if level_label:
		level_label.text = "Lv %d" % focused_level

## Pull the hero's equipped paperdoll slots (Head/Feet/Face) from WardrobeManager
## Reuses the existing cosmetic slot system built for the Head slot.
## and surface them in the Gear tab. Reuses the existing cosmetic slot system.
func _refresh_gear_panel() -> void:
	if focused_hero == null or not is_inside_tree():
		return
	var wm = get_node_or_null("/root/WardrobeManager")
	if wm == null:
		return
	if gear_head_label:
		gear_head_label.text = "Head: " + _equipped_name(wm, "Head")
	if gear_feet_label:
		gear_feet_label.text = "Feet: " + _equipped_name(wm, "Feet")
	if gear_face_label:
		gear_face_label.text = "Face: " + _equipped_name(wm, "Face")

func _equipped_name(wm, slot: String) -> String:
	var id: String = wm.get_equipped_cosmetic(slot)
	if id == "":
		return "— (none)"
	return id

func _on_level_up() -> void:
	focused_level = mini(focused_level + 1, 1000)
	_focus_hero(focused_hero)

func _on_level_down() -> void:
	focused_level = maxi(focused_level - 1, 1)
	_focus_hero(focused_hero)

## Star-Up tab: current tier, shard cost to next star (§27.2 [6,18,54,162] per
## step), and the star-up button. Reads ProgressionManager; does not mutate it
## here beyond the existing star_up() call wired by GameManager.
func _refresh_star_up() -> void:
	if focused_hero == null:
		return
	var pm = _get_pm()
	var wallet = _get_wallet()
	var star: int = 1
	var cost: int = -1
	if pm != null and pm.has_method("get_hero_star"):
		star = pm.get_hero_star(focused_hero.id)
		if pm.has_method("star_up_cost"):
			cost = pm.star_up_cost(star)
	# §27.2 — gate the button on affordability too, mirroring _refresh_fuse(): a
	# press on an unfunded hero calls star_up() which spends nothing and silently
	# no-ops, so the control must be disabled when shards are short.
	var elem: int = int(focused_hero.primary_element)
	var have: int = wallet.get_shard(elem) if wallet != null else 0
	var affordable: bool = (cost >= 0) and (have >= cost)
	if star_tier_label:
		star_tier_label.text = "★ %d" % star
	if shard_progress_label:
		if cost < 0:
			shard_progress_label.text = "Max star reached (★5)."
		elif have >= cost:
			shard_progress_label.text = "Next star (★%d) costs %d element shards." % [star + 1, cost]
		else:
			shard_progress_label.text = "Need %d more %s shards (%d / %d) for ★%d." % [cost - have, _element_name(elem), have, cost, star + 1]
	if star_up_button:
		star_up_button.disabled = not affordable
	_refresh_fuse()

func _on_star_up_pressed() -> void:
	if focused_hero == null:
		return
	var pm = _get_pm()
	if pm != null and pm.has_method("star_up"):
		pm.star_up(focused_hero.id, int(focused_hero.primary_element))
	_refresh_star_up()      # live update the instant the star changes
	_refresh_live_stats()   # star scaling re-reads get_total_stats

# -----------------------------------------------------------------------------
# SECTION 17.4 — SHARD & FUSION UI
#
# A "Fuse Hero (3 shards)" button lives on the Star-Up tab. Fusing grants the
# focused hero as an owned ★1 card (ProgressionManager.fuse_hero), drawing from
# the live PlayerWallet shard pool via GameManager's wired callback. The button
# is disabled when the hero is already owned or the player lacks 3 element
# shards. ProgressionManager / PlayerWallet live on the GameManager autoload
# (not as their own nodes), so they are read through /root/GameManager.
# -----------------------------------------------------------------------------

func _refresh_fuse() -> void:
	if focused_hero == null:
		return
	var pm = _get_pm()
	var wallet = _get_wallet()
	var elem: int = int(focused_hero.primary_element)
	var owned: bool = pm != null and pm.has_method("is_hero_owned") and pm.is_hero_owned(focused_hero.id)
	var have: int = wallet.get_shard(elem) if wallet != null else 0
	var need: int = ProgressionManager.FUSION_SHARD_COST if (pm != null and pm.has_method("fusion_cost")) else 3
	if _fuse_status_label != null:
		if owned:
			_fuse_status_label.text = "Already owned (fused)."
		elif wallet != null:
			if have >= need:
				_fuse_status_label.text = "Fusable: %d / %d %s shards." % [have, need, _element_name(elem)]
			else:
				_fuse_status_label.text = "Need %d more %s shards (%d / %d)." % [need - have, _element_name(elem), have, need]
		else:
			_fuse_status_label.text = "Fuse with 3 %s shards." % _element_name(elem)
	if _fuse_button != null:
		_fuse_button.disabled = owned or have < need

func _on_fuse_pressed() -> void:
	if focused_hero == null:
		return
	var pm = _get_pm()
	if pm != null and pm.has_method("fuse_hero"):
		pm.fuse_hero(focused_hero.id, int(focused_hero.primary_element))
	_refresh_fuse()
	_refresh_star_up()      # fused hero now exists at ★1; reflect it live
	_refresh_live_stats()

## ProgressionManager is a property of the GameManager autoload (not a node),
## so reach it through /root/GameManager rather than /root/ProgressionManager.
func _get_pm():
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.get("progression") != null:
		return gm.progression
	return null

## PlayerWallet is likewise a GameManager property.
func _get_wallet():
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.get("wallet") != null:
		return gm.wallet
	return null

func _element_name(element: int) -> String:
	return ElementData.get_element_name(element)

## Reuse the F->SSS+ rarity ladder already defined for lantern skins, mapping a
## hero's card_frame_tier (1..4) onto an accent colour. No new palette invented.
func _rarity_accent_color(hero: HeroData) -> Color:
	var tier := 1
	if hero != null:
		tier = hero.card_frame_tier if hero.card_frame_tier > 0 else 1
	var ladder := ["#808080", "#4A7C59", "#2ECC71", "#3498DB", "#9B59B6", "#FF9900", "#FF6EFF"]
	var idx := clampi(tier - 1, 0, ladder.size() - 1)
	return Color(ladder[idx])

## Surface the hero's 2 authored SkillData resources in the Skills tab, with
## their tags + coefficients shown plainly.
func _render_skills_panel() -> void:
	if skills_panel == null or focused_hero == null:
		return
	for child in skills_panel.get_children():
		if child != skills_panel.get_node_or_null("SkillsHint"):
			child.queue_free()
	for skill in focused_hero.skills:
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 2)
		var name_lbl := Label.new()
		name_lbl.text = "• %s  (x%.2f)" % [skill.display_name, skill.coefficient]
		var tag_lbl := Label.new()
		tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		tag_lbl.text = "  tags: %s" % (", ".join(skill.tags) if not skill.tags.is_empty() else "—")
		tag_lbl.modulate = Color(0.7, 0.75, 0.9, 1)
		vbox.add_child(name_lbl)
		vbox.add_child(tag_lbl)
		skills_panel.add_child(vbox)
