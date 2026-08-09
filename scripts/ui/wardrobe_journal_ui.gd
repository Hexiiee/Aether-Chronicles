extends Control

## =============================================================================
## WARDROBE JOURNAL & COSMETIC BOUTIQUE UI
## Full interactive UI for:
##   1. Hero Card Skins Collection (150 skins - browse, filter, equip)
##   2. Reliquary Lantern Skins (70 skins, F -> SSS+ - browse, filter, equip)
##   3. Free Moplet (Aetherling) Color Customizer
##   4. Weekly 50-Item Cosmetic Boutique Shop (Tokens & Real-Money IAP stub)
##   5. Monthly Login Streak Rewards
## =============================================================================

@onready var tab_container: TabContainer = $VBox/TabContainer
@onready var currency_label: Label = $VBox/TopBar/CurrencyLabel
@onready var header_accent: ColorRect = get_node_or_null("VBox/HeaderAccent") as ColorRect
@onready var back_button: Button = get_node_or_null("VBox/TopBar/BackButton") as Button
@onready var moplet_color_picker: ColorPicker = $VBox/TabContainer/MopletCustomizer/HBox/ColorPicker
@onready var moplet_preview_rect: ColorRect = find_child("PreviewRect", true, false) as ColorRect
@onready var moplet_color_code_label: Label = find_child("ColorCodeLabel", true, false) as Label
@onready var moplet_sprite: TextureRect = find_child("MopletSprite", true, false) as TextureRect
@onready var part_tabs: HBoxContainer = find_child("PartTabs", true, false) as HBoxContainer
@onready var part_swatches: GridContainer = find_child("PartSwatches", true, false) as GridContainer
@onready var face_grid: GridContainer = find_child("FaceGrid", true, false) as GridContainer
@onready var blush_toggle: CheckBox = find_child("BlushToggle", true, false) as CheckBox

# Skins tab
@onready var skin_grid: GridContainer = $VBox/TabContainer/HeroSkins/Body/HBox/Scroll/VBoxFilter/SkinGrid
@onready var skin_detail_title: Label = $VBox/TabContainer/HeroSkins/Body/HBox/DetailPanel/VBox/TitleLabel
@onready var skin_detail_tier: Label = $VBox/TabContainer/HeroSkins/Body/HBox/DetailPanel/VBox/TierLabel
@onready var skin_detail_lore: Label = $VBox/TabContainer/HeroSkins/Body/HBox/DetailPanel/VBox/LoreLabel
@onready var skin_detail_source: Label = $VBox/TabContainer/HeroSkins/Body/HBox/DetailPanel/VBox/SourceLabel
@onready var equip_skin_button: Button = $VBox/TabContainer/HeroSkins/Body/HBox/DetailPanel/VBox/EquipButton
## "All Tiers" filter. Lives in its own FilterRow directly beneath the tab bar
## (not inside the scrolling grid) so it never competes with the four real tabs
## for horizontal space.
@onready var tier_filter_option: OptionButton = $VBox/TabContainer/HeroSkins/Body/FilterRow/TierFilter

# Lantern Skins tab — mirrors the Hero Skins tab structure exactly (same card
# layout, same filter row, same detail panel), but equips through the cosmetic
# slot path: WardrobeManager.equip_cosmetic("lantern", id).
@onready var lantern_grid: GridContainer = $VBox/TabContainer/LanternSkins/Body/HBox/Scroll/VBoxFilter/LanternGrid
@onready var lantern_tier_filter: OptionButton = $VBox/TabContainer/LanternSkins/Body/FilterRow/TierFilter
@onready var lantern_detail_title: Label = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/TitleLabel
@onready var lantern_detail_tier: Label = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/TierLabel
@onready var lantern_detail_stats: Label = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/StatsLabel
@onready var lantern_detail_lore: Label = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/LoreLabel
@onready var lantern_detail_source: Label = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/SourceLabel
@onready var lantern_equip_button: Button = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/EquipButton
@onready var lantern_frame_swatch: ColorRect = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/SwatchRow/FrameSwatch
@onready var lantern_glass_swatch: ColorRect = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/SwatchRow/GlassSwatch
@onready var lantern_flame_swatch: ColorRect = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/SwatchRow/FlameSwatch
@onready var lantern_particle_swatch: ColorRect = $VBox/TabContainer/LanternSkins/Body/HBox/DetailPanel/VBox/SwatchRow/ParticleSwatch

# Shop tab
@onready var shop_grid: GridContainer = $VBox/TabContainer/BoutiqueShop/VBox/Scroll/ShopGrid
@onready var wishlist_button: Button = $VBox/TabContainer/BoutiqueShop/VBox/WishlistBar/SetWishlistButton
@onready var wishlist_label: Label = $VBox/TabContainer/BoutiqueShop/VBox/WishlistBar/WishlistLabel

