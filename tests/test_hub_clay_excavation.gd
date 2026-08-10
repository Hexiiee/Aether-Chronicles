extends SceneTree

## =============================================================================
## STONEWARREN CLAY EXCAVATION — resource-node reward regression test
##
## The hub's Soft Clay Patch interactable (delve within 3.5 m of (-10, 0, 4))
## routes its reward through _excavate_patch(). This suite proves the reward
## lands in the REAL PlayerWallet (250 coins + 3 Terra shards) and fires only
## once. It used to call nonexistent wallet helpers (add_soft_currency /
## add_hero_shards) which SCRIPT-ERRORED at runtime and granted nothing — no
## test covered it, so the bug shipped. This suite is the guard.
##
## Style B (extends SceneTree, --script). Run with --path so the REAL
## GameManager autoload loads; the hub's _get_gm() resolves it and the reward
## lands in its live wallet. (An earlier draft stubbed a duplicate GameManager,
## but the hub always resolves /root/GameManager — the first-registered node —
## so a stub was silently bypassed.)
## =============================================================================

static var _passed := 0
static var _failed := 0

const HUB_SCENE := "res://scenes/world/stonewarren_hub.tscn"
const TERRA := 2


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	# The REAL GameManager autoload is present under --path.
	var gm: Node = root.get_node_or_null("GameManager")
	if gm == null:
		print("  FAIL: GameManager autoload not loaded (run with --path)")
		_failed += 1
		_finish()
		return

	# Mark the gift ceremony done BEFORE instantiating the hub, so _ready()
	# doesn't launch it (it awaits card frames and would stall this suite).
	gm.set_player_flag("stonewarren_ceremony_done", true)

	var hub: Node = (load(HUB_SCENE) as PackedScene).instantiate()
	hub.name = "HubUnderTest"
	root.add_child(hub)
	await process_frame
	await process_frame

	var wallet: RefCounted = gm.get("wallet")

	# Establish a known-clean baseline so this suite is order-independent:
	#  * The wallet file persists to user:// — a previous suite (e.g.
	#    test_unified_save_load) could have left coins / shards behind.
	#  * The unified snapshot (game_state.dat) persists excavated-patch state;
	#    the hub restores it in _ready(), which would make this patch look
	#    already-mined. Clear it so the grant path is exercised fresh.
	if wallet != null and wallet.has_method("reset_progress"):
		wallet.reset_progress()
	if gm.has_method("set_excavated_patch"):
		gm.set_excavated_patch("clay_patch", false)
	if FileAccess.file_exists("user://game_state.dat"):
		DirAccess.remove_absolute("user://game_state.dat")

	var coins0: int = wallet.get("soft_currency")
	var shards0: int = wallet.call("get_shard", TERRA)

	# Drive the REAL interaction poll: stand in the clay patch while delving.
	var prot: Node3D = hub.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D")
	if prot == null:
		print("  FAIL: protagonist missing from hub scene")
		_failed += 1
		_finish()
		return
	prot.global_position = Vector3(-10, 0, 4)
	prot.set("is_delving", true)

	hub.call("_check_interactions")
	_check(wallet.get("soft_currency") == coins0 + 250,
		"excavation grants 250 coins (%d -> %d)" % [coins0, wallet.get("soft_currency")])
	_check(wallet.call("get_shard", TERRA) == shards0 + 3,
		"excavation grants 3 Terra shards (%d -> %d)" % [shards0, wallet.call("get_shard", TERRA)])

	# Idempotence: the poll guard (_excavated_patches) blocks a second grant.
	hub.call("_check_interactions")
	_check(wallet.get("soft_currency") == coins0 + 250,
		"clay patch excavates once (no double grant)")

	_finish()


func _finish() -> void:
	print()
	print("=== TEST SUMMARY ===")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("  %s: %s" % ["PASS" if ok else "FAIL", detail])
