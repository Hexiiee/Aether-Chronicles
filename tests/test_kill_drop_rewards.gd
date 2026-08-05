extends SceneTree

# ITEM 3 (design doc Section 23) — KILL/DROP REWARDS: live integration test.
#
# Mirrors test_movement_abilities.gd: static run_all_tests() + assert helpers,
# driven by the _live_count_runner scene (NOT --script) so project autoloads
# exist. RewardManager is pure logic; PlayerWallet persists. No combat/balance
# code is touched.

# Deterministic RNG for exact single-drop assertions (duck-typed: randf()).
class ScriptedRNG:
	extends RefCounted
	var _queue: Array = []
	func push(values: Array) -> void:
		_queue.append_array(values)
	func randf() -> float:
		if _queue.is_empty():
			return 0.0
		return _queue.pop_front()


# New modules are preloaded (not referenced by global class_name) so the suite
# runs under headless without requiring the editor's script-class cache to list
# them. Existing globals (ElementData/RegionData/BattleCalculator) are cached.
const RewardManager = preload("res://scripts/systems/reward_manager.gd")
const PlayerWallet = preload("res://scripts/systems/player_wallet.gd")

static var _passed: int = 0
static var _failed: int = 0


func _init():
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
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
		printerr("FAIL: " + msg)


# Misses both material and cosmetic (0.99 >= all chances). Shard still 100%.
static func _miss_rng() -> ScriptedRNG:
	var r := ScriptedRNG.new()
	r.push([0.99, 0.99])
	return r


static func run_all_tests() -> void:
	print("=== CHECKPOINT 23: KILL/DROP REWARDS ===")
	print()

	_test_currency_scaling()
	_test_luck_scaling()
	_test_difficulty_multiplier()
	_test_material_drop()
	_test_shard_always()
	_test_boss_shard_bonus()
	_test_cosmetic_direct_unlock()
	_test_pity_forces_material()
	_test_pity_resets_on_material()
	_test_cosmetic_already_owned()
	_test_none_element_dungeon()
	_test_save_load_roundtrip()
	_test_statistical_rates()


# --- 1. Currency scales with danger_tier (luck 1.0, diff 1.0) ---------------
static func _test_currency_scaling() -> void:
	print("T1 currency scales with danger_tier")
	var tier1 := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], _miss_rng(), {})
	var tier5 := RewardManager.roll_kill_drop("aether_rift", false, 1.0, [], _miss_rng(), {})
	_assert(tier1.currency == 8, "tier1 (emberhold) currency should be 8, got %d" % tier1.currency)
	_assert(tier5.currency == 40, "tier5 (aether_rift) currency should be 40, got %d" % tier5.currency)
	_assert(tier5.currency == 5 * tier1.currency, "tier5 should be 5x tier1")


# --- 2. Luck scales currency within [1.0, 1.25] -----------------------------
static func _test_luck_scaling() -> void:
	print("T2 Luck reward scaling")
	var low := RewardManager.roll_kill_drop("emberhold", false, 1.0, [85, 85], _miss_rng(), {})
	var high := RewardManager.roll_kill_drop("emberhold", false, 1.0, [140, 140], _miss_rng(), {})
	_assert(low.currency == 8, "luck floor (85) currency should be 8, got %d" % low.currency)
	_assert(high.currency == 10, "luck 140 currency should be 10 (x1.25), got %d" % high.currency)
	_assert(high.currency > low.currency, "higher luck should yield more currency")


# --- 3. Difficulty reward multiplier ----------------------------------------
static func _test_difficulty_multiplier() -> void:
	print("T3 difficulty reward multiplier")
	var normal := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], _miss_rng(), {})
	var hard := RewardManager.roll_kill_drop("emberhold", false, 1.5, [], _miss_rng(), {})
	_assert(normal.currency == 8, "normal mult 1.0 -> 8")
	_assert(hard.currency == 12, "hard mult 1.5 -> 12, got %d" % hard.currency)