# Login Rewards tab
@onready var login_grid: GridContainer = $VBox/TabContainer/MonthlyLogin/VBox/Scroll/LoginGrid
@onready var claim_login_button: Button = $VBox/TabContainer/MonthlyLogin/VBox/ClaimButton
@onready var login_status_label: Label = $VBox/TabContainer/MonthlyLogin/VBox/StatusLabel

const SkinDataClass := preload("res://scripts/systems/hero_skin_data.gd")
const LanternSkinDataClass := preload("res://scripts/systems/reliquary_lantern_skin_data.gd")

var _selected_skin_data = null
var _skin_catalog: Array = []
var _selected_lantern_data = null
var _lantern_catalog: Array = []

func _ready() -> void:
	if back_button:
		back_button.focus_mode = Control.FOCUS_NONE
		back_button.pressed.connect(_on_back_pressed)

	# Reserve a real height for the tab bar so its buttons don't overflow down
	# over the first content row (the "All Tiers" FilterRow). Godot's TabContainer
	# otherwise sizes the bar from the tab text/theme alone, which — with this
	# project's default theme — collapses to a few pixels, letting the 4 tab
	# buttons render on top of the tab content beneath them.
	if tab_container != null:
		var bar: TabBar = tab_container.find_child("TabBar", false, false) as TabBar
		if bar == null:
			for c in tab_container.get_children():
				if c is TabBar:
					bar = c
					break
		if bar != null:
			bar.custom_minimum_size = Vector2(bar.custom_minimum_size.x, 40.0)
			bar.size.y = maxf(bar.size.y, 40.0)

	_load_skin_catalog()
	_load_lantern_catalog()
	_update_currency_display()
	_setup_moplet_customizer()
	_setup_skins_tab()
	_setup_lantern_tab()
	_setup_shop_tab()
	_setup_login_tab()

	var wm = _get_wardrobe()
	if wm:
		wm.inventory_updated.connect(_on_inventory_updated)
		wm.hero_skin_changed.connect(func(_h, _s): _refresh_skins_grid())
		# Keep the lantern grid's EQUIPPED badge in sync when the slot changes
		# from anywhere (shop grant, save load, another UI), not just this tab.
		wm.equipment_changed.connect(func(slot, _id):
			if slot == "lantern":
				_refresh_lantern_grid()
		)

	# Smooth tab-switch transition (visual only): fade + slide the incoming tab
	# panel in instead of an instant cut. Pure presentation; no logic changed.
	if tab_container != null and tab_container.has_signal("tab_changed"):
		tab_container.tab_changed.connect(_on_tab_changed)
		# Fade the initially-active tab in once on first open.
		_fade_in_current_tab()

func _on_back_pressed() -> void:
	queue_free()

## Smooth tab-switch transition (visual only). The TabContainer swaps the visible
## child instantly; this re-fades the now-visible tab panel so the cut reads as a
## soft cross-dissolve rather than a hard flip. No game logic depends on timing.
func _on_tab_changed(_tab: int) -> void:
	_fade_in_current_tab()

