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
##
## VISUAL POLISH LAYER (additive, see "MENU FEEDBACK" section at the bottom):
##   Step 1 — Tween-driven hover feedback: subtle button scale-up, a soft
##            procedurally-generated sound sting, and a light colour-tint
##            transition on the background gradient panel. Purely presentational;
##            no handler, stat, combat, balance or data path is touched.
## =============================================================================

# ── Node references ──────────────────────────────────────────────────────────
@onready var play_button:     Button = $MarginContainer/HBox/Left/VButtons/PlayButton
@onready var team_button:     Button = $MarginContainer/HBox/Left/VButtons/TeamButton
@onready var wardrobe_button: Button = $MarginContainer/HBox/Left/VButtons/WardrobeButton
@onready var delve_button:    Button = $MarginContainer/HBox/Left/VButtons/DelveButton
@onready var siege_button:    Button = $MarginContainer/HBox/Left/VButtons/SiegeButton
@onready var settings_button: Button = $MarginContainer/HBox/Left/VButtons/SettingsButton
@onready var codex_button: Button = $MarginContainer/HBox/Left/VButtons/CodexButton
@onready var quit_button: Button = $MarginContainer/HBox/Left/VButtons/QuitButton

@onready var discovery_label:    Label = $MarginContainer/HBox/Right/StatsPanel/VBox/DiscoveryLabel
@onready var hero_count_label:   Label = $MarginContainer/HBox/Right/StatsPanel/VBox/HeroCountLabel
@onready var token_label:        Label = $MarginContainer/HBox/Right/StatsPanel/VBox/TokenLabel
@onready var login_label:        Label = $MarginContainer/HBox/Right/StatsPanel/VBox/LoginLabel
@onready var login_claim_button: Button = $MarginContainer/HBox/Right/StatsPanel/VBox/LoginClaimButton
@onready var manifesto_label:    Label = $MarginContainer/HBox/Right/StatsPanel/VBox/ManifestoLabel

@onready var version_label: Label = $VersionLabel
@onready var title_label:   Label = $TitleLabel
@onready var subtitle_label: Label = $SubtitleLabel

# DEBUG (additive): on-screen heartbeat + FeaturedHeroCard population tracer.
# Surfaces silent failures (e.g. a blank featured card) instead of leaving the
# menu broken with no clue. Purely a debug aid — not a gameplay feature.
@onready var debug_label: Label = $DebugLabel
var _debug_last_ok: bool = true
var _debug_last_step: String = "init"
var _debug_heartbeat: float = 0.0
## Rolling trace of every card_debug step seen this session. The whole
## population cascade fires in one frame, so without history the label only
## ever shows the final step.
const DEBUG_TRACE_MAX: int = 14
# Gated to debug builds: in a release export OS.is_debug_build() is false, so the
# heartbeat label, the population tracer, and its error logging are all inert.
static var DEBUG_ENABLED := OS.is_debug_build()
var _debug_steps: Array[String] = []
var _debug_fail_count: int = 0

# Background gradient panel — tinted on hover by the menu feedback layer.
@onready var bg_gradient: ColorRect = get_node_or_null("BgGradient") as ColorRect

# ── Internal state ────────────────────────────────────────────────────────────
var _all_heroes: Array = []          # HeroData roster (the player's collection)
var _hero_count_loaded: int = 0

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_wire_buttons()
	_accent_build_team_button()
	_count_heroes_async()
	_refresh_stats()
	_setup_menu_feedback()

	# DEBUG (additive): route the FeaturedHeroCard population tracer to the
	# on-screen debug label so a blank card reports its failing step.
	#
	# ORDERING IS LOAD-BEARING: this connect MUST happen before
	# _setup_featured_showcase(). set_pool() emits the whole population cascade
	# (showcase:set_pool -> _show_current -> fhc:* -> set_hero:*) SYNCHRONOUSLY.
	# When the connect ran after it, every one of those emissions fired into an
	# empty listener list and the label only ever showed the direct
	# _on_card_debug("menu:ready", ...) call below — looking like the chain had
	# never run at all.
	if DEBUG_ENABLED:
		if showcase != null and showcase.has_signal("card_debug"):
			showcase.card_debug.connect(_on_card_debug)
		else:
			_on_card_debug("menu:connect", false,
				"MenuShowcase missing or has no card_debug signal — showcase=%s" % showcase)

	if not DEBUG_ENABLED and debug_label != null:
		debug_label.visible = false

	_setup_featured_showcase()
	_setup_roster_strip()
	_setup_new_unlock_spotlight()
	_apply_burrow_theme()

	# AETHERWALKER'S CODEX — surface the Codex tip the first time the main menu
	# opens (player-state trigger, not a timer). Safe no-op if autoload absent.
	var tm = get_node_or_null("/root/TutorialManager")
	if tm != null:
		tm.notify("first_main_menu_opened")

	_on_card_debug("menu:ready", true, "main menu _ready complete")

	# Refresh stats whenever wardrobe/login changes
	var wm = get_node_or_null("/root/WardrobeManager")
	if wm:
		wm.inventory_updated.connect(_refresh_stats)
	var lrm = get_node_or_null("/root/LoginRewardManager")
	if lrm:
		lrm.login_reward_claimed.connect(func(_d, _r): _refresh_stats())

# ── DEBUG: heartbeat + FeaturedHeroCard population tracer ───────────────────────
# Surfaces silent failures (e.g. a blank featured card) on-screen instead of
# leaving the menu broken with no clue. Not a gameplay feature.

func _process(delta: float) -> void:
	if not DEBUG_ENABLED or debug_label == null:
		return
	_debug_heartbeat += delta
	if _debug_heartbeat >= 1.0:
		_debug_heartbeat = 0.0
		var status := "OK" if _debug_last_ok else "FAIL"
		debug_label.text = "HB %ds | %s | last: %s\nsteps(%d, %d fail): %s" % [
			int(Time.get_ticks_msec() / 1000.0), status, _debug_last_step,
			_debug_steps.size(), _debug_fail_count, ", ".join(_debug_steps)]
		debug_label.modulate = Color(0.6, 1.0, 0.6) if _debug_last_ok else Color(1.0, 0.4, 0.4)

