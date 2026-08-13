extends SceneTree

## "First Roamer" quest (2026-08-11 L2 slice) end-to-end verification.
##
## Drives the REAL Warden's Hold interior scene (wardens_hold_interior.tscn -
## Warden Cinder now lives INSIDE the Stone Stronghold as the quest hub) + the
## REAL GameManager/TutorialManager autoloads: hook -> accept -> (simulated
## roamer victory) -> report-back -> reward, plus the state machine guard rails
## (no victory without accept, no completion outside the Hollow Wilds, no
## double reward).
##
## The quest's own code paths are the same ones the player uses:
##   - wardens_hold_interior.interact_elder_now() / accept_first_roamer_quest()
##   - feral_roamer._report_quest_victory(result) (called by _on_combat_ended)
##   - stonewarren_elder.greeting() (state-aware)
##
## The test saves/restores the real save files (world envelope, wallet, codex
## unlocks) so a run never pollutes the player's actual progress.
##
## Run: godot --headless --path <project> --script res://tests/test_first_quest.gd

const INTERIOR_SCENE := "res://scenes/world/wardens_hold_interior.tscn"
const CEREMONY_FLAG := "stonewarren_ceremony_done"
const QUEST_TIP_ID := "stonewarren_first_roamer"
const SAVE_FILES: Array[String] = [
	"user://game_state.dat",
	"user://player_wallet.save",
	"user://codex_unlocked.save",
]

var _passed := 0
var _failed := 0
var _backups: Dictionary = {}


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== First Roamer Quest: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _tut() -> Node:
	return root.get_node_or_null("TutorialManager")


func _backup_saves() -> void:
	_backups.clear()
	for p in SAVE_FILES:
		if FileAccess.file_exists(p):
			_backups[p] = FileAccess.get_file_as_bytes(p)


func _restore_saves() -> void:
	for p in SAVE_FILES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		if _backups.has(p):
			var f := FileAccess.open(p, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_backups[p])
				f.close()
	_backups.clear()


func _run_tests() -> void:
	print("=== CHECKPOINT FIRST ROAMER QUEST (L2) ===")
	_backup_saves()
	await _test_state_machine_guards()
	await _test_interior_hook_accept_and_report()
	_restore_saves()
	_finish()


## 1. The quest's guard rails, on the real GameManager + a bare FeralRoamer.
func _test_state_machine_guards() -> void:
	var gm := _gm()
	_assert(gm != null, "GameManager autoload present")
	_assert(_tut() != null, "TutorialManager autoload present")
	var roamer := preload("res://scripts/world/feral_roamer.gd").new()
	_assert(roamer != null, "FeralRoamer script instantiates")
	# In-tree like the real scenes (orphan nodes cannot resolve /root paths).
	root.add_child(roamer)
	await create_timer(0.05).timeout
	if gm == null:
		return

	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false)
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false)
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, false)

	# A win before the quest is accepted must NOT complete it.
	roamer._report_quest_victory("victory")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false) == false,
		"victory before accept does not complete the quest")

	# A loss must never complete it either.
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, true)
	roamer._report_quest_victory("defeat")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false) == false,
		"defeat does not complete the quest")

	# A win in another region (roamers also spawn in ash_reaches/root_fen) must
	# not complete the Hollow Wilds quest.
	roamer._battle_region_id = "ash_reaches"
	roamer._report_quest_victory("victory")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false) == false,
		"a victory outside the Hollow Wilds does not complete the quest")

	# The real path: accepted + Hollow Wilds + victory -> done + codex tip.
	roamer._battle_region_id = "hollow_wilds"
	roamer._report_quest_victory("victory")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false) == true,
		"accepted quest completes on a Hollow Wilds victory")
	_assert(_tut() != null and _tut().is_unlocked(QUEST_TIP_ID),
		"quest codex tip unlocks on victory")
	roamer.queue_free()
	await create_timer(0.05).timeout


## 2. Scene-level: interior -> hook -> accept -> report-back -> reward (clay precedent).
func _test_interior_hook_accept_and_report() -> void:
	var gm := _gm()
	gm.set_player_flag(CEREMONY_FLAG, true)
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false)
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false)
	gm.set_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, false)

	var interior = load(INTERIOR_SCENE).instantiate()
	root.add_child(interior)
	await create_timer(0.2).timeout
	var elder: Node = interior.get_node_or_null("SubViewportContainer/SubViewport/World3DStage/StonewarrenElder")
	_assert(elder != null, "interior scene carries the StonewarrenElder")
	if elder == null:
		return

	# Hook: pre-accept greeting points at the Hollow Wilds and offers the task.
	_assert(elder.greeting().contains("roamer"), "pre-accept greeting hooks the quest")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false) == false,
		"quest not accepted yet")

	# Accept (public API, same path as the accept button).
	interior.accept_first_roamer_quest()
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_ACCEPTED, false) == true,
		"accept sets the accepted flag")
	_assert(elder.greeting().contains("north gate"), "accepted greeting tracks progress")

	# Simulate the win (the roamer's own hook, as _on_combat_ended would call it).
	var roamer := preload("res://scripts/world/feral_roamer.gd").new()
	root.add_child(roamer)
	await create_timer(0.05).timeout
	roamer._report_quest_victory("victory")
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_DONE, false) == true,
		"simulated wilds victory marks the objective done")

	# Report-back: wallet snapshot -> interact -> reward granted exactly once.
	var coins_before: int = gm.wallet.soft_currency
	var terra_before: int = gm.wallet.get_shard(ElementData.Element.TERRA)
	interior.interact_elder_now()
	_assert(gm.get_player_flag(StonewarrenElder.QUEST_FLAG_REWARDED, false) == true,
		"report-back marks the quest rewarded")
	_assert(gm.wallet.soft_currency - coins_before == 250,
		"reward grants 250 coins (got %d)" % (gm.wallet.soft_currency - coins_before))
	_assert(gm.wallet.get_shard(ElementData.Element.TERRA) - terra_before == 3,
		"reward grants 3 Terra Shards (got %d)" % (gm.wallet.get_shard(ElementData.Element.TERRA) - terra_before))
	var label: Label = interior.get_node_or_null("HUD/DialoguePanel/DialogueLabel")
	_assert(label != null and label.text.contains("Stonewarding"),
		"success dialogue foreshadows the Stonewarding questline")

	# Idempotency: a second report-back must not double-pay.
	interior.interact_elder_now()
	_assert(gm.wallet.soft_currency - coins_before == 250,
		"no double reward on repeat report-back")

	# Close the success dialogue timer and the scene.
	interior.queue_free()
	roamer.queue_free()
	await create_timer(0.1).timeout
