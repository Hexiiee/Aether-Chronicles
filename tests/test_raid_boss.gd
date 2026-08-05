extends SceneTree

# Section 21.1 single-process logic suite, matching the STYLE A contract used by
# _live_count_runner.tscn (static run_all_tests + static _passed/_failed, and the
# outer _init prints + quits). This is the FAST regression layer; the live
# two-process gate (test_aether_warden_raid.gd) is the actual acceptance bar,
# same as 21.2.

const RaidBoss := preload("res://scripts/systems/raid_boss.gd")
const RaidRewards := preload("res://scripts/systems/raid_rewards.gd")
const ElementData := preload("res://scripts/systems/element_data.gd")
const DungeonManager := preload("res://scripts/systems/dungeon_manager.gd")
const ElementMatrix := preload("res://scripts/systems/element_matrix.gd")

static var _passed: int = 0
static var _failed: int = 0


func _init():
	run_all_tests()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit()


static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("RAID TEST FAIL: " + msg)


static func run_all_tests() -> void:
	print("=== SECTION 21.1 RAID BOSS (logic) ===")
	_test_matrix_derivation()
	_test_start_state()
	_test_crystal_gate_blocks_damage()
	_test_phase_transition_rotates_weakness()
	_test_enrage_tick()
	_test_group_scaling()
	_test_rewards_competitive_safe()


static func _test_matrix_derivation() -> void:
	for e in ElementData.get_all():
		var weak: Array = RaidBoss.get_phase_weakness_elements(int(e))
		var resist: Array = RaidBoss.get_phase_resistant_elements(int(e))
		_assert(weak.size() == 2, "element %s should have exactly 2 weaknesses, got %d" % [ElementData.get_element_name(e), weak.size()])
		_assert(resist.size() == 2, "element %s should have exactly 2 resistances, got %d" % [ElementData.get_element_name(e), resist.size()])
		for w in weak:
			_assert(abs(ElementMatrix.get_multiplier(int(w), int(e)) - 1.25) < 0.001, "weakness %s vs %s multiplier should be 1.25" % [ElementData.get_element_name(w), ElementData.get_element_name(e)])


static func _test_start_state() -> void:
	var rb: RefCounted = RaidBoss.new("aether_warden_pyre", 2)
	_assert(rb.phase_index == 0, "starts at phase 0")
	_assert(not rb.gate_open, "gate starts closed")
	_assert(not rb.cleared, "not cleared at start")
	_assert(rb.crystals_remaining >= 1, "has at least one crystal")
	_assert(abs(rb.phase_hp - rb.phase_max_hp) < 0.001, "phase hp full at start")
	_assert(rb.phase_element == ElementData.Element.PYRE, "phase1 element is PYRE")
	_assert(rb.get_current_crystal_elements() == RaidBoss.get_phase_resistant_elements(ElementData.Element.PYRE), "crystal elements == resistant elements")
	_assert(rb.intensity >= 1.0, "intensity read from DungeonManager >= 1.0")


static func _test_crystal_gate_blocks_damage() -> void:
	var rb: RefCounted = RaidBoss.new("aether_warden_pyre", 2)
	var weak_elem: int = int(RaidBoss.get_phase_weakness_elements(ElementData.Element.PYRE)[0])
	var broke: bool = rb.break_crystal(weak_elem)
	_assert(not broke, "weakness element cannot break crystal")
	_assert(not rb.gate_open, "gate still closed after wrong break")
	var r: Dictionary = rb.attempt_damage(weak_elem, 200.0)
	_assert(r.blocked and r.applied == 0.0, "attack blocked while gate closed")
	_assert(abs(rb.phase_hp - rb.phase_max_hp) < 0.001, "phase hp unchanged while gate closed")
	broke = false
	for re in RaidBoss.get_phase_resistant_elements(ElementData.Element.PYRE):
		var b: bool = rb.break_crystal(int(re))
		broke = b or broke
	_assert(broke and rb.gate_open, "resistant elements break all crystals and open the gate")
	r = rb.attempt_damage(weak_elem, 200.0)
	_assert(not r.blocked and r.applied > 199.0, "weakness damage lands after gate opens")


static func _test_phase_transition_rotates_weakness() -> void:
	var rb: RefCounted = RaidBoss.new("aether_warden_pyre", 2)
	var guard := 0
	while not rb.is_cleared() and guard < 10:
		if not rb.gate_open:
			for re in RaidBoss.get_phase_resistant_elements(rb.phase_element):
				rb.break_crystal(int(re))
		var w: int = int(rb.get_current_weakness_elements()[0])
		rb.attempt_damage(w, rb.phase_max_hp + 1000.0)
		guard += 1
	_assert(rb.is_cleared(), "raid clears after all 3 phases")
	_assert(rb.phase_index == 2, "ended on last phase index")
	var start_weak: Array = RaidBoss.get_phase_weakness_elements(ElementData.Element.PYRE)
	var end_weak: Array = RaidBoss.get_phase_weakness_elements(ElementData.Element.TERRA)
	_assert(start_weak != end_weak, "weakness set rotated between phase 0 and phase 2")


static func _test_enrage_tick() -> void:
	var rb: RefCounted = RaidBoss.new("aether_warden_pyre", 2)
	_assert(not rb.enraged, "not enraged at start")
	for i in range(RaidBoss.ENRAGE_TICKS - 1):
		rb.tick_enrage()
	_assert(not rb.enraged, "not enraged before threshold")
	rb.tick_enrage()
	_assert(rb.enraged, "enrages at threshold tick")
	_assert(abs(rb.get_damage_multiplier() - RaidBoss.ENRAGE_MULT) < 0.001, "enrage multiplier applied")
	_assert(not rb.gate_open, "enrage did not open the gate")


static func _test_group_scaling() -> void:
	var solo: float = RaidBoss.get_group_scaling(1)
	var duo: float = RaidBoss.get_group_scaling(2)
	var quad: float = RaidBoss.get_group_scaling(4)
	_assert(abs(solo - 1.0) < 0.001, "solo scaling = 1.0")
	_assert(duo > solo, "2p tougher than solo")
	_assert(quad > duo, "4p tougher than 2p")
	var rb_solo: float = RaidBoss.new("aether_warden_pyre", 1).phase_max_hp
	var rb_quad: float = RaidBoss.new("aether_warden_pyre", 4).phase_max_hp
	_assert(rb_quad > rb_solo, "4p boss has more phase HP than solo (DungeonManager read untouched)")


static func _test_rewards_competitive_safe() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var drop: Dictionary = RaidRewards.roll_raid_drop("aether_warden_pyre", "aether_rift", 3, 2, [70, 70], rng)
	_assert(drop.get("shard_count", 0) > 0, "raid drop has shards")
	_assert(RaidRewards.is_competitive_safe(drop), "raid drop is competitive-safe (no material, no power item)")
	_assert(int(drop.get("material_count", 0)) == 0, "raid drop has zero materials")
	_assert(int(drop.get("power_items", 0)) == 0, "raid drop has zero power items")
	_assert(int(drop.get("currency", 0)) > 0, "raid drop includes soft currency (approved C2)")