func _on_card_debug(step: String, ok: bool, detail: String) -> void:
	if not DEBUG_ENABLED:
		return
	_debug_last_ok = ok
	_debug_last_step = "%s :: %s" % [step, detail]
	# Keep a running trace. The population cascade fires synchronously in a
	# single frame, so a "last step only" label hides every step but the final
	# one — which is exactly what made this failure look like total silence.
	_debug_steps.append("%s %s" % ["OK " if ok else "FAIL", step])
	if _debug_steps.size() > DEBUG_TRACE_MAX:
		_debug_steps.pop_front()
	if not ok:
		_debug_fail_count += 1
	print("[CardDebug] %s | %s :: %s" % ["OK" if ok else "FAIL", step, detail])
	if debug_label != null:
		var status := "OK" if ok else "FAIL"
		debug_label.text = "[%s] %s :: %s\nsteps(%d, %d fail): %s" % [
			status, step, detail, _debug_steps.size(), _debug_fail_count,
			", ".join(_debug_steps)]
		debug_label.modulate = Color(0.6, 1.0, 0.6) if ok else Color(1.0, 0.4, 0.4)
	if not ok:
		push_error("[FeaturedHeroCard DEBUG] %s :: %s" % [step, detail])

# ── Step 3: Featured Hero Showcase ──────────────────────────────────────────────

@onready var showcase: Node = get_node_or_null("MenuShowcase")

## Step 4: Silhouette Roster Strip (isolated bottom-edge node).
@onready var roster_strip: Node = get_node_or_null("RosterStrip")
@onready var roster_hbox: Node = get_node_or_null("RosterStrip/RosterHBox")
const ROSTER_PORTRAIT_SIZE := Vector2(28, 28)

func _setup_featured_showcase() -> void:
	# DEBUG: very first line, so this step proves the function is entered at all
	# and distinguishes "never called" from "called but returned early".
	_on_card_debug("menu:_setup_featured_showcase:enter", true,
		"showcase=%s valid=%s" % [showcase, is_instance_valid(showcase) if showcase != null else false])
	if showcase == null or not is_instance_valid(showcase):
		_on_card_debug("menu:_setup_featured_showcase:no_showcase", false,
			"MenuShowcase node missing — showcase population aborted before set_pool")
		return
	# Cycle the rarest/strongest owned heroes (real roster loaded in _count_heroes_async).
	var pool := _showcase_heroes(4)
	_on_card_debug("menu:_showcase_heroes", pool.size() > 0,
		"ranked pool=%d (from _all_heroes=%d)" % [pool.size(), _all_heroes.size()])
	showcase.set_pool(pool, 5.0)

func _setup_roster_strip() -> void:
	if roster_hbox == null or not is_instance_valid(roster_hbox):
		return
	if _all_heroes.is_empty():
		_all_heroes = _load_hero_pool()
	for hero in _all_heroes:
		var cell := TextureRect.new()
		cell.name = "RosterCell"
		cell.custom_minimum_size = ROSTER_PORTRAIT_SIZE
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if hero.portrait_texture != null:
			cell.texture = hero.portrait_texture
		if _is_hero_owned(hero):
			# Owned heroes render full colour.
			cell.modulate = Color(1, 1, 1, 1)
		else:
			# Unowned heroes render as a dark, element-coloured silhouette.
			cell.modulate = ElementData.get_color(hero.primary_element).darkened(0.55)
		roster_hbox.add_child(cell)

## Ownership source for the roster strip. This codebase has no per-hero unlock
## gate (the full 150-card roster is the collection), so every loaded hero
## counts as owned. Wire a real unlock source here when one is added; the
## silhouette branch above already handles the unowned case.
func _is_hero_owned(_hero: HeroData) -> bool:
	return true

# ── Step 6: New-unlock spotlight (lowest priority, additive) ──────────────────
# The most recently unlocked hero/skin gets a one-time "steps into the light"
# entrance the next time the menu opens, then joins the normal showcase rotation.
func _setup_new_unlock_spotlight() -> void:
	if is_inside_tree():
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and gm.get("recently_unlocked_hero") != null:
			play_new_unlock_spotlight(gm.recently_unlocked_hero)

