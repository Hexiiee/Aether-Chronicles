class_name AetherlingDelveDemo
extends Control

## Interactive 2.5D Demo Scene showcasing the Aetherling Moplet Protagonist
## moving through a 3D environment and burrowing in Delve Stance with dirt trails.

const MAIN_MENU_SCENE_PATH := "res://scenes/main.tscn"

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/World3DStage/Camera3D
@onready var protagonist: AetherlingProtagonist25D = $SubViewportContainer/SubViewport/World3DStage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var gender_male_btn: Button = $HUD/ControlsPanel/HBoxContainer/MaleBtn
@onready var gender_female_btn: Button = $HUD/ControlsPanel/HBoxContainer/FemaleBtn
@onready var delve_btn: Button = $HUD/ControlsPanel/HBoxContainer/DelveBtn
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var encounter_bar: ProgressBar = $HUD/EncounterPanel/VBox/EncounterBar
@onready var encounter_label: Label = $HUD/EncounterPanel/VBox/EncounterLabel
@onready var grace_label: Label = $HUD/EncounterPanel/VBox/GraceLabel
@onready var context_label: Label = $HUD/EncounterPanel/VBox/ContextLabel
@onready var depth_btn: Button = $HUD/ControlsPanel/HBoxContainer/DepthBtn
@onready var vigor_bar: VigorBar = $HUD/VigorBar
@onready var dive_gate: DiveGate = $SubViewportContainer/SubViewport/World3DStage/DiveGate
@onready var gate_label: Label = $HUD/EncounterPanel/VBox/GateLabel

const COMBAT_ARENA_SCENE_PATH := "res://scenes/combat/combat_arena.tscn"

var _in_combat := false
var _active_arena: Node = null

# Phase 1 — Dig gauge + Brick/Floor HUD (created at runtime; no .tscn edit).
var _dig_bar: ProgressBar = null
var _dig_label: Label = null
var _brick_label: Label = null

# §14.2 — Courage HUD + Brave Walk toggle (built at runtime; no .tscn edit).
var _courage_bar: ProgressBar = null
var _courage_label: Label = null
var _brave_btn: Button = null

# Delve visual layer: earthy screen-edge vignette (fades in while burrowing).
var _delve_vignette: ColorRect = null

# Dive-destination chooser: cycles the DiveGate's destination_scene between the
# two generated delve biomes (none -> grassland -> snow). Defaults to NONE so
# the dive stays in-world (the pre-biome contract); picking a destination sends
# the run into that biome scene (sink-in entrance there).
const DIVE_DEST_GRASSLAND := "res://scenes/world/delve_grassland.tscn"
const DIVE_DEST_SNOW := "res://scenes/world/delve_snow.tscn"
var _dest_btn: Button = null
var _dest_label: Label = null
var _dest_index: int = 0

