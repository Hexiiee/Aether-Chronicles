extends SceneTree

## Phase 4 — §14.7 dive-gate "full sync" verification.
##
## Proves the dive gate ↔ Encounter Meter ↔ Vigor ↔ lantern ↔ codex ↔ save
## contract against the REAL delve-demo scene and the REAL GameManager autoload
## (reachable from this deferred entry point):
##
##   - DiveGate starts/ends a dive run (delve stance + meter reset), and the
##     run ends whenever the Aetherling surfaces (manual or exhaustion stand);
##   - eruption → grace locks the gate shut; grace end reopens it;
##   - an exhausted (locked) Vigor pool refuses the dive entirely;
##   - the lantern flame dims with the pool (§14.10 low-vigor guttering) and
##     a skin swap keeps the dim;
##   - dive state (run/depth/fill) rides the GameManager world envelope;
##   - the existing env interactables are untouched:
##   - (DiveGate is a new Node3D, not an Interactable; the env scene's
##     interactable list keeps its exact member count, prompts and positions.)
##
## No rendering required. Run:
##   godot --headless --path <project> --script res://tests/test_dive_gate_sync.gd

const DEMO_SCENE := "res://scenes/world/aetherling_delve_demo.tscn"
const ENV_SCENE := "res://scenes/world/stonewarren_env.tscn"

var _passed := 0
var _failed := 0
var _demo: Node = null
var _gate: DiveGate = null
var _hero: AetherlingProtagonist25D = null


class Flag extends RefCounted:
	var v: bool = false
	var count: int = 0
	func fire() -> void:
		v = true
		count += 1


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Dive Gate Sync: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_tests() -> void:
	print("=== CHECKPOINT DIVE GATE FULL SYNC (Phase 4) ===")
	await _test_gate_resolves_and_starts_run()
	await _test_gate_ends_on_surface()
	await _test_meter_grace_locks_gate()
	await _test_exhaustion_locks_gate()
	await _test_prompt_reflects_sync_state()
	await _test_lantern_dims_with_vigor()
	await _test_lantern_skin_swap_keeps_dim()
	await _test_codex_tips_present()
	await _test_save_fields_roundtrip()
	await _test_interactables_untouched()
	await _cleanup()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _spawn_demo() -> void:
	_demo = load(DEMO_SCENE).instantiate()
	root.add_child(_demo)
	_gate = _demo.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/DiveGate") as DiveGate
	_hero = _demo.get_node_or_null(
		"SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D") as AetherlingProtagonist25D


func _set_vigor(current: float) -> void:
	if _hero != null and _hero.vigor != null:
		_hero.vigor.current = current


# ---------------------------------------------------------------------------
# 1. Gate ↔ meter: a run starts, resets the meter, and syncs to GameManager.
# ---------------------------------------------------------------------------