## Plays a one-time spotlight entrance on the featured card for `hero`. Safe no-op
## if the showcase/card isn't present. Caller is responsible for feeding the
## recently-unlocked hero (GameManager.recently_unlocked_hero when wired).
func play_new_unlock_spotlight(hero: HeroData) -> void:
	if showcase == null or not is_instance_valid(showcase):
		return
	if showcase.has_method("set_pool"):
		showcase.set_pool([hero], 0.0)  # freeze rotation on the spotlighted hero
	var card = showcase.get_node_or_null("FeaturedHeroCard")
	if card == null or not is_instance_valid(card):
		return
	# "Steps into the light": fade up from black + a gentle scale pop.
	card.modulate = Color(0, 0, 0, 1)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(card, "modulate", Color(1, 1, 1, 1), 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(card, "scale", Vector2(1.0, 1.0), 0.25)

func _wire_buttons() -> void:
	play_button.pressed.connect(_on_play)
	team_button.pressed.connect(_on_build_team)
	wardrobe_button.pressed.connect(_on_open_wardrobe)
	delve_button.pressed.connect(_on_open_delve)
	siege_button.pressed.connect(_on_open_siege)
	settings_button.pressed.connect(_on_settings)
	codex_button.pressed.connect(_on_open_codex)
	quit_button.pressed.connect(_on_quit)
	login_claim_button.pressed.connect(_on_claim_login)

# ── Build-Team CTA accent (visual only) ────────────────────────────────────────
# Gives the BUILD TEAM button the same Aether-tinted accent trim used across the
# Genshin-style detail screens (team builder / wardrobe). Pure presentation: no
# handler, stat, or data path is touched.
func _accent_build_team_button() -> void:
	if team_button == null or not is_instance_valid(team_button):
		return
	var accent := Color("#9B59B6")   # Aether/rare-tier accent (reuses F->SSS+ ladder)
	team_button.add_theme_color_override("font_color", accent.lightened(0.25))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.12, 0.26, 0.85)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	team_button.add_theme_stylebox_override("normal", sb)
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.bg_color = Color(0.26, 0.18, 0.42, 0.95)
	team_button.add_theme_stylebox_override("hover", sb_hover)
	var sb_pressed := sb.duplicate() as StyleBoxFlat
	sb_pressed.bg_color = Color(0.34, 0.24, 0.52, 1.0)
	team_button.add_theme_stylebox_override("pressed", sb_pressed)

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

	# Build a random Feral encounter (2-3 Ferals from data/ferals/)
	var feral_pool: Array = _load_feral_pool()
	var enemy_team: Array = []
	var encounter_size: int = randi_range(2, 3)
	if feral_pool.size() > 0:
		feral_pool.shuffle()
		for i in range(min(encounter_size, feral_pool.size())):
			enemy_team.append(feral_pool[i])

	# Fallback: if no ferals found, use first 3 heroes as before
	if enemy_team.is_empty():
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

	# Section 27.1 / enemy scaling: enemies track the squad's average level,
	# clamped to the current region's danger_tier band. Resolve via GameManager
	# (falls back to level 1 before progression exists).
	var combat_manager = arena as CombatManager
	if combat_manager:
		var gm := get_node_or_null("/root/GameManager")
		var region_id := ""
		var enemy_lvl := 1
		var difficulty := "Normal"
		if gm != null:
			region_id = gm.world_manager.current_region_id if gm.world_manager != null else ""
			enemy_lvl = gm.resolve_enemy_level(team, region_id)
			# Section 24 — pass the player's selected difficulty tier through so
			# CombatManager._create_unit scales enemy stats (Hard = 1.25x, etc.).
			difficulty = gm.get_selected_difficulty()
		combat_manager.start_combat(team, enemy_team, 1, region_id, difficulty, enemy_lvl)

	var combat_ui = arena.get_node_or_null("CombatUI")
	if combat_ui and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)

func _on_open_wardrobe() -> void:
	var wardrobe_ui = preload("res://scenes/ui/wardrobe_journal_ui.tscn").instantiate()
	get_tree().current_scene.add_child(wardrobe_ui)

func _on_open_delve() -> void:
	# DELVE WORLD now opens the first real region — the Stonewarren hub (the
	# opening safe zone). WorldManager.enter_region updates region state + the
	# native Terra buff AND loads the registered hub scene. The old delve
	# prototype remains at res://scenes/world/aetherling_delve_demo.tscn if it
	# is ever needed again.
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.world_manager != null:
		gm.world_manager.enter_region("stonewarren")
	else:
		var hub_path := "res://scenes/world/stonewarren_hub.tscn"
		if ResourceLoader.exists(hub_path):
			get_tree().change_scene_to_file(hub_path)
		else:
			push_warning("[MainMenu] Stonewarren hub scene not found: " + hub_path)

func _on_open_siege() -> void:
	# WEEKEND FERAL SIEGE — open the siege scene. The manager enforces the
	# real-calendar Saturday/Sunday gate; the scene shows a dormant message
	# outside the window. (Section 15 — minimal vertical slice.)
	var siege_path := "res://scenes/world/weekend_feral_siege.tscn"
	if ResourceLoader.exists(siege_path):
		get_tree().change_scene_to_file(siege_path)
	else:
		push_warning("[MainMenu] Weekend Feral Siege scene not found: " + siege_path)

func _on_settings() -> void:
	var settings_ui = preload("res://scenes/ui/settings_menu_ui.tscn").instantiate()
	get_tree().current_scene.add_child(settings_ui)

func _on_open_codex() -> void:
	# AETHERWALKER'S CODEX — permanent, always-available compendium. Reachable
	# from the main menu at all times, regardless of the contextual-tips toggle.
	var codex_ui = preload("res://scenes/ui/codex_menu_ui.tscn").instantiate()
	get_tree().current_scene.add_child(codex_ui)

func _on_quit() -> void:
	get_tree().quit()

func _on_claim_login() -> void:
	var lrm = get_node_or_null("/root/LoginRewardManager")
	if lrm:
		var reward = lrm.try_claim_daily_login()
		if not reward.is_empty():
			_refresh_stats()

# ── Hero roster load (drives Step 3 showcase + roster stat) ────────────────────

func _count_heroes_async() -> void:
	# Load the real hero roster from disk so later steps can pull the player's
	# strongest/rarest owned heroes. This codebase treats the full 150-card
	# roster as the player's collection (no separate unlock gate exists), so the
	# whole pool is eligible; Step 4/6 narrow it with real unlock data when present.
	_all_heroes = _load_hero_pool()
	_hero_count_loaded = _all_heroes.size()
	hero_count_label.text = "🃏 Hero Roster: %d Cards Available" % _hero_count_loaded

## Build the HeroData pool from res://data/heroes/. Null-guarded; returns [] on
## any failure so callers degrade to "no heroes" rather than erroring.
func _load_hero_pool() -> Array:
	var pool: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir == null:
		_on_card_debug("menu:_load_hero_pool", false,
			"DirAccess.open('res://data/heroes/') returned null — no heroes can load")
		return pool
	dir.list_dir_begin()
	var file := dir.get_next()
	var seen := 0
	while file != "":
		if file.ends_with(".tres") or file.ends_with(".res"):
			seen += 1
			var res = load("res://data/heroes/" + file)
			if res is HeroData:
				pool.append(res)
		file = dir.get_next()
	_on_card_debug("menu:_load_hero_pool", pool.size() > 0,
		"loaded %d HeroData from %d resource files" % [pool.size(), seen])
	return pool

