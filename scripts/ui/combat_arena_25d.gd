class_name CombatArena25D
extends Control

## 2.5D Combat Arena embedding 3D Stage Environment + 2.5D Billboard Units
## connected to the underlying CombatManager backend.

@onready var stage_3d: World3DStage = $SubViewportContainer/SubViewport/World3DStage
@onready var combat_manager: CombatManager = $CombatManager
@onready var combat_ui: CombatUI = $HUD/CombatUI
@onready var log_label: Label = $HUD/BottomPanel/LogLabel
@onready var auto_fight_button: Button = $HUD/BottomPanel/AutoFightButton

var unit_25d_scene: PackedScene = preload("res://scenes/entities/unit_25d.tscn")
var spawned_units: Dictionary = {} # Maps Dictionary unit data -> Unit25D node

# External battle configuration. Set these on the instance BEFORE add_child() from
# a host scene (e.g. the main menu). When configured_team is non-empty the arena
# runs a real battle from these rosters instead of the built-in demo, so the 2.5D
# arena is reachable through normal game flow (not only by opening the scene).
var configured_team: Array = []
var configured_enemy: Array = []
var configured_region: String = ""
var configured_difficulty: String = "Normal"
var configured_enemy_lvl: int = 1

func _ready() -> void:
	if auto_fight_button:
		auto_fight_button.pressed.connect(_on_auto_fight_pressed)

	if combat_manager:
		combat_manager.damage_dealt.connect(_on_damage_dealt)
		combat_manager.evasion_occurred.connect(_on_evasion_occurred)
		combat_manager.cadence_feedback.connect(_on_cadence_feedback)
		combat_manager.attack_started.connect(_on_attack_started)
		combat_manager.combat_ended.connect(_on_combat_ended)

	# Host scenes drive a real battle; opening the scene directly keeps the demo.
	if configured_team.size() > 0:
		start_configured_battle()
	else:
		setup_demo_25d_battle()
		start_demo_combat()

func start_demo_combat() -> void:
	# Build a real combat from HeroData resources (CombatManager.start_combat
	# expects HeroData, not the plain demo spec dicts). Mirror the pairing
	# main_menu.gd:263-267 already uses correctly.
	var player_heroes := _load_hero_data("res://data/heroes/", 3)
	var enemy_heroes := _load_hero_data("res://data/ferals/", 3, true)

	if player_heroes.size() == 0 or enemy_heroes.size() == 0:
		append_log("Combat init skipped: missing HeroData resources.")
		return

	# Section 24 — honour the player's selected difficulty tier when available
	# (falls back to "Normal" for the bare demo with no GameManager).
	var gm := get_node_or_null("/root/GameManager")
	var difficulty := "Normal"
	if gm != null and gm.has_method("get_selected_difficulty"):
		difficulty = gm.get_selected_difficulty()
	combat_manager.start_combat(player_heroes, enemy_heroes, 1, "", difficulty, 1)

	# Re-key spawned_units from the demo spec dicts to the CombatManager unit
	# dicts so damage routing (step 4) can find a Unit25D by the cm unit dict.
	_rekey_spawned_units()
	# Keep the on-screen billboards in sync with the manager's starting HP.
	for unit in combat_manager.player_team + combat_manager.enemy_team:
		var node := spawned_units.get(unit) as Unit25D
		if node != null:
			node.max_hp = unit.max_hp
			node.current_hp = unit.hp

	if combat_ui and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)

## Real battle driven by a host scene (main menu / team builder). Spawns 2.5D
## billboards from the provided rosters and starts the CombatManager with them,
## mirroring the demo path but using the caller's HeroData/FeralData teams.
func start_configured_battle() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if (configured_difficulty == "" or configured_difficulty == "Normal") and gm != null and gm.has_method("get_selected_difficulty"):
		configured_difficulty = gm.get_selected_difficulty()
	if configured_enemy_lvl <= 1 and gm != null and gm.has_method("resolve_enemy_level"):
		configured_enemy_lvl = gm.resolve_enemy_level(configured_team, configured_region)

	_spawn_units_from_roster(configured_team, false)
	_spawn_units_from_roster(configured_enemy, true)

	if configured_team.size() == 0 or configured_enemy.size() == 0:
		append_log("Configured battle skipped: empty roster.")
		return

	combat_manager.start_combat(configured_team, configured_enemy, 1, configured_region, configured_difficulty, configured_enemy_lvl)
	_rekey_spawned_units()
	for unit in combat_manager.player_team + combat_manager.enemy_team:
		var node := spawned_units.get(unit) as Unit25D
		if node != null:
			node.max_hp = unit.max_hp
			node.current_hp = unit.hp

	if combat_ui and combat_ui.has_method("initialize"):
		combat_ui.initialize(combat_manager)
	append_log("2.5D battle started: %d vs %d." % [configured_team.size(), configured_enemy.size()])