func _fade_in_current_tab() -> void:
	if tab_container == null:
		return
	var current = tab_container.get_current_tab_control()
	if current == null:
		return
	current.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(current, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Subtle upward settle for a little extra polish. 'position' is the Control-
	# compatible equivalent of Node2D's 'position_offset'.
	current.position = Vector2(0, 10)
	tw.parallel().tween_property(current, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _on_inventory_updated() -> void:
	_update_currency_display()
	_refresh_skins_grid()
	_refresh_lantern_grid()
	_refresh_shop_grid()
	_refresh_login_grid()

func _update_currency_display() -> void:
	var gm = null
	if is_inside_tree():
		gm = get_node_or_null("/root/GameManager")
	var tokens: int = 0
	if gm and gm.get("wallet") != null:
		tokens = gm.wallet.soft_currency
	currency_label.text = "Courage Tokens: %d" % tokens

# ---------------------------------------------------------------------------
# TAB 1: HERO SKINS COLLECTION (150 SKINS)
# ---------------------------------------------------------------------------

func _setup_skins_tab() -> void:
	tier_filter_option.clear()
	tier_filter_option.add_item("All Tiers", 99)
	tier_filter_option.add_item("Common", 0)
	tier_filter_option.add_item("Rare", 1)
	tier_filter_option.add_item("Epic", 2)
	tier_filter_option.add_item("Legendary", 3)
	tier_filter_option.add_item("Aetherial", 4)
	tier_filter_option.item_selected.connect(func(_idx): _refresh_skins_grid())

	equip_skin_button.pressed.connect(_on_equip_selected_skin)
	_refresh_skins_grid()

func _refresh_skins_grid() -> void:
	for child in skin_grid.get_children():
		child.queue_free()

	var selected_tier_filter: int = tier_filter_option.get_selected_id()
	var wm = _get_wardrobe()

	for skin in _skin_catalog:
		if selected_tier_filter != 99 and int(skin.tier) != selected_tier_filter:
			continue

		var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)
		var is_equipped: bool = wm != null and wm.get_equipped_hero_skin(skin.hero_id) == skin.skin_id

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(160, 210)

		# Apply dynamic tier border stylebox reflecting skin rarity & state
		var stylebox: StyleBoxFlat = skin.create_tier_border_stylebox(is_equipped, not is_owned)
		card.add_theme_stylebox_override("panel", stylebox)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		# Thumbnail portrait
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(0, 90)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if skin.portrait_texture != null:
			portrait.texture = skin.portrait_texture
		elif skin.card_art_texture != null:
			portrait.texture = skin.card_art_texture
		else:
			portrait.texture = PlaceholderSpriteGenerator.create_hero_texture(skin.hero_id, 0, Vector2i(96, 96))
		vbox.add_child(portrait)

		# Skin name
		var name_lbl := Label.new()
		name_lbl.text = skin.skin_name
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(name_lbl)

		# Tier label
		var tier_lbl := Label.new()
		tier_lbl.text = skin.get_tier_label()
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tier_color := Color(skin.get_tier_color())
		tier_lbl.modulate = tier_color
		vbox.add_child(tier_lbl)

		# Status label
		var status_lbl := Label.new()
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if is_equipped:
			status_lbl.text = "✨ EQUIPPED"
			status_lbl.modulate = Color(0.2, 1.0, 0.4)
		elif is_owned:
			status_lbl.text = "✓ OWNED"
			status_lbl.modulate = Color(0.7, 0.9, 1.0)
		else:
			status_lbl.text = "🔒 LOCKED"
			status_lbl.modulate = Color(0.6, 0.6, 0.6)
		vbox.add_child(status_lbl)

		# Select button overlay / wrapper
		var btn := Button.new()
		btn.text = "Select"
		btn.custom_minimum_size = Vector2(0, 28)
		btn.pressed.connect(func(): _select_skin(skin))
		vbox.add_child(btn)

		# Silhouetted/dimmed visual styling for locked items
		if not is_owned:
			card.modulate = Color(0.5, 0.5, 0.55, 0.75)
		else:
			card.modulate = Color(1, 1, 1, 1)

		skin_grid.add_child(card)

func _select_skin(skin) -> void:
	_selected_skin_data = skin
	skin_detail_title.text = skin.skin_name
	skin_detail_tier.text = "Tier: %s (0 COMBAT STATS)" % skin.get_tier_label()
	skin_detail_tier.modulate = Color(skin.get_tier_color())
	# Consistent accent-trim colour scaled by the selected item's rarity (reuses
	# the F->SSS+ tier colours already defined for lantern skins). Visual only.
	if header_accent != null:
		header_accent.color = Color(skin.get_tier_color())
	skin_detail_lore.text = skin.lore_snippet
	skin_detail_source.text = "Source: %s" % skin.acquisition_source

	var wm = _get_wardrobe()
	var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)
	var is_equipped: bool = wm != null and wm.get_equipped_hero_skin(skin.hero_id) == skin.skin_id

	equip_skin_button.visible = is_owned
	if is_equipped:
		equip_skin_button.text = "Equipped"
		equip_skin_button.disabled = true
	else:
		equip_skin_button.text = "Equip Skin"
		equip_skin_button.disabled = false

func _on_equip_selected_skin() -> void:
	if _selected_skin_data == null:
		return
	var wm = _get_wardrobe()
	if wm:
		wm.equip_hero_skin(_selected_skin_data.hero_id, _selected_skin_data.skin_id)
		_select_skin(_selected_skin_data)

# ---------------------------------------------------------------------------
# TAB 2: RELIQUARY LANTERN SKINS (70 SKINS, F -> SSS+)
# ---------------------------------------------------------------------------
# Reuses the Hero Skins card pattern verbatim (PanelContainer -> Margin -> VBox
# with name / tier / status / Select). The only structural differences are:
#   * the catalog is ReliquaryLanternSkinData, which has a 10-tier ladder
#     (F..SSS+) instead of the hero skins' 5 tiers, and
#   * equipping goes through the cosmetic-slot API, equip_cosmetic("lantern", id),
#     which the Aetherling protagonist already listens to via equipment_changed
#     -> ReliquaryLantern3D.apply_skin_by_id(). No new plumbing required.