## Build the FeralData pool from res://data/ferals/.
func _load_feral_pool() -> Array:
	var pool: Array = []
	var dir := DirAccess.open("res://data/ferals/")
	if dir == null:
		return pool
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".tres") or file.ends_with(".res"):
			var res = load("res://data/ferals/" + file)
			if res is FeralData:
				pool.append(res)
		file = dir.get_next()
	return pool

## Ranked showcase pool: rarest first (card_frame_tier), then strongest (stat
## total at level 1). Returns up to `count` HeroData.
func _showcase_heroes(count: int = 4) -> Array:
	if _all_heroes.is_empty():
		_all_heroes = _load_hero_pool()
	var ranked: Array = _all_heroes.duplicate()
	ranked.sort_custom(func(a: HeroData, b: HeroData) -> bool:
		if a.card_frame_tier != b.card_frame_tier:
			return a.card_frame_tier > b.card_frame_tier
		return _stat_total(a) > _stat_total(b))
	if ranked.size() > count:
		ranked = ranked.slice(0, count)
	return ranked

func _stat_total(hero: HeroData) -> int:
	var s := hero.get_total_stats(1)
	return int(s.get("HP", 0)) + int(s.get("ATK", 0)) + int(s.get("DEF", 0)) + int(s.get("SPD", 0))


## =============================================================================
## MENU FEEDBACK — Step 1 + Step 2: element-aware hover polish
## =============================================================================
## Self-contained presentational layer. Everything below is additive:
##   * no existing handler, label, stat or autoload call is modified
##   * every lookup is null-guarded, so a missing node degrades to "no effect"
##     rather than an error (important for the headless test harness)
##   * colours are pulled from the existing 10-element system (ElementData +
##     AccessibilityManager's colorblind remap) — NO new palette values are
##     invented. The forest-green/oceanic-blue DELVE split is Terra+Aqua
##     blended; the WARDROBE stardust is Sona-tinted; PLAY embers are Pyre.
##
## Effects that fire on hover (and on keyboard focus, so feedback is not
## mouse-only) — Step 1 foundation:
##   1. SCALE   — subtle centre-pivot scale-up on the button itself
##   2. STING   — a soft, short, procedurally generated blip (no audio assets
##                exist in the project yet, so the waveform is synthesised at
##                runtime into an AudioStreamWAV — nothing to import or ship)
##   3. TINT    — a light colour-tint transition on the background panel
##   Step 2 "Elemental Resonance" additions:
##   4. EMBERS  — PLAY/Quick Battle emits Pyre ember particles (GPUParticles2D)
##   5. RUNES   — DELVE WORLD floats element-coloured rune glyphs upward
##   6. SHIMMER — WARDROBE & BOUTIQUE gets a Sona-tinted stardust/cloth shimmer
## All hover VFX live in a dedicated `MenuFxLayer` Control so they never
## intercept input (mouse_filter = IGNORE) or occlude the actual buttons.
## =============================================================================

# Tuning — deliberately understated. Motion should read as "responsive",
# not "bouncy"; the menu is a calm hub screen.
const HOVER_SCALE: float = 1.035
const HOVER_SCALE_TIME: float = 0.13
const HOVER_RESET_TIME: float = 0.18
const BG_TINT_TIME: float = 0.30
const BG_TINT_STRENGTH: float = 0.32   # blend weight toward the accent colour
const STING_VOLUME_DB: float = -16.0
const STING_MIN_INTERVAL_MS: int = 45  # de-machine-guns fast cursor sweeps

# ── Step 2: Elemental Resonance mapping ───────────────────────────────────────
# Each feature button is tied to our real 10-element system. `combo` is optional
# (DELVE = forest-green Terra + oceanic-blue Aqua).No new colours invented — the
# accent/tint/particles all derive from ElementData via _element_color().
enum _FxKind { NONE, EMBERS, RUNES, SHIMMER }
const _BTN_PLAY:     int = ElementData.Element.PYRE
const _BTN_TEAM:     int = ElementData.Element.AETHER
const _BTN_WARDROBE: int = ElementData.Element.SONA
const _BTN_DELVE_A:  int = ElementData.Element.TERRA
const _BTN_DELVE_B:  int = ElementData.Element.AQUA
const FX_EMBER_AMOUNT: int = 16
const RUNE_COUNT: int = 6

var _fx_layer: Control = null
var _button_specs: Dictionary = {}      # Button -> {element, combo, fx}
var _button_fx: Dictionary = {}         # Button -> per-button fx state

var _feedback_buttons: Array[Button] = []
var _hover_tweens: Dictionary = {}     # Button -> Tween
var _hovered: Dictionary = {}          # Button -> bool
var _focused: Dictionary = {}          # Button -> bool
var _bg_tween: Tween = null
var _bg_base_color: Color = Color(0.08, 0.06, 0.18, 0.45)
var _hover_sfx: AudioStreamPlayer = null
var _last_sting_ms: int = 0

# ── Setup ─────────────────────────────────────────────────────────────────────

func _setup_menu_feedback() -> void:
	if bg_gradient != null:
		_bg_base_color = bg_gradient.color

	_hover_sfx = AudioStreamPlayer.new()
	_hover_sfx.name = "MenuHoverSfx"
	_hover_sfx.stream = _build_hover_sting()
	_hover_sfx.volume_db = STING_VOLUME_DB
	add_child(_hover_sfx)

	# Ordered so the pitch ladder walks down the nav column naturally.
	_feedback_buttons = []
	for btn in [
		play_button, team_button, wardrobe_button,
		delve_button, settings_button, quit_button,
		login_claim_button,
	]:
		if btn != null and is_instance_valid(btn):
			_feedback_buttons.append(btn)

	for btn in _feedback_buttons:
		_hovered[btn] = false
		_focused[btn] = false
		btn.mouse_entered.connect(_on_feedback_hover.bind(btn, true))
		btn.mouse_exited.connect(_on_feedback_hover.bind(btn, false))
		btn.focus_entered.connect(_on_feedback_focus.bind(btn, true))
		btn.focus_exited.connect(_on_feedback_focus.bind(btn, false))

	_setup_button_specs()
	_setup_fx_layer()