func _ready() -> void:
	# Buttons live under layout containers in the demo scene. Make them
	# non-focusable so pressing SPACE (the delve key) while one is focused does
	# NOT also fire its "ui_accept" -> double-toggle the stance. (deliverable 8)
	for btn in [back_btn, gender_male_btn, gender_female_btn, delve_btn, depth_btn]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)
	if gender_male_btn:
		gender_male_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.MALE))
	if gender_female_btn:
		gender_female_btn.pressed.connect(func(): _select_gender(AetherlingProtagonist25D.Gender.FEMALE))
	if delve_btn:
		delve_btn.pressed.connect(_on_delve_toggle)
	if depth_btn:
		depth_btn.pressed.connect(_on_depth_cycle)

	if protagonist:
		protagonist.stance_changed.connect(_on_stance_changed)
		protagonist.gender_changed.connect(_on_gender_changed)
		protagonist.eruption.connect(_on_eruption)
		protagonist.encounter_meter_changed.connect(_on_meter_changed)
		protagonist.delve_depth_changed.connect(_on_depth_changed)
		# Phase 1 — Delve Vigor: exhaustion lock is vent-only, so clearly
		# signpost it (and the vent itself) when the pool locks.
		protagonist.vigor_exhausted.connect(func():
			_grace_note("Vigor exhausted — run to the Ember Vent to delve again!"))
		protagonist.vigor_refilled.connect(func():
			_grace_note("Ember Vent refilled your Vigor — delve away!"))
		protagonist.slipped_off_wall.connect(func():
			_grace_note("Vigor ran dry mid-climb — you slipped off the wall!"))
		protagonist.delve_blocked.connect(func():
			_grace_note("Too exhausted to delve — find an Ember Vent first."))
		protagonist.delve_region_denied.connect(func():
			_grace_note("This is a safe land — delve only in the Guild world or the hostile wilds."))
		# §14.2 — Courage + Brave Walk HUD wiring.
		protagonist.courage_changed.connect(_on_courage_changed)
		protagonist.brave_walk_changed.connect(_on_brave_walk_changed)
		protagonist.courage_depleted.connect(func():
			_grace_note("Out of Courage — forced back into Delve Stance (fear-stagger)!"))
		# §14.6 Delve Verbs — surface each verb's moment in the HUD.
		protagonist.periscope_changed.connect(func(p: bool):
			_grace_note("Periscope Peek — scouting, no encounter fill." if p else "Periscope down."))
		protagonist.dive_dash_used.connect(func(_b: float):
			_grace_note("Dive-Dash! Burst of speed — the Encounter Meter spiked."))
		protagonist.burrow_ambush_used.connect(func(_fs: bool):
			_grace_note("Burrow Ambush! Erupting beneath the feral — first strike!"))
		protagonist.hold_breath_changed.connect(func(h: bool):
			_grace_note("Holding Breath — freezing to let the feral pass." if h else "Breath released."))
		protagonist.feral_passed.connect(func():
			_grace_note("The hunting feral slipped right by — safe."))
		protagonist.mound_bait_dropped.connect(func(r: int):
			_grace_note("Mound Bait dropped — a decoy trail pulls the patrol away (%d left)." % r))

	# Bind the HUD Vigor bar to the protagonist's shared pool (resolved during
	# the child's _ready, so it is available here).
	if protagonist != null and protagonist.vigor != null and vigor_bar != null:
		vigor_bar.bind_pool(protagonist.vigor)

	# §14.2 — Courage HUD bar + Brave Walk button (runtime, no .tscn edit).
	_build_courage_hud()

	# Delve visual layer: an earthy screen-edge vignette (shader) that fades in
	# while burrowing, reinforcing "underground" instead of normal-space travel.
	# Built at runtime so no .tscn edit is required.
	_build_delve_vignette()

	# Phase 4 — Dive Gate sync: hand the gate the protagonist (it drives the
	# Aetherling through the public API only) and mirror its live prompt into
	# the HUD. Interact input is handled here, NOT in the gate: the gate lives
	# inside the demo SubViewport, whose input is forwarded to this Control.
	if dive_gate != null:
		dive_gate.set_protagonist(protagonist)
		if gate_label != null:
			dive_gate.prompt_changed.connect(func(text: String):
				if gate_label != null:
					gate_label.text = text)

	# Phase 1 — Dig gauge HUD: a bottom-left panel showing the Dig gauge fill
	# and live Brick / Floor-piece counts from the PlayerWallet.
	_build_dig_hud()

	# Delve-biome destination chooser: bottom-centre cycle button.
	_build_destination_hud()

	# §14.6 Delve Verbs: runtime buttons (no .tscn edit) so the demo is playable.
	_build_verbs_hud()

	update_status()
	_on_meter_changed(0.0)
	_update_context_label()

## Cycle the DiveGate's destination (none -> grassland -> snow -> none). The
## chooser is purely opt-in: default stays none so the dive remains in-world
## until the player picks a biome.
func _cycle_dive_destination() -> void:
	_dest_index = (_dest_index + 1) % 3
	var dest := ""
	var name_str := "None (in-world dive)"
	match _dest_index:
		1:
			dest = DIVE_DEST_GRASSLAND
			name_str = "Grassland Delve"
		2:
			dest = DIVE_DEST_SNOW
			name_str = "Snow Delve"
	if dive_gate != null:
		dive_gate.destination_scene = dest
	if _dest_label != null:
		_dest_label.text = "Dive Destination: %s" % name_str
	update_status()


