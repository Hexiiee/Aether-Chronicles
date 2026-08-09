extends Node

const TipData := preload("res://scripts/systems/tip_data.gd")
const CodexTips := preload("res://scripts/systems/codex_tips.gd")

# =============================================================================
# AETHERWALKER'S CODEX — TutorialManager (Autoload)
#
# Watches for player-state triggers and, the FIRST time each fires, surfaces a
# small, non-blocking, skippable contextual tip (a coach-mark/banner). The tip
# is tied to PLAYER STATE, never a timer. Once shown, the tip id is permanently
# marked "unlocked" in the player's save data, and the same tip never appears
# again.
#
# DESIGN CONTRACTS:
#   * Non-blocking: the banner is added to the current scene with
#     mouse_filter = IGNORE so it never steals input. It auto-dismisses.
#   * Once-only: unlocked set persisted to user://codex_unlocked.save.
#   * Settings toggle: if contextual tips are disabled
#     (contextual_tips_enabled == false), notify() still records the unlock
#     (so the Codex entry exists) but shows NO banner. The Codex itself is
#     always available regardless of this toggle.
#   * The full Codex list (unlocked tips) is reachable from the main menu at
#     all times via CodexUI.
# =============================================================================

const SAVE_PATH := "user://codex_unlocked.save"

# Set false to suppress contextual banners for experienced players. The Codex
# menu stays available. Persisted by SettingsMenuUI-style toggle via
# set_contextual_tips_enabled().
var contextual_tips_enabled: bool = true

# Persisted set of unlocked tip ids.
var _unlocked: Dictionary = {}

# The banner scene path. Kept as a const so the coverage/test story is obvious;
# if the scene is missing, notify() degrades to unlock-only (no crash), which
# keeps headless tests safe.
const BANNER_SCENE := "res://scenes/ui/codex_tip_banner.tscn"

signal tip_shown(tip: TipData)
signal tip_unlocked(tip_id: String)

func _ready() -> void:
	_load_unlocked()


# ── Trigger entry point ────────────────────────────────────────────────────────

## Call this when a player-state trigger condition is met. `trigger_key` must
## match a TipData.trigger_condition in the CodexTips catalogue. The first time
## a tip with that trigger fires, the matching tip is unlocked (and, if
## contextual tips are enabled, shown as a banner). Subsequent calls are no-ops.
##
## A trigger may map to several tips (e.g. combat start → several). All matching,
## not-yet-unlocked tips are unlocked; only their FIRST-ever appearance shows a
## banner.
func notify(trigger_key: String) -> void:
	if trigger_key == "" or trigger_key == null:
		return
	var matched := _tips_for_trigger(trigger_key)
	for tip in matched:
		if _unlocked.has(tip.id):
			continue
		_unlock(tip)
		if contextual_tips_enabled:
			_show_banner(tip)
		else:
			# Still emit so tests / UI can observe the unlock even when silent.
			tip_unlocked.emit(tip.id)


## Direct unlock by tip id (used by the Codex when an entry is discovered via a
## non-trigger path, e.g. coverage tooling). Safe no-op if already unlocked.
func unlock_by_id(tip_id: String) -> void:
	var tip := CodexTips.get_tip(_key_for_id(tip_id))
	if tip == null:
		if not _unlocked.has(tip_id):
			_unlock_id_only(tip_id)
		return
	if _unlocked.has(tip.id):
		return
	_unlock(tip)


## Returns the set of tip ids the player has unlocked.
func get_unlocked_ids() -> Array[String]:
	var out: Array[String] = []
	for id in _unlocked.keys():
		out.append(id)
	return out


## The unlocked TipData entries, for the Codex UI list.
func get_unlocked_tips() -> Array[TipData]:
	var out: Array[TipData] = []
	for id in _unlocked.keys():
		var tip := _tip_by_id(id)
		if tip != null:
			out.append(tip)
	return out


func is_unlocked(tip_id: String) -> bool:
	return _unlocked.has(tip_id)


func set_contextual_tips_enabled(enabled: bool) -> void:
	contextual_tips_enabled = enabled
	_save_unlocked()


## Test helper: wipe the unlocked set (and its save file) so a suite can start
## from a clean state. Not used in production UI.
func clear_unlocks_for_test() -> void:
	_unlocked.clear()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


# ── Internal ────────────────────────────────────────────────────────────────────

func _tips_for_trigger(trigger_key: String) -> Array[TipData]:
	var out: Array[TipData] = []
	for tip in CodexTips.all_tips():
		if tip.trigger_condition == trigger_key:
			out.append(tip)
	return out


func _key_for_id(tip_id: String) -> String:
	# TipData ids are the catalogue keys; get_tip() accepts the key.
	return tip_id


func _tip_by_id(tip_id: String) -> TipData:
	return CodexTips.get_tip(tip_id)


func _unlock(tip: TipData) -> void:
	_unlock_id_only(tip.id)


func _unlock_id_only(tip_id: String) -> void:
	if _unlocked.has(tip_id):
		return
	_unlocked[tip_id] = true
	_save_unlocked()
	tip_unlocked.emit(tip_id)


func _show_banner(tip: TipData) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	if not ResourceLoader.exists(BANNER_SCENE):
		# Degrade gracefully: no banner asset, but the unlock is recorded.
		return
	var banner := load(BANNER_SCENE)
	if banner == null:
		return
	var inst = banner.instantiate()
	if inst == null:
		return
	# Ensure the banner never blocks input and floats above HUD.
	inst.mouse_filter = Control.MOUSE_FILTER_IGNORE if inst is Control else 0
	if inst.has_method("set_tip"):
		inst.set_tip(tip)
	var root := tree.current_scene
	if root == null:
		root = tree.root
	root.add_child(inst)
	tip_shown.emit(tip)


func _save_unlocked() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_var({"unlocked": _unlocked, "contextual": contextual_tips_enabled})
	file.close()


func _load_unlocked() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var data = file.get_var()
	file.close()
	if data is Dictionary:
		var u = data.get("unlocked", {})
		if u is Dictionary:
			_unlocked = u
		# Restore the toggle if it was persisted (do not clobber a fresh default
		# when the file predates persistence of the flag).
		if data.has("contextual"):
			contextual_tips_enabled = bool(data["contextual"])
