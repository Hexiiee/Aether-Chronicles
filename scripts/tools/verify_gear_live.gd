extends SceneTree

## Live-verification harness for the protagonist equipped-gear visual (slice 1).
##
## Loads the REAL protagonist showcase scene (same AetherlingProtagonist25D
## wiring the running game uses) so the protagonist's _ready fires and builds
## the floating gear primitive from the player-level gear slot. Equips F / A /
## SSS+ and prints the live gear state to prove the correct tier tint shows.
##
## Run: godot --headless --path . --script res://scripts/tools/verify_gear_live.gd

const GearPassiveDataClass := preload("res://scripts/systems/gear_passive_data.gd")
const ProtagonistClass := preload("res://scripts/entities/aetherling_protagonist_25d.gd")

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _verify_live_demo()
	print("\nLIVE GEAR VERIFY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _verify_live_demo() -> void:
	print("=== LIVE: load protagonist showcase (real game scene graph) ===")
	var scene := load("res://scenes/world/aetherling_delve_demo.tscn") as PackedScene
	assert_true(scene != null, "Protagonist showcase scene loads")
	if scene == null:
		return

	# Set the player-level gear BEFORE _ready so the protagonist reads it live.
	var gm = get_root().get_node_or_null("GameManager")
	var pm = gm.progression if gm != null else null
	assert_true(pm != null, "ProgressionManager autoload available in live scene")

	for tier in ["", "F", "A", "SSS+"]:
		if pm != null:
			pm.equip_player_gear(tier)
		var root := scene.instantiate()
		get_root().add_child(root)
		await create_timer(0.4).timeout

		var hero := root.find_child("AetherlingProtagonist25D", true, false) as ProtagonistClass
		assert_true(hero != null, "[%s] protagonist present in live scene" % (tier if tier != "" else "bare"))
		if hero == null:
			root.queue_free()
			continue
		var gv = hero.gear_visual
		assert_true(gv != null, "[%s] floating gear primitive attached" % (tier if tier != "" else "bare"))

		if tier == "":
			assert_true(not gv.visible, "bare: gear primitive HIDDEN (no gear)")
		else:
			assert_true(gv.visible, "[%s] gear primitive VISIBLE when equipped" % tier)
			var expect: Color = GearPassiveDataClass.tier_color(tier)
			var got: Color = gv.get_gear_color()
			var ok := absf(expect.r - got.r) < 0.001 and absf(expect.g - got.g) < 0.001 and absf(expect.b - got.b) < 0.001
			assert_true(ok, "[%s] gear albedo_color == tier_color %s (got %s)" % [tier, expect, got])
			var em: float = GearPassiveDataClass.tier_emission(tier)
			if em > 0.0:
				assert_true(gv._mat.emission_enabled, "[%s] high tier GLOWS (emission on)" % tier)
			else:
				assert_true(not gv._mat.emission_enabled, "[%s] low tier does not glow" % tier)

		root.queue_free()
		await create_timer(0.05).timeout

	if pm != null:
		pm.equip_player_gear("")


func assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: " + msg)
	else:
		_failed += 1
		printerr("  FAIL: " + msg)
