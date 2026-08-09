extends Node

const TipData := preload("res://scripts/systems/tip_data.gd")
const CodexTipsClass = preload("res://scripts/systems/codex_tips.gd")

# =============================================================================
# AETHERWALKER'S CODEX — SYSTEM TEST
#
# Style-A suite (run via _live_count_runner.tscn so autoloads, including
# TutorialManager, are instantiated).
#
# Covers the four required behaviours:
#   1. Each trigger fires its tip EXACTLY ONCE (re-notifying is a no-op).
#   2. The Codex lists ONLY unlocked tips.
#   3. Disabling contextual tips does NOT remove Codex access (unlocks still
#      recorded; get_unlocked_tips still returns them).
#   4. The coverage audit correctly WARNS on a deliberately-uncovered system
#      (CodexUncoveredProbe) by name — i.e. the audit detects gaps.
# =============================================================================

static var _passed: int = 0
static var _failed: int = 0


func _ready() -> void:
	run_all_tests()
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		get_tree().quit(1)
	else:
		get_tree().quit()


static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + msg)


static func run_all_tests() -> void:
	print("=== CHECKPOINT: CODEX SYSTEM TEST ===")
	_test_trigger_fires_tip_exactly_once()
	_test_codex_lists_only_unlocked()
	_test_disable_contextual_keeps_codex_access()
	_test_coverage_audit_warns_on_uncovered()


static func _tm():
	# The TutorialManager autoload is a node at /root/TutorialManager, not an
	# engine singleton, so reach it through the live SceneTree main loop.
	var tree = Engine.get_main_loop()
	if tree == null:
		return null
	return tree.root.get_node_or_null("TutorialManager")


# ---------------------------------------------------------------------------
# 1. Each trigger fires its tip exactly once.
# ---------------------------------------------------------------------------
static func _test_trigger_fires_tip_exactly_once() -> void:
	print("T1 each trigger fires its matching tip exactly once")
	var tm = _tm()
	_assert(tm != null, "TutorialManager autoload is present")
	if tm == null:
		return

	tm.clear_unlocks_for_test()
	var prior: int = tm.get_unlocked_ids().size()

	# A trigger that maps to one tip.
	tm.notify("first_forge_screen_opened")
	tm.notify("first_forge_screen_opened")
	tm.notify("first_forge_screen_opened")
	var after: int = tm.get_unlocked_ids().size()
	_assert(after == prior + 1, "forge trigger unlocked exactly one tip (got %d, expected %d)" % [after - prior, 1])
	_assert(tm.is_unlocked("forge_manager"), "forge_manager tip is unlocked")

	# A trigger that maps to SEVERAL tips (combat start) must unlock each once,
	# and never double-count on repeat.
	var combat_tips: int = 0
	for tip in CodexTipsClass.all_tips():
		if tip.trigger_condition == "first_combat_started":
			combat_tips += 1
	_assert(combat_tips > 1, "first_combat_started maps to multiple tips")
	var before_combat: int = tm.get_unlocked_ids().size()
	tm.notify("first_combat_started")
	tm.notify("first_combat_started")
	var delta: int = tm.get_unlocked_ids().size() - before_combat
	_assert(delta == combat_tips, "combat trigger unlocked %d tips exactly once (got %d)" % [combat_tips, delta])

	# Re-firing an already-unlocked trigger never adds more.
	var after_repeat: int = tm.get_unlocked_ids().size()
	tm.notify("first_combat_started")
	_assert(tm.get_unlocked_ids().size() == after_repeat, "repeated trigger does not re-unlock")
	tm.clear_unlocks_for_test()


# ---------------------------------------------------------------------------
# 2. Codex lists only unlocked tips.
# ---------------------------------------------------------------------------
static func _test_codex_lists_only_unlocked() -> void:
	print("T2 Codex lists only unlocked tips")
	var tm = _tm()
	_assert(tm != null, "TutorialManager present")
	if tm == null:
		return
	tm.clear_unlocks_for_test()

	# Unlock a known subset.
	tm.unlock_by_id("forge_manager")
	tm.unlock_by_id("wardrobe_manager")
	var unlocked: Array[TipData] = tm.get_unlocked_tips()
	_assert(unlocked.size() == 2, "exactly two tips unlocked (got %d)" % unlocked.size())

	# No locked tip id should appear in the unlocked list.
	var all_ids: Array[String] = []
	for tip in CodexTipsClass.all_tips():
		all_ids.append(tip.id)
	var unlocked_ids: Array[String] = tm.get_unlocked_ids()
	for id in all_ids:
		if id != "forge_manager" and id != "wardrobe_manager":
			_assert(not (id in unlocked_ids), "locked tip %s is NOT in unlocked list" % id)

	# Every unlocked tip is a valid, well-formed TipData.
	for tip in unlocked:
		_assert(tip.is_valid(), "unlocked tip %s is valid" % tip.id)
	tm.clear_unlocks_for_test()