# ── Signal entry points ───────────────────────────────────────────────────────

func _on_feedback_hover(btn: Button, entered: bool) -> void:
	var was_active := _is_highlighted(btn)
	_hovered[btn] = entered
	_apply_highlight_change(btn, was_active)

func _on_feedback_focus(btn: Button, entered: bool) -> void:
	var was_active := _is_highlighted(btn)
	_focused[btn] = entered
	_apply_highlight_change(btn, was_active)

## A button is "highlighted" if the cursor is over it OR it holds keyboard
## focus. Tracking both prevents the two sources fighting each other — e.g.
## clicking PLAY (which grabs focus) then moving the mouse away no longer
## snaps the button back to rest while it is still the focused control.
func _is_highlighted(btn: Button) -> bool:
	return _hovered.get(btn, false) or _focused.get(btn, false)

func _apply_highlight_change(btn: Button, was_active: bool) -> void:
	var is_active := _is_highlighted(btn)
	if is_active == was_active:
		return
	_tween_button_scale(btn, HOVER_SCALE if is_active else 1.0)
	if is_active:
		_play_hover_sting(btn)
	_set_button_fx(btn, is_active)
	_refresh_background_tint()

# ── Effect 1: button scale ────────────────────────────────────────────────────

func _tween_button_scale(btn: Button, target: float) -> void:
	if btn == null or not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	# Pivot is resolved at hover time, not in _ready(): container children have
	# no meaningful size until the first layout pass has run.
	btn.pivot_offset = btn.size * 0.5

	var prev = _hover_tweens.get(btn)
	if prev != null and is_instance_valid(prev) and prev.is_valid():
		prev.kill()

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2(target, target),
		HOVER_SCALE_TIME if target > 1.0 else HOVER_RESET_TIME)
	_hover_tweens[btn] = tw

# ── Effect 2: sound sting ─────────────────────────────────────────────────────

func _play_hover_sting(btn: Button) -> void:
	if _hover_sfx == null or not is_instance_valid(_hover_sfx):
		return
	var now := Time.get_ticks_msec()
	if now - _last_sting_ms < STING_MIN_INTERVAL_MS:
		return
	_last_sting_ms = now
	# Slight per-button pitch offset gives the nav column a gentle tonal ladder
	# instead of one repeated identical click.
	var idx := _feedback_buttons.find(btn)
	if idx < 0:
		idx = 0
	_hover_sfx.pitch_scale = 1.10 - (float(idx) * 0.035)
	_hover_sfx.play()

## Synthesises a short, soft two-partial blip. The project currently ships zero
## audio assets, so generating the waveform in-engine avoids adding a binary
## dependency for a 100 ms UI sound. Mono, 16-bit, 22.05 kHz.
func _build_hover_sting() -> AudioStreamWAV:
	var mix_rate := 22050
	var frames := int(mix_rate * 0.10)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(mix_rate)
		var attack: float = clampf(t / 0.004, 0.0, 1.0)   # 4 ms fade-in kills the click
		var decay: float = exp(-t * 32.0)
		var wave: float = sin(TAU * 660.0 * t) * 0.65 + sin(TAU * 990.0 * t) * 0.35
		var sample: float = clampf(wave * attack * decay * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

# ── Effect 3: background tint ─────────────────────────────────────────────────

func _refresh_background_tint() -> void:
	if bg_gradient == null or not is_instance_valid(bg_gradient):
		return
	var target := _bg_base_color
	for btn in _feedback_buttons:
		if _is_highlighted(btn):
			target = _blend_bg(_hover_accent_for(btn))
			break

	if _bg_tween != null and is_instance_valid(_bg_tween) and _bg_tween.is_valid():
		_bg_tween.kill()
	_bg_tween = create_tween()
	_bg_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_bg_tween.tween_property(bg_gradient, "color", target, BG_TINT_TIME)

## Blend an accent toward the authored background colour, preserving the
## original alpha so the panel never darkens or occludes content.
func _blend_bg(accent: Color) -> Color:
	var c := _bg_base_color.lerp(accent, BG_TINT_STRENGTH)
	c.a = _bg_base_color.a
	return c

## STEP 1: a single neutral lift derived from the background's own colour —
## no new palette values invented. STEP 2 replaces this body with per-button
## element colours pulled from ElementData / AccessibilityManager.
func _hover_accent_for(btn: Button) -> Color:
	return _element_accent_for(btn)

## ── Element routing (Step 2) ───────────────────────────────────────────────────

## Route element colours through AccessibilityManager when present, so the
## colorblind remap applies to menu hover feedback exactly as it does to the
## element grid / cards. Falls back to ElementData otherwise (e.g. headless tests).
func _element_color(element: int) -> Color:
	var am = get_node_or_null("/root/AccessibilityManager")
	if am != null and is_instance_valid(am):
		return am.get_element_color(element)
	return ElementData.get_color(element)

## Resolve a button's hover accent colour from its element spec. DELVE blends
## Terra (forest green) + Aqua (oceanic blue) — the only "new" pairing, and it
## is composed entirely from existing element colours, never hardcoded.
func _element_accent_for(btn: Button) -> Color:
	var spec = _button_specs.get(btn)
	if spec == null:
		return _bg_base_color.lightened(0.42)
	var primary := _element_color(spec.element)
	if spec.combo >= 0:
		var secondary := _element_color(spec.combo)
		return primary.lerp(secondary, 0.5)
	return primary

## ── Step 2 button specs + fx layer ─────────────────────────────────────────────

func _setup_button_specs() -> void:
	_button_specs = {}
	_button_specs[play_button] = { "element": _BTN_PLAY, "combo": -1, "fx": _FxKind.EMBERS }
	_button_specs[team_button] = { "element": _BTN_TEAM, "combo": -1, "fx": _FxKind.NONE }
	_button_specs[wardrobe_button] = { "element": _BTN_WARDROBE, "combo": -1, "fx": _FxKind.SHIMMER }
	_button_specs[delve_button] = { "element": _BTN_DELVE_A, "combo": _BTN_DELVE_B, "fx": _FxKind.RUNES }
	_button_specs[settings_button] = { "element": -1, "combo": -1, "fx": _FxKind.NONE }
	_button_specs[quit_button] = { "element": -1, "combo": -1, "fx": _FxKind.NONE }
	_button_specs[login_claim_button] = { "element": -1, "combo": -1, "fx": _FxKind.NONE }

func _setup_fx_layer() -> void:
	_fx_layer = Control.new()
	_fx_layer.name = "MenuFxLayer"
	_fx_layer.z_index = -1   # above Background/BgGradient, below the UI controls
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)
	for btn in _feedback_buttons:
		_button_fx[btn] = { "embers": null, "rune": null, "shimmer": null, "rune_tween": null, "shimmer_tween": null }

