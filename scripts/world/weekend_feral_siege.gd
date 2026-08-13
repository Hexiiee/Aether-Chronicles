class_name WeekendFeralSiege
extends Control

# =============================================================================
# SECTION 15 — WEEKEND FERAL SIEGE (Part 1 + Part 2: live slice + siege field)
#
# Thin UI layer over two pure-logic cores:
#   * WeekendFeralSiegeLogic  — the siege state machine, wave plan, rewards, the
#     real-calendar gate, and (post-fix) per-team-level BattleSimulator resolution.
#   * SiegeField              — the LIVE spatial sim: a 3D lane the ferals march
#     down, hero "towers" placed at real world positions by clicking the ground,
#     towers that actually fire at enemies in range, Elemental Orbs that drop on
#     kills and feed same-element towers XP -> level-up -> an Upgrade Choice.
#
# The 3D stage (World3DStage) is reused; this script raycasts the camera through
# the SubViewport to place towers on the ground and mirrors the SiegeField each
# frame as simple meshes so the Tide *feels* alive.
# =============================================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"
const SIEGE_FIELD_SCRIPT := preload("res://scripts/systems/siege_field.gd")
const SIEGE_SEED := 20260810

## Elements the player can deploy as towers in this slice (core six are enough to
## exercise the matrix; hidden elements gate in later).
const DEPLOYABLE := [
	{"name": "Pyre", "element": ElementData.Element.PYRE},
	{"name": "Aqua", "element": ElementData.Element.AQUA},
	{"name": "Terra", "element": ElementData.Element.TERRA},
	{"name": "Ventus", "element": ElementData.Element.VENTUS},
]

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var stage: Node3D = $SubViewportContainer/SubViewport/World3DStage
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var wave_label: Label = $HUD/StatusPanel/VBox/WaveLabel
@onready var tower_label: Label = $HUD/StatusPanel/VBox/TowerLabel
@onready var resolve_btn: Button = $HUD/ControlsPanel/VBox/ActionRow/ResolveWaveButton
@onready var clear_btn: Button = $HUD/ControlsPanel/VBox/ActionRow/ClearTowersButton
@onready var result_label: Label = $HUD/ControlsPanel/VBox/ResultLabel
@onready var deploy_row: HBoxContainer = $HUD/ControlsPanel/VBox/DeployRow

var siege: WeekendFeralSiegeLogic
var field

## Live 3D render roots / per-entity mesh maps.
var _field_root: Node3D
var _structure_mesh: MeshInstance3D
var _lane_mesh: MeshInstance3D
var _tower_nodes: Dictionary = {}   # slot -> MeshInstance3D
var _enemy_nodes: Dictionary = {}    # enemy id -> MeshInstance3D
var _orb_nodes: Dictionary = {}      # orb id -> MeshInstance3D
var _last_element: int = ElementData.Element.PYRE
var _tower_seq := 0
var _upgrade_popup: Panel
var _upgrade_slot := -1

func _ready() -> void:
	for btn in [back_btn, resolve_btn, clear_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)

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

	_build_field_scene()
	_start_siege()

func _build_field_scene() -> void:
	# The SiegeField is the live sim; build the default lane + defended structure
	# in world space so the 3D view reads as a real defense line.
	field = SIEGE_FIELD_SCRIPT.new()
	field.configure(SIEGE_SEED)
	field.add_lane(Vector3(0, 0.5, 14), Vector3(0, 0.5, -2))
	field.wave_resolved.connect(_on_field_wave_resolved)
	field.upgrade_offered.connect(_on_upgrade_offered)

	_field_root = Node3D.new()
	_field_root.name = "SiegeFieldRoot"
	stage.add_child(_field_root)

	# Lane strip from spawn to the structure.
	_lane_mesh = MeshInstance3D.new()
	_lane_mesh.mesh = BoxMesh.new()
	_lane_mesh.mesh.size = Vector3(3.0, 0.1, 16.0)
	var lane_mat := StandardMaterial3D.new()
	lane_mat.albedo_color = Color(0.35, 0.28, 0.18)
	_lane_mesh.material_override = lane_mat
	_lane_mesh.position = Vector3(0, 0.05, 6.0)
	_field_root.add_child(_lane_mesh)

	# The defended structure (guild house) at the lane end.
	_structure_mesh = MeshInstance3D.new()
	_structure_mesh.mesh = BoxMesh.new()
	_structure_mesh.mesh.size = Vector3(3.0, 3.0, 3.0)
	var str_mat := StandardMaterial3D.new()
	str_mat.albedo_color = Color(0.85, 0.55, 0.22)
	str_mat.emission_enabled = true
	str_mat.emission = Color(0.9, 0.6, 0.2)
	str_mat.emission_energy_multiplier = 1.2
	_structure_mesh.material_override = str_mat
	_structure_mesh.position = Vector3(0, 1.5, -2.0)
	_field_root.add_child(_structure_mesh)

	_build_upgrade_popup()