## Tier ladder for the filter dropdown. Built from the resource's own TIER_INFO
## so adding a tier there automatically appears here (no duplicated list).
const LANTERN_ALL_TIERS_ID: int = 99

func _setup_lantern_tab() -> void:
	lantern_tier_filter.clear()
	lantern_tier_filter.add_item("All Tiers", LANTERN_ALL_TIERS_ID)
	for tier_idx in LanternSkinDataClass.Tier.values():
		var info: Dictionary = LanternSkinDataClass.TIER_INFO.get(tier_idx, {})
		lantern_tier_filter.add_item(str(info.get("label", "Tier %d" % tier_idx)), tier_idx)
	lantern_tier_filter.item_selected.connect(func(_idx): _refresh_lantern_grid())

	lantern_equip_button.pressed.connect(_on_equip_selected_lantern)
	_refresh_lantern_grid()

func _refresh_lantern_grid() -> void:
	if lantern_grid == null:
		return
	for child in lantern_grid.get_children():
		child.queue_free()

	var selected_tier_filter: int = lantern_tier_filter.get_selected_id()
	var wm = _get_wardrobe()
	var equipped_id: String = wm.get_equipped_cosmetic("lantern") if wm else ""

	for skin in _lantern_catalog:
		if selected_tier_filter != LANTERN_ALL_TIERS_ID and int(skin.tier) != selected_tier_filter:
			continue

		var is_owned: bool = wm != null and wm.has_cosmetic(skin.skin_id)
		var is_equipped: bool = skin.skin_id == equipped_id

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(160, 210)
		card.add_theme_stylebox_override("panel", _lantern_tier_stylebox(skin, is_equipped, not is_owned))

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		# Lantern "portrait": there is no authored 2D art for lanterns yet, so
		# the thumbnail is a live colour read of the skin itself (glass body +
		# flame core + ember tint). This makes each of the 70 entries visually
		# distinct and, crucially, previews the SAME fields the 3D lantern uses.
		vbox.add_child(_make_lantern_thumbnail(skin))

		var name_lbl := Label.new()
		name_lbl.text = skin.skin_name
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(name_lbl)

		var tier_lbl := Label.new()
		tier_lbl.text = skin.get_tier_label()
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tier_lbl.modulate = Color(skin.get_tier_color())
		vbox.add_child(tier_lbl)

		var status_lbl := Label.new()
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if is_equipped:
			status_lbl.text = "✨ EQUIPPED"
			status_lbl.modulate = Color(0.2, 1.0, 0.4)
		elif is_owned:
			status_lbl.text = "✓ OWNED"
			status_lbl.modulate = Color(0.7, 0.9, 1.0)
		else:
			status_lbl.text = "🔒 LOCKED"
			status_lbl.modulate = Color(0.6, 0.6, 0.6)
		vbox.add_child(status_lbl)

		var btn := Button.new()
		btn.text = "Select"
		btn.custom_minimum_size = Vector2(0, 28)
		btn.pressed.connect(func(): _select_lantern(skin))
		vbox.add_child(btn)

		card.modulate = Color(1, 1, 1, 1) if is_owned else Color(0.5, 0.5, 0.55, 0.75)
		lantern_grid.add_child(card)

