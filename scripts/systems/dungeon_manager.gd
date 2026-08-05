extends Node
class_name DungeonManager

# =============================================================================
# PHASE 4B / 4C — DUNGEON INTEGRATION (design doc Section 3.2)
#
# 4B  "Hidden Dungeons scale their hazard difficulty based on the number of
#      hidden elements the player has unlocked. More unlocks = more complex
#      environmental mechanics."
#
# 4C  "Philippines Difficulty dynamically selects 1-2 hidden elements to
#      incorporate into calamity mechanics (e.g. Aether gravity wells during
#      earthquakes, Umbra darkness during typhoons)."
#
# SECRECY RULE (Section 11, test 5): a hidden element may never appear in a
# hazard or calamity before the player has discovered it. Every selection here
# draws exclusively from ElementDiscoveryManager's discovered set, so a fresh
# save runs hidden dungeons on their base hazards only.
# =============================================================================

signal dungeon_entered(dungeon_id: String, hazard_profile: Dictionary)
signal dungeon_cleared(dungeon_id: String)
signal calamity_rolled(calamity_id: String, elements: Array)

## Each extra hidden element unlocked raises hazard intensity by 15%.
const HAZARD_INTENSITY_STEP: float = 0.15

## A dungeon always runs at least its own base hazard.
const BASE_HAZARD_SLOTS: int = 1

## Philippines Difficulty never uses more than 2 hidden elements at once.
const MAX_CALAMITY_ELEMENTS: int = 2

## Environmental mechanic contributed by each hidden element once discovered.
static var ELEMENT_HAZARDS: Dictionary = {
	ElementData.Element.UMBRA: {
		"id": "creeping_darkness",
		"display_name": "Creeping Darkness",
		"description": "Vision collapses to a small radius; ferals ambush from stealth."
	},
	ElementData.Element.GLACIES: {
		"id": "flash_freeze",
		"display_name": "Flash Freeze",
		"description": "Standing water freezes; slowed units risk the frozen status."
	},
	ElementData.Element.SONA: {
		"id": "resonant_quake",
		"display_name": "Resonant Quake",
		"description": "Harmonic pulses echo buffs and debuffs across the whole room."
	},
	ElementData.Element.AETHER: {
		"id": "gravity_well",
		"display_name": "Gravity Well",
		"description": "Collapsing space drags combatants together and reflects damage."
	}
}

## Calamity types for the Philippines dungeon. `affinity` lists the hidden
## elements that thematically belong to that calamity; they are preferred when
## available, then any other discovered hidden element fills the slot.
static var CALAMITIES: Dictionary = {
	"typhoon": {
		"display_name": "Typhoon",
		"affinity": [ElementData.Element.UMBRA, ElementData.Element.AETHER],
		"base_hazards": ["storm_surge", "gale_walls"]
	},
	"earthquake": {
		"display_name": "Earthquake",
		"affinity": [ElementData.Element.AETHER, ElementData.Element.SONA],
		"base_hazards": ["fissures", "falling_debris"]
	},
	"volcanic_ashfall": {
		"display_name": "Volcanic Ashfall",
		"affinity": [ElementData.Element.UMBRA, ElementData.Element.GLACIES],
		"base_hazards": ["ashfall", "thermal_shock"]
	},
	"flood_surge": {
		"display_name": "Flood Surge",
		"affinity": [ElementData.Element.GLACIES, ElementData.Element.SONA],
		"base_hazards": ["rising_water", "undertow"]
	}
}

## Injected by GameManager. Falls back to the /root/GameManager autoload.
var discovery: ElementDiscoveryManager = null

var current_dungeon_id: String = ""


# -----------------------------------------------------------------------------
# DISCOVERY ACCESS
# -----------------------------------------------------------------------------

func _get_discovery() -> ElementDiscoveryManager:
	if discovery != null:
		return discovery
	if not is_inside_tree():
		return null
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("element_discovery") != null:
		return gm.element_discovery
	return null