func _build_upgrade_popup() -> void:
	_upgrade_popup = Panel.new()
	_upgrade_popup.visible = false
	_upgrade_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_upgrade_popup.custom_minimum_size = Vector2(520, 220)
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)
	_upgrade_popup.add_child(vbox)
	var title := Label.new()
	title.text = "LEVEL UP! Choose an upgrade path:"
	vbox.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 1
	vbox.add_child(grid)
	var paths := ["Damage", "Attack Speed", "Range", "Trait Amplification", "Support Conversion"]
	var i := 0
	for p in paths:
		var b := Button.new()
		b.text = p
		b.pressed.connect(_on_upgrade_choice.bind(i))
		grid.add_child(b)
		i += 1
	$HUD.add_child(_upgrade_popup)

func _start_siege() -> void:
	siege = WeekendFeralSiegeLogic.new()
	# In production the calendar gate applies; for the slice we always allow entry
	# so the loop is exercisable any day (mirrors other systems' dev override).
	siege.force_active = true
	var hidden := _unlocked_hidden_count()
	var region := _current_region()
	var courage := _courage_ready()
	if not siege.start_siege(hidden, SIEGE_SEED, region, courage):
		result_label.text = "The Hollow Gate is dormant, or you lack the courage to face the Tide. Sieges open on Saturdays and Sundays."
		_set_controls_enabled(false)
		_refresh_status()
		return
	siege.siege_victory.connect(_on_siege_victory)
	siege.siege_defeat.connect(_on_siege_defeat)
	siege.wave_started.connect(_on_manager_wave_started)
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
	_last_element = element
	# Default placement along the lane so the siege works immediately; the player
	# can also click the 3D view to drop a tower at a precise spot (see input).
	var side := 1.0 if (_tower_seq % 2 == 0) else -1.0
	var z := 8.0 - float(_tower_seq) * 1.5
	var pos := Vector3(side * 3.0, 0.5, clampf(z, -1.0, 12.0))
	_place_tower(element, pos)
	_tower_seq += 1

## Deploy a hero tower into BOTH the manager (for wave resolution/rewards) and the
## live SiegeField (for the spatial sim + orbs/upgrades). Returns the field slot.
func _place_tower(element: int, pos: Vector3) -> int:
	var mslot := siege.deploy_tower(element, _player_level())
	if mslot < 0:
		result_label.text = "No tower slot free — clear a tower or win the siege."
		_refresh_status()
		return -1
	var fslot: int = field.place_tower(element, _player_level(), pos, 0)
	if fslot < 0:
		return -1
	_create_tower_mesh(fslot, element, pos)
	result_label.text = "Deployed %s tower (#%d) at the line." % [ElementData.get_element_name(element), mslot + 1]
	_refresh_status()
	return fslot

func _player_level() -> int:
	# Use a modest default hero level so towers are competitive with ferals.
	return 20

func _on_clear_pressed() -> void:
	for i in range(siege.towers_deployed_count() - 1, -1, -1):
		siege.remove_tower(i)
	# Clear the field towers + their meshes too.
	for slot in _tower_nodes.keys():
		_tower_nodes[slot].queue_free()
	_tower_nodes.clear()
	field.towers.clear()
	_tower_seq = 0
	result_label.text = "Towers cleared."
	_refresh_status()

