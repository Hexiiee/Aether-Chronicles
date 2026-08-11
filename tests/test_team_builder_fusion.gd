extends SceneTree

# SECTION 17.4 — Shard & Fusion wired into the Team Builder Star-Up tab.
# Tree-free (mirrors test_team_builder_fix): subclasses TeamBuilder and
# overrides the two autoload lookup helpers (_get_pm / _get_wallet) so the
# fusion logic runs without needing the GameManager autoload or a live scene
# tree (which --script mode cannot host). Asserts the Fuse button gating and
# that a press actually fuses a hero and consumes 3 shards.

const TeamBuilderClass := preload("res://scripts/ui/team_builder.gd")
const ProgressionClass := preload("res://scripts/systems/progression_manager.gd")
const WalletClass := preload("res://scripts/systems/player_wallet.gd")

static var _passed: int = 0
static var _failed: int = 0

static func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

# TeamBuilder with its autoload lookups pointed at scripted instances.
class TestTeamBuilder extends TeamBuilder:
	var _t_pm = null
	var _t_wallet = null
	func _get_pm():
		return _t_pm
	func _get_wallet():
		return _t_wallet

func _init():
	_passed = 0
	_failed = 0
	print("=== LIVE TEAM BUILDER FUSION UI (Section 17.4) ===")
	print("\n--- Fuse button gates on shards and fuses on press ---")

	var pm: ProgressionClass = ProgressionClass.new()
	var wallet: WalletClass = WalletClass.new()
	pm.spend_shards_callback = func(element: int, count: int) -> bool: return wallet.spend_shard(element, count)

	# Build the TeamBuilder logic object (no scene/tree needed) and inject the
	# scripted progression + wallet via the overridden lookups.
	var tb = TestTeamBuilder.new()
	tb._t_pm = pm
	tb._t_wallet = wallet

	var hero = load("res://data/heroes/hero_ember.tres") as HeroData
	tb.focused_hero = hero
	var elem: int = int(hero.primary_element)

	# The Star-Up tab's Fuse button + status label (normally built by
	# _setup_detail_view inside the tree); create them here to exercise the
	# same wiring the real scene uses.
	var btn = Button.new()
	btn.name = "FuseButton"
	tb.set("_fuse_button", btn)
	var lbl = Label.new()
	lbl.name = "FuseStatus"
	tb.set("_fuse_status_label", lbl)

	_assert(tb.get("_fuse_button") != null, "Fuse button present")
	_assert(not pm.is_hero_owned(hero.id), "hero not owned before fusion")

	tb._refresh_fuse()   # 0 shards -> button disabled
	_assert(tb.get("_fuse_button").disabled, "Fuse button disabled with 0 shards")

	wallet.hero_shards[elem] = 3
	tb._refresh_fuse()
	_assert(not tb.get("_fuse_button").disabled, "Fuse button enabled with 3 shards")

	tb._on_fuse_pressed()
	_assert(pm.is_hero_owned(hero.id), "hero owned after fuse press")
	_assert(wallet.get_shard(elem) == 0, "3 shards consumed by fusion (got %d)" % wallet.get_shard(elem))
	_assert(tb.get("_fuse_button").disabled, "Fuse button disabled again once owned")

	# Re-press must not double-fuse / double-spend.
	tb._on_fuse_pressed()
	_assert(wallet.get_shard(elem) == 0, "no extra shards spent on owned re-fuse")
	_assert(pm.get_owned_heroes().has(hero.id), "owned hero listed in collection")

	print()
	print("=== TEAM BUILDER FUSION UI SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