## Runtime destination-chooser HUD (same runtime pattern as the dig/courage
## panels; no .tscn edit).
func _build_destination_hud() -> void:
	var panel := VBoxContainer.new()
	panel.name = "DestinationPanel"
	panel.anchors_preset = Control.PRESET_CENTER_BOTTOM
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -120
	panel.offset_bottom = -70
	panel.alignment = BoxContainer.ALIGNMENT_CENTER

	_dest_label = Label.new()
	_dest_label.name = "DestLabel"
	_dest_label.text = "Dive Destination: None (in-world dive)"
	_dest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_dest_label)

	_dest_btn = Button.new()
	_dest_btn.name = "DestBtn"
	_dest_btn.text = "Cycle Dive Destination (T)"
	_dest_btn.focus_mode = Control.FOCUS_NONE
	_dest_btn.pressed.connect(_cycle_dive_destination)
	panel.add_child(_dest_btn)

	if has_node("HUD"):
		get_node("HUD").add_child(panel)


## §14.6 Delve Verbs — runtime buttons in the Controls panel so the demo is fully
## playable without a keyboard. Each calls the protagonist's public verb method
## (the same path the char_peek/char_dash/char_ambush/char_hold/char_bait input
## actions use), so button + key stay in lockstep.
func _build_verbs_hud() -> void:
	var box := get_node_or_null("HUD/ControlsPanel/HBoxContainer")
	if box == null or protagonist == null:
		return
	var defs := [
		["Peek (P)", func(): protagonist.periscope_peek()],
		["Dash (F)", func(): protagonist.dive_dash()],
		["Ambush (G)", func(): protagonist.burrow_ambush()],
		["Hold (H)", func(): protagonist.hold_breath()],
		["Bait (V)", func(): protagonist.drop_mound_bait()],
	]
	for d in defs:
		var btn := Button.new()
		btn.text = d[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(d[1])
		box.add_child(btn)


func _on_back_pressed() -> void:
	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	else:
		push_warning("[AetherlingDelveDemo] Main menu scene not found: " + MAIN_MENU_SCENE_PATH)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_T:
		_cycle_dive_destination()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("char_interact") and dive_gate != null \
			and dive_gate.protagonist_in_range():
		# Phase 4 — interact at the Dive Gate starts/ends the dive run.
		# Swallowed while a battle is up so combat input cannot surface you.
		if not _in_combat:
			dive_gate.toggle_run()
			get_viewport().set_input_as_handled()

func _select_gender(gender: AetherlingProtagonist25D.Gender) -> void:
	if protagonist:
		protagonist.set_gender(gender)
	update_status()

func _on_delve_toggle() -> void:
	if protagonist:
		protagonist.toggle_delve()
	update_status()


func _on_depth_cycle() -> void:
	if protagonist:
		protagonist.cycle_delve_depth()
	_update_context_label()


func _on_depth_changed(_depth: int) -> void:
	_update_context_label()


func _update_context_label() -> void:
	if context_label == null or protagonist == null:
		return
	var depth_name := "Mid"
	match protagonist.delve_depth:
		EncounterMeter.Depth.SKIM: depth_name = "Surface Skim"
		EncounterMeter.Depth.MID: depth_name = "Mid Delve"
		EncounterMeter.Depth.DEEP: depth_name = "Deep Delve"
	var meter := protagonist.encounter_meter
	var medium := "loam" if meter == null else meter.medium
	var region := ""
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.world_manager != null:
		region = gm.world_manager.current_region_id
	var region_str := region if region != "" else "—"
	context_label.text = "Depth: %s   Region: %s   Medium: %s" % [depth_name, region_str, medium]

func _on_stance_changed(_is_delving: bool) -> void:
	update_status()
	_update_context_label()

func _on_meter_changed(ratio: float) -> void:
	if encounter_bar:
		encounter_bar.value = ratio
	if encounter_label:
		var pct := int(ratio * 100.0)
		encounter_label.text = "Encounter Meter  %d%%" % pct

func _on_eruption(encounter_data: Dictionary) -> void:
	# §14.7 hand-off: a full Encounter Meter eruption erupts a real Feral into a
	# combat encounter (mirrors main_menu.gd::_start_combat).
	_launch_feral_encounter(encounter_data)


## Build a real feral battle from the eruption and switch into the combat scene.
## Returns true if the arena was launched. Falls back to a grace note if the
## battle scene or combatants are unavailable, so the loop never silently dies.
## §14.6 eruption hand-off: the eruption data carries verb context (e.g. a
## Burrow Ambush's first_strike). We hand it to the CombatManager so the player's
## team opens the fight when they ambushed a detected feral.
func _launch_feral_encounter(encounter_data: Dictionary) -> bool:
	if _in_combat:
		return false
	if not ResourceLoader.exists(COMBAT_ARENA_SCENE_PATH):
		_grace_note("A Feral erupted — but no battle scene is available.")
		return false

	var arena = load(COMBAT_ARENA_SCENE_PATH).instantiate()
	var combat_manager = arena as CombatManager
	if combat_manager == null:
		arena.queue_free()
		_grace_note("A Feral erupted — but the battle failed to start.")
		return false

	var enemy_team := _build_feral_team()
	var player_team := _build_player_team()
	if enemy_team.is_empty() or player_team.is_empty():
		arena.queue_free()
		_grace_note("A Feral erupted — not enough combatants to fight.")
		return false

	# Swap the delve view for the battle arena (combat_arena.tscn is a full-rect
	# Control carrying the CombatManager, same path main_menu uses).
	if has_node("SubViewportContainer"):
		$SubViewportContainer.visible = false
	if has_node("HUD"):
		$HUD.visible = false
	add_child(arena)
	_active_arena = arena
	_in_combat = true
	_grace_note("A Feral erupted from the ground — battle!")

	var region_id := ""
	var difficulty := "Normal"
	var enemy_lvl := 1
	var gm = get_node_or_null("/root/GameManager")
	if gm != null:
		region_id = gm.world_manager.current_region_id if gm.world_manager != null else ""
		enemy_lvl = gm.resolve_enemy_level(player_team, region_id)
		difficulty = gm.get_selected_difficulty() if gm.has_method("get_selected_difficulty") else "Normal"
	combat_manager.start_combat(player_team, enemy_team, 1, region_id, difficulty, enemy_lvl)
	# §14.6 Burrow Ambush first-strike: the player's whole team acts first.
	if encounter_data.get("first_strike", false):
		combat_manager.player_first_strike = true

	combat_manager.combat_ended.connect(_on_combat_ended)
	var combat_ui = arena.get_node_or_null("CombatUI")
	if combat_ui != null and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)
	return true


