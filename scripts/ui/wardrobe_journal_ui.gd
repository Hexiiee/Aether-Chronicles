extends Control

## =============================================================================
## WARDROBE JOURNAL & COSMETIC BOUTIQUE UI
## Full interactive UI for:
##   1. Hero Card Skins Collection (150 skins - browse, filter, equip)
##   2. Free Moplet (Aetherling) Color Customizer
##   3. Weekly 50-Item Cosmetic Boutique Shop (Tokens & Real-Money IAP stub)
##   4. Monthly Login Streak Rewards
## =============================================================================

@onready var tab_container: TabContainer = $VBox/TabContainer
@onready var currency_label: Label = $VBox/TopBar/CurrencyLabel
@onready var back_button: Button = get_node_or_null("VBox/TopBar/BackButton") as Button
@onready var moplet_color_picker: ColorPicker = $VBox/TabContainer/MopletCustomizer/HBox/ColorPicker
@onready var moplet_preview_rect: ColorRect = find_child("PreviewRect", true, false) as ColorRect
@onready var moplet_color_code_label: Label = find_child("ColorCodeLabel", true, false) as Label
@onready var moplet_sprite: TextureRect = find_child("MopletSprite", true, false) as TextureRect

# Skins tab
@onready var skin_grid: GridContainer = $VBox/TabContainer/HeroSkins/HBox/Scroll/VBoxFilter/SkinGrid
@onready var skin_detail_title: Label = $VBox/TabContainer/HeroSkins/HBox/DetailPanel/VBox/TitleLabel
@onready var skin_detail_tier: Label = $VBox/TabContainer/HeroSkins/HBox/DetailPanel/VBox/TierLabel
@onready var skin_detail_lore: Label = $VBox/TabContainer/HeroSkins/HBox/DetailPanel/VBox/LoreLabel
@onready var skin_detail_source: Label = $VBox/TabContainer/HeroSkins/HBox/DetailPanel/VBox/SourceLabel
@onready var equip_skin_button: Button = $VBox/TabContainer/HeroSkins/HBox/DetailPanel/VBox/EquipButton
@onready var tier_filter_option: OptionButton = $VBox/TabContainer/HeroSkins/HBox/Scroll/VBoxFilter/TierFilter

# Shop tab
@onready var shop_grid: GridContainer = $VBox/TabContainer/BoutiqueShop/VBox/Scroll/ShopGrid
@onready var wishlist_button: Button = $VBox/TabContainer/BoutiqueShop/VBox/WishlistBar/SetWishlistButton
@onready var wishlist_label: Label = $VBox/TabContainer/BoutiqueShop/VBox/WishlistBar/WishlistLabel

# Login Rewards tab
@onready var login_grid: GridContainer = $VBox/TabContainer/MonthlyLogin/VBox/Scroll/LoginGrid
@onready var claim_login_button: Button = $VBox/TabContainer/MonthlyLogin/VBox/ClaimButton
@onready var login_status_label: Label = $VBox/TabContainer/MonthlyLogin/VBox/StatusLabel

const SkinDataClass := preload("res://scripts/systems/hero_skin_data.gd")

var _selected_skin_data = null
var _skin_catalog: Array = []

func _ready() -> void:
	if back_button:
		back_button.focus_mode = Control.FOCUS_NONE
		back_button.pressed.connect(_on_back_pressed)

	_load_skin_catalog()
	_update_currency_display()
	_setup_moplet_customizer()
	_setup_skins_tab()
	_setup_shop_tab()
	_setup_login_tab()

	var wm = _get_wardrobe()
	if wm:
		wm.inventory_updated.connect(_on_inventory_updated)
		wm.hero_skin_changed.connect(func(_h, _s): _refresh_skins_grid())

func _on_back_pressed() -> void:
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _on_inventory_updated() -> void:
	_update_currency_display()
	_refresh_skins_grid()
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
# TAB 2: FREE MOPLET (AETHERLING) COLOR CUSTOMIZER
# ---------------------------------------------------------------------------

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

	# Generate a procedural Moplet sprite for the live preview
	if moplet_sprite:
		var moplet_tex := PlaceholderSpriteGenerator.create_hero_texture("Aqua", 0, Vector2i(128, 128))
		moplet_sprite.texture = moplet_tex

	# Load saved color from WardrobeManager if available
	var wm = _get_wardrobe()
	var saved_color_hex := ""
	if wm:
		saved_color_hex = wm.get_equipped_cosmetic("moplet_color")
	if saved_color_hex != "":
		moplet_color_picker.color = Color(saved_color_hex)
	else:
		moplet_color_picker.color = Color("#1E90FF")

	_on_moplet_color_changed(moplet_color_picker.color)

func _on_moplet_color_changed(color: Color) -> void:
	if moplet_preview_rect:
		moplet_preview_rect.color = color
	if moplet_sprite:
		moplet_sprite.modulate = color.lightened(0.15)
	if moplet_color_code_label:
		moplet_color_code_label.text = "Hex Color: #" + color.to_html(false).to_upper() + " (100% Free)"
	var wm = _get_wardrobe()
	if wm:
		wm.equip_cosmetic("moplet_color", "#" + color.to_html(false))

# ---------------------------------------------------------------------------
# TAB 3: AETHERIAL COSMETIC BOUTIQUE (SHOP)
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

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(200, 240)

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
		var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)
		if is_owned:
			btn_token.text = "Owned"
			btn_token.disabled = true
		else:
			btn_token.text = "Buy (100 Tokens)"
			btn_token.pressed.connect(func(): csm.purchase_with_courage_tokens(skin.skin_id, 100))

		vbox.add_child(btn_token)
		shop_grid.add_child(card)

# ---------------------------------------------------------------------------
# TAB 4: MONTHLY LOGIN STREAK REWARDS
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
