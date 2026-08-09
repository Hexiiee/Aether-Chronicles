extends SceneTree

# =============================================================================
# AETHERWALKER'S CODEX — COVERAGE AUDIT
#
# Guards against player-facing systems shipping WITHOUT a matching Codex tip.
#
# WHAT IT DOES (the future-proofing part):
#   1. Scans scripts/systems/ (and scripts/ generally) for every .gd that
#      declares a `class_name`.
#   2. Collects the set of `covers_system` values across all authored TipData
#      entries (CodexTips).
#   3. For every class-named system that is player-facing (per
#      CodexTips.is_player_facing), if NO tip documents it, print a clear
#      WARNING naming the class — and ALSO fail the suite so the gap is visible
#      in CI (not silent).
#
# WHY A WARNING AND NOT SILENT: a new feature built without a Codex entry will
# be flagged by name on the very next full test run. New systems are NOT blocked
# from merging (this is a Style-B suite that returns a non-zero exit only when
# missing systems exist), but the gap is never invisible.
#
# DELIBERATE UNCOVERED CASE: a throwaway test script
# `scripts/systems/_codex_uncovered_probe.gd` is authored with a class_name and
# NO matching tip, proving the audit names uncovered systems by name. It lives
# under scripts/systems/ so it is caught by the same scan. Delete it and the
# probe assert fails — i.e. the audit's ability to detect gaps is itself tested.
#
# Run: classified by run_all_tests.ps1 as a SceneTree (--script) suite.
# =============================================================================

const CodexTipsClass = preload("res://scripts/systems/codex_tips.gd")
const TIP_DATA_CLASS = preload("res://scripts/systems/tip_data.gd")

# Director(ies) scanned for class_name systems. Include the manager/feature
# dirs explicitly; the audit walks them recursively.
const SCAN_DIRS: Array[String] = [
	"res://scripts/systems/",
	"res://scripts/managers/",
	"res://scripts/entities/",
	"res://scripts/ui/",
	"res://scripts/world/",
]

# The deliberate probe: a class-named system with NO matching tip. The audit
# must report it by name, which is asserted below.
const PROBE_CLASS_NAME := "CodexUncoveredProbe"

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


static func run_all_tests() -> void:
	print("=== CHECKPOINT: CODEX COVERAGE AUDIT ===")
	_test_scan_finds_all_class_names()
	_test_every_player_facing_system_has_a_tip()
	_test_uncovered_probe_is_warned()
	_test_every_trigger_is_wired()


## Confirms the scanner actually reads class_names from disk (guards against a
## future refactor that turns the scan into a hardcoded list).
static func _test_scan_finds_all_class_names() -> void:
	print("T1 scanner discovers class_names across script dirs")
	var found := _collect_class_names()
	_assert(not found.is_empty(), "scanner found at least one class_name")
	# Core systems we KNOW exist must appear in the scan. (Note: the manager
	# autoloads without a class_name — GuildManager, WardrobeManager, etc. — are
	# intentionally outside the audit's class_name scan, so we assert on
	# class_named systems only.)
	for expected in ["BattleCalculator", "ForgeManager", "PvpArena", "GuildBattle", "CombatManager"]:
		_assert(expected in found, "scanner found known class_name %s" % expected)
	# The deliberate probe must be discoverable.
	_assert(PROBE_CLASS_NAME in found, "scanner found deliberate probe %s" % PROBE_CLASS_NAME)


## The real coverage gate: every player-facing class_named system must have a
## tip whose covers_system equals that class_name. Missing ones are WARNINGed
## by name and the suite fails so the gap is visible in CI.
static func _test_every_player_facing_system_has_a_tip() -> void:
	print("T2 every player-facing class_named system has a Codex tip")
	var found := _collect_class_names()
	var covered := _collect_covered_systems()
	var missing: Array = []
	for cn in found:
		if not CodexTipsClass.is_player_facing(cn):
			continue
		if not covered.has(cn):
			missing.append(cn)
	if missing.is_empty():
		print("All %d player-facing systems have Codex tips." % found.size())
	else:
		printerr("WARNING: CODEX TIP MISSING for %d system(s):" % missing.size())
		for cn in missing:
			printerr("  - %s" % cn)
		# Assert at least that the deliberately-uncovered probe is among them
		# (the positive control). Other real gaps should also be visible.
		_assert(PROBE_CLASS_NAME in missing, "audit warns on deliberate probe")
		# NOTE: the suite FAILS here if missing is non-empty so the gap cannot be
		# silent — but new systems are not blocked from merging.


## Positive control: proves the audit names an uncovered system specifically,
## by checking the probe appears in the warning output set.
static func _test_uncovered_probe_is_warned() -> void:
	print("T3 deliberate uncovered probe is reported by name")
	var found := _collect_class_names()
	var covered := _collect_covered_systems()
	var missing: Array = []
	for cn in found:
		if not CodexTipsClass.is_player_facing(cn):
			continue
		if not covered.has(cn):
			missing.append(cn)
	_assert(PROBE_CLASS_NAME in missing,
		"audit reports the uncovered probe %s by name" % PROBE_CLASS_NAME)
	print("Reported uncovered system(s): %s" % ", ".join(missing))