func _test_gate_resolves_and_starts_run() -> void:
	print("--- Dive Gate resolves, starts a run: delve stance + meter reset ---")
	_spawn_demo()
	await create_timer(0.15).timeout  # protagonist _ready: meter, vigor, lantern

	_assert(_gate != null, "DiveGate node present in the demo world")
	_assert(_gate != null and _gate.protagonist == _hero, "demo handed the gate the protagonist")
	if _gate == null or _hero == null:
		_demo.queue_free()
		return

	_assert(not _gate.run_active, "gate idle before the dive")
	_assert(_gate.can_start_run(), "run can start on a fresh meter + full vigor")
	_assert(_hero.encounter_meter.get_ratio() == 0.0, "meter starts empty")

	var started := Flag.new()
	var ended := Flag.new()
	_gate.run_started.connect(started.fire)
	_gate.run_ended.connect(ended.fire)

	_gate.toggle_run()
	_assert(started.v, "run_started emitted")
	_assert(_gate.run_active, "gate run_active after toggle")
	_assert(_hero.is_delving, "protagonist entered Delve Stance (in the earth)")
	_assert(_hero.encounter_meter.get_ratio() == 0.0, "gate reset the meter (fresh danger gauge)")
	var gm := root.get_node_or_null("GameManager")
	_assert(gm != null and gm.dive_run_active == true, "GameManager.dive_run_active set by the gate")

	# Fill the meter mid-run; the gate prompt follows it (sync both ways).
	# Distance-to-fill is scaled by the meter's live per-meter rate (region
	# danger tier from the save envelope), so derive the metres from the rate
	# instead of hard-coding a distance that could erupt under a hot region.
	var target_fill := 40.0
	_hero.encounter_meter.add_distance(target_fill / _hero.encounter_meter.get_fill_per_meter(), 1.0)
	await create_timer(0.05).timeout
	_assert(_gate.current_prompt().contains("%") or _gate.current_prompt().contains("danger"),
		"gate prompt reflects the live meter ratio")
	_assert(absf(_hero.encounter_meter.get_ratio() - target_fill / 100.0) < 0.02,
		"meter sits at the targeted fill (%d%%)" % int(target_fill))
	_assert(gm != null and absf(gm.encounter_meter_fill - _hero.encounter_meter.get_ratio()) < 0.001,
		"protagonist mirrored meter fill into GameManager")

	# Depth cycles mirror too (dive_depth save sync).
	_hero.cycle_delve_depth()
	_assert(gm != null and gm.dive_depth == _hero.delve_depth, "protagonist mirrored delve depth")

	_assert(not ended.v, "no run_ended yet")
	# End the run before teardown: the gate restores an in-progress run from
	# the GameManager envelope on spawn (save-resume), so a run left active
	# here would leak into the next section's fresh demo.
	_gate.toggle_run()
	_assert(ended.v, "run_ended fired on the toggle")
	_gate.queue_free()
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 2. Surfacing ends the run (manual toggle AND the sync path).
# ---------------------------------------------------------------------------