## Show/hide a button's element-specific VFX. Built lazily on first activation.
func _set_button_fx(btn: Button, active: bool) -> void:
	var spec = _button_specs.get(btn)
	if spec == null or _fx_layer == null or not is_instance_valid(_fx_layer):
		return
	if spec.fx == _FxKind.EMBERS:
		_toggle_embers(btn, active)
	elif spec.fx == _FxKind.RUNES:
		_toggle_runes(btn, active, spec)
	elif spec.fx == _FxKind.SHIMMER:
		_toggle_shimmer(btn, active, spec)

func _toggle_embers(btn: Button, active: bool) -> void:
	var state = _button_fx.get(btn, {})
	var parts: GPUParticles2D = state.get("embers")
	if parts == null:
		parts = _make_embers(btn)
		state["embers"] = parts
		_button_fx[btn] = state
	if active:
		parts.emitting = true
		parts.restart()
	else:
		parts.emitting = false

func _make_embers(btn: Button) -> GPUParticles2D:
	var spec = _button_specs.get(btn, {})
	var tint := Color.WHITE
	if spec.element >= 0:
		tint = _element_color(spec.element)

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(btn.size.x * 0.5, 8.0, 0.0)
	mat.emission_shape_offset = Vector3(0.0, btn.size.y * 0.5 + 6.0, 0.0)
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 22.0
	mat.initial_velocity_min = 26.0
	mat.initial_velocity_max = 54.0
	mat.gravity = Vector3(0.0, 46.0, 0.0)
	mat.linear_accel_min = -10.0
	mat.linear_accel_max = 8.0
	mat.lifetime_randomness = 0.4
	mat.color = tint
	mat.hue_variation_min = -0.04
	mat.hue_variation_max = 0.08
	mat.scale_min = 6.0
	mat.scale_max = 12.0

	var parts := GPUParticles2D.new()
	parts.name = "Embers_%s" % btn.name
	parts.process_material = mat
	parts.texture = _soft_particle_texture()
	parts.position = btn.position + btn.pivot_offset   # pivot_offset == centre at hover time
	parts.amount = FX_EMBER_AMOUNT
	parts.lifetime = 0.9
	parts.one_shot = false
	parts.emitting = false
	_fx_layer.add_child(parts)
	return parts

## A 16x16 soft radial dot, generated once. Gives particles a glow rather than a
## hard square. White so the process-material colour tints it correctly.
func _soft_particle_texture() -> Texture2D:
	if _particle_tex != null:
		return _particle_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length() / 7.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_particle_tex = ImageTexture.create_from_image(img)
	return _particle_tex

var _particle_tex: ImageTexture = null

func _toggle_runes(btn: Button, active: bool, spec: Dictionary) -> void:
	var state = _button_fx.get(btn, {})
	var rune: Control = state.get("rune")
	if rune == null:
		rune = _make_runes(btn, spec)
		state["rune"] = rune
		_button_fx[btn] = state
	if active:
		if not rune.is_inside_tree():
			_fx_layer.add_child(rune)
		rune.visible = true
		var tw := create_tween()
		tw.set_loops()
		tw.tween_property(rune, "modulate:a", 0.55, 1.4).from(0.0)
		tw.parallel().tween_property(rune, "position", rune.position - Vector2(0, 26.0), 2.8).from(rune.position)
		state["rune_tween"] = tw
	else:
		var tw = state.get("rune_tween")
		if tw != null and is_instance_valid(tw):
			tw.kill()
		var reset := create_tween()
		reset.tween_property(rune, "modulate:a", 0.0, 0.25)
		reset.tween_callback(func(): rune.visible = false)
		var base := _local_anchor(btn)
		rune.position = base

func _make_runes(btn: Button, spec: Dictionary) -> Control:
	var rune := Control.new()
	rune.name = "Runes_%s" % btn.name
	rune.visible = false
	rune.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := _local_anchor(btn)
	rune.position = base
	var col := _element_color(spec.element).lerp(_element_color(spec.combo), 0.5)
	var shapes := [_rune_diamond(), _rune_triangle(), _rune_plus(), _rune_chevron()]
	var rng := RandomNumberGenerator.new()
	rune.set_meta("draw_data", [])
	for i in RUNE_COUNT:
		var shape: PackedVector2Array = shapes[rng.randi_range(0, shapes.size() - 1)]
		var size := rng.randf_range(10.0, 18.0)
		var ox := rng.randf_range(0.0, btn.size.x)
		var oy := rng.randf_range(-40.0, btn.size.y + 30.0)
		rune.set_meta("draw_data", rune.get_meta("draw_data", []) + [{
			"points": _scaled_polygon(shape, size),
			"pos": Vector2(ox, oy),
			"color": col,
		}])
	rune.draw.connect(_draw_runes.bind(rune))
	return rune