## Hidden elements the player has actually discovered, in canonical order.
func get_unlocked_hidden_elements() -> Array:
	var unlocked: Array = []
	var dm := _get_discovery()
	if dm == null:
		return unlocked
	for element in ElementData.get_all_hidden():
		if dm.is_discovered(element):
			unlocked.append(int(element))
	return unlocked


func get_unlocked_hidden_count() -> int:
	return get_unlocked_hidden_elements().size()


# -----------------------------------------------------------------------------
# 4B — HAZARD SCALING
# -----------------------------------------------------------------------------

## Hazard tier == number of hidden elements unlocked (0-4). Non-hidden dungeons
## never scale: they always run at tier 0.
func get_hazard_tier(dungeon_id: String = "") -> int:
	if not dungeon_id.is_empty() and not RegionData.is_hidden_dungeon(dungeon_id):
		return 0
	return get_unlocked_hidden_count()


func get_hazard_intensity(dungeon_id: String = "") -> float:
	return 1.0 + HAZARD_INTENSITY_STEP * get_hazard_tier(dungeon_id)


func get_hazard_slots(dungeon_id: String = "") -> int:
	return BASE_HAZARD_SLOTS + get_hazard_tier(dungeon_id)


## Full environmental description of a dungeon run at the player's current
## progression. Mechanics = the dungeon's own base hazards, then one mechanic
## per discovered hidden element, truncated to the available hazard slots.
func get_hazard_profile(dungeon_id: String) -> Dictionary:
	var is_hidden := RegionData.is_hidden_dungeon(dungeon_id)
	var tier := get_hazard_tier(dungeon_id)
	var slots := get_hazard_slots(dungeon_id)
	var mechanics: Array = []

	for hazard_id in RegionData.get_base_hazards(dungeon_id):
		mechanics.append({
			"id": hazard_id,
			"display_name": String(hazard_id).capitalize(),
			"source": "base",
			"element": RegionData.NONE_ELEMENT
		})

	if is_hidden:
		for element in get_unlocked_hidden_elements():
			if mechanics.size() >= slots:
				break
			mechanics.append(_element_mechanic(element))

	return {
		"dungeon_id": dungeon_id,
		"display_name": RegionData.get_display_name(dungeon_id),
		"exists": RegionData.has_region(dungeon_id),
		"is_hidden_dungeon": is_hidden,
		"is_calamity_dungeon": RegionData.is_calamity_dungeon(dungeon_id),
		"danger_tier": RegionData.get_danger_tier(dungeon_id),
		"hidden_elements_unlocked": get_unlocked_hidden_count(),
		"hazard_tier": tier,
		"hazard_slots": slots,
		"intensity": get_hazard_intensity(dungeon_id),
		"mechanics": mechanics,
		"mechanic_ids": mechanics.map(func(m): return m["id"])
	}


func _element_mechanic(element: int) -> Dictionary:
	var hazard: Dictionary = ELEMENT_HAZARDS.get(element, {})
	return {
		"id": hazard.get("id", "unknown_hazard"),
		"display_name": hazard.get("display_name", "Unknown Hazard"),
		"description": hazard.get("description", ""),
		"source": "hidden_element",
		"element": element,
		"element_name": ElementData.get_element_name(element)
	}


# -----------------------------------------------------------------------------
# 4C — PHILIPPINES CALAMITY MECHANICS
# -----------------------------------------------------------------------------

func get_calamity_ids() -> Array:
	return CALAMITIES.keys()


## Deterministically pick which calamity a run uses, given a seed.
func pick_calamity(rng_seed: int = 0) -> String:
	var ids: Array = get_calamity_ids()
	if ids.is_empty():
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	return ids[rng.randi_range(0, ids.size() - 1)]


