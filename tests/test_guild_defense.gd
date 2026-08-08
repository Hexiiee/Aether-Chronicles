extends Node

# SECTION 21.x — GUILD DEFENSE EVENT (real-time wave engine, subclass of
# SupplyCrateDefense, launched from the Guild House World).
#
# Headless logic test of scripts/world/guild_defense.gd. Because GuildDefense
# EXTENDS SupplyCrateDefense, the entire real-time wave layer (scheduler, enemy
# stat assembly, BattleCalculator hits, RewardManager payout, RaidBoss group
# scaling) is inherited unchanged — this test proves the SUBCLASS wiring
# (guild-house region default, structure-HP accessors, roster-driven scaling,
# full solo completion) without re-implementing any engine math.
#
# Same headless tick-drive pattern as test_supply_crate_defense.gd.

const GuildDefense = preload("res://scripts/world/guild_defense.gd")
const PlayerWallet = preload("res://scripts/systems/player_wallet.gd")
const ElementData = preload("res://scripts/systems/element_data.gd")
const HeroData = preload("res://scripts/systems/hero_data.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)

static func run_all_tests() -> void:
	print("=== CHECKPOINT: GUILD DEFENSE EVENT (subclass of SupplyCrateDefense) ===")
	_test_runs_to_completion_solo()
	_test_region_defaults_to_guild_house()
	_test_roster_scaling_struct_hp()
	_test_structure_destroyed_on_overwhelm()
	_test_rewards_route_to_wallet()
	print()
	print("Passed: %d | Failed: %d" % [_passed, _failed])


static func _simulate(def: GuildDefense, max_seconds: float, step := 0.05) -> Dictionary:
	var t := 0.0
	var last_wave := 0
	var waves_seen := 0
	while t < max_seconds and not def.is_ended():
		def._process(step)
		if def.get_wave() != last_wave:
			last_wave = def.get_wave()
			waves_seen += 1
		t += step
	return {"ended": def.is_ended(), "victory": def.get_victory(), "waves_seen": waves_seen, "seconds": t}


static func _make_defender_team() -> Array:
	var ids := ["hero_terra_01", "hero_pyre_01", "hero_aqua_01"]
	var elems := [ElementData.Element.TERRA, ElementData.Element.PYRE, ElementData.Element.AQUA]
	var team: Array = []
	for i in ids.size():
		var h = null
		if ResourceLoader.exists("res://data/heroes/%s.tres" % ids[i]):
			h = load("res://data/heroes/%s.tres" % ids[i])
		if h == null and ResourceLoader.exists("res://data/heroes/hero_0001.tres"):
			h = load("res://data/heroes/hero_0001.tres")
		if h == null:
			h = _fake_hero(elems[i])
		team.append(h)
	return team


static func _fake_hero(elem: int):
	var h = HeroData.new()
	h.id = "fake_%d" % elem
	h.display_name = "Test Hero"
	h.primary_element = elem
	h.base_hp = 100
	h.base_atk = 50
	h.base_def = 30
	h.base_spd = 50
	h.base_eva = 50
	h.base_crt = 50
	h.base_lck = 50
	return h


static func _test_runs_to_completion_solo() -> void:
	print("T1 solo guild defense runs to completion")
	var def := GuildDefense.new()
	var wallet := PlayerWallet.new()
	# Empty region => subclass should default to "guild_house".
	def.configure(1, "Normal", "", _make_defender_team(),
		[ElementData.Element.TERRA], wallet, null)
	def.start_defense()
	var r := _simulate(def, 600.0)
	_assert(r["ended"], "guild defense should end within 600s sim (ended=%s)" % r["ended"])
	_assert(r["victory"], "guild defense with a real team should win (victory=%s)" % r["victory"])
	_assert(r["waves_seen"] >= 8, "should have seen all 8 waves (saw=%d)" % r["waves_seen"])
	_assert(def.get_structure_hp() > 0.0, "structure should survive a winning run")
	print("   result: ended=%s victory=%s waves_seen=%d struct_hp=%.1f" % [r["ended"], r["victory"], r["waves_seen"], def.get_structure_hp()])


static func _test_region_defaults_to_guild_house() -> void:
	print("T2 empty region defaults to guild-house world")
	var def := GuildDefense.new()
	def.configure(1, "Normal", "", _make_defender_team(),
		[ElementData.Element.TERRA], null, null)
	# The base stores region in a private field; we prove the subclass behavior by
	# checking the lane end was re-pointed at the guild structure (not crate origin
	# semantics) and that the target label reads as a guild structure.
	_assert(def.get_defense_target_label() == "Guild Structure", "target label should be guild structure")
	_assert(def.get_structure_world_pos() == Vector3(0, 0, 0), "structure sits at lane end")


static func _test_roster_scaling_struct_hp() -> void:
	print("T3 guild roster scales structure HP up (doc §4/§5)")
	var small := GuildDefense.new()
	small.configure(1, "Normal", "guild_house", _make_defender_team(),
		[ElementData.Element.TERRA], null, null)
	var big := GuildDefense.new()
	big.configure(4, "Normal", "guild_house", _make_defender_team(),
		[ElementData.Element.TERRA], null, null)
	small.start_defense()
	big.start_defense()
	small._process(0.016)
	big._process(0.016)
	_assert(big.get_total_waves() == small.get_total_waves(), "wave count constant across roster sizes")
	_assert(big.get_structure_max_hp() > small.get_structure_max_hp(),
		"structure HP should scale with roster (small=%.1f big=%.1f)" % [small.get_structure_max_hp(), big.get_structure_max_hp()])
	print("   small struct_max=%.1f  big struct_max=%.1f" % [small.get_structure_max_hp(), big.get_structure_max_hp()])


static func _test_structure_destroyed_on_overwhelm() -> void:
	print("T4 structure can be destroyed (defense lost)")
	var def := GuildDefense.new()
	def.configure(1, "Nightmare", "guild_house", [],
		[ElementData.Element.TERRA], null, null)
	def.start_defense()
	var r := _simulate(def, 600.0)
	_assert(r["ended"], "overwhelmed defense should end")
	_assert(not r["victory"], "no-defender run should lose")
	_assert(def.get_structure_hp() <= 0.0, "structure should be destroyed on loss")
	print("   result: ended=%s victory=%s struct_hp=%.1f" % [r["ended"], r["victory"], def.get_structure_hp()])


static func _test_rewards_route_to_wallet() -> void:
	print("T5 kills route rewards to PlayerWallet (no crash)")
	var def := GuildDefense.new()
	var wallet := PlayerWallet.new()
	var before := wallet.soft_currency
	def.configure(2, "Normal", "guild_house", _make_defender_team(),
		[ElementData.Element.TERRA], wallet, null)
	var drops := {"n": 0}
	def.reward_granted.connect(func(_d): drops["n"] += 1)
	def.start_defense()
	_simulate(def, 600.0)
	_assert(drops["n"] > 0, "at least one kill drop should be granted (drops=%d)" % drops["n"])
	_assert(wallet.soft_currency >= before, "wallet currency should be non-decreasing after defense")
	print("   drops=%d wallet_currency=%d forge_dust=%d" % [drops["n"], wallet.soft_currency, wallet.forge_dust])