func _draw_runes(rune: Control) -> void:
	var data: Array = rune.get_meta("draw_data", [])
	for d in data:
		rune.draw_set_transform(d.pos, 0.0, Vector2.ONE)
		rune.draw_polygon(d.points, [d.color])

## Local-space anchor for an fx node, derived from the button's own rect so VFX
## track the button regardless of where the menu is laid out.
func _local_anchor(btn: Button) -> Vector2:
	return btn.position + Vector2(0.0, btn.size.y * 0.5)

func _scaled_polygon(poly: PackedVector2Array, scale: float) -> PackedVector2Array:
	var out: PackedVector2Array = []
	for p in poly:
		out.append(p * scale)
	return out

func _rune_diamond() -> PackedVector2Array:
	return [Vector2(0, -1), Vector2(0.6, 0), Vector2(0, 1), Vector2(-0.6, 0)]
func _rune_triangle() -> PackedVector2Array:
	return [Vector2(0, -1), Vector2(0.9, 0.7), Vector2(-0.9, 0.7)]
func _rune_plus() -> PackedVector2Array:
	return [Vector2(-0.25, -1), Vector2(0.25, -1), Vector2(0.25, -0.25), Vector2(1, -0.25),
			Vector2(1, 0.25), Vector2(0.25, 0.25), Vector2(0.25, 1), Vector2(-0.25, 1),
			Vector2(-0.25, 0.25), Vector2(-1, 0.25), Vector2(-1, -0.25), Vector2(-0.25, -0.25)]
func _rune_chevron() -> PackedVector2Array:
	return [Vector2(-1, -0.6), Vector2(0, -1), Vector2(1, -0.6), Vector2(1, 0),
			Vector2(0, -0.4), Vector2(-1, 0)]

func _toggle_shimmer(btn: Button, active: bool, spec: Dictionary) -> void:
	var state = _button_fx.get(btn, {})
	var shimmer: ColorRect = state.get("shimmer")
	if shimmer == null:
		shimmer = _make_shimmer(btn, spec)
		state["shimmer"] = shimmer
		_button_fx[btn] = state
	if active:
		if not shimmer.is_inside_tree():
			_fx_layer.add_child(shimmer)
		shimmer.visible = true
		shimmer.modulate.a = 0.0
		var tw := create_tween()
		tw.set_loops()
		tw.tween_property(shimmer, "modulate:a", 0.20, 0.9).from(0.0)
		tw.chain().tween_property(shimmer, "modulate:a", 0.0, 0.9)
		state["shimmer_tween"] = tw
	else:
		var tw = state.get("shimmer_tween")
		if tw != null and is_instance_valid(tw):
			tw.kill()
		if shimmer.is_inside_tree():
			_fx_layer.remove_child(shimmer)
		shimmer.visible = false

func _make_shimmer(btn: Button, spec: Dictionary) -> ColorRect:
	var shimmer := ColorRect.new()
	shimmer.name = "Shimmer_%s" % btn.name
	shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shimmer.position = btn.position
	shimmer.size = btn.size
	var col := _element_color(spec.element)   # Sona starlight
	shimmer.color = col.lightened(0.25)
	shimmer.modulate.a = 0.0
	shimmer.visible = false
	return shimmer


## =============================================================================
## BURROW VISUAL PASS — underground/lantern theming for the main menu
## =============================================================================
## Replaces the flat navy background, plain colour-square element tiles, "???"
## locked text, default system font and flat grey nav bars with the burrow look:
## layered dirt + roots under a warm lantern, glowing gem orbs, silhouetted
## locked orbs, a rustic serif display face and carved-wood plank buttons.
##
## STRICTLY PRESENTATIONAL. This section assigns materials, styleboxes, fonts and
## colours only. It does not connect, disconnect or re-route any signal, and it
## does not touch navigation, stats, save data or the element/discovery logic.
## Every node lookup is null-guarded so a trimmed scene or the headless test
## harness degrades to "unstyled" rather than erroring.
## =============================================================================

var _burrow_bg_material: ShaderMaterial = null

func _apply_burrow_theme() -> void:
	_apply_burrow_background()
	_apply_menu_typography()
	_apply_wood_buttons()
	_apply_parchment_panels()
	_apply_element_orbs()

# ── Background ────────────────────────────────────────────────────────────────

func _apply_burrow_background() -> void:
	var bg := get_node_or_null("Background") as ColorRect
	if bg == null or not is_instance_valid(bg):
		return
	var vp_size := Vector2(1920, 1080)
	if is_inside_tree() and get_viewport() != null:
		vp_size = get_viewport().get_visible_rect().size
	_burrow_bg_material = MenuBurrowTheme.apply_burrow_background(bg, vp_size)

	# The old BgGradient is a flat navy wash that would mute the burrow art.
	# It is still the hover-tint target (_refresh_background_tint), so it is kept
	# alive and simply dropped to a near-transparent warm veil instead of being
	# removed — that preserves the Step 1 tint behaviour without hiding the dirt.
	if bg_gradient != null and is_instance_valid(bg_gradient):
		_bg_base_color = Color(0.12, 0.07, 0.03, 0.10)
		bg_gradient.color = _bg_base_color

# ── Typography ────────────────────────────────────────────────────────────────