# --- 4. Material drop (forced hit) -------------------------------------------
static func _test_material_drop() -> void:
	print("T4 material drop (forced)")
	var r := ScriptedRNG.new()
	r.push([0.01, 0.99])  # material hit, cosmetic miss
	var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], r, {})
	_assert(res.material_count == 1, "material count should be 1")
	_assert(res.material_element == ElementData.Element.PYRE, "material element should be PYRE")
	_assert(res.material_name == "Emberdust", "material name should be Emberdust, got '%s'" % res.material_name)


# --- 5. Hero shard dropped at 100% -------------------------------------------
static func _test_shard_always() -> void:
	print("T5 hero shard 100%")
	var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], _miss_rng(), {})
	_assert(res.shard_count == 1, "normal shard count should be 1")
	_assert(res.shard_element == ElementData.Element.PYRE, "shard element PYRE")
	_assert(res.shard_name == "Pyre Shard", "shard name 'Pyre Shard', got '%s'" % res.shard_name)


# --- 6. Boss shard bonus -----------------------------------------------------
static func _test_boss_shard_bonus() -> void:
	print("T6 boss shard bonus")
	var res := RewardManager.roll_kill_drop("emberhold", true, 1.0, [], _miss_rng(), {})
	_assert(res.shard_count == 2, "boss shard count should be 2 (1 + bonus), got %d" % res.shard_count)
	_assert(res.currency == 48, "boss currency = 8 * 6 = 48, got %d" % res.currency)


# --- 7. Cosmetic direct unlock (forced) --------------------------------------
static func _test_cosmetic_direct_unlock() -> void:
	print("T7 cosmetic direct unlock")
	var r := ScriptedRNG.new()
	r.push([0.99, 0.01])  # material miss, cosmetic hit
	var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], r, {})
	_assert(res.cosmetic_id == "ember_circlet", "cosmetic should be predetermined ember_circlet, got '%s'" % res.cosmetic_id)
	_assert(res.cosmetic_name == "Emberforge Circlet", "cosmetic name")
	_assert(res.cosmetic_slot == "Head", "cosmetic slot Head")


# --- 8. Pity forces a material after PITY_THRESHOLD misses -------------------
static func _test_pity_forces_material() -> void:
	print("T8 pity forces material at threshold")
	var pity := {"counter": 0}
	var last_triggered := false
	for i in range(RewardManager.PITY_THRESHOLD):
		var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], _miss_rng(), pity)
		if i < RewardManager.PITY_THRESHOLD - 1:
			_assert(not res.pity_triggered, "pity should NOT trigger before threshold (kill %d)" % (i + 1))
		else:
			last_triggered = res.pity_triggered
			_assert(res.pity_triggered, "pity SHOULD trigger on kill %d" % (i + 1))
			_assert(res.material_count == 1, "pity-forced material count 1")
			_assert(res.material_name == "Emberdust", "pity material is Emberdust")
	_assert(pity.get("counter", -1) == 0, "pity counter resets after trigger")
	_assert(last_triggered, "last kill triggered pity")


# --- 9. Pity resets when a material drops ------------------------------------
static func _test_pity_resets_on_material() -> void:
	print("T9 pity resets on material drop")
	var pity := {"counter": 9}
	var r := ScriptedRNG.new()
	r.push([0.01, 0.99])  # material hit -> should reset
	var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], r, pity)
	_assert(not res.pity_triggered, "pity must not trigger when material present")
	_assert(pity.get("counter", -1) == 0, "counter resets to 0 on material")