## Spawn 2.5D billboards for a roster of HeroData/FeralData, keyed by the source
## resource so _rekey_spawned_units() can later map them to CombatManager units
## by display name. Used by the configured-battle path (the demo builds its own
## hardcoded specs).
func _spawn_units_from_roster(roster: Array, is_enemy: bool) -> void:
	for i in range(roster.size()):
		var data = roster[i]
		if data == null:
			continue
		var spawn_pos := stage_3d.get_enemy_spawn_pos(i) if is_enemy else stage_3d.get_player_spawn_pos(i)
		var u_node: Unit25D = unit_25d_scene.instantiate()
		u_node.unit_name = data.get("display_name")
		u_node.element_name = ElementData.get_element_name(int(data.get("primary_element")))
		u_node.is_enemy = is_enemy
		# Gear visual (Section 27.3): show the hero's equipped tier on the
		# combat billboard, mirroring the protagonist's floating gear primitive.
		var hid := ""
		if data != null:
			hid = data.id if "id" in data else str(data.get("id", ""))
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and gm.get("progression") != null and hid != "":
			u_node.gear_tier = gm.progression.get_equipped_gear(hid)
		var hp: int = 500
		if data.has_method("get_total_stats"):
			var stats: Dictionary = data.get_total_stats(1)
			hp = int(stats.get("HP", 500))
		u_node.max_hp = hp
		u_node.current_hp = hp
		stage_3d.add_child(u_node)
		u_node.global_position = spawn_pos
		u_node.base_position_3d = spawn_pos
		spawned_units[data] = u_node

func _rekey_spawned_units() -> void:
	# The demo spawned Unit25D nodes keyed by spec dict; remap them to the
	# CombatManager unit dicts (matched by display name) so combat events can
	# resolve a sprite from the unit dict emitted on signals.
	var by_name: Dictionary = {}
	for spec in spawned_units.keys():
		var node := spawned_units[spec] as Unit25D
		if node != null:
			by_name[node.unit_name] = node
	spawned_units.clear()
	for unit in combat_manager.player_team + combat_manager.enemy_team:
		var nm: String = unit.hero_data.display_name
		if by_name.has(nm):
			spawned_units[unit] = by_name[nm]

func _load_hero_data(dir_path: String, count: int, is_feral: bool = false) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".tres"):
			var res = load(dir_path + file)
			if (is_feral and res is FeralData) or (not is_feral and res is HeroData):
				out.append(res)
				if out.size() >= count:
					break
		file = dir.get_next()
	dir.list_dir_end()
	return out

func setup_demo_25d_battle() -> void:
	# Define 3 Player Heroes and 3 Enemies
	var hero_specs := [
		{"name": "Ignis", "element": "Pyre", "atk": 110, "def": 50, "hp": 520},
		{"name": "Kaito", "element": "Aqua", "atk": 95, "def": 65, "hp": 580},
		{"name": "Gaia", "element": "Terra", "atk": 85, "def": 90, "hp": 640}
	]
	var enemy_specs := [
		{"name": "Gloom Fiend", "element": "Umbra", "atk": 100, "def": 55, "hp": 500},
		{"name": "Glacier Beast", "element": "Glacies", "atk": 90, "def": 80, "hp": 600},
		{"name": "Volt Crawler", "element": "Fulmen", "atk": 115, "def": 45, "hp": 460}
	]

	spawned_units.clear()

	# Spawn Player 2.5D Units on 3D Stage
	for i in range(hero_specs.size()):
		var spec: Dictionary = hero_specs[i]
		var spawn_pos := stage_3d.get_player_spawn_pos(i)
		var u_node: Unit25D = unit_25d_scene.instantiate()
		u_node.unit_name = spec["name"]
		u_node.element_name = spec["element"]
		u_node.is_enemy = false
		u_node.max_hp = spec["hp"]
		u_node.current_hp = spec["hp"]
		stage_3d.add_child(u_node)
		u_node.global_position = spawn_pos
		u_node.base_position_3d = spawn_pos
		# Lookup table: demo spec dict -> its Unit25D node (required before
		# damage routing can map a combat-manager unit dict to a sprite).
		spawned_units[spec] = u_node

	# Spawn Enemy 2.5D Units on 3D Stage
	for i in range(enemy_specs.size()):
		var spec: Dictionary = enemy_specs[i]
		var spawn_pos := stage_3d.get_enemy_spawn_pos(i)
		var u_node: Unit25D = unit_25d_scene.instantiate()
		u_node.unit_name = spec["name"]
		u_node.element_name = spec["element"]
		u_node.is_enemy = true
		u_node.max_hp = spec["hp"]
		u_node.current_hp = spec["hp"]
		stage_3d.add_child(u_node)
		u_node.global_position = spawn_pos
		u_node.base_position_3d = spawn_pos
		spawned_units[spec] = u_node

	append_log("2.5D Stage Loaded. 3D Background & Billboard Sprites Ready.")

