extends RefCounted
class_name RaidBoss

# =============================================================================
# SECTION 21.1 — CO-OP BOSS RAIDS ("Aether Wardens")
#
# Host-authoritative raid boss logic. PURE / DETERMINISTIC: RNG is injected, all
# combat math is delegated to the EXISTING, verified systems so this module adds
# NO new damage/balance math:
#   - ElementMatrix.get_multiplier()  -> weakness (1.25) / resistance (0.8) per
#     phase is DERIVED from the existing 10x10 matrix. No new matrix, no new
#     weakness table. ElementMatrix.validate_advantages() guarantees exactly 2
#     weakness + 2 resist elements per element, so each phase deterministically
#     yields a weakness set and a resistance set.
#   - BattleCalculator.calculate_damage(...) is called by the CALLER, passing the
#     boss's current phase element as the defender element, so the §8.4 damage
#     formula already folds in the matrix multiplier. RaidBoss only applies the
#     *encounter layer* on top of that already-computed number: crystal gate ->
#     phase HP -> phase transition -> enrage bookkeeping. CombatManager is NOT
#     reused (it is single-player, turn-ordered, its round-based stalemate cap
#     -> would force a
#     draw mid-raid). Rewards are NOT minted here (see raid_rewards.gd) to keep
#     the no-power-creep economy in one place.
#
# This is a NEW script. Raid logic deliberately does NOT live in combat_manager.gd
# (verified single-player core, zero network awareness, hard-scoped to one local
# team; its round-based stalemate cap would force-draw a multi-phase raid). It also does NOT live
# in Party.state_bag (would rebroadcast the whole member/active_party payload on
# every raid tick); replication goes through a dedicated NetworkManager RPC.
#
# DungeonManager hazard scaling is READ AS-IS (get_hazard_intensity). Group-size
# scaling is composed ON TOP here (mirrors DifficultyManager.get_effective_hazard_intensity
# taking the Phase-4 base as a parameter) so DungeonManager's verified behaviour
# is untouched.
# =============================================================================

const ENRAGE_MULT := 1.5
const CHIP_FRACTION := 0.25
const GROUP_SIZE_STEP := 0.15          # intensity/HP/enrage-duration scales up with group size
const BASE_PHASE_HP := 500.0
const ENRAGE_TICKS := 12               # per-phase enrage budget (tick-based, not wall-clock)

## Phase 3-phase Aether Wardens. Each is themed by a rotating trio of elements;
## element 0..n are the PHASE elements (only their weakness/resist chains matter).
## dungeon_id points at a hidden dungeon so DungeonManager's intensity scaling has
## a real tier to read; the raid uses it as the difficulty source only.
const WARDENS: Dictionary = {
	"aether_warden_pyre": {
		"display_name": "Aether Warden: Cinder Sovereign",
		"dungeon_id": "aether_rift",
		"phase_elements": [
			ElementData.Element.PYRE,
			ElementData.Element.AQUA,
			ElementData.Element.TERRA,
		],
	},
	"aether_warden_umbra": {
		"display_name": "Aether Warden: Hollow Regent",
		"dungeon_id": "whispering_catacombs",
		"phase_elements": [
			ElementData.Element.UMBRA,
			ElementData.Element.GLACIES,
			ElementData.Element.SONA,
		],
	},
	"aether_warden_lux": {
		"display_name": "Aether Warden: Radiant Arbiter",
		"dungeon_id": "symphony_of_spires",
		"phase_elements": [
			ElementData.Element.LUX,
			ElementData.Element.VENTUS,
			ElementData.Element.FULMEN,
		],
	},
}

# --- derived weakness/resist tables (built lazily at runtime) ----------------
const WEAKNESS_MULT := 1.25
const RESIST_MULT := 0.8
static var WEAKNESS_SETS: Dictionary = {}
static var RESIST_SETS: Dictionary = {}
static var _element_sets_built: bool = false


static func _ensure_element_sets() -> void:
	if _element_sets_built:
		return
	for e in ElementData.get_all():
		var weak: Array = []
		var resist: Array = []
		for a in ElementData.get_all():
			if a == e:
				continue
			var m: float = ElementMatrix.get_multiplier(int(a), int(e))
			if m >= WEAKNESS_MULT:
				weak.append(int(a))
			elif m <= RESIST_MULT:
				resist.append(int(a))
		WEAKNESS_SETS[int(e)] = weak
		RESIST_SETS[int(e)] = resist
	_element_sets_built = true


# --- per-instance state ------------------------------------------------------
var boss_id: String = ""
var display_name: String = ""
var dungeon_id: String = ""
var party_size: int = 1
var intensity: float = 1.0