# --- 10. Cosmetic already owned -> +50% currency, no double-unlock ----------
static func _test_cosmetic_already_owned() -> void:
	print("T10 cosmetic already-owned conversion")
	var r1 := ScriptedRNG.new(); r1.push([0.99, 0.01])
	var res1 := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], r1, {})
	var w := PlayerWallet.new()
	var s1 := w.apply_drop(res1)
	_assert(s1.currency_gained == 8, "first currency 8")
	_assert(s1.cosmetic_newly_unlocked, "first unlock is new")
	_assert(w.has_cosmetic("ember_circlet"), "wallet owns ember_circlet")
	_assert(w.soft_currency == 8, "wallet currency 8")

	var r2 := ScriptedRNG.new(); r2.push([0.99, 0.01])
	var res2 := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], r2, {})
	var s2 := w.apply_drop(res2)
	_assert(s2.cosmetic_newly_unlocked == false, "second is NOT a new unlock")
	_assert(s2.currency_gained == 12, "owned cosmetic -> 8 + 50%% = 12, got %d" % s2.currency_gained)
	_assert(w.soft_currency == 20, "wallet currency 8 + 12 = 20, got %d" % w.soft_currency)
	_assert(w.has_cosmetic("ember_circlet"), "still owns after re-drop")


# --- 11. NONE-element dungeon (neutral material/shard naming) ----------------
static func _test_none_element_dungeon() -> void:
	print("T11 NONE-element dungeon naming")
	var r := ScriptedRNG.new(); r.push([0.01, 0.99])  # material hit on neutral
	var res := RewardManager.roll_kill_drop("gate_verge_warrens", false, 1.0, [], r, {})
	_assert(res.material_element == RegionData.NONE_ELEMENT, "neutral material element -1")
	_assert(res.material_name == "Wild Sigil", "neutral material 'Wild Sigil', got '%s'" % res.material_name)
	_assert(res.shard_name == "Wild Shard", "neutral shard 'Wild Shard', got '%s'" % res.shard_name)
	_assert(res.currency == 16, "gate_verge_warrens danger_tier 2 -> 16 currency, got %d" % res.currency)


# --- 12. Save/load roundtrip -------------------------------------------------
static func _test_save_load_roundtrip() -> void:
	print("T12 save/load roundtrip")
	var w := PlayerWallet.new()
	w.soft_currency = 123
	w.materials[ElementData.Element.PYRE] = 4
	w.materials[RegionData.NONE_ELEMENT] = 2
	w.hero_shards[ElementData.Element.AQUA] = 7
	w.owned_cosmetics["ember_circlet"] = true
	w.pity_counter = 3
	w.save_progress()

	var w2 := PlayerWallet.new()
	w2.load_progress()
	_assert(w2.soft_currency == 123, "soft currency persisted")
	_assert(w2.get_material(ElementData.Element.PYRE) == 4, "material persisted")
	_assert(w2.get_material(RegionData.NONE_ELEMENT) == 2, "neutral material persisted")
	_assert(w2.get_shard(ElementData.Element.AQUA) == 7, "shard persisted")
	_assert(w2.has_cosmetic("ember_circlet"), "cosmetic persisted")
	_assert(w2.pity_counter == 3, "pity counter persisted")

	w.reset_progress()
	var w3 := PlayerWallet.new()
	w3.load_progress()
	_assert(w3.soft_currency == 0, "reset clears currency")


# --- 13. Statistical rates over many rolls (seeded RNG) ----------------------
static func _test_statistical_rates() -> void:
	print("T13 statistical drop rates (seeded, 3000 rolls)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var n := 3000
	var mat := 0
	var shard := 0
	var cos := 0
	var pity_state := {"counter": 0}
	var pity_forced := 0
	for i in range(n):
		var res := RewardManager.roll_kill_drop("emberhold", false, 1.0, [], rng, pity_state)
		if res.material_count > 0:
			mat += 1
		if res.shard_count > 0:
			shard += 1
		if res.cosmetic_id != "":
			cos += 1
		if res.pity_triggered:
			pity_forced += 1
	var mat_rate := float(mat) / float(n)
	var cos_rate := float(cos) / float(n)
	_assert(abs(mat_rate - 0.35) < 0.05, "material rate ~0.35, got %.3f" % mat_rate)
	_assert(shard == n, "shard 100%% over %d rolls, got %d" % [n, shard])
	_assert(abs(cos_rate - 0.015) < 0.02, "cosmetic rate ~0.015, got %.4f" % cos_rate)
	_assert(pity_forced > 0, "pity should trigger at least once over %d rolls" % n)