# ---------------------------------------------------------------------------
# 3. Disabling contextual tips keeps Codex access.
# ---------------------------------------------------------------------------
static func _test_disable_contextual_keeps_codex_access() -> void:
	print("T3 disabling contextual tips keeps Codex access")
	var tm = _tm()
	_assert(tm != null, "TutorialManager present")
	if tm == null:
		return
	tm.clear_unlocks_for_test()
	tm.set_contextual_tips_enabled(false)
	_assert(tm.contextual_tips_enabled == false, "contextual tips disabled")

	# A trigger still records the unlock even though no banner shows.
	# (first_wardrobe_opened maps to several tips; we only assert that the
	# unlock set grew and the specific wardrobe tip is present.)
	var before: int = tm.get_unlocked_ids().size()
	tm.notify("first_wardrobe_opened")
	_assert(tm.get_unlocked_ids().size() > before, "unlock recorded while contextual tips disabled")
	_assert(tm.is_unlocked("wardrobe_manager"), "wardrobe tip unlocked despite disabled banners")
	# Codex access via get_unlocked_tips is unaffected.
	var unlocked: Array[TipData] = tm.get_unlocked_tips()
	var has_wardrobe := false
	for t in unlocked:
		if t.id == "wardrobe_manager":
			has_wardrobe = true
	_assert(has_wardrobe, "Codex still lists the unlocked wardrobe tip")

	# Re-enabling restores banner behaviour (no crash, unlock still present).
	tm.set_contextual_tips_enabled(true)
	_assert(tm.is_unlocked("wardrobe_manager"), "unlock persists after re-enabling")
	tm.clear_unlocks_for_test()


# ---------------------------------------------------------------------------
# 4. Coverage audit warns on a deliberately-uncovered system by name.
# ---------------------------------------------------------------------------
static func _test_coverage_audit_warns_on_uncovered() -> void:
	print("T4 coverage audit warns on a deliberately-uncovered system")
	var found: Array[String] = _collect_class_names()
	var covered: Array[String] = _collect_covered_systems()
	var missing: Array[String] = []
	for cn in found:
		if not CodexTipsClass.is_player_facing(cn):
			continue
		if not covered.has(cn):
			missing.append(cn)
	_assert("CodexUncoveredProbe" in missing,
		"audit reports deliberate uncovered probe 'CodexUncoveredProbe' by name")
	print("Audit would warn on: %s" % ", ".join(missing))


# ── Mirror of the audit's helpers (kept in sync with test_codex_coverage.gd) ──
static func _collect_class_names() -> Array[String]:
	var dirs := ["res://scripts/systems/", "res://scripts/managers/",
		"res://scripts/entities/", "res://scripts/ui/", "res://scripts/world/"]
	var out: Array[String] = []
	for d in dirs:
		_walk(d, out)
	var dedup: Array[String] = []
	for cn in out:
		if cn != "" and cn not in dedup:
			dedup.append(cn)
	return dedup


static func _walk(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.include_hidden = false
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := dir_path + name
		if dir.current_is_dir():
			_walk(full + "/", out)
		elif name.ends_with(".gd"):
			var cn := _class_name_of(full)
			if cn != "":
				out.append(cn)
		name = dir.get_next()
	dir.list_dir_end()


static func _class_name_of(script_path: String) -> String:
	var f := FileAccess.open(script_path, FileAccess.READ)
	if f == null:
		return ""
	var re := RegEx.new()
	re.compile("^class_name\\s+(\\w+)")
	while not f.eof_reached():
		var line := f.get_line()
		var m := re.search(line)
		if m:
			f.close()
			return m.get_string(1)
	f.close()
	return ""


static func _collect_covered_systems() -> Array[String]:
	var out: Array[String] = []
	for tip in CodexTipsClass.all_tips():
		if tip.covers_system != "":
			out.append(tip.covers_system)
	return out
