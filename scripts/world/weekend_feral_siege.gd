class_name WeekendFeralSiege
extends Control

# =============================================================================
# SECTION 15 — WEEKEND FERAL SIEGE (Part 1: minimal vertical slice scene)
#
# Thin UI layer over WeekendFeralSiege (the pure-logic manager). The 3D stage is
# reused for atmosphere; this slice drives combat through the manager's
# BattleSimulator-backed resolution and reports progress in the HUD. No live
# avatar combat is simulated here yet (that is a later iteration) — the vertical
# slice proves the whole loop: gate → deploy towers → resolve waves → win/lose.
# =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"

## Elements the player can deploy as towers in this slice (core six are enough to
## exercise the matrix; hidden elements gate in later).
const DEPLOYABLE := [
	{"name": "Pyre", "element": ElementData.Element.PYRE},
	{"name": "Aqua", "element": ElementData.Element.AQUA},
	{"name": "Terra", "element": ElementData.Element.TERRA},
	{"name": "Ventus", "element": ElementData.Element.VENTUS},
]

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var wave_label: Label = $HUD/StatusPanel/VBox/WaveLabel
@onready var tower_label: Label = $HUD/StatusPanel/VBox/TowerLabel
@onready var resolve_btn: Button = $HUD/ControlsPanel/VBox/ActionRow/ResolveWaveButton
@onready var clear_btn: Button = $HUD/ControlsPanel/VBox/ActionRow/ClearTowersButton
@onready var result_label: Label = $HUD/ControlsPanel/VBox/ResultLabel
@onready var deploy_row: HBoxContainer = $HUD/ControlsPanel/VBox/DeployRow

var siege: WeekendFeralSiegeLogic

func _ready() -> void:
	for btn in [back_btn, resolve_btn, clear_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)

	# Wire the four deploy buttons to their elements.
	var idx := 0
	for entry in DEPLOYABLE:
		var btn := deploy_row.get_child(idx) as Button
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE
			btn.pressed.connect(_on_deploy_pressed.bind(int(entry["element"])))
		idx += 1

	if resolve_btn:
		resolve_btn.pressed.connect(_on_resolve_pressed)
	if clear_btn:
		clear_btn.pressed.connect(_on_clear_pressed)

	_start_siege()

func _start_siege() -> void:
	siege = WeekendFeralSiegeLogic.new()
	# In production the calendar gate applies; for the slice we always allow entry
	# so the loop is exercisable any day (mirrors other systems' dev override).
	siege.force_active = true
	var hidden := _unlocked_hidden_count()
	var region := _current_region()
	var courage := _courage_ready()
	if not siege.start_siege(hidden, 20260810, region, courage):
		result_label.text = "The Hollow Gate is dormant, or you lack the courage to face the Tide. Sieges open on Saturdays and Sundays."
		_set_controls_enabled(false)
		_refresh_status()
		return
	siege.siege_victory.connect(_on_siege_victory)
	siege.siege_defeat.connect(_on_siege_defeat)
	# Section 16.1 - flight is forbidden during a siege so the tower-defense mode
	# stays grounded, even for a Level-100 player wearing the Freewing Mantle.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("set_freewing_restricted"):
		gm.set_freewing_restricted(true)
	_refresh_status()

func _current_region() -> String:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("world_manager") != null:
		var rid = gm.world_manager.current_region_id
		if rid != null and rid != "":
			return str(rid)
	return "emberhold"

func _courage_ready() -> bool:
	# Section 15.2 - entering the Tide requires Brave Walk (courage). Read the
	# CourageMeter from GameManager when present; default to ready off-window.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("courage_meter") != null:
		var cm = gm.courage_meter
		if cm != null and cm.has_method("is_brave_walk_unlocked"):
			return cm.is_brave_walk_unlocked()
	return true

func _unlocked_hidden_count() -> int:
	var dm := get_node_or_null("/root/DungeonManager")
	if dm != null and dm.has_method("get_unlocked_hidden_count"):
		return dm.get_unlocked_hidden_count()
	return 0