## Tier-coloured border matching the Hero Skins cards. ReliquaryLanternSkinData
## has no create_tier_border_stylebox() of its own, so it's built here from the
## resource's own tier colour rather than duplicating a colour table.
func _lantern_tier_stylebox(skin, is_equipped: bool, is_locked: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var tier_color := Color(skin.get_tier_color())
	sb.bg_color = Color(0.10, 0.12, 0.20, 0.85)
	var w: int = 3 if is_equipped else 2
	sb.border_width_left = w
	sb.border_width_top = w
	sb.border_width_right = w
	sb.border_width_bottom = w
	sb.border_color = Color(0.2, 1.0, 0.4) if is_equipped else tier_color
	if is_locked:
		sb.border_color = Color(tier_color.r, tier_color.g, tier_color.b, 0.35)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	return sb

## A small procedural preview of the lantern built from the skin's own colour
## fields — glass housing, flame core, and an ember dot row tinted by
## particle_color. Deliberately reads the same fields the 3D node consumes.
func _make_lantern_thumbnail(skin) -> Control:
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(0, 90)

	var glass_sb := StyleBoxFlat.new()
	glass_sb.bg_color = skin.glass_tint
	glass_sb.border_width_left = 3
	glass_sb.border_width_top = 3
	glass_sb.border_width_right = 3
	glass_sb.border_width_bottom = 3
	glass_sb.border_color = skin.frame_color
	glass_sb.corner_radius_top_left = 10
	glass_sb.corner_radius_top_right = 10
	glass_sb.corner_radius_bottom_left = 4
	glass_sb.corner_radius_bottom_right = 4
	holder.add_theme_stylebox_override("panel", glass_sb)

	var inner := VBoxContainer.new()
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_child(inner)

	# Flame core
	var core := ColorRect.new()
	core.color = skin.flame_color
	core.custom_minimum_size = Vector2(0, 34)
	core.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	core.custom_minimum_size.x = 34
	inner.add_child(core)

	# Ember motes, tinted by particle_color (the field wired into the 3D system)
	var embers := HBoxContainer.new()
	embers.alignment = BoxContainer.ALIGNMENT_CENTER
	embers.add_theme_constant_override("separation", 4)
	for i in range(3):
		var dot := ColorRect.new()
		dot.color = skin.particle_color
		dot.custom_minimum_size = Vector2(6, 6)
		embers.add_child(dot)
	inner.add_child(embers)

	return holder

func _select_lantern(skin) -> void:
	_selected_lantern_data = skin
	lantern_detail_title.text = skin.skin_name
	lantern_detail_tier.text = "Tier: %s (0 COMBAT STATS)" % skin.get_tier_label()
	lantern_detail_tier.modulate = Color(skin.get_tier_color())
	if header_accent != null:
		header_accent.color = Color(skin.get_tier_color())

	# Surface the two fields that were previously invisible in the UI.
	lantern_detail_stats.text = "Ember Drift: %.2fx   •   Flame Energy: %.1f" % [
		skin.orbit_speed, skin.flame_energy
	]
	if lantern_frame_swatch: lantern_frame_swatch.color = skin.frame_color
	if lantern_glass_swatch: lantern_glass_swatch.color = skin.glass_tint
	if lantern_flame_swatch: lantern_flame_swatch.color = skin.flame_color
	if lantern_particle_swatch: lantern_particle_swatch.color = skin.particle_color

	lantern_detail_lore.text = skin.lore_snippet
	lantern_detail_source.text = "Source: %s" % skin.acquisition_source

	var wm = _get_wardrobe()
	var is_owned: bool = wm != null and wm.has_cosmetic(skin.skin_id)
	var is_equipped: bool = wm != null and wm.get_equipped_cosmetic("lantern") == skin.skin_id

	lantern_equip_button.visible = is_owned
	if is_equipped:
		lantern_equip_button.text = "Equipped"
		lantern_equip_button.disabled = true
	else:
		lantern_equip_button.text = "Equip Lantern"
		lantern_equip_button.disabled = false

## Equip through the SAME cosmetic-slot path the protagonist already listens to.
## WardrobeManager.equip_cosmetic() emits equipment_changed("lantern", id), which
## AetherlingProtagonist25D._on_equipment_changed() forwards to the live
## ReliquaryLantern3D.apply_skin_by_id() — so the 3D lantern retints immediately.
func equip_lantern_skin(skin_id: String) -> void:
	var wm = _get_wardrobe()
	if wm:
		wm.equip_cosmetic("lantern", skin_id)
	_refresh_lantern_grid()

func _on_equip_selected_lantern() -> void:
	if _selected_lantern_data == null:
		return
	equip_lantern_skin(_selected_lantern_data.skin_id)
	_select_lantern(_selected_lantern_data)

func _load_lantern_catalog() -> void:
	_lantern_catalog.clear()
	var wm = _get_wardrobe()
	if wm and wm.has_method("get_all_lantern_skins"):
		# Single source of truth — the same catalog loader the tests exercise.
		_lantern_catalog = wm.get_all_lantern_skins()
	else:
		var dir := DirAccess.open("res://data/lantern_skins/")
		if dir:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while fname != "":
				if fname.ends_with(".tres"):
					var res = load("res://data/lantern_skins/" + fname)
					if res:
						_lantern_catalog.append(res)
				fname = dir.get_next()
			dir.list_dir_end()

	# Present highest rarity first so SSS+ pieces lead the grid.
	_lantern_catalog.sort_custom(func(a, b):
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		return String(a.skin_name) < String(b.skin_name)
	)

# ---------------------------------------------------------------------------
# TAB 3: FREE MOPLET (AETHERLING) MULTI-PART COLOR + FACE CUSTOMIZER
# ---------------------------------------------------------------------------

## The five independently-coloured Moplet parts. Each has its OWN wardrobe slot
## key, so recolouring one part cannot disturb any other. (Replaces the retired
## single global `moplet_color`.)
const MOPLET_PARTS := [
	{"key": "moplet_body_color", "label": "Body / Skin", "default": "#1E90FF"},
	{"key": "moplet_ear_color", "label": "Ear Tufts", "default": "#7FC8F8"},
	{"key": "moplet_sigil_color", "label": "Sigil Glow", "default": "#9E73F2"},
	{"key": "moplet_eye_color", "label": "Eye Iris", "default": "#40598C"},
	{"key": "moplet_blush_color", "label": "Cheek Blush", "default": "#FF9EA8"},
]

## Which part the shared ColorPicker is currently editing.
var _active_part_index: int = 0
## part slot key -> Color. The single source of truth for the live preview.
var _part_colors: Dictionary = {}
var _part_swatch_rects: Dictionary = {}
var _part_buttons: Array = []

func _setup_moplet_customizer() -> void:
	moplet_color_picker.color_changed.connect(_on_moplet_color_changed)

	# Preset swatch buttons for quick selection
	var preset_colors = [
		Color("#FF4500"), Color("#1E90FF"), Color("#8B4513"), Color("#87CEEB"),
		Color("#FFD700"), Color("#FFFACD"), Color("#4B0082"), Color("#E0FFFF"),
		Color("#DA70D6"), Color("#9400D3"), Color("#FFFFFF"), Color("#2ECC71")
	]
	for c in preset_colors:
		moplet_color_picker.add_preset(c)

	# Use the REAL Moplet front-art (from the turnaround-sheet-derived assets),
	# not the generic procedural hero thumbnail. Match the player's protagonist
	# gender when the live Aetherling is available, else default to male.
	if moplet_sprite:
		moplet_sprite.texture = _moplet_front_texture()

	# Load each part's saved colour independently from the WardrobeManager.
	var wm = _get_wardrobe()
	for part in MOPLET_PARTS:
		var hex := ""
		if wm:
			hex = wm.get_equipped_cosmetic(part["key"])
		if hex == "":
			hex = part["default"]
		_part_colors[part["key"]] = Color(hex)

	_build_part_selector()
	_build_part_swatches()
	_setup_face_gallery()

	# Show the first part in the shared picker without writing anything.
	_select_part(0)

## One toggle button per part; they drive which part the shared ColorPicker
## edits. This is the "reuse the existing color-picker UI, repeated per part"
## approach — one picker, five targets, rather than five heavy picker widgets.
func _build_part_selector() -> void:
	if part_tabs == null:
		return
	for child in part_tabs.get_children():
		child.queue_free()
	_part_buttons.clear()
	for i in range(MOPLET_PARTS.size()):
		var part = MOPLET_PARTS[i]
		var btn := Button.new()
		btn.text = part["label"]
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		btn.pressed.connect(func(): _select_part(idx))
		part_tabs.add_child(btn)
		_part_buttons.append(btn)

## A small live swatch per part, so all five colours are visible at once and a
## change to one is obviously isolated from the others.
func _build_part_swatches() -> void:
	if part_swatches == null:
		return
	for child in part_swatches.get_children():
		child.queue_free()
	_part_swatch_rects.clear()
	for part in MOPLET_PARTS:
		var holder := VBoxContainer.new()
		var rect := ColorRect.new()
		rect.custom_minimum_size = Vector2(28, 28)
		rect.color = _part_colors.get(part["key"], Color.WHITE)
		rect.tooltip_text = part["label"]
		holder.add_child(rect)
		part_swatches.add_child(holder)
		_part_swatch_rects[part["key"]] = rect

func _select_part(index: int) -> void:
	_active_part_index = clampi(index, 0, MOPLET_PARTS.size() - 1)
	var part = MOPLET_PARTS[_active_part_index]
	for i in range(_part_buttons.size()):
		_part_buttons[i].button_pressed = (i == _active_part_index)
	# Update the picker WITHOUT emitting, so merely switching parts never
	# rewrites a colour value.
	moplet_color_picker.set_block_signals(true)
	moplet_color_picker.color = _part_colors.get(part["key"], Color.WHITE)
	moplet_color_picker.set_block_signals(false)
	_refresh_color_readout()

## Colour change from the shared picker. Writes ONLY the active part's slot.
func _on_moplet_color_changed(color: Color) -> void:
	var part = MOPLET_PARTS[_active_part_index]
	set_part_color(part["key"], color)

## Set one part's colour. Public so tests (and other systems) can drive a
## single part directly and confirm the other four are untouched.
func set_part_color(slot_key: String, color: Color) -> void:
	_part_colors[slot_key] = color

	# Live preview: only this part's visual target updates.
	var rect: ColorRect = _part_swatch_rects.get(slot_key, null)
	if rect:
		rect.color = color
	if slot_key == "moplet_body_color":
		if moplet_preview_rect:
			moplet_preview_rect.color = color
		if moplet_sprite:
			moplet_sprite.modulate = color.lightened(0.15)

	_refresh_color_readout()

	var wm = _get_wardrobe()
	if wm:
		wm.equip_cosmetic(slot_key, "#" + color.to_html(false))

## Read back a part's current colour (live preview state).
func get_part_color(slot_key: String) -> Color:
	return _part_colors.get(slot_key, Color.WHITE)

func _refresh_color_readout() -> void:
	if moplet_color_code_label == null:
		return
	var part = MOPLET_PARTS[_active_part_index]
	var c: Color = _part_colors.get(part["key"], Color.WHITE)
	moplet_color_code_label.text = "%s: #%s (100%% Free)" % [
		part["label"], c.to_html(false).to_upper()
	]

# --- Face presets (§20.2 cosmetic slot, gallery matches the Skins tab) -------

## Face is a normal 11-slot cosmetic slot reusing CosmeticData + PaperdollSlot3D
## — NOT a parallel system, and NOT a continuous slider rig (the face is
## authored to read at 64px, so presets carry the whole expressive range).
func _setup_face_gallery() -> void:
	if blush_toggle:
		var wm_b = _get_wardrobe()
		if wm_b:
			blush_toggle.button_pressed = wm_b.get_equipped_cosmetic("moplet_blush") == "on"
		blush_toggle.toggled.connect(_on_blush_toggled)
	_refresh_face_grid()

## Blush/freckle toggle is independent of the equipped preset: flipping it
## never changes which Face preset is equipped.
func _on_blush_toggled(enabled: bool) -> void:
	var wm = _get_wardrobe()
	if wm:
		wm.equip_cosmetic("moplet_blush", "on" if enabled else "")

func _refresh_face_grid() -> void:
	if face_grid == null:
		return
	for child in face_grid.get_children():
		child.queue_free()

	var wm = _get_wardrobe()
	var equipped: String = wm.get_equipped_cosmetic("Face") if wm else ""
	var catalog: Dictionary = PaperdollSlot3D.get_catalog().get("Face", {})

	for face_id in catalog.keys():
		var data = catalog[face_id]

		# Same card layout as the Skins tab grid.
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(150, 130)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		var name_lbl := Label.new()
		name_lbl.text = data.display_name
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(name_lbl)

		var status_lbl := Label.new()
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if face_id == equipped:
			status_lbl.text = "✨ EQUIPPED"
			status_lbl.modulate = Color(0.2, 1.0, 0.4)
		else:
			status_lbl.text = "Available"
			status_lbl.modulate = Color(0.7, 0.9, 1.0)
		vbox.add_child(status_lbl)

		var btn := Button.new()
		btn.text = "Equip"
		btn.custom_minimum_size = Vector2(0, 28)
		btn.disabled = face_id == equipped
		var fid := str(face_id)
		btn.pressed.connect(func(): equip_face_preset(fid))
		vbox.add_child(btn)

		face_grid.add_child(card)

## Equip a Face preset through the SAME WardrobeManager path a Head item uses.
func equip_face_preset(face_id: String) -> void:
	var wm = _get_wardrobe()
	if wm:
		wm.equip_cosmetic("Face", face_id)
	_refresh_face_grid()

## Real Moplet front-art for the live preview (from the turnaround-sheet-derived
## assets), instead of the generic procedural hero thumbnail. The protagonist is
## spawned into the tree (not a /root autoload), so gender preference isn't
## queryable here; default to the male front art, which exists alongside female.
func _moplet_front_texture() -> Texture2D:
	var path := "res://data/assets/aetherling/moplet_male_front.png"
	if ResourceLoader.exists(path):
		return load(path)
	return null

# ---------------------------------------------------------------------------
# TAB 4: AETHERIAL COSMETIC BOUTIQUE (SHOP)
# ---------------------------------------------------------------------------

func _setup_shop_tab() -> void:
	_refresh_shop_grid()

func _refresh_shop_grid() -> void:
	for child in shop_grid.get_children():
		child.queue_free()

	var csm = _get_shop()
	var wm = _get_wardrobe()
	if csm == null:
		return

	wishlist_label.text = "Wishlist Slot: " + (csm.wishlist_skin_id if csm.wishlist_skin_id != "" else "None Pinned")

	for skin_id in csm.weekly_featured:
		var skin = csm._get_skin(skin_id)
		if skin == null:
			continue

		var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(200, 240)

		# Apply dynamic tier border stylebox for boutique shop item card
		var stylebox: StyleBoxFlat = skin.create_tier_border_stylebox(false, not is_owned)
		card.add_theme_stylebox_override("panel", stylebox)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 8)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		# Thumbnail portrait
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(0, 90)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if skin.portrait_texture != null:
			portrait.texture = skin.portrait_texture
		elif skin.card_art_texture != null:
			portrait.texture = skin.card_art_texture
		else:
			portrait.texture = PlaceholderSpriteGenerator.create_hero_texture(skin.hero_id, 0, Vector2i(96, 96))
		vbox.add_child(portrait)

		var title := Label.new()
		title.text = skin.skin_name
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(title)

		var tier_badge := Label.new()
		tier_badge.text = skin.get_tier_label()
		tier_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tier_badge.modulate = Color(skin.get_tier_color())
		vbox.add_child(tier_badge)

		var price_info := Label.new()
		price_info.text = "$%.2f USD / 100 Tokens" % skin.get_price_usd()
		price_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price_info.modulate = Color(1.0, 0.85, 0.4)
		vbox.add_child(price_info)

		var btn_token := Button.new()
		if is_owned:
			btn_token.text = "Owned"
			btn_token.disabled = true
		else:
			btn_token.text = "Buy (100 Tokens)"
			btn_token.pressed.connect(func(): csm.purchase_with_courage_tokens(skin.skin_id, 100))

		vbox.add_child(btn_token)
		shop_grid.add_child(card)

