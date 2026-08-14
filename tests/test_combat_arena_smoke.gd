extends SceneTree

## Smoke test for scenes/combat/combat_arena_25d.tscn (Style B: self-running
## via --script). Loads the arena headless and asserts that the CombatUI
## script's @onready node paths all resolve. This guards against the
## regression where CombatUI referenced ../PlayerGrid, ../EnemyGrid,
## ../TopPanel/TurnOrderContainer and ../BottomPanel/EndTurnButton that did
## not exist in the scene, throwing on every load.

const ARENA_SCENE_25D := "res://scenes/combat/combat_arena_25d.tscn"
const ARENA_SCENE_D3 := "res://scenes/combat/combat_arena.tscn"

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== CHECKPOINT: COMBAT ARENA 2.5D SMOKE ===")

	var scene = load(ARENA_SCENE_25D)
	assert_not_null(scene, "combat_arena_25d.tscn loads without error")

	var arena = scene.instantiate()
	get_root().add_child(arena)
	# Let _ready() chains (CombatUI, CombatManager, etc.) fire.
	await create_timer(0.1).timeout

	var ui = arena.get_node_or_null("HUD/CombatUI")
	assert_not_null(ui, "CombatUI node present")

	# The four node paths that previously did not resolve.
	assert_not_null(ui.get_node_or_null("../PlayerGrid"), "CombatUI/../PlayerGrid resolves")
	assert_not_null(ui.get_node_or_null("../EnemyGrid"), "CombatUI/../EnemyGrid resolves")
	assert_not_null(ui.get_node_or_null("../TopPanel/TurnOrderContainer"), "CombatUI/../TopPanel/TurnOrderContainer resolves")
	assert_not_null(ui.get_node_or_null("../BottomPanel/EndTurnButton"), "CombatUI/../BottomPanel/EndTurnButton resolves")

	# The sibling paths that already resolved (regression guard).
	assert_not_null(ui.get_node_or_null("../BottomPanel/LogLabel"), "CombatUI/../BottomPanel/LogLabel resolves")
	assert_not_null(ui.get_node_or_null("../BottomPanel/AutoFightButton"), "CombatUI/../BottomPanel/AutoFightButton resolves")
	# Player-turn prompt banner (HUD/TurnBanner + BannerLabel).
	assert_not_null(ui.get_node_or_null("../TurnBanner"), "CombatUI/../TurnBanner resolves (25d)")
	assert_not_null(ui.get_node_or_null("../TurnBanner/BannerLabel"), "CombatUI/../TurnBanner/BannerLabel resolves (25d)")

	arena.queue_free()
	await _run_d3()


func _run_d3() -> void:
	print("=== CHECKPOINT: COMBAT ARENA D3 SMOKE ===")

	var scene = load(ARENA_SCENE_D3)
	assert_not_null(scene, "combat_arena.tscn (D3/delve) loads without error")

	var arena = scene.instantiate()
	get_root().add_child(arena)
	await create_timer(0.1).timeout

	# In combat_arena.tscn the CombatUI and TurnBanner are parented at the
	# scene root (no HUD node), so the sibling paths resolve one level up.
	var ui = arena.get_node_or_null("CombatUI")
	assert_not_null(ui, "CombatUI node present (D3)")

	assert_not_null(ui.get_node_or_null("../PlayerGrid"), "CombatUI/../PlayerGrid resolves (D3)")
	assert_not_null(ui.get_node_or_null("../EnemyGrid"), "CombatUI/../EnemyGrid resolves (D3)")
	assert_not_null(ui.get_node_or_null("../TopPanel/TurnOrderContainer"), "CombatUI/../TopPanel/TurnOrderContainer resolves (D3)")
	assert_not_null(ui.get_node_or_null("../BottomPanel/EndTurnButton"), "CombatUI/../BottomPanel/EndTurnButton resolves (D3)")
	assert_not_null(ui.get_node_or_null("../BottomPanel/LogLabel"), "CombatUI/../BottomPanel/LogLabel resolves (D3)")
	assert_not_null(ui.get_node_or_null("../BottomPanel/AutoFightButton"), "CombatUI/../BottomPanel/AutoFightButton resolves (D3)")
	# D3 arena parity: the YOUR TURN prompt banner must resolve here too.
	assert_not_null(ui.get_node_or_null("../TurnBanner"), "CombatUI/../TurnBanner resolves (D3)")
	assert_not_null(ui.get_node_or_null("../TurnBanner/BannerLabel"), "CombatUI/../TurnBanner/BannerLabel resolves (D3)")

	arena.queue_free()
	_finish()


func _finish() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	if _failed > 0:
		call_deferred("quit", 1)
	else:
		call_deferred("quit")


func assert_not_null(value, message: String) -> void:
	if value == null:
		_failed += 1
		push_error("ASSERT FAILED: " + message)
	else:
		_passed += 1
