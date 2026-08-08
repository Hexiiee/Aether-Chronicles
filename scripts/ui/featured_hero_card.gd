extends Control
class_name FeaturedHeroCard

## Featured Hero card for the main menu showcase (Step 3).
##
## REUSES the existing HeroCardView presentation (foil / parallax / rim-light
## shaders) — it is instantiated as the card's FRONT face and never modified.
## This wrapper adds:
##   * cursor-driven parallax-rotate: the front card leans toward the cursor
##     (reusing HeroCardView's own parallax shader via set_parallax())
##   * a hover FLIP that reveals the card BACK (lore + rarity tier + stars),
##     reusing HeroData.card_frame_tier metadata — no new shaders are built.
##
## Pure presentation: no combat / balance / data mutation. Null-guarded so it
## degrades to an empty card if no HeroData is supplied.

signal hovered(hero: HeroData)
signal flip_changed(flipped: bool)
## DEBUG (additive): forwards HeroCardView's step reports upward.
signal card_debug(step: String, ok: bool, detail: String)

@onready var flip: Control = $Flip
@onready var front: Control = $Flip/Front
@onready var back: Control = $Flip/Back
@onready var card_view: Node = $Flip/Front/HeroCardView

## HeroCardView is resolved at runtime; call its methods dynamically so this card
## works even when the engine's global class cache hasn't registered the child
## class (e.g. headless runs). All three methods exist on HeroCardView.
func _card_set_hero(h: HeroData) -> void:
	if card_view != null and card_view.has_method("set_hero"):
		card_view.call("set_hero", h, 1)
@onready var back_title: Label = $Flip/Back/VBox/BackTitle
@onready var rarity_tier: Label = $Flip/Back/VBox/RarityTier
@onready var lore_text: Label = $Flip/Back/VBox/LoreText
@onready var back_stars: Label = $Flip/Back/VBox/BackStars

var hero: HeroData = null
var _flipped: bool = false
var _flip_tween: Tween = null
var _hover_tween: Tween = null

func _ready() -> void:
	# Face the front toward the viewer initially.
	flip.rotation = 0.0
	front.visible = true
	back.visible = false
	back.modulate.a = 0.0
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	# Forward the inner HeroCardView's per-step debug reports upward.
	if card_view != null and card_view.has_signal("card_debug"):
		card_view.connect("card_debug", _on_card_view_debug)

func _on_card_view_debug(step: String, ok: bool, detail: String) -> void:
	card_debug.emit(step, ok, detail)

func set_hero(hero_data: HeroData) -> void:
	hero = hero_data
	card_debug.emit("fhc:set_hero:start", true, "hero=%s" % (hero.display_name if hero != null else "null"))
	if hero == null:
		card_debug.emit("fhc:set_hero:null", false, "null hero passed — card stays blank")
		return
	if not is_node_ready() or card_view == null or not card_view.is_node_ready():
		await ready
		if not is_node_ready() or card_view == null or not card_view.is_node_ready():
			card_debug.emit("fhc:set_hero:await_ready", false, "wrapper/card_view never became ready")
			return
	if card_view == null:
		card_debug.emit("fhc:card_view:missing", false, "HeroCardView child not found — cannot populate")
		return
	card_debug.emit("fhc:card_view:present", true, "HeroCardView resolved")
	_card_set_hero(hero)
	card_debug.emit("fhc:_card_set_hero:called", true, "delegated to HeroCardView.set_hero")
	# Build the back face from existing metadata (no new text fields invented).
	var tier := hero.card_frame_tier
	if tier <= 0:
		tier = CardDesignData.get_recommended_tier(hero)
	rarity_tier.text = "Rarity Tier: %s" % _tier_name(tier)
	back_stars.text = "★".repeat(mini(tier, 4))
	back_title.text = hero.display_name
	lore_text.text = _lore_blurb(hero, tier)
	card_debug.emit("fhc:back_face:built", true, "title='%s' tier=%d" % [hero.display_name, tier])

## Cursor-driven parallax: feed the front card a normalised cursor position.
## `norm` is Vector2 in 0..1 over the card rect. Safe to call every frame.
func set_parallax(norm: Vector2) -> void:
	if card_view != null and card_view.has_method("set_parallax"):
		card_view.call("set_parallax", norm)

func is_flipped() -> bool:
	return _flipped

func _on_mouse_entered() -> void:
	if hero != null:
		hovered.emit(hero)
	_flip(true)

func _on_mouse_exited() -> void:
	_flip(false)

## Quick flip: rotate the flip pivot 0 <-> PI. The back is shown only near the
## fully-reversed pose so the two faces never visually overlap mid-spin.
func _flip(to_back: bool) -> void:
	if to_back == _flipped:
		return
	_flipped = to_back
	flip_changed.emit(_flipped)

	if _flip_tween != null and is_instance_valid(_flip_tween):
		_flip_tween.kill()
	_flip_tween = create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	var target := PI if to_back else 0.0
	_flip_tween.tween_property(flip, "rotation", target, 0.45)
	if to_back:
		_flip_tween.tween_callback(func(): _show_face(false))
	else:
		_flip_tween.tween_callback(func(): _show_face(true))

func _show_face(front_visible: bool) -> void:
	front.visible = front_visible
	if not front_visible:
		back.visible = true
		back.modulate.a = 1.0
	else:
		back.visible = false

func _tier_name(tier: int) -> String:
	match tier:
		CardDesignData.TIER_RARE: return "Rare"
		CardDesignData.TIER_HOLOGRAPHIC: return "Holographic"
		CardDesignData.TIER_MYTHIC: return "Mythic"
		_: return "Standard"

## No explicit lore field exists on HeroData, so the back blurb is composed from
## existing metadata (element + tier). Kept short and factual — no invented story.
func _lore_blurb(h: HeroData, tier: int) -> String:
	var elem := ElementData.get_element_name(h.primary_element)
	var tier_name := _tier_name(tier)
	return "%s-element hero.\n%s frame tier.\nA champion of the Aetherlings' reliquary." % [elem, tier_name]