# ---------------------------------------------------------------------------
# TAB 5: MONTHLY LOGIN STREAK REWARDS
# ---------------------------------------------------------------------------

func _setup_login_tab() -> void:
	claim_login_button.pressed.connect(_on_claim_daily_login)
	_refresh_login_grid()

func _refresh_login_grid() -> void:
	for child in login_grid.get_children():
		child.queue_free()

	var lrm = _get_login_manager()
	if lrm == null:
		return

	var current_streak: int = lrm.streak_day
	login_status_label.text = "Current Monthly Streak: Day %d" % current_streak

	if lrm.already_claimed_today():
		claim_login_button.text = "Already Claimed Today"
		claim_login_button.disabled = true
	else:
		claim_login_button.text = "Claim Day %d Reward!" % (current_streak + 1)
		claim_login_button.disabled = false

	for day in range(1, 29):
		var prev = lrm.preview_reward(day)
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(110, 110)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		cell.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		var day_lbl := Label.new()
		day_lbl.text = "Day %d" % day
		day_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(day_lbl)

		var token_amt: int = prev.get("courage_tokens", 0)
		var has_skin: bool = prev.get("skin_tier", -1) >= 0

		var reward_lbl := Label.new()
		reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if has_skin:
			reward_lbl.text = "✨ +Skin!"
			reward_lbl.modulate = Color(1.0, 0.84, 0.0)
		else:
			reward_lbl.text = "💎 +%d" % token_amt
			reward_lbl.modulate = Color(0.4, 0.8, 1.0)
		vbox.add_child(reward_lbl)

		var status_lbl := Label.new()
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		if day <= current_streak:
			cell.modulate = Color(0.3, 0.9, 0.4, 0.9) # Claimed green
			status_lbl.text = "✅ Claimed"
		elif day == current_streak + 1:
			cell.modulate = Color(1.0, 0.85, 0.3, 1.0) # Today's highlight
			status_lbl.text = "⭐ TODAY"
		else:
			cell.modulate = Color(0.5, 0.5, 0.6, 0.7) # Future locked
			status_lbl.text = "Locked"

		vbox.add_child(status_lbl)
		login_grid.add_child(cell)

func _on_claim_daily_login() -> void:
	var lrm = _get_login_manager()
	if lrm:
		var reward = lrm.try_claim_daily_login()
		if not reward.is_empty():
			_on_inventory_updated()

# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------

func _get_wardrobe():
	if is_inside_tree():
		return get_node_or_null("/root/WardrobeManager")
	return null

func _get_shop():
	if is_inside_tree():
		return get_node_or_null("/root/CosmeticShopManager")
	return null

func _get_login_manager():
	if is_inside_tree():
		return get_node_or_null("/root/LoginRewardManager")
	return null

func _load_skin_catalog() -> void:
	_skin_catalog.clear()
	var dir := DirAccess.open("res://data/hero_skins/")
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".tres"):
				var res = load("res://data/hero_skins/" + fname)
				if res and res.get_script() == SkinDataClass:
					_skin_catalog.append(res)
			fname = dir.get_next()
		dir.list_dir_end()
