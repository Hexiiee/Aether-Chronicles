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
@onready var moplet_color_picker: ColorPicker = $VBox/TabContainer/MopletCustomizer/HBox/ColorPicker
@onready var moplet_preview_rect: ColorRect = $VBox/TabContainer/MopletCustomizer/HBox/VBoxPreview/PreviewRect
@onready var moplet_color_code_label: Label = $VBox/TabContainer/MopletCustomizer/HBox/VBoxPreview/ColorCodeLabel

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

func _on_inventory_updated() -> void:
	_update_currency_display()
	_refresh_skins_grid()
	_refresh_shop_grid()
	_refresh_login_grid()

func _update_currency_display() -> void:
	var gm = get_node_or_null("/root/GameManager")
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

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(140, 60)
		var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)
		var is_equipped: bool = wm != null and wm.get_equipped_hero_skin(skin.hero_id) == skin.skin_id

		var prefix := "[EQUIPPED] " if is_equipped else ("[OWNED] " if is_owned else "[LOCKED] ")
		btn.text = prefix + skin.skin_name
		btn.tooltip_text = skin.lore_snippet

		# Apply tier color border / theme tint
		var tier_color := Color(skin.get_tier_color())
		btn.modulate = tier_color if is_owned else Color(0.6, 0.6, 0.6, 0.8)

		btn.pressed.connect(func(): _select_skin(skin))
		skin_grid.add_child(btn)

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
	moplet_preview_rect.color = color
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

		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(180, 120)

		var title := Label.new()
		title.text = skin.skin_name
		title.autowrap_mode = TextServer.AUTOWRAP_WORD
		card.add_child(title)

		var price_info := Label.new()
		price_info.text = "$%.2f USD / 100 Tokens" % skin.get_price_usd()
		card.add_child(price_info)

		var btn_token := Button.new()
		var is_owned: bool = wm != null and wm.has_hero_skin(skin.hero_id, skin.skin_id)
		if is_owned:
			btn_token.text = "Owned"
			btn_token.disabled = true
		else:
			btn_token.text = "Buy (100 Tokens)"
			btn_token.pressed.connect(func(): csm.purchase_with_courage_tokens(skin.skin_id, 100))

		card.add_child(btn_token)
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
		cell.custom_minimum_size = Vector2(90, 70)
		var lbl := Label.new()
		var token_amt: int = prev.get("courage_tokens", 0)
		var has_skin: bool = prev.get("skin_tier", -1) >= 0
		lbl.text = "Day %d\n+%d Tkn%s" % [day, token_amt, "\n+Skin!" if has_skin else ""]
		cell.add_child(lbl)

		if day <= current_streak:
			cell.modulate = Color(0.4, 1.0, 0.4) # Claimed green
		elif day == current_streak + 1:
			cell.modulate = Color(1.0, 0.9, 0.3) # Today's highlight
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
	return get_node_or_null("/root/WardrobeManager")

func _get_shop():
	return get_node_or_null("/root/CosmeticShopManager")

func _get_login_manager():
	return get_node_or_null("/root/LoginRewardManager")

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
