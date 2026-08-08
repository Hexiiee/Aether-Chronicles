extends Control
class_name MenuShowcase

## Main-menu Featured Hero Showcase (Step 3).
##
## Hosts one FeaturedHeroCard and cycles it through the player's strongest /
## rarest owned heroes on a timer. The card slowly parallax-rotates toward the
## cursor via FeaturedHeroCard.set_parallax(), which reuses HeroCardView's
## existing foil/parallax/rim-light shaders. Hover flips the card to reveal the
## back (lore + rarity tier) using existing card_frame_tier metadata.
##
## PRESENTATIONAL ONLY: no combat / balance / data mutation. Heroes are supplied
## by the main menu (set_pool) so the showcase stays decoupled from data loading.

signal hero_changed(hero: HeroData)
## DEBUG (additive): forwards the FeaturedHeroCard's per-step population reports
## up to the main menu's on-screen debug label.
signal card_debug(step: String, ok: bool, detail: String)

const DEFAULT_CYCLE_SECONDS: float = 5.0

@onready var card: Node = $FeaturedHeroCard

var _pool: Array = []
var _index: int = 0
var _cycle_seconds: float = DEFAULT_CYCLE_SECONDS
var _timer: float = 0.0
var _running: bool = false
var _card_flipped: bool = false

func _ready() -> void:
	if card != null:
		card.flip_changed.connect(_on_card_flip)
		if card.has_signal("card_debug"):
			card.connect("card_debug", _on_card_debug)

func _on_card_debug(step: String, ok: bool, detail: String) -> void:
	card_debug.emit(step, ok, detail)

## Provide the ranked hero pool (set by main_menu). `count` limits how many are
## cycled. Safe if empty — the showcase simply stays idle.
func set_pool(heroes: Array, cycle_seconds: float = DEFAULT_CYCLE_SECONDS) -> void:
	_pool = heroes.duplicate()
	_cycle_seconds = cycle_seconds
	_index = 0
	card_debug.emit("showcase:set_pool", _pool.size() > 0, "pool_size=%d" % _pool.size())
	if _pool.is_empty():
		_running = false
		return
	_show_current()
	_running = true

## Jump to a specific hero (used by Step 6 spotlight). Keeps cycling afterward.
func spotlight(hero: HeroData) -> void:
	card_debug.emit("showcase:spotlight", hero != null, "hero=%s" % (hero.display_name if hero != null else "null"))
	if hero == null:
		return
	if _pool.is_empty():
		_pool = [hero]
		_index = 0
		_show_current()
		_running = true
		return
	var at := _pool.find(hero)
	if at < 0:
		_pool.push_front(hero)
		at = 0
	_index = at
	_show_current()

func _show_current() -> void:
	if _pool.is_empty() or card == null:
		card_debug.emit("showcase:_show_current", false, "empty pool or missing card — cannot show hero")
		return
	var h: HeroData = _pool[_index]
	card_debug.emit("showcase:_show_current", true, "showing '%s' (%d/%d)" % [h.display_name, _index + 1, _pool.size()])
	if card.has_method("set_hero"):
		card.call("set_hero", h)
	hero_changed.emit(h)
	_timer = 0.0

func _process(delta: float) -> void:
	if card == null:
		return
	# Cursor parallax — lean the card toward the cursor within its rect.
	var rect: Rect2 = card.get_global_rect()
	if rect.size.x > 0.0 and rect.size.y > 0.0:
		var mp := get_viewport().get_mouse_position()
		var norm := Vector2(
			clampf((mp.x - rect.position.x) / rect.size.x, 0.0, 1.0),
			clampf((mp.y - rect.position.y) / rect.size.y, 0.0, 1.0)
		)
		if card.has_method("set_parallax"):
			card.call("set_parallax", norm)

	# Auto-cycle, but pause while the player is reading a flipped card.
	if _running and not _card_flipped:
		_timer += delta
		if _timer >= _cycle_seconds:
			_advance()

func _advance() -> void:
	if _pool.is_empty():
		return
	_index = (_index + 1) % _pool.size()
	_show_current()

func _on_card_flip(flipped: bool) -> void:
	_card_flipped = flipped
	# Reset the cycle timer whenever the player interacts so a flip isn't cut short.
	_timer = 0.0