func _on_auto_fight_pressed() -> void:
	append_log("Auto Fight Initiated in 2.5D Arena.")

func _on_damage_dealt(target_dict: Variant, damage: int, _element: ElementData.Element) -> void:
	append_log("Hit! Dealt %d damage." % damage)
	# Route the combat-manager damage event to the target's 2.5D billboard so
	# its HP label/bar and hit animation update (was previously log-only).
	var target_unit: Dictionary = {}
	if target_dict is Dictionary:
		target_unit = target_dict
	var node := spawned_units.get(target_unit) as Unit25D
	if node != null:
		node.take_damage(damage)
		_kick_camera(node)   # subtle, toggleable camera punch on impact


## Section: combat juice — a brief, fast-decaying camera kick on impact.
## Directional (toward the struck billboard) and tiny (0.05u) so it reads as a
## punch, not a ride. Gated by AccessibilityManager.screen_shake_enabled, which
## defaults to OFF; only the camera kick is gated this way (hit-flash and damage
## numbers stay under the broader juice_enabled switch).
func _kick_camera(target_node: Unit25D) -> void:
	var am := get_node_or_null("/root/AccessibilityManager")
	if am != null and not am.get_screen_shake_enabled():
		return
	if stage_3d == null or stage_3d.camera_3d == null or target_node == null:
		return
	var cam := stage_3d.camera_3d
	if not cam.has_meta("base_offset"):
		cam.set_meta("base_offset", cam.position)
	var base_off: Vector3 = cam.get_meta("base_offset")
	# Kick opposite the target's screen side for a "recoil into the hit" feel.
	var dir := 1 if target_node.global_position.x >= cam.global_position.x else -1
	var kick := Vector3(dir * 0.05, 0.02, 0.0)
	var tw := create_tween()
	tw.tween_property(cam, "position", base_off + kick, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cam, "position", base_off, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _on_evasion_occurred(target_dict: Variant, _element: ElementData.Element) -> void:
	append_log("DODGED! Target evaded the incoming attack.")

func _on_cadence_feedback(_unit_dict: Variant, grade: String, action_type: String, _element: int) -> void:
	append_log("Cadence Timing [%s]: %s!" % [action_type.to_upper(), grade])

func _on_attack_started(attacker_dict: Dictionary, target_dict: Dictionary) -> void:
	# Play the attacker's lunge toward the target's billboard. Hit flash /
	# knockback and defeat dissolve are handled inside Unit25D.take_damage(),
	# which _on_damage_dealt routes into.
	var attacker := spawned_units.get(attacker_dict) as Unit25D
	var target := spawned_units.get(target_dict) as Unit25D
	if attacker != null and target != null:
		attacker.play_attack_animation(target.global_position)

func append_log(msg: String) -> void:
	if log_label:
		log_label.text = msg


# ── Post-battle result screen ──────────────────────────────────────────────────
# CombatManager emits combat_ended("victory" | "defeat") when the battle resolves.
# Show a Victory/Defeat overlay; its button frees this arena (revealing the main
# menu that spawned it).

const CombatResultScreenClass := preload("res://scripts/ui/combat_result_screen.gd")

func _on_combat_ended(result: String) -> void:
	if has_node("CombatResultScreen"):
		return  # already shown (combat_ended can fire once, but guard anyway)
	var screen: CombatResultScreen = CombatResultScreenClass.new()
	screen.name = "CombatResultScreen"
	add_child(screen)
	var subtitle := "Enemy defeated — rewards granted." if result == "victory" \
		else "Your team was overwhelmed."
	screen.setup(result, subtitle)
	screen.return_requested.connect(_on_return_to_menu)
	append_log("Battle ended: %s." % result)


func _on_return_to_menu() -> void:
	# This arena was added on top of the main menu (current_scene); freeing it
	# returns the player to that menu.
	queue_free()
