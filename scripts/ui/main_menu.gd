extends Control

## =============================================================================
## MAIN MENU — Aetherial Chronicles
## Buttons:
##   1. PLAY / Quick Battle  → opens TeamBuilder overlay
##   2. BUILD TEAM           → opens TeamBuilder overlay
##   3. WARDROBE & BOUTIQUE  → opens Wardrobe Journal UI
##   4. DELVE WORLD          → opens Aetherling Delve Demo
##   5. SETTINGS (stub)
##   6. QUIT
## Live stats shown: Hero collection progress, element discovery, daily login
## =============================================================================

# ── Node references ──────────────────────────────────────────────────────────
@onready var play_button:     Button = $MarginContainer/HBox/Left/VButtons/PlayButton
@onready var team_button:     Button = $MarginContainer/HBox/Left/VButtons/TeamButton
@onready var wardrobe_button: Button = $MarginContainer/HBox/Left/VButtons/WardrobeButton
@onready var delve_button:    Button = $MarginContainer/HBox/Left/VButtons/DelveButton
@onready var settings_button: Button = $MarginContainer/HBox/Left/VButtons/SettingsButton
@onready var quit_button:     Button = $MarginContainer/HBox/Left/VButtons/QuitButton

@onready var discovery_label:    Label = $MarginContainer/HBox/Right/StatsPanel/VBox/DiscoveryLabel
@onready var hero_count_label:   Label = $MarginContainer/HBox/Right/StatsPanel/VBox/HeroCountLabel
@onready var token_label:        Label = $MarginContainer/HBox/Right/StatsPanel/VBox/TokenLabel
@onready var login_label:        Label = $MarginContainer/HBox/Right/StatsPanel/VBox/LoginLabel
@onready var login_claim_button: Button = $MarginContainer/HBox/Right/StatsPanel/VBox/LoginClaimButton
@onready var manifesto_label:    Label = $MarginContainer/HBox/Right/StatsPanel/VBox/ManifestoLabel

@onready var version_label: Label = $VersionLabel
@onready var title_label:   Label = $TitleLabel
@onready var subtitle_label: Label = $SubtitleLabel

# ── Internal state ────────────────────────────────────────────────────────────
var _all_heroes: Array = []
var _hero_count_loaded: int = 0

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_wire_buttons()
	_count_heroes_async()
	_refresh_stats()

	# Refresh stats whenever wardrobe/login changes
	var wm = get_node_or_null("/root/WardrobeManager")
	if wm:
		wm.inventory_updated.connect(_refresh_stats)
	var lrm = get_node_or_null("/root/LoginRewardManager")
	if lrm:
		lrm.login_reward_claimed.connect(func(_d, _r): _refresh_stats())

func _wire_buttons() -> void:
	play_button.pressed.connect(_on_play)
	team_button.pressed.connect(_on_build_team)
	wardrobe_button.pressed.connect(_on_open_wardrobe)
	delve_button.pressed.connect(_on_open_delve)
	settings_button.pressed.connect(_on_settings)
	quit_button.pressed.connect(_on_quit)
	login_claim_button.pressed.connect(_on_claim_login)

# ── Stats panel refresh ───────────────────────────────────────────────────────

func _refresh_stats() -> void:
	_update_discovery_label()
	_update_hero_count_label()
	_update_token_label()
	_update_login_label()

func _update_discovery_label() -> void:
	var manager = get_node_or_null("/root/GameManager")
	if manager and manager.element_discovery:
		var pct: float = manager.element_discovery.get_discovery_percentage()
		var found: int = int(round(pct / 25.0 * 4.0))
		discovery_label.text = "🌟 Elements Discovered: %d / 4 (%.0f%%)" % [found, pct]
	else:
		discovery_label.text = "🌟 Elements Discovered: 0 / 4"

func _update_hero_count_label() -> void:
	# Count unique heroes owned via wardrobe skins as a proxy, or total if all unlocked
	var total: int = 150
	hero_count_label.text = "🃏 Hero Roster: 150 Cards Available"

func _update_token_label() -> void:
	var gm = get_node_or_null("/root/GameManager")
	var tokens: int = 0
	if gm and gm.get("wallet") != null:
		tokens = gm.wallet.soft_currency
	token_label.text = "💎 Courage Tokens: %d" % tokens

func _update_login_label() -> void:
	var lrm = get_node_or_null("/root/LoginRewardManager")
	if lrm == null:
		login_label.text = "📅 Monthly Login: Unavailable"
		login_claim_button.visible = false
		return
	var streak: int = lrm.streak_day
	if lrm.already_claimed_today():
		login_label.text = "📅 Monthly Login Streak: Day %d ✅ Claimed" % streak
		login_claim_button.visible = false
	else:
		login_label.text = "📅 Monthly Login Streak: Day %d — Unclaimed!" % (streak + 1)
		login_claim_button.visible = true
		login_claim_button.text = "Claim Day %d Reward" % (streak + 1)

# ── Button handlers ───────────────────────────────────────────────────────────

func _on_play() -> void:
	_open_team_builder()

func _on_build_team() -> void:
	_open_team_builder()

func _open_team_builder() -> void:
	var team_builder = preload("res://scenes/ui/team_builder.tscn").instantiate()
	get_tree().current_scene.add_child(team_builder)
	team_builder.team_confirmed.connect(_start_combat)

func _start_combat(team: Array[HeroData]) -> void:
	var arena = preload("res://scenes/combat/combat_arena.tscn").instantiate()
	get_tree().current_scene.add_child(arena)

	var enemy_team: Array[HeroData] = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "" and enemy_team.size() < 3:
			if file.ends_with(".tres"):
				var resource = load("res://data/heroes/" + file)
				if resource is HeroData and not team.has(resource):
					enemy_team.append(resource)
			file = dir.get_next()

	if enemy_team.size() < 3:
		for hero in team:
			if enemy_team.size() < 3:
				enemy_team.append(hero)

	var combat_manager = arena as CombatManager
	if combat_manager:
		combat_manager.start_combat(team, enemy_team, 1)

	var combat_ui = arena.get_node_or_null("CombatUI")
	if combat_ui and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)

func _on_open_wardrobe() -> void:
	var wardrobe_ui = preload("res://scenes/ui/wardrobe_journal_ui.tscn").instantiate()
	get_tree().current_scene.add_child(wardrobe_ui)

func _on_open_delve() -> void:
	var delve_scene_path := "res://scenes/world/aetherling_delve_demo.tscn"
	if ResourceLoader.exists(delve_scene_path):
		get_tree().change_scene_to_file(delve_scene_path)
	else:
		push_warning("[MainMenu] Delve world scene not found: " + delve_scene_path)

func _on_settings() -> void:
	var settings_ui = preload("res://scenes/ui/settings_menu_ui.tscn").instantiate()
	get_tree().current_scene.add_child(settings_ui)

func _on_quit() -> void:
	get_tree().quit()

func _on_claim_login() -> void:
	var lrm = get_node_or_null("/root/LoginRewardManager")
	if lrm:
		var reward = lrm.try_claim_daily_login()
		if not reward.is_empty():
			_refresh_stats()

# ── Async hero loader (non-blocking) ─────────────────────────────────────────

func _count_heroes_async() -> void:
	# Already known: 150 hero cards in the roster
	hero_count_label.text = "🃏 Hero Roster: 150 Cards Available"