func _on_resolve_pressed() -> void:
	if siege == null or siege.get_state() != WeekendFeralSiegeLogic.State.ACTIVE:
		return
	if not siege.has_towers():
		result_label.text = "Deploy at least one tower before resolving a wave."
		return
	# The manager's wave resolution drives state/rewards; the SiegeField wave (begun
	# from wave_started) runs the live visuals alongside it.
	var res := siege.resolve_next_wave(SIEGE_SEED)
	if res.is_empty():
		return
	if res.get("player_won", false):
		result_label.text = "Wave %d cleared! Ferals remaining: %d" % [res["wave"], res.get("ferals_remaining", 0)]
	else:
		result_label.text = "Wave %d lost — the Tide broke through." % res["wave"]
	_refresh_status()

func _on_manager_wave_started(wave_index: int, feral_elements: Array) -> void:
	# Mirror the manager's wave into the live field so ferals march the lane.
	var w := siege.generate_feral_wave(wave_index, SIEGE_SEED)
	field.begin_wave(w["elements"], int(w["level"]), 0.6)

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

func _on_field_wave_resolved(_wave_index: int, player_won: bool, leaked: int) -> void:
	# Purely informational — the manager's wave_started/resolution is authoritative.
	pass

func _on_upgrade_offered(slot: int, _new_level: int) -> void:
	_upgrade_slot = slot
	_upgrade_popup.visible = true

func _on_upgrade_choice(path: int) -> void:
	if _upgrade_slot < 0:
		return
	field.choose_upgrade(_upgrade_slot, path)
	_upgrade_slot = -1
	_upgrade_popup.visible = false
	result_label.text = "Upgrade applied: %s." % ["Damage", "Attack Speed", "Range", "Trait Amplification", "Support Conversion"][path]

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
		return
	# Click-to-place: a left click on the 3D stage drops a tower of the last
	# deployed element at the clicked ground point, or collects a nearby orb.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var gp = _ground_point(event)
		if gp == null:
			return
		if _collect_orb_at(gp):
			get_viewport().set_input_as_handled()
			return
		_place_tower(_last_element, gp)
		get_viewport().set_input_as_handled()

func _ground_point(_event: InputEvent = null):
	if camera_3d == null:
		return null
	var vp := camera_3d.get_viewport()
	if vp == null:
		return null
	var mpos := vp.get_mouse_position()
	var rect := vp.get_visible_rect()
	if rect.size.x <= 0 or rect.size.y <= 0:
		return null
	var ndc := Vector2(
		(mpos.x / rect.size.x) * 2.0 - 1.0,
		-((mpos.y / rect.size.y) * 2.0 - 1.0)
	)
	var origin := camera_3d.project_ray_origin(ndc)
	var dir := camera_3d.project_ray_normal(ndc)
	if abs(dir.y) < 0.0001:
		return null
	var t := -origin.y / dir.y
	if t < 0:
		return null
	var p := origin + dir * t
	p.y = 0.5
	return p

# -----------------------------------------------------------------------------
# ORB COLLECTION (§15.7) — click near an orb to feed it to the nearest
# same-element tower (mismatched orbs grant reduced XP, rewarding wave reading).
# -----------------------------------------------------------------------------

func _collect_orb_at(point: Vector3) -> bool:
	var best_orb := -1
	var best_d := 2.5
	var best_element := -1
	for o in field.alive_orbs():
		var d := Vector2(point.x, point.z).distance_to(Vector2(o["pos"].x, o["pos"].z))
		if d < best_d:
			best_d = d
			best_orb = int(o["id"])
			best_element = int(o["element"])
	if best_orb < 0:
		return false
	var slot := -1
	var bd := 9999.0
	for t in field.alive_towers():
		if int(t["element"]) != best_element:
			continue
		var dd := Vector2(point.x, point.z).distance_to(Vector2(t["pos"].x, t["pos"].z))
		if dd < bd:
			bd = dd
			slot = int(t["slot"])
	if slot < 0:
		result_label.text = "No same-element tower nearby to absorb that orb."
		return true
	var xp: float = field.collect_orb(best_orb, slot)
	_refresh_status()
	result_label.text = "Fed Elemental Orb -> +%d XP (level %d)." % [int(xp), int(field.alive_towers()[slot]["level"])]
	return true