func _on_deploy_pressed(element: int) -> void:
	var slot := siege.deploy_tower(element, _player_level())
	if slot < 0:
		result_label.text = "No tower slot free — clear a tower or win the siege."
	else:
		result_label.text = "Deployed %s tower (#%d)." % [ElementData.get_element_name(element), slot + 1]
	_refresh_status()

func _player_level() -> int:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("wallet") != null:
		# Use a modest default hero level so towers are competitive with ferals.
		return 20
	return 20

func _on_clear_pressed() -> void:
	for i in range(siege.towers_deployed_count() - 1, -1, -1):
		siege.remove_tower(i)
	result_label.text = "Towers cleared."
	_refresh_status()

func _on_resolve_pressed() -> void:
	if siege == null or siege.get_state() != WeekendFeralSiegeLogic.State.ACTIVE:
		return
	if not siege.has_towers():
		result_label.text = "Deploy at least one tower before resolving a wave."
		return
	var res := siege.resolve_next_wave(20260810)
	if res.is_empty():
		return
	if res.get("player_won", false):
		result_label.text = "Wave %d cleared! Ferals remaining: %d" % [res["wave"], res.get("ferals_remaining", 0)]
	else:
		result_label.text = "Wave %d lost — the Tide broke through." % res["wave"]
	_refresh_status()

func _on_siege_victory(_waves: int, rewards: Dictionary) -> void:
	var gm := get_node_or_null("/root/GameManager")
	var coins := int(rewards.get("coins", 0))
	var dust := int(rewards.get("forge_dust", 0))
	var applied := {"hero_shards": 0, "boss_hero_granted": false}
	if gm != null:
		applied = siege.apply_rewards_full(gm.get("wallet"), gm.get("progression"), rewards)
	var shards := int(applied.get("hero_shards", 0))
	var boss_line := ""
	if applied.get("boss_hero_granted", false):
		boss_line = "; NEW hero card: " + str(rewards.get("boss_hero_id", ""))
	elif not str(rewards.get("boss_hero_id", "")).is_empty():
		boss_line = "; boss card dupe -> shards"
	result_label.text = "SIEGE WON! Cleared %d waves — +%d coins, +%d Forge Dust, +%d shards%s" % [
		rewards.get("waves_cleared", 0), coins, dust, shards, boss_line]
	_set_controls_enabled(false)

func _on_siege_defeat(wave: int) -> void:
	result_label.text = "SIEGE LOST at wave %d. The Gate feasts." % wave
	_set_controls_enabled(false)

func _refresh_status() -> void:
	if siege == null:
		return
	wave_label.text = "Wave: %d / %d" % [siege._wave_index, siege.get_waves_total()]
	tower_label.text = "Towers: %d / %d" % [siege.towers_deployed_count(), siege.get_tower_slots()]

func _set_controls_enabled(enabled: bool) -> void:
	if resolve_btn:
		resolve_btn.disabled = not enabled
	if clear_btn:
		clear_btn.disabled = not enabled
	for btn in deploy_row.get_children():
		if btn is Button:
			btn.disabled = not enabled

func _on_back_pressed() -> void:
	# §16.1 — clear the siege flight restriction when leaving the mode.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("set_freewing_restricted"):
		gm.set_freewing_restricted(false)
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	else:
		push_warning("[WeekendFeralSiege] Main menu scene not found: " + MAIN_MENU_SCENE_PATH)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if camera_3d != null:
		# Gentle orbit so the stage feels alive during the siege.
		camera_3d.global_rotation_degrees.y += 4.0 * delta
	# Section 15.1/15.2 - the Tide plays out over ~25 minutes: auto-resolve waves
	# on the cadence so the siege is a real-time defense, not click-through.
	if siege != null and siege.get_state() == WeekendFeralSiegeLogic.State.ACTIVE:
		var res := siege.advance_time(delta)
		if not res.is_empty():
			if res.get("player_won", false):
				result_label.text = "Wave %d cleared by the Tide!" % res["wave"]
			else:
				result_label.text = "Wave %d lost — the Tide broke through." % res["wave"]
		_refresh_status()
