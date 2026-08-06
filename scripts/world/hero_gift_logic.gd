class_name HeroGiftLogic
extends RefCounted

## =============================================================================
## STONEWARREN OPENING — HERO GIFT CEREMONY (pure decision logic)
##
## All the *rules* for the opening hero-gift live here so they can be unit-tested
## without instantiating any Control/scene. The UI (HeroGiftCeremony) and the hub
## (StonewarrenHub) drive this object; this file has no scene-tree, autoload, or
## rendering dependency.
##
## Reusable pattern: the same flow will be reused (or subclassed) by the other
## five nations' opening beats — only the pool/flavour changes.
## =============================================================================

# --- Random-path weighting (DESIGN DECISION — confirm with design) ----------
# The "fate" roll pool is restricted to COMMON + RARE tiers only
# (card_frame_tier 1..2). This EXCLUDES Holographic (tier 3, hidden elements)
# and Mythic (tier 4, unison dual-aspect) entirely, per the brief:
#   "weighted toward Common/Rare tiers only (exclude Mythic entirely from this
#    pool — confirm with me before finalizing weights ...)".
# Within the pool we bias toward Common.
const COMMON_WEIGHT: int = 3   # tier 1
const RARE_WEIGHT: int = 1     # tier 2

const HEROES_DIR: String = "res://data/heroes/"


func load_all_heroes() -> Array[HeroData]:
	var pool: Array[HeroData] = []
	var dir := DirAccess.open(HEROES_DIR)
	if dir == null:
		return pool
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".tres"):
			var res = load(HEROES_DIR + fname)
			if res is HeroData:
				pool.append(res)
		fname = dir.get_next()
	dir.list_dir_end()
	return pool


## Heroes eligible for the random "fate" roll: Common/Rare only.
func get_random_pool() -> Array[HeroData]:
	var out: Array[HeroData] = []
	for h in load_all_heroes():
		if h.card_frame_tier >= 1 and h.card_frame_tier <= 2:
			out.append(h)
	return out


## Weighted random hero from the Common/Rare pool (Common 75% / Rare 25%).
func roll_random_hero(rng: RandomNumberGenerator) -> HeroData:
	var pool := get_random_pool()
	if pool.is_empty():
		return null
	var weighted: Array[HeroData] = []
	for h in pool:
		var w := RARE_WEIGHT if h.card_frame_tier >= 2 else COMMON_WEIGHT
		for i in w:
			weighted.append(h)
	return weighted[rng.randi_range(0, weighted.size() - 1)]


## All heroes for the "Choose" browse list (any tier, the full 150).
func get_browse_pool() -> Array[HeroData]:
	return load_all_heroes()


func get_elements() -> Array:
	return ElementData.get_all()


## Filter a hero list by primary element. element == -1 means "all".
func filter_by_element(heroes: Array[HeroData], element: int) -> Array[HeroData]:
	if element == -1:
		return heroes
	var out: Array[HeroData] = []
	for h in heroes:
		if int(h.primary_element) == element:
			out.append(h)
	return out


# --- Display helpers (mirror Wardrobe codex card conventions) ---------------

static func tier_label(tier: int) -> String:
	match tier:
		1: return "Common"
		2: return "Rare"
		3: return "Holographic"
		4: return "Mythic"
		_: return "Common"


static func tier_color(tier: int) -> Color:
	match tier:
		1: return Color("#8B6F47")   # Common      - bronze
		2: return Color("#3FA7FF")   # Rare        - blue
		3: return Color("#B266FF")   # Holographic - violet
		4: return Color("#FFC94D")   # Mythic      - gold
		_: return Color("#8B6F47")


## Short lore snippet. HeroData has NO dedicated lore field yet (placeholder), so
## we synthesise a one-line descriptor. Flagged as a stub in the build report.
static func lore_snippet(hero: HeroData) -> String:
	if hero == null:
		return ""
	var elem := ElementData.get_element_name(hero.primary_element)
	if hero.unison_aspect_id != "" and CardDesignData.get_dual_aspect(hero.unison_aspect_id) != null:
		var aspect = CardDesignData.get_dual_aspect(hero.unison_aspect_id)
		return "%s — a %s unison hero (%s)." % [hero.display_name, elem, aspect["display_name"]]
	return "%s — a %s-element hero of Stonewarren's sheltered kind." % [hero.display_name, elem]


## Best available portrait/art texture, with graceful fallbacks.
static func hero_icon(hero: HeroData) -> Texture2D:
	if hero == null:
		return null
	if hero.card_art_texture != null:
		return hero.card_art_texture
	if hero.portrait_texture != null:
		return hero.portrait_texture
	if ClassDB.class_exists("PlaceholderSpriteGenerator"):
		return PlaceholderSpriteGenerator.create_hero_texture(ElementData.get_element_name(hero.primary_element), 0, Vector2i(96, 96))
	return null