## Restore the delve view once the battle concludes; the player can keep
## burrowing and trigger the next eruption.
func _on_combat_ended(_result: String) -> void:
	if _active_arena != null:
		_active_arena.queue_free()
		_active_arena = null
	_in_combat = false
	if has_node("SubViewportContainer"):
		$SubViewportContainer.visible = true
	if has_node("HUD"):
		$HUD.visible = true
	_grace_note("Safe to burrow on — Delve again to hunt more Ferals.")


## 2-3 FeralData drawn from res://data/ferals/ (mirrors main_menu._load_feral_pool).
func _build_feral_team() -> Array:
	var pool: Array = []
	var dir := DirAccess.open("res://data/ferals/")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "":
			if file.ends_with(".tres") or file.ends_with(".res"):
				var res = load("res://data/ferals/" + file)
				if res is FeralData:
					pool.append(res)
			file = dir.get_next()
	if pool.is_empty():
		return []
	pool.shuffle()
	var size := randi_range(2, 3)
	var team: Array = []
	for i in range(min(size, pool.size())):
		team.append(pool[i])
	return team


## Player's active team (GameManager.team), or a fallback of 3 heroes from
## res://data/heroes/ when no team is set (e.g. launched straight from the demo).
func _build_player_team() -> Array:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.team.size() >= 1:
		return gm.team.duplicate()
	var pool: Array = []
	var dir := DirAccess.open("res://data/heroes/")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "" and pool.size() < 3:
			if file.ends_with(".tres") or file.ends_with(".res"):
				var res = load("res://data/heroes/" + file)
				if res is HeroData:
					pool.append(res)
			file = dir.get_next()
	return pool