# -----------------------------------------------------------------------------
# MESH HELPERS
# -----------------------------------------------------------------------------

func _element_color(element: int) -> Color:
	match int(element):
		ElementData.Element.PYRE: return Color(0.95, 0.35, 0.15)
		ElementData.Element.AQUA: return Color(0.2, 0.6, 0.95)
		ElementData.Element.TERRA: return Color(0.6, 0.45, 0.25)
		ElementData.Element.VENTUS: return Color(0.55, 0.9, 0.5)
		ElementData.Element.FULMEN: return Color(0.95, 0.85, 0.2)
		ElementData.Element.LUX: return Color(1.0, 0.95, 0.6)
		ElementData.Element.UMBRA: return Color(0.5, 0.25, 0.7)
		ElementData.Element.GLACIES: return Color(0.5, 0.85, 0.95)
		ElementData.Element.SONA: return Color(0.95, 0.6, 0.8)
		ElementData.Element.AETHER: return Color(0.6, 0.4, 0.9)
	return Color(0.8, 0.8, 0.8)

func _create_tower_mesh(slot: int, element: int, pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = CylinderMesh.new()
	m.mesh.top_radius = 0.4
	m.mesh.bottom_radius = 0.5
	m.mesh.height = 1.6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _element_color(element)
	mat.emission_enabled = true
	mat.emission = _element_color(element)
	mat.emission_energy_multiplier = 0.6
	m.material_override = mat
	m.position = pos
	_field_root.add_child(m)
	_tower_nodes[slot] = m

func _create_enemy_mesh(e: Dictionary) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(0.8, 0.8, 0.8)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _element_color(int(e["element"]))
	m.material_override = mat
	_field_root.add_child(m)
	return m

func _create_orb_mesh(o: Dictionary) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = SphereMesh.new()
	m.mesh.radius = 0.35
	m.mesh.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _element_color(int(o["element"]))
	mat.emission_enabled = true
	mat.emission = _element_color(int(o["element"]))
	mat.emission_energy_multiplier = 2.0
	m.material_override = mat
	_field_root.add_child(m)
	return m

# -----------------------------------------------------------------------------
# PER-FRAME: orbit for atmosphere + step the live field + sync meshes
# -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if camera_3d != null:
		# Gentle orbit so the stage feels alive during the siege.
		camera_3d.global_rotation_degrees.y += 4.0 * delta

	if siege != null and siege.get_state() == WeekendFeralSiegeLogic.State.ACTIVE:
		siege.advance_time(delta)

	if field != null and field.is_wave_active():
		field.step(delta)
		_sync_field_visuals()

	_refresh_status()

func _sync_field_visuals() -> void:
	# Enemies: create-on-spawn, move, free-on-death.
	var seen := {}
	for e in field.alive_enemies():
		seen[int(e["id"])] = true
		if not _enemy_nodes.has(int(e["id"])):
			_enemy_nodes[int(e["id"])] = _create_enemy_mesh(e)
		_enemy_nodes[int(e["id"])].position = field.enemy_world_pos(e)
	for id in _enemy_nodes.keys():
		if not seen.has(id):
			_enemy_nodes[id].queue_free()
			_enemy_nodes.erase(id)
	# Orbs: create-on-drop, free-on-collect.
	var oseen := {}
	for o in field.alive_orbs():
		oseen[int(o["id"])] = true
		if not _orb_nodes.has(int(o["id"])):
			_orb_nodes[int(o["id"])] = _create_orb_mesh(o)
		_orb_nodes[int(o["id"])].position = o["pos"]
	for id in _orb_nodes.keys():
		if not oseen.has(id):
			_orb_nodes[id].queue_free()
			_orb_nodes.erase(id)
	# Structure tint reflects remaining HP.
	if _structure_mesh != null and _structure_mesh.material_override != null:
		var frac := clampf(field.structure_hp / field.structure_max, 0.0, 1.0)
		_structure_mesh.material_override.albedo_color = Color(0.85 * frac + 0.15, 0.55 * frac, 0.22 * frac)