## Select the 1-2 hidden elements woven into this calamity.
## Returns [] when the player has discovered no hidden elements (secrecy rule),
## 1 element when only one is known, otherwise exactly 2. Affinity elements are
## preferred; any remaining slot is filled deterministically from the seed.
func roll_calamity_elements(calamity_id: String, rng_seed: int = 0) -> Array:
	var selected: Array = []
	if not CALAMITIES.has(calamity_id):
		push_warning("DungeonManager: unknown calamity '%s'" % calamity_id)
		return selected

	var pool: Array = get_unlocked_hidden_elements()
	if pool.is_empty():
		return selected

	var target: int = min(MAX_CALAMITY_ELEMENTS, pool.size())
	var affinity: Array = CALAMITIES[calamity_id].get("affinity", [])

	for element in affinity:
		if selected.size() >= target:
			break
		if pool.has(int(element)) and not selected.has(int(element)):
			selected.append(int(element))

	if selected.size() < target:
		var remaining: Array = []
		for element in pool:
			if not selected.has(element):
				remaining.append(element)
		var rng := RandomNumberGenerator.new()
		rng.seed = rng_seed
		while selected.size() < target and not remaining.is_empty():
			var index: int = rng.randi_range(0, remaining.size() - 1)
			selected.append(remaining[index])
			remaining.remove_at(index)

	return selected


## Everything a Philippines run needs: calamity type, the hidden elements it
## borrows, their mechanics, and the hazard scaling from 4B.
func get_calamity_profile(calamity_id: String, rng_seed: int = 0, dungeon_id: String = "philippines_typhoon") -> Dictionary:
	var elements: Array = roll_calamity_elements(calamity_id, rng_seed)
	var calamity: Dictionary = CALAMITIES.get(calamity_id, {})
	var mechanics: Array = []

	for hazard_id in calamity.get("base_hazards", []):
		mechanics.append({
			"id": hazard_id,
			"display_name": String(hazard_id).capitalize(),
			"source": "calamity",
			"element": RegionData.NONE_ELEMENT
		})
	for element in elements:
		mechanics.append(_element_mechanic(element))

	return {
		"calamity_id": calamity_id,
		"display_name": calamity.get("display_name", "Unknown Calamity"),
		"exists": CALAMITIES.has(calamity_id),
		"dungeon_id": dungeon_id,
		"elements": elements,
		"element_names": elements.map(func(e): return ElementData.get_element_name(e)),
		"uses_hidden_elements": not elements.is_empty(),
		"hidden_elements_unlocked": get_unlocked_hidden_count(),
		"hazard_tier": get_hazard_tier(dungeon_id),
		"intensity": get_hazard_intensity(dungeon_id),
		"mechanics": mechanics,
		"mechanic_ids": mechanics.map(func(m): return m["id"]),
		"seed": rng_seed
	}


# -----------------------------------------------------------------------------
# RUN LIFECYCLE
# -----------------------------------------------------------------------------

## Enter a dungeon and return its hazard profile. Emits dungeon_entered.
func enter_dungeon(dungeon_id: String) -> Dictionary:
	if not RegionData.has_region(dungeon_id):
		push_warning("DungeonManager: unknown dungeon '%s'" % dungeon_id)
		return {}
	current_dungeon_id = dungeon_id
	var profile := get_hazard_profile(dungeon_id)
	dungeon_entered.emit(dungeon_id, profile)
	return profile


## Clear a dungeon. GameManager forwards this to QuestProgression, which owns
## the hidden-element unlock conditions (Phase 3A).
func clear_dungeon(dungeon_id: String) -> bool:
	if not RegionData.has_region(dungeon_id):
		push_warning("DungeonManager: unknown dungeon '%s'" % dungeon_id)
		return false
	dungeon_cleared.emit(dungeon_id)
	return true


## Roll and announce a calamity for a Philippines run.
func start_calamity(calamity_id: String, rng_seed: int = 0) -> Dictionary:
	var profile := get_calamity_profile(calamity_id, rng_seed)
	if not profile.get("exists", false):
		return profile
	calamity_rolled.emit(calamity_id, profile.get("elements", []))
	return profile


func reset() -> void:
	current_dungeon_id = ""