func _grace_note(text: String) -> void:
	if grace_label:
		grace_label.text = text


## Phase 1 — build the Dig gauge + Brick/Floor HUD as a runtime VBox pinned to
## the bottom-left of the HUD. Wired to the protagonist's dig signals and polled
## for Brick/Floor counts each frame (the wallet has no change signal).
func _build_dig_hud() -> void:
	var panel := VBoxContainer.new()
	panel.name = "DigPanel"
	panel.anchors_preset = Control.PRESET_BOTTOM_LEFT
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 12
	panel.offset_top = -110
	panel.offset_right = 270
	panel.offset_bottom = -12

	_dig_label = Label.new()
	_dig_label.name = "DigLabel"
	_dig_label.text = "Dig Gauge 0%"
	panel.add_child(_dig_label)

	_dig_bar = ProgressBar.new()
	_dig_bar.name = "DigBar"
	_dig_bar.max_value = 1.0
	_dig_bar.value = 0.0
	_dig_bar.custom_minimum_size = Vector2(240, 14)
	panel.add_child(_dig_bar)

	_brick_label = Label.new()
	_brick_label.name = "BrickLabel"
	_brick_label.text = "Bricks: 0   Floor pieces: 0"
	panel.add_child(_brick_label)

	if has_node("HUD"):
		get_node("HUD").add_child(panel)

	if protagonist != null:
		protagonist.dig_gauge_changed.connect(_on_dig_gauge_changed)
		protagonist.dig_harvested.connect(_on_dig_harvested)
	_on_dig_gauge_changed(0.0)
	_refresh_resource_counts()


func _on_dig_gauge_changed(ratio: float) -> void:
	if _dig_bar != null:
		_dig_bar.value = ratio
	if _dig_label != null:
		_dig_label.text = "Dig Gauge %d%%  (E to harvest Brick)" % int(ratio * 100.0)


func _on_dig_harvested(_bricks: int) -> void:
	_grace_note("Harvested a Brick from the Dig Gauge!")
	_refresh_resource_counts()


func _refresh_resource_counts() -> void:
	if _brick_label == null:
		return
	var bricks := 0
	var floors := 0
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		bricks = gm.wallet.bricks
		floors = gm.wallet.floor_pieces
	_brick_label.text = "Bricks: %d   Floor pieces: %d" % [bricks, floors]

## §14.2 — build the Courage HUD bar + Brave Walk button at runtime (no .tscn
## edit). Mirrors the Dig HUD: a bottom-right VBox with a ProgressBar that the
## protagonist's `courage_changed` signal drives, and a toggle button bound to
## `protagonist.toggle_brave_walk()`.
func _build_courage_hud() -> void:
	var panel := VBoxContainer.new()
	panel.name = "CouragePanel"
	panel.anchors_preset = Control.PRESET_BOTTOM_RIGHT
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -270
	panel.offset_top = -80
	panel.offset_right = -12
	panel.offset_bottom = -12

	_courage_label = Label.new()
	_courage_label.name = "CourageLabel"
	_courage_label.text = "Courage 100%"
	panel.add_child(_courage_label)

	_courage_bar = ProgressBar.new()
	_courage_bar.name = "CourageBar"
	_courage_bar.max_value = 100.0
	_courage_bar.value = 100.0
	_courage_bar.custom_minimum_size = Vector2(240, 14)
	panel.add_child(_courage_bar)

	_brave_btn = Button.new()
	_brave_btn.name = "BraveBtn"
	_brave_btn.text = "Brave Walk (B)"
	_brave_btn.focus_mode = Control.FOCUS_NONE
	_brave_btn.pressed.connect(func():
		if protagonist != null:
			protagonist.toggle_brave_walk())
	panel.add_child(_brave_btn)

	if has_node("HUD"):
		get_node("HUD").add_child(panel)

	if protagonist != null and protagonist.courage != null:
		_on_courage_changed(protagonist.courage.current, protagonist.courage.effective_max())
		_on_brave_walk_changed(protagonist.is_brave_walk)


