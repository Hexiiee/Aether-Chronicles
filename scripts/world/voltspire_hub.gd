extends Control

# =============================================================================
# VOLTSPIRE HUB (Nation 2 — the Fulmen nation)
#
# The second nation hub, following the template stonewarren_hub.gd /
# guild_district_world.gd established: a Control shell wrapping a 3D
# SubViewport, a walkable protagonist, camera follow, a back button, and the
# generic Interactable group poll (so placed objects need no world-code branch).
#
# Voltspire's identity per §13.5: "Vertical spires, rail-lifts, visible timers
# everywhere", "obsessed with records to three decimal places", "speedrun and
# precision challenges; leaderboard rivalries". The greybox reflects that —
# tall angular spires and a public record board — and the region greeting quotes
# the nation's documented wrist-display line.
#
# This hub exists primarily to give the leaderboard billboard a real home; it is
# deliberately a minimal greybox, not a finished nation build-out.
# =============================================================================

const STONEWARREN_SCENE_PATH := "res://scenes/world/stonewarren_hub.tscn"
const LeaderboardBillboardScript := preload("res://scripts/world/leaderboard_billboard.gd")
const LeaderboardBoardScript := preload("res://scripts/systems/leaderboard_board.gd")
const AetherwalkerSpawnerScript := preload("res://scripts/world/aetherwalker_spawner.gd")
const AetherwalkerManagerScript := preload("res://scripts/systems/aetherwalker_manager.gd")
const LocationMessagePosterScript := preload("res://scripts/world/location_message_poster.gd")
const LocationMessageManagerScript := preload("res://scripts/systems/location_message_manager.gd")

@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/Stage/Camera3D
@onready var stage: Node3D = $SubViewportContainer/SubViewport/Stage
@onready var protagonist: Node3D = $SubViewportContainer/SubViewport/Stage/AetherlingProtagonist25D
@onready var back_btn: Button = $HUD/TopPanel/HBoxContainer/BackButton
@onready var region_label: Label = $HUD/TopPanel/HBoxContainer/RegionLabel
@onready var status_label: Label = $HUD/StatusPanel/StatusLabel
@onready var dialogue_panel: Panel = $HUD/DialoguePanel
@onready var dialogue_label: Label = $HUD/DialoguePanel/DialogueLabel
@onready var interact_prompt: Label = $HUD/InteractPrompt

var _active_interactable: Interactable = null
var billboard: Node3D = null
var board: RefCounted = null
var aetherwalker_spawner: Node3D = null
var message_poster: Node3D = null


func _ready() -> void:
	if back_btn != null:
		back_btn.focus_mode = Control.FOCUS_NONE
		back_btn.pressed.connect(_on_back_pressed)
	_build_terrain()
	_setup_board()
	_place_billboard()
	_place_aetherwalker_spawner()
	_place_message_poster()
	if region_label != null:
		region_label.text = "⚡ Voltspire   (Fulmen)"
	if status_label != null:
		status_label.text = "Voltspire — walk to the record board and press E. Esc = back to Stonewarren."
	if protagonist != null:
		protagonist.set_physics_process(true)


# -----------------------------------------------------------------------------
# LEADERBOARD WIRING
# -----------------------------------------------------------------------------

## Build the shared ranking model and point it at the §27.10 account backend.
## The AccountManager is owned by NetworkManager (autoload) and backed by the
## MockAccountBackend; the same live-wiring gap that fed the Aetherwalker spawner
## is closed here so the billboard shows real rankings in a live session.
func _setup_board() -> void:
	board = LeaderboardBoardScript.new()
	var nm = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("get_account_manager"):
		var am = nm.get_account_manager()
		if am != null:
			board.source = am
			if am.profile != null:
				var prof = am.profile
				board.self_id = prof.account_id if prof.account_id != "" else prof.id
	elif nm != null and nm.local_profile != null and nm.local_profile.id != "":
		board.self_id = nm.local_profile.id


func _place_billboard() -> void:
	billboard = LeaderboardBillboardScript.new()
	billboard.name = "LeaderboardBillboard"
	billboard.board = board
	billboard.position = Vector3(0, 0, -6)
	stage.add_child(billboard)


# -----------------------------------------------------------------------------
# AETHERWALKER SPAWNER (Feature 1, placement)
# Mounted here and ticks every frame; it only SPAWNS echoes while the player is
# in a HOSTILE-LAND zone (RegionData.safe_zone == false). Voltspire is a safe
# hub, so it correctly stays quiet here; the same spawner activates in any
# hostile region the player explores (it reads the live region each tick).
func _place_aetherwalker_spawner() -> void:
	aetherwalker_spawner = AetherwalkerSpawnerScript.new()
	aetherwalker_spawner.name = "AetherwalkerSpawner"
	aetherwalker_spawner.spawn_root = stage
	aetherwalker_spawner.player_pos_provider = func() -> Vector3:
		return protagonist.global_position if protagonist != null else Vector3.ZERO
	aetherwalker_spawner.region_provider = func() -> String:
		var gm = get_node_or_null("/root/GameManager")
		if gm != null and gm.has_method("get_current_region_id"):
			return str(gm.get_current_region_id())
		return "voltspire"
	stage.add_child(aetherwalker_spawner)