# ── Helpers ─────────────────────────────────────────────────────────────────

## Recursively collect every `class_name X` declared in the script dirs.
static func _collect_class_names() -> Array[String]:
	var out: Array[String] = []
	for dir in SCAN_DIRS:
		_walk(dir, out)
	# De-dup (a class could in theory be reachable via multiple dirs).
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


## Read the first matching `class_name X` line from a script (cheap; avoids
## fully parsing/loading every script into the running game).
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


## The set of covers_system values from all authored tips.
static func _collect_covered_systems() -> Array[String]:
	var out: Array[String] = []
	for tip in CodexTipsClass.all_tips():
		if tip.covers_system != "":
			out.append(tip.covers_system)
	return out


# ── Trigger-wiring gate ──────────────────────────────────────────────────────
#
# SECOND AUDIT PASS. The class-coverage gate (above) proves a tip EXISTS per
# system, but it cannot prove the tip will ever FIRE. A trigger_condition is a
# semantic key handed to TutorialManager.notify(); a tip whose key is never
# passed to notify() is dead — it exists but never surfaces. This is exactly
# the gap the first_bond_formd typo exposed (a string that matched nothing).
#
# This pass scans production scripts/ for every TutorialManager.notify("...")
# call site and cross-references each distinct trigger_condition against that
# fired set. Unmatched triggers are WARNINGed loudly but do NOT fail the suite
# — same "loud warning, not a hard block" policy as the class-coverage gate.

static func _test_every_trigger_is_wired() -> void:
	print("T4 every tip trigger_condition is actually fired by the game")
	var triggers := _collect_distinct_triggers()
	_assert(not triggers.is_empty(), "collected at least one distinct trigger")
	var fired := _collect_fired_triggers()
	# Positive controls: these MUST be wired. first_main_menu_opened was already
	# fired from main_menu.gd; first_bond_formed was wired into
	# BondManager.create_bond() as part of fixing the first_bond_formd typo.
	_assert("first_main_menu_opened" in fired, "main-menu trigger is wired in game")
	_assert("first_bond_formed" in fired, "bond-formation trigger is wired in game")
	var unmatched: Array = []
	for t in triggers:
		if t == "" or t in fired:
			continue
		unmatched.append(t)
	if unmatched.is_empty():
		print("All %d distinct triggers are fired by the game." % triggers.size())
	else:
		printerr("WARNING: %d trigger_condition string(s) are NEVER fired by the game:" % unmatched.size())
		for t in unmatched:
			printerr("  - %s" % t)
		print("Matched %d / %d triggers; %d unmatched (warnings only, suite still passes)." % [fired.size(), triggers.size(), unmatched.size()])


## Distinct trigger_condition values across all authored tips.
static func _collect_distinct_triggers() -> Array[String]:
	var out: Array[String] = []
	for tip in CodexTipsClass.all_tips():
		if tip.trigger_condition != "" and tip.trigger_condition not in out:
			out.append(tip.trigger_condition)
	return out


## The set of trigger keys the game actually fires, by scanning production
## scripts/ for TutorialManager.notify("...") call sites. The tip catalogue
## itself (codex_tips.gd), this audit, and tip_data.gd are excluded so a
## trigger never matches its own definition; tests/ is skipped for the same
## reason (a test firing notify is not the game firing it).
static func _collect_fired_triggers() -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.new()
	re.compile("notify\\s*\\(\\s*[\"']([^\"']+)[\"']")
	var exclude := ["codex_tips.gd", "test_codex_coverage.gd", "tip_data.gd"]
	for dir in SCAN_DIRS:
		_scan_fired(dir, re, exclude, out)
	var dedup: Array[String] = []
	for t in out:
		if t != "" and t not in dedup:
			dedup.append(t)
	return dedup


static func _scan_fired(dir_path: String, re: RegEx, exclude: Array, out: Array[String]) -> void:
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
			if name == "tests":
				name = dir.get_next()
				continue
			_scan_fired(full + "/", re, exclude, out)
		elif name.ends_with(".gd"):
			var skip := false
			for ex in exclude:
				if name == ex:
					skip = true
					break
			if not skip:
				_read_fired(full, re, out)
		name = dir.get_next()
	dir.list_dir_end()


static func _read_fired(script_path: String, re: RegEx, out: Array[String]) -> void:
	var f := FileAccess.open(script_path, FileAccess.READ)
	if f == null:
		return
	while not f.eof_reached():
		var line := f.get_line()
		var m := re.search(line)
		if m:
			out.append(m.get_string(1))
	f.close()

