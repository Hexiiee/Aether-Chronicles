extends SceneTree

## Unit test for the post-battle CombatResultScreen overlay.

const CombatResultScreenClass := preload("res://scripts/ui/combat_result_screen.gd")

static var _passed: int = 0
static var _failed: int = 0

func _init() -> void:
	_run()

func _run() -> void:
	print("\n-- Testing CombatResultScreen --")
	var screen = CombatResultScreenClass.new()
	self.root.add_child(screen)
	# @onready nodes init on _ready, which needs a processed frame under --script.
	if not screen.is_node_ready():
		await self.process_frame
		await self.process_frame

	screen.setup("victory", "Enemy defeated - rewards granted.")
	assert_eq(screen._title.text, "VICTORY", "setup('victory') shows VICTORY")
	assert_eq(screen._subtitle.text, "Enemy defeated - rewards granted.", "victory subtitle correct")

	screen.setup("defeat", "Custom line")
	assert_eq(screen._title.text, "DEFEAT", "setup('defeat') shows DEFEAT")
	assert_eq(screen._subtitle.text, "Custom line", "defeat subtitle set from arg")

	var fired := [false]
	screen.return_requested.connect(func(): fired[0] = true)
	screen.return_requested.emit()
	print("DBG direct emit -> fired=", fired[0], " conns=", screen.return_requested.get_connections().size())
	assert_true(fired[0], "Return signal fires on direct emit")
	fired[0] = false
	screen._on_button_pressed()
	print("DBG after handler -> fired=", fired[0])
	assert_true(fired[0], "Return button emits return_requested")

	screen.queue_free()
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

static func assert_eq(a, b, msg: String) -> void:
	if a == b:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		print("  [FAIL] %s (expected %s, got %s)" % [msg, str(b), str(a)])

static func assert_true(c: bool, msg: String) -> void:
	if c:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		print("  [FAIL] %s" % msg)