func _apply_menu_typography() -> void:
	var display := MenuBurrowTheme.display_font()
	var body := MenuBurrowTheme.body_font()
	var hand := MenuBurrowTheme.hand_font()

	# Title — large warm serif with a lantern-gold tint and a soft dark outline
	# so it stays legible against the brightest part of the lantern pool.
	if title_label != null and is_instance_valid(title_label):
		if display != null:
			title_label.add_theme_font_override("font", display)
		title_label.add_theme_font_size_override("font_size", 62)
		title_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.58))
		title_label.add_theme_color_override("font_outline_color", Color(0.10, 0.05, 0.02, 0.9))
		title_label.add_theme_constant_override("outline_size", 8)
		title_label.add_theme_color_override("font_shadow_color", Color(0.9, 0.55, 0.15, 0.35))
		title_label.add_theme_constant_override("shadow_offset_y", 3)

	# Subtitle — hand-lettered, like a note scrawled by a Moplet.
	if subtitle_label != null and is_instance_valid(subtitle_label):
		if hand != null:
			subtitle_label.add_theme_font_override("font", hand)
		subtitle_label.add_theme_font_size_override("font_size", 24)
		subtitle_label.add_theme_color_override("font_color", Color(0.86, 0.75, 0.58))
		subtitle_label.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.85))
		subtitle_label.add_theme_constant_override("outline_size", 5)

	# Section headers.
	for header_path in [
		"MarginContainer/HBox/Center/ElementPanelLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/StatsPanelTitle",
	]:
		var lbl := get_node_or_null(header_path) as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		if display != null:
			lbl.add_theme_font_override("font", display)
		lbl.add_theme_font_size_override("font_size", 26)
		lbl.add_theme_color_override("font_color", MenuBurrowTheme.LANTERN)
		lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.85))
		lbl.add_theme_constant_override("outline_size", 5)

	# Body copy in the stats panel — parchment-toned serif.
	for body_path in [
		"MarginContainer/HBox/Right/StatsPanel/VBox/DiscoveryLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/HeroCountLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/TokenLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/LoginLabel",
		"MarginContainer/HBox/Right/StatsPanel/VBox/ManifestoLabel",
		"VersionLabel",
	]:
		var lbl := get_node_or_null(body_path) as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		if body != null:
			lbl.add_theme_font_override("font", body)
		lbl.add_theme_font_size_override("font_size", 17)
		lbl.add_theme_color_override("font_color", MenuBurrowTheme.PARCHMENT)

# ── Carved-wood nav buttons ───────────────────────────────────────────────────

func _apply_wood_buttons() -> void:
	var display := MenuBurrowTheme.display_font()
	var nav_buttons: Array = [
		play_button, team_button, wardrobe_button,
		delve_button, settings_button, quit_button,
	]
	var idx := 0.0
	for btn in nav_buttons:
		if btn == null or not is_instance_valid(btn):
			idx += 1.0
			continue

		# Each plank gets its own grain/knot seed.
		var wood := MenuBurrowTheme.make_wood_material(idx * 3.77)
		if wood != null:
			btn.material = wood

		# Accent stays element-derived, matching the existing hover FX mapping.
		var accent := _element_accent_for(btn)
		btn.add_theme_stylebox_override("normal", MenuBurrowTheme.wood_stylebox("normal", accent))
		btn.add_theme_stylebox_override("hover", MenuBurrowTheme.wood_stylebox("hover", accent))
		btn.add_theme_stylebox_override("pressed", MenuBurrowTheme.wood_stylebox("pressed", accent))
		btn.add_theme_stylebox_override("focus", MenuBurrowTheme.wood_stylebox("focus", accent))

		if display != null:
			btn.add_theme_font_override("font", display)
		btn.add_theme_font_size_override("font_size", 21)
		# Carved letterforms: pale engraved text with a dark cut shadow.
		btn.add_theme_color_override("font_color", Color(0.94, 0.86, 0.70))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.76))
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.50))
		btn.add_theme_color_override("font_outline_color", Color(0.07, 0.04, 0.02, 0.95))
		btn.add_theme_constant_override("outline_size", 4)

		# Warm the plank under the cursor. Uses its own local signal connections
		# on the shader material only — the button's `pressed` signal and every
		# existing handler are untouched.
		btn.mouse_entered.connect(_on_wood_hover.bind(btn, true))
		btn.mouse_exited.connect(_on_wood_hover.bind(btn, false))
		btn.focus_entered.connect(_on_wood_hover.bind(btn, true))
		btn.focus_exited.connect(_on_wood_hover.bind(btn, false))
		idx += 1.0

func _on_wood_hover(btn: Button, active: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var mat := btn.material as ShaderMaterial
	if mat == null:
		return
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(v: float): mat.set_shader_parameter("hover_glow", v),
		float(mat.get_shader_parameter("hover_glow") if mat.get_shader_parameter("hover_glow") != null else 0.0),
		1.0 if active else 0.0,
		0.20)

# ── Parchment panels ──────────────────────────────────────────────────────────

func _apply_parchment_panels() -> void:
	var stats_panel := get_node_or_null("MarginContainer/HBox/Right/StatsPanel") as PanelContainer
	if stats_panel != null and is_instance_valid(stats_panel):
		stats_panel.add_theme_stylebox_override("panel", MenuBurrowTheme.parchment_stylebox())

	# Give the stats column a little breathing room now that it has a plate.
	var stats_vbox := get_node_or_null("MarginContainer/HBox/Right/StatsPanel/VBox") as VBoxContainer
	if stats_vbox != null and is_instance_valid(stats_vbox):
		stats_vbox.add_theme_constant_override("separation", 10)

	# Nav column spacing, so the planks read as separate boards.
	var vbuttons := get_node_or_null("MarginContainer/HBox/Left/VButtons") as VBoxContainer
	if vbuttons != null and is_instance_valid(vbuttons):
		vbuttons.add_theme_constant_override("separation", 16)

# ── Element orbs ──────────────────────────────────────────────────────────────

## Push the orb styling down into the element grid. The grid owns card creation
## and discovery state, so it applies the look per-card; this just tells it to.
func _apply_element_orbs() -> void:
	var grid := get_node_or_null("MarginContainer/HBox/Center/ScrollContainer/GridContainer")
	if grid == null or not is_instance_valid(grid):
		return
	if grid.has_method("apply_burrow_style"):
		grid.apply_burrow_style()