# -----------------------------------------------------------------------------
# LOCATION MESSAGE POSTER (Feature 2 / 2a, placement)
# A placed interactable; the player presses E to open the preset-phrase drop UI.
func _place_message_poster() -> void:
	message_poster = LocationMessagePosterScript.new()
	message_poster.name = "LocationMessagePoster"
	message_poster.position = Vector3(-6, 0, -3)
	stage.add_child(message_poster)


# -----------------------------------------------------------------------------
# GREYBOX TERRAIN — vertical spires + rail-lift posts
# -----------------------------------------------------------------------------
func _build_terrain() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.13, 0.14, 0.18)
	ground.material_override = gmat
	stage.add_child(ground)

	# Tall angular spires ringing the plaza.
	var spire_spots := [
		Vector3(-12, 0, -14), Vector3(12, 0, -14),
		Vector3(-16, 0, 2), Vector3(16, 0, 2),
		Vector3(-7, 0, -20), Vector3(7, 0, -20),
	]
	var i := 0
	for spot in spire_spots:
		i += 1
		var spire := MeshInstance3D.new()
		spire.name = "Spire%d" % i
		var bm := BoxMesh.new()
		var h: float = 9.0 + float(i % 3) * 4.0
		bm.size = Vector3(2.2, h, 2.2)
		spire.mesh = bm
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.20, 0.22, 0.28)
		smat.metallic = 0.7
		smat.roughness = 0.4
		spire.material_override = smat
		spire.position = spot + Vector3(0, h * 0.5, 0)
		stage.add_child(spire)

		# A glowing timer band near the top of each spire — "visible timers
		# everywhere".
		var band := MeshInstance3D.new()
		band.name = "SpireTimer%d" % i
		var bandm := BoxMesh.new()
		bandm.size = Vector3(2.35, 0.5, 2.35)
		band.mesh = bandm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(1.0, 0.72, 0.15)
		bmat.emission_enabled = true
		bmat.emission = Color(1.0, 0.72, 0.15)
		bmat.emission_energy_multiplier = 1.5
		band.material_override = bmat
		band.position = spot + Vector3(0, h - 1.0, 0)
		stage.add_child(band)


# -----------------------------------------------------------------------------
# NAVIGATION / SHELL
# -----------------------------------------------------------------------------
func _on_back_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm != null and gm.wallet != null:
		gm.wallet.save_progress()
	if ResourceLoader.exists(STONEWARREN_SCENE_PATH):
		get_tree().change_scene_to_file(STONEWARREN_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if camera_3d != null and protagonist != null:
		var target := protagonist.global_position + Vector3(0, 4.0, 7.5)
		camera_3d.global_position = camera_3d.global_position.lerp(target, 5.0 * delta)
		# Guard the look basis (see guild_district_world.gd): skip look_at when
		# the camera is (near) directly above the aim to avoid a zero-determinant
		# basis / "det == 0" engine assertion.
		var _cam_aim := protagonist.global_position + Vector3(0, 0.9, 0)
		var _cam_to := _cam_aim - camera_3d.global_position
		if absf(_cam_to.x) > 0.01 or absf(_cam_to.z) > 0.01:
			camera_3d.look_at(_cam_aim, Vector3(0, 1, 0))
	# Keep snapshots warm without ever blocking a view (no-ops while valid).
	if board != null:
		board.refresh_due()
	# Drive Aetherwalker sightings while the player explores (the spawner itself
	# gates on hostile zones and the ~10-min cadence).
	if aetherwalker_spawner != null and aetherwalker_spawner.has_method("tick"):
		aetherwalker_spawner.tick(delta)
	_poll_interactables()


## Generic Interactable group poll — identical to guild_house.gd /
## guild_district_world.gd. No per-object branches.
func _poll_interactables() -> void:
	if protagonist == null:
		return
	var ppos := protagonist.global_position
	var best: Interactable = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var it := node as Interactable
		if it == null or not it.is_active():
			continue
		var d: float = it.distance_to(ppos)
		if d <= it.interact_radius and d < best_dist:
			best = it
			best_dist = d

	_active_interactable = best
	if interact_prompt != null:
		var show := best != null
		interact_prompt.visible = show
		if show:
			interact_prompt.text = best.prompt_text

	if best != null and Input.is_action_just_pressed("char_interact"):
		best.try_interact()


func _show_dialogue(text: String) -> void:
	if dialogue_panel == null or dialogue_label == null:
		return
	dialogue_label.text = text
	dialogue_panel.visible = true