var phase_index: int = 0
var phase_element: int = -1
var phase_hp: float = 0.0
var phase_max_hp: float = 0.0
var crystals_remaining: int = 0
var unbroken_crystals: Array = []   # element ints still standing this phase
var gate_open: bool = false
var tick_in_phase: int = 0
var enraged: bool = false
var cleared: bool = false

var rng: RandomNumberGenerator = null   # only used for reward rolling; null ok for logic tests


# -----------------------------------------------------------------------------
# CONSTRUCTION / DICT SERIALIZATION
# -----------------------------------------------------------------------------

func _init(p_boss_id: String, p_party_size: int = 1, p_rng: RandomNumberGenerator = null, p_dm = null) -> void:
	_ensure_element_sets()
	boss_id = p_boss_id
	party_size = max(1, int(p_party_size))
	rng = p_rng
	if not WARDENS.has(boss_id):
		push_error("RaidBoss: unknown boss '%s'" % boss_id)
		return
	var def: Dictionary = WARDENS[boss_id]
	display_name = def.get("display_name", boss_id)
	dungeon_id = def.get("dungeon_id", "aether_rift")
	var base_intensity: float = 1.0
	if p_dm != null:
		base_intensity = p_dm.get_hazard_intensity(dungeon_id)
	else:
		base_intensity = DungeonManager.new().get_hazard_intensity(dungeon_id)
	intensity = base_intensity * get_group_scaling(party_size)
	_begin_phase(0)


func to_dict() -> Dictionary:
	return {
		"boss_id": boss_id,
		"display_name": display_name,
		"dungeon_id": dungeon_id,
		"party_size": party_size,
		"intensity": intensity,
		"phase_index": phase_index,
		"phase_element": phase_element,
		"phase_hp": phase_hp,
		"phase_max_hp": phase_max_hp,
		"crystals_remaining": crystals_remaining,
		"unbroken_crystals": unbroken_crystals,
		"gate_open": gate_open,
		"tick_in_phase": tick_in_phase,
		"enraged": enraged,
		"cleared": cleared,
	}


func from_dict(d: Dictionary) -> void:
	_ensure_element_sets()
	boss_id = d.get("boss_id", "")
	display_name = d.get("display_name", "")
	dungeon_id = d.get("dungeon_id", "")
	party_size = int(d.get("party_size", 1))
	intensity = float(d.get("intensity", 1.0))
	phase_index = int(d.get("phase_index", 0))
	phase_element = int(d.get("phase_element", -1))
	phase_hp = float(d.get("phase_hp", 0.0))
	phase_max_hp = float(d.get("phase_max_hp", 0.0))
	crystals_remaining = int(d.get("crystals_remaining", 0))
	var uc = d.get("unbroken_crystals", [])
	unbroken_crystals = []
	for x in uc:
		unbroken_crystals.append(int(x))
	gate_open = bool(d.get("gate_open", false))
	tick_in_phase = int(d.get("tick_in_phase", 0))
	enraged = bool(d.get("enraged", false))
	cleared = bool(d.get("cleared", false))


# -----------------------------------------------------------------------------
# BOSS ROTATION (deterministic; the weekly-cadence SCHEDULER is explicitly OUT
# of scope for this slice — callers pass an explicit rotation_index).
# -----------------------------------------------------------------------------

static func get_boss_ids() -> Array:
	return WARDENS.keys()


## Pick a boss for a given weekly rotation index. Purely positional; no calendar
## dependency. Mirrors DungeonManager.pick_calamity(seed) shape.
static func select_boss(rotation_index: int) -> String:
	var ids: Array = get_boss_ids()
	if ids.is_empty():
		return ""
	return ids[int(rotation_index) % ids.size()]


# -----------------------------------------------------------------------------
# GROUP-SIZE SCALING (composed over DungeonManager, NOT inside it)
# -----------------------------------------------------------------------------

## Effective intensity = (Phase-4 base from DungeonManager) * group-size factor.
## Larger groups => tougher boss (more HP, longer enrage budget). This is the
## "raid difficulty by group size" the design asks for, applied as a thin layer
## so DungeonManager's verified formula is read untouched.
static func get_group_scaling(member_count: int) -> float:
	var n: int = max(1, int(member_count))
	return 1.0 + GROUP_SIZE_STEP * (n - 1)


# -----------------------------------------------------------------------------
# MATRIX-DERIVED WEAKNESS / RESISTANCE (the only source of truth = ElementMatrix)
# -----------------------------------------------------------------------------

static func get_phase_weakness_elements(phase_elem: int) -> Array:
	_ensure_element_sets()
	return WEAKNESS_SETS.get(int(phase_elem), [])


static func get_phase_resistant_elements(phase_elem: int) -> Array:
	_ensure_element_sets()
	return RESIST_SETS.get(int(phase_elem), [])


func get_current_weakness_elements() -> Array:
	return get_phase_weakness_elements(phase_element)