func _test_gate_ends_on_surface() -> void:
	print("--- Surfacing ends the run; toggle_run ends it from the gate too ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _gate == null or _hero == null:
		_demo.queue_free()
		return

	_gate.toggle_run()
	_assert(_gate.run_active and _hero.is_delving, "run started for the end-path test")

	# Manual Surface (SPACE) while a run is active -> the gate must notice.
	_hero.toggle_delve()
	_assert(not _hero.is_delving, "protagonist surfaced")
	await create_timer(0.05).timeout
	_assert(not _gate.run_active, "gate ended the run the moment the Aetherling surfaced")
	var gm := root.get_node_or_null("GameManager")
	_assert(gm != null and gm.dive_run_active == false, "GameManager dive_run_active cleared on surface")

	# And the gate's own toggle ends it too (run active -> E -> surface).
	_gate.toggle_run()
	_assert(_gate.run_active and _hero.is_delving, "run restarted")
	_gate.toggle_run()
	_assert(not _gate.run_active, "toggle_run ended the run")
	_assert(not _hero.is_delving, "protagonist surfaced via gate toggle")

	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 3. Meter eruption → grace locks the gate; grace end reopens it.
# ---------------------------------------------------------------------------

func _test_meter_grace_locks_gate() -> void:
	print("--- Eruption grace locks the gate shut, then it reopens ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _gate == null or _hero == null:
		_demo.queue_free()
		return
	_gate.toggle_run()
	_assert(_gate.run_active, "run active for grace test")

	# Erupt: fill the meter (default grace 2.5 s is live on this meter).
	var erupted := Flag.new()
	_hero.eruption.connect(func(_d: Dictionary): erupted.fire())
	_hero.encounter_meter.add_distance(200.0, 1.0)
	await create_timer(0.05).timeout
	_assert(erupted.v, "eruption fired mid-run")
	_assert(_gate.current_prompt().contains("grace"), "gate shows the ambush-grace prompt")
	_assert(not _gate.can_start_run() or not _gate.run_active, "gate refuses while grace is up")

	# Eruptions also leave the run live (combat follows, then the loop keeps on).
	_assert(_gate.run_active, "dive run survives the eruption (combat hand-off keeps it)")
	var gm := root.get_node_or_null("GameManager")
	_assert(gm != null and gm.dive_run_active == true, "dive_run_active survives eruption")

	# End the run while grace is still up, then drain the grace window via the
	# documented add_distance(0.0, delta) tick; the gate must reopen.
	_gate.toggle_run()
	_assert(not _gate.run_active, "run ended during grace")
	_hero.encounter_meter.add_distance(0.0, 3.0)  # grace elapses
	await create_timer(0.05).timeout
	_assert(_gate.can_start_run(), "gate reopened after the grace window")

	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 4. Exhausted (locked) Vigor pool refuses the dive.
# ---------------------------------------------------------------------------

func _test_exhaustion_locks_gate() -> void:
	print("--- Exhausted Vigor locks the gate; refill reopens it ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _gate == null or _hero == null or _hero.vigor == null:
		_demo.queue_free()
		return

	# Drain the shared pool to zero mid-drain -> exhaustion lock engages.
	_hero.vigor.current = 0.0
	_hero.vigor.tick(0.1, ["delve"], false)
	_assert(_hero.vigor.is_exhausted(), "pool locked at zero")
	_assert(not _gate.can_start_run(), "gate refuses while the pool is exhaustion-locked")
	_assert(_gate.current_prompt().contains("Ember Vent"), "gate prompts to find an Ember Vent")

	# Vent refill (the ONLY unlock) reopens both the pool and the gate.
	_hero.vigor.refill_full()
	await create_timer(0.05).timeout
	_assert(_gate.can_start_run(), "gate reopened after the pool refilled")
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 5. Prompt/sync-probe line renders the whole contract readably.
# ---------------------------------------------------------------------------

func _test_prompt_reflects_sync_state() -> void:
	print("--- prompt + probe line carry gate/meter/vigor state ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _gate == null or _hero == null:
		_demo.queue_free()
		return

	_gate.toggle_run()
	var line := _gate.sync_probe_line()
	_assert(line.contains("GATE run=true"), "probe shows the run state: " + line)
	_assert(line.contains("meter=0%"), "probe shows the reset meter: " + line)
	_assert(line.contains("vigor="), "probe shows the pool: " + line)

	# Distance gating: far = out of range; at the gate = in range.
	_gate.global_position = _hero.global_position + Vector3(50, 0, 0)
	_assert(not _gate.protagonist_in_range(), "gate out of range when far away")
	_gate.global_position = _hero.global_position + Vector3(1, 0, 0)
	_assert(_gate.protagonist_in_range(), "gate in range at the ring")
	_gate.toggle_run()
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 6. Lantern flame dims with the pool (§14.10).
# ---------------------------------------------------------------------------

func _test_lantern_dims_with_vigor() -> void:
	print("--- lantern flame follows the pool: full burn, then guttering ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _hero == null or _hero.reliquary_lantern == null or _hero.vigor == null:
		_demo.queue_free()
		return
	var lantern := _hero.reliquary_lantern
	# The demo spawns an Ember Vent that fast-refills the shared pool by
	# overlap; its constant trickle would fight the zero-pool asserts below,
	# so the test disables the refill rate for this section.
	_hero.vigor.vent_refill_per_sec = 0.0
	_assert(lantern.light_node != null, "lantern carries its OmniLight3D")
	if lantern.light_node == null:
		_demo.queue_free()
		return

	var baseline: float = lantern.current_skin_data.flame_energy if lantern.current_skin_data != null else 1.8

	# Full pool -> full brightness (ratio >= threshold).
	_hero.vigor.refill_full()
	await create_timer(0.05).timeout
	_assert(lantern._dim_scale == 1.0, "dim_scale 1.0 at full vigor")
	_assert(absf(lantern.light_node.light_energy - baseline) < 0.001,
		"full-vigor light_energy is the skin baseline (%.2f)" % baseline)

	# Inside the low band (e.g. 12.5%) -> scaled down, still above the floor.
	_set_vigor(0.125)
	_hero.vigor.changed.emit(_hero.vigor.current, _hero.vigor.effective_max())
	await create_timer(0.05).timeout
	_assert(lantern._dim_scale < 1.0 and lantern._dim_scale > 0.35,
		"mid-low dim_scale %.2f inside (0.35, 1.0)" % lantern._dim_scale)
	_assert(absf(lantern.light_node.light_energy - baseline * lantern._dim_scale) < 0.001,
		"light_energy scaled by the dim factor")

	# At zero the flame bottoms out at the DIM_FLOOR. The wire is fully
	# synchronous (emit -> _on_vigor_changed -> set_vigor_ratio -> _apply_dim),
	# so assert immediately — awaiting frames lets the protagonist's natural
	# regen tick nudge the pool off zero and fight the floor.
	_set_vigor(0.0)
	_hero.vigor.changed.emit(0.0, _hero.vigor.effective_max())
	_assert(absf(lantern._dim_scale - 0.35) < 0.001, "dim_scale bottoms at DIM_FLOOR (0.35)")
	_assert(absf(lantern.light_node.light_energy - baseline * 0.35) < 0.001,
		"light_energy at 35%% of baseline on an empty pool")
	if lantern._core_mat != null:
		_assert(absf(lantern._core_mat.emission_energy_multiplier - 3.0 * lantern._dim_scale) < 0.001,
			"core shard emission scales with the dim too")

	# Refill restores full brightness (the wire is a single call site).
	_hero.vigor.refill_full()
	_assert(lantern._dim_scale == 1.0, "dim_scale back to 1.0 after refill")
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 7. Skin swaps re-assert the dim instead of snapping to full.
# ---------------------------------------------------------------------------

func _test_lantern_skin_swap_keeps_dim() -> void:
	print("--- a skin swap keeps the low-vigor dim ---")
	_spawn_demo()
	await create_timer(0.15).timeout
	if _hero == null or _hero.reliquary_lantern == null:
		_demo.queue_free()
		return
	var lantern := _hero.reliquary_lantern

	lantern.set_vigor_ratio(0.1)  # deep dim
	var dimmed := lantern._dim_scale
	var before: float = lantern.light_node.light_energy
	_assert(dimmed < 1.0, "lantern dimmed for the swap test")

	lantern.apply_skin_by_id("reliquary_lantern_base")
	_assert(lantern._dim_scale == dimmed, "dim factor survives the skin swap")
	_assert(absf(lantern.light_node.light_energy - before) < 0.001,
		"light_energy stayed dimmed across the swap (no snap to full)")

	lantern.set_vigor_ratio(1.0)
	_assert(lantern._dim_scale == 1.0, "full ratio restores full brightness")
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 8. Codex tips ship for every new/gapped system (catalogue-level check; the
#    trigger-firing side of the contract lives in test_codex_system).
# ---------------------------------------------------------------------------

func _test_codex_tips_present() -> void:
	print("--- codex tips exist for the dive gate, meter, vigor, vents ---")
	var tips = load("res://scripts/systems/codex_tips.gd")
	for tid in ["dive_gate", "encounter_meter", "vigor_pool", "ember_vent", "reliquary_lantern_3d"]:
		_assert(tips.TIPS.has(tid), "tip '%s' exists in the catalogue" % tid)
		if tips.TIPS.has(tid):
			var t = tips.TIPS[tid]
			_assert(t.validation_errors().is_empty(), "tip '%s' validates" % tid)
	_assert(tips.TIPS["dive_gate"].trigger_condition == "first_dive_gate_used",
		"dive_gate tip triggers on first gate use")
	_assert(tips.TIPS["encounter_meter"].trigger_condition == "first_encounter_eruption",
		"encounter_meter tip triggers on first eruption")
	_assert(tips.TIPS["vigor_pool"].trigger_condition == "first_vigor_exhausted",
		"vigor_pool tip triggers on first exhaustion")
	_assert(tips.TIPS["ember_vent"].trigger_condition == "first_ember_vent_refill",
		"ember_vent tip triggers on first vent refill")


# ---------------------------------------------------------------------------
# 9. Save fields round-trip through the real GameManager world envelope, and a
#    freshly-spawned protagonist resumes them.
# ---------------------------------------------------------------------------

func _test_save_fields_roundtrip() -> void:
	print("--- dive fields round-trip the envelope; a new protagonist resumes ---")
	var gm := root.get_node_or_null("GameManager")
	_assert(gm != null, "GameManager autoload reachable")
	if gm == null:
		return

	gm.dive_run_active = true
	gm.dive_depth = 2
	gm.encounter_meter_fill = 0.42
	var path: String = gm.save_game()
	_assert(path != "", "save_game wrote the envelope")
	var loaded: bool = gm.load_game()
	_assert(loaded, "load_game applied the save")
	_assert(gm.dive_run_active == true, "dive_run_active restored")
	_assert(gm.dive_depth == 2, "dive_depth restored")
	_assert(absf(gm.encounter_meter_fill - 0.42) < 0.001, "encounter_meter_fill restored")

	# A protagonist born AFTER the load resumes depth (and fill, only for an
	# in-progress run).
	_spawn_demo()
	await create_timer(0.15).timeout
	if _hero != null:
		_assert(_hero.delve_depth == 2, "protagonist resumed the saved Deep stance")
		if _hero.encounter_meter != null:
			_assert(absf(_hero.encounter_meter.get_ratio() - 0.42) < 0.001,
				"protagonist resumed the saved meter fill (run in progress)")
	_demo.queue_free()
	await create_timer(0.1).timeout


# ---------------------------------------------------------------------------
# 10. Interactables untouched: the env interactable list is byte-identical in
#     membership/prompts/positions, and the DiveGate is NOT an Interactable.
# ---------------------------------------------------------------------------

func _test_interactables_untouched() -> void:
	print("--- existing env interactables unchanged; gate is a new kind of object ---")
	var env_scene = load(ENV_SCENE)
	_assert(env_scene != null, "stonewarren_env.tscn loads")
	if env_scene == null:
		return
	var env = env_scene.instantiate()
	root.add_child(env)
	var int_root = env.get_node_or_null("Interactables")
	_assert(int_root != null, "env scene keeps its Interactables root")

	var found: Dictionary = {}
	if int_root != null:
		for child in int_root.get_children():
			# WildsGateN/S/E/W extend Interactable via wilds_gate.gd, so match
			# the class rather than the exact script path.
			if child is Interactable:
				found[child.name] = {
					"prompt": child.prompt_text,
					"pos": child.position,
				}
	# Hall slot + 4 wilds gates + StrongholdGate + AetherfallGate (the Warden's
	# Hold / §14.8 Stonewarding gate and the Aetherfall Valley SE gate).
	_assert(found.size() == 7, "7 env interactables (Hall slot + 4 wilds gates + StrongholdGate + AetherfallGate), got %d" % found.size())
	_assert(found.has("WarrenHallSlot"), "WarrenHallSlot preserved")
	_assert(found.has("WildsGateN") and found.has("WildsGateS")
		and found.has("WildsGateE") and found.has("WildsGateW"), "all four wilds gates preserved")
	_assert(found.has("StrongholdGate"), "StrongholdGate (Warden's Hold / §14.8) preserved")
	_assert(found.has("AetherfallGate"), "AetherfallGate (Aetherfall Valley SE gate) preserved")
	if found.has("WarrenHallSlot"):
		_assert(found["WarrenHallSlot"]["prompt"] == "[E] Enter the Warren Hall",
			"Warren Hall prompt unchanged")
		_assert(found["WarrenHallSlot"]["pos"].is_equal_approx(Vector3(8.5, 0, -16)),
			"Warren Hall slot still at its reserved position")
	if found.has("WildsGateN"):
		_assert(found["WildsGateN"]["prompt"].contains("Cross into the Hollow Wilds"),
			"north wilds gate prompt unchanged")
	env.queue_free()

	_assert(_gate == null or _gate.get_script().resource_path == "res://scripts/world/dive_gate.gd",
		"DiveGate is its own script, not an Interactable subclass (no hub change)")


# ---------------------------------------------------------------------------
# 11. Cleanup: leave GameManager dive state + envelope deterministic for the
#     suites that run after this one.
# ---------------------------------------------------------------------------

func _cleanup() -> void:
	print("--- cleanup: dive state reset ---")
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.dive_run_active = false
		gm.dive_depth = 0
		gm.encounter_meter_fill = 0.0
		gm.save_game()