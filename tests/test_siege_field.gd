extends SceneTree

# =============================================================================
# SECTION 15 (Part 2) — live siege field (lanes / towers / orbs / upgrades) logic.
# Pure-RefCounted harness: drives SiegeField directly with mock geometry, prints
# `Passed: N | Failed: N`. Run via run_all_tests.ps1 (Style-B --script suite).
# =============================================================================

const SiegeFieldScript := preload("res://scripts/systems/siege_field.gd")

var _passed := 0
var _failed := 0

func _init() -> void:
	_test_lane_and_tower_kill_drops_orb()
	_test_orb_same_vs_mismatch_xp()
	_test_level_up_and_upgrade()
	_test_structure_breach()
	_test_wave_win_and_lose()
	_test_barracks_spawn_blockers()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

func _new_field():
	var f = SiegeFieldScript.new()
	f.configure(12345)
	# Lane runs from z=20 (feral spawn) to z=0 (structure at origin).
	f.add_lane(Vector3(0, 0, 20), Vector3(0, 0, 0))
	return f

# --- 1. tower fires at an enemy in range and the kill drops an orb -----------
func _test_lane_and_tower_kill_drops_orb() -> void:
	var f = _new_field()
	f.place_tower(ElementData.Element.PYRE, 5, Vector3(0, 0, 10), 0)
	f.begin_wave([ElementData.Element.PYRE], 5, 0.1)
	for _i in 120:
		f.step(0.1)
	_assert(f.killed_count() >= 1, "tower killed the wave enemy")
	_assert(f.orb_count() >= 1, "kill dropped an Elemental Orb")
	_assert(f.wave_won(), "wave won with structure intact")

# --- 2. same-element orb = full XP; mismatch = heavily reduced ---------------
func _test_orb_same_vs_mismatch_xp() -> void:
	var f = _new_field()
	f.place_tower(ElementData.Element.PYRE, 5, Vector3(0, 0, 10), 0)
	f.begin_wave([ElementData.Element.PYRE, ElementData.Element.AQUA], 5, 0.1)
	for _i in 120:
		f.step(0.1)
	# Two enemies -> two orbs; measure XP on fresh towers to be exact.
	var f2 = _new_field()
	var slot: int = f2.place_tower(ElementData.Element.PYRE, 5, Vector3(0, 0, 10), 0)
	f2.begin_wave([ElementData.Element.PYRE], 5, 0.1)
	for _i in 120:
		f2.step(0.1)
	var o2: Array = f2.alive_orbs()
	var xp_same: float = f2.collect_orb(int(o2[0]["id"]), slot)
	_assert(xp_same >= 90.0, "same-element orb grants full XP (got %f)" % xp_same)
	var f3 = _new_field()
	var s3: int = f3.place_tower(ElementData.Element.PYRE, 5, Vector3(0, 0, 10), 0)
	f3.begin_wave([ElementData.Element.AQUA], 5, 0.1)
	for _i in 120:
		f3.step(0.1)
	var o3: Array = f3.alive_orbs()
	var xp_mis: float = f3.collect_orb(int(o3[0]["id"]), s3)
	_assert(xp_mis < xp_same, "mismatched orb grants reduced XP (got %f vs %f)" % [xp_mis, xp_same])

# --- 3. feeding two orbs levels the tower and offers an upgrade ---------------
func _test_level_up_and_upgrade() -> void:
	var f = _new_field()
	var slot: int = f.place_tower(ElementData.Element.PYRE, 5, Vector3(0, 0, 10), 0)
	f.begin_wave([ElementData.Element.PYRE, ElementData.Element.PYRE, ElementData.Element.PYRE], 5, 0.1)
	for _i in 180:
		f.step(0.1)
	var orbs: Array = f.alive_orbs()
	_assert(orbs.size() >= 2, "enough orbs dropped to level the tower")
	f.collect_orb(int(orbs[0]["id"]), slot)
	f.collect_orb(int(orbs[1]["id"]), slot)
	var tower: Dictionary = f.alive_towers()[slot]
	_assert(int(tower["level"]) >= 2, "tower leveled up past base (got %d)" % int(tower["level"]))
	_assert(f.pending_upgrade(slot) >= 0, "an Upgrade Choice is pending after level-up")
	var before := float(tower["dmg_mult"])
	var ok := f.choose_upgrade(slot, SiegeFieldScript.Upgrade.DAMAGE)
	_assert(ok, "choose_upgrade(DAMAGE) applied")
	_assert(float(tower["dmg_mult"]) > before, "DAMAGE upgrade raised dmg_mult")
	_assert(f.pending_upgrade(slot) < 0, "no upgrade pending after choice")

# --- 4. an undefended structure takes breach damage ---------------------------
func _test_structure_breach() -> void:
	var f = _new_field()
	f.begin_wave([ElementData.Element.PYRE], 5, 0.1)
	for _i in 200:
		f.step(0.1)
	_assert(f.structure_hp < f.structure_max, "undefended structure took breach damage")
	_assert(not f.wave_won(), "wave lost when structure was breached")

# --- 5. wave resolution distinguishes win vs lose -----------------------------
func _test_wave_win_and_lose() -> void:
	var win = _new_field()
	win.place_tower(ElementData.Element.PYRE, 8, Vector3(0, 0, 10), 0)
	win.begin_wave([ElementData.Element.PYRE, ElementData.Element.AQUA], 5, 0.1)
	for _i in 200:
		win.step(0.1)
	_assert(win.is_wave_complete(), "win field completes")
	_assert(win.wave_won(), "win field reports victory")
	var lose = _new_field()
	lose.begin_wave([ElementData.Element.PYRE, ElementData.Element.AQUA], 5, 0.1)
	for _i in 200:
		lose.step(0.1)
	_assert(lose.wave_won() == false, "lose field reports defeat")

# --- 6. barracks spawn friendly blockers that body-block the lane -------------
func _test_barracks_spawn_blockers() -> void:
	var f = _new_field()
	f.place_barracks(SiegeFieldScript.BarracksKind.BARRACKS, Vector3(0, 0, 5), 0)
	# Barracks spawn during a wave (step() is gated on an active wave), so begin one.
	f.begin_wave([ElementData.Element.AQUA, ElementData.Element.AQUA], 5, 0.1)
	for _i in 120:
		f.step(0.1)
	var total_units := 0
	for b in f.barracks:
		total_units += b["units"].size()
	_assert(total_units > 0, "barracks spawned friendly blocker units")