func get_current_resistant_elements() -> Array:
	return get_phase_resistant_elements(phase_element)


## The crystal element(s) for the current phase == the boss's RESISTANT element(s).
## Crystals may ONLY be broken by those elements (the mechanic gate forces the
## party to bring the right breaker(s), not just a damage race). Multiple resistant
## elements => multiple crystals; all must be broken to open the burst window.
func get_current_crystal_elements() -> Array:
	return get_current_resistant_elements()


# -----------------------------------------------------------------------------
# ENCOUNTER LIFECYCLE
# -----------------------------------------------------------------------------

func _begin_phase(index: int) -> void:
	phase_index = index
	var def: Dictionary = WARDENS.get(boss_id, {})
	var elems: Array = def.get("phase_elements", [])
	phase_element = int(elems[index]) if index < elems.size() else -1
	phase_max_hp = BASE_PHASE_HP * intensity
	phase_hp = phase_max_hp
	# One crystal per resistant element (always >= 1); here exactly one breaker
	# element, so a single crystal per phase is the gate.
	var resist: Array = get_current_resistant_elements()
	crystals_remaining = resist.size()
	unbroken_crystals = []
	for r in resist:
		unbroken_crystals.append(int(r))
	if crystals_remaining <= 0:
		crystals_remaining = 1
		unbroken_crystals = [phase_element]
	gate_open = false
	tick_in_phase = 0
	enraged = false


## Mechanic gate: break one crystal. Only an unbroken crystal's element counts.
## Returns true when a crystal actually broke (gate may now be open).
func break_crystal(attacker_element: int) -> bool:
	if cleared:
		return false
	if gate_open:
		return false
	var elem: int = int(attacker_element)
	if unbroken_crystals.has(elem):
		unbroken_crystals.erase(elem)
		crystals_remaining = unbroken_crystals.size()
		if crystals_remaining == 0:
			gate_open = true
		return true
	return false


## Attempt raid damage. `raw_damage` is ALREADY computed by the caller via
## BattleCalculator.calculate_damage(...), passing phase_element as defender, so
## the matrix weakness/resist multiplier is already inside it.
##
## Encounter layer (NOT new math):
##  - gate closed           -> 0 damage (pre-damage mechanic gate enforced).
##  - gate open + weakness  -> full raw_damage.
##  - gate open + non-weak  -> raw_damage * CHIP_FRACTION (hard weakness-gating
##                             rule; CHIP_FRACTION mirrors the §8.4 soft-cap 0.25).
##
## Returns {applied, blocked, chip, result, weak}. On a phase clear, advances
## the phase (or marks cleared).
func attempt_damage(attacker_element: int, raw_damage: float) -> Dictionary:
	var out: Dictionary = {"applied": 0.0, "blocked": false, "chip": false, "result": "none", "weak": false}
	if cleared or raw_damage <= 0.0:
		return out
	if not gate_open:
		out.blocked = true
		out.result = "gate_closed"
		return out
	var weak: bool = get_current_weakness_elements().has(int(attacker_element))
	out.weak = weak
	var dealt: float = raw_damage
	if not weak:
		dealt *= CHIP_FRACTION
		out.chip = true
	dealt = max(0.0, dealt)
	phase_hp -= dealt
	out.applied = dealt
	if phase_hp <= 0.0:
		phase_hp = 0.0
		_advance_phase()
		out.result = "phase_cleared" if cleared else "phase_advanced"
	else:
		out.result = "hit"
	return out


func _advance_phase() -> void:
	var def: Dictionary = WARDENS.get(boss_id, {})
	var elems: Array = def.get("phase_elements", [])
	if phase_index + 1 >= elems.size():
		cleared = true
		gate_open = false
	else:
		_begin_phase(phase_index + 1)


## Enrage tick. Tick-based (NOT wall-clock) so both connected instances stay
## deterministic. Returns true on the tick the boss first enrages.
func tick_enrage() -> bool:
	if cleared:
		return false
	tick_in_phase += 1
	if not enraged and tick_in_phase >= ENRAGE_TICKS:
		enraged = true
		return true
	return false


func get_damage_multiplier() -> float:
	return ENRAGE_MULT if enraged else 1.0


func is_cleared() -> bool:
	return cleared


## Compact digest for the two-process acceptance gate (printed on both sides).
func digest() -> String:
	return "boss=%s phase=%d/%d elem=%s hp=%d/%d crystals=%d gate=%s enraged=%s cleared=%s" % [
		boss_id, phase_index + 1, WARDENS.get(boss_id, {}).get("phase_elements", []).size(),
		ElementData.get_element_name(phase_element), int(phase_hp), int(phase_max_hp),
		crystals_remaining, gate_open, enraged, cleared
	]