func _on_courage_changed(current: float, max_value: float) -> void:
	if _courage_bar != null:
		_courage_bar.max_value = max_value
		_courage_bar.value = current
	if _courage_label != null:
		_courage_label.text = "Courage %d%%" % int(current / max_value * 100.0) if max_value > 0.0 else "Courage 0%"


func _on_brave_walk_changed(is_brave: bool) -> void:
	if _brave_btn != null:
		_brave_btn.text = "Delve Stance (B)" if is_brave else "Brave Walk (B)"
		_brave_btn.button_pressed = is_brave
	if status_label != null:
		update_status()


func _on_gender_changed(_is_female: bool) -> void:
	update_status()

func update_status() -> void:
	if not protagonist or not status_label:
		return
	var g_str := "Female Moplet" if protagonist.current_gender == AetherlingProtagonist25D.Gender.FEMALE else "Male Moplet"
	var s_str := "UNDERGROUND (Delve Stance)" if protagonist.is_delving else "SURFACE (Normal Walk)"
	var vigor_str := "n/a"
	var pool := protagonist.vigor
	if pool != null:
		vigor_str = "%.0f/%.0f" % [pool.current, pool.effective_max()]
		if pool.is_exhausted():
			vigor_str += " (LOCKED)"
	var brave_str := "Delve Stance" if not protagonist.is_brave_walk else "BRAVE WALK"
	var courage_str := "n/a"
	if protagonist.courage != null:
		courage_str = "%.0f/%.0f" % [protagonist.courage.current, protagonist.courage.effective_max()]
	status_label.text = "Protagonist: %s  |  Stance: %s  |  Vigor: %s  |  Courage: %s (%s)  |  Controls: WASD Move, SPACE Delve, SHIFT Sprint, Q Depth, B Brave Walk, P Peek, F Dash, G Ambush, H Hold Breath, V Bait" % [g_str, s_str, vigor_str, courage_str, brave_str]

func _process(delta: float) -> void:
	if camera_3d and protagonist:
		# Smooth 3D camera tracking behind Moplet. While delving, drop the
		# camera lower and closer to sell "below the surface", easing back to
		# the surface framing when surfaced.
		var surf := protagonist.global_position + Vector3(0, 4.0, 7.5)
		var sub := protagonist.global_position + Vector3(0, 2.2, 5.6)
		var target_cam_pos := sub if protagonist.is_delving else surf
		camera_3d.global_position = camera_3d.global_position.lerp(target_cam_pos, 4.0 * delta)
	# Delve vignette: fade the earthy edge tint in/out with the stance.
	if _delve_vignette != null:
		var target_alpha := 0.85 if (protagonist != null and protagonist.is_delving) else 0.0
		var cur: float = _delve_vignette.material.get_shader_parameter("alpha")
		var na := lerpf(cur, target_alpha, minf(1.0, 6.0 * delta))
		_delve_vignette.material.set_shader_parameter("alpha", na)
	_refresh_resource_counts()


## Build the underground vignette: a full-rect ColorRect with a radial alpha
## shader (dark earthy edges, clear centre) that fades in while delving. Sits
## above the 3D viewport but below the HUD text so controls stay readable.
func _build_delve_vignette() -> void:
	var rect := ColorRect.new()
	rect.name = "DelveVignette"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.material = _vignette_shader()
	rect.material.set_shader_parameter("alpha", 0.0)
	rect.material.set_shader_parameter("edge_color", Color(0.18, 0.10, 0.05))
	rect.material.set_shader_parameter("edge_softness", 0.55)
	# Negative z_index keeps the tint below the HUD text/controls (which are
	# z_index 0) while still overlaying the 3D viewport beneath it.
	rect.z_index = -1
	add_child(rect)
	_delve_vignette = rect


func _vignette_shader() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = """
shader_type canvas_item;
uniform float alpha : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(0.18, 0.10, 0.05, 1.0);
uniform float edge_softness : hint_range(0.0, 1.0) = 0.55;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv) * 2.0;          // 0 centre -> ~1.41 corners
	float v = smoothstep(1.0 - edge_softness, 1.0, d);
	COLOR = vec4(edge_color.rgb, v * alpha);
}
"""
	return sm

