extends Interactable
class_name LeaderboardBillboard

# =============================================================================
# VOLTSPIRE LEADERBOARD BILLBOARD (physical world object)
#
# A placed Interactable in the Voltspire hub. Walk into range, press E, the
# leaderboard UI opens. Uses the SAME reusable Interactable pattern as
# GuildPortal / GuildResourceNode / GuildDefenseTrigger — the host world's
# generic `_poll_interactables()` loop handles range detection and the prompt,
# so this adds no new branch to any world code and no Area3D (the project polls
# distance rather than using physics volumes).
#
# The sign itself is greybox geometry built procedurally, matching how every
# other world object here is made (stonewarren_elder.gd, the hub props): an
# angular Voltspire spire-steel frame, a glowing display face, and a billboarded
# Label3D header. Voltspire has "visible timers everywhere", so the board face
# renders its own next-refresh countdown — the snapshot staleness IS the
# in-world clock.
# =============================================================================

const LEADERBOARD_UI_SCENE := "res://scenes/ui/leaderboard_panel.tscn"
const LeaderboardBoardScript := preload("res://scripts/systems/leaderboard_board.gd")

## Voltspire orange-yellow (Fulmen).
const VOLT_ACCENT := Color(1.0, 0.72, 0.15)
const VOLT_STEEL := Color(0.24, 0.26, 0.31)

@export var board_title: String = "VOLTSPIRE RECORDS"

## The shared ranking model. The host may inject one (so the hub and the UI
## read the same cache); otherwise the billboard makes its own.
var board: RefCounted = null

var _face_label: Label3D = null
var _timer_label: Label3D = null
var _ui: Control = null
var _refresh_accum: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	# Slightly wider than the default 3.2 — it is a large sign you read from a
	# distance, not a person you talk to.
	interact_radius = 4.0
	prompt_text = "[E] Read the Voltspire Records"
	if board == null:
		board = LeaderboardBoardScript.new()
	_build()
	interacted.connect(_on_interacted)


# -----------------------------------------------------------------------------
# GREYBOX GEOMETRY (same procedural approach as the other world objects)
# -----------------------------------------------------------------------------
func _build() -> void:
	# Two support posts.
	for x in [-1.6, 1.6]:
		var post := MeshInstance3D.new()
		post.name = "Post%s" % ("L" if x < 0 else "R")
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, 2.2, 0.18)
		post.mesh = pm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = VOLT_STEEL
		pmat.metallic = 0.8
		pmat.roughness = 0.35
		post.material_override = pmat
		post.position = Vector3(x, 1.1, 0)
		add_child(post)

	# The board face.
	var face := MeshInstance3D.new()
	face.name = "Face"
	var fm := BoxMesh.new()
	fm.size = Vector3(3.6, 2.1, 0.16)
	face.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.06, 0.07, 0.10)
	fmat.emission_enabled = true
	fmat.emission = VOLT_ACCENT * 0.35
	fmat.emission_energy_multiplier = 0.6
	face.material_override = fmat
	face.position = Vector3(0, 3.15, 0)
	add_child(face)

	# Angular Voltspire crest above the face.
	var crest := MeshInstance3D.new()
	crest.name = "Crest"
	var cm := PrismMesh.new()
	cm.size = Vector3(1.1, 0.5, 0.16)
	crest.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = VOLT_ACCENT
	cmat.emission_enabled = true
	cmat.emission = VOLT_ACCENT
	cmat.emission_energy_multiplier = 1.4
	crest.material_override = cmat
	crest.position = Vector3(0, 4.45, 0)
	add_child(crest)

	# Billboarded title.
	_face_label = Label3D.new()
	_face_label.name = "TitleLabel"
	_face_label.text = board_title
	_face_label.position = Vector3(0, 3.75, 0.12)
	_face_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_face_label.font_size = 40
	_face_label.modulate = VOLT_ACCENT
	add_child(_face_label)

	# The always-visible timer — Voltspire's defining set dressing.
	_timer_label = Label3D.new()
	_timer_label.name = "TimerLabel"
	_timer_label.text = "NEXT SYNC --:--:--"
	_timer_label.position = Vector3(0, 2.55, 0.12)
	_timer_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_timer_label.font_size = 24
	add_child(_timer_label)


func _process(delta: float) -> void:
	# Drive the visible countdown ~4x/sec (cheap; no backend contact — this
	# reads the cached snapshot's age, it does not poll the source).
	_refresh_accum += delta
	if _refresh_accum >= 0.25:
		_refresh_accum = 0.0
		_update_timer_label()


func _update_timer_label() -> void:
	if _timer_label == null or board == null:
		return
	var secs: int = board.seconds_until_refresh(LeaderboardBoardScript.Category.ARENA_RANK, board.now_unix())
	_timer_label.text = "NEXT SYNC  " + LeaderboardBoardScript.format_countdown(secs)


# -----------------------------------------------------------------------------
# INTERACTION
# -----------------------------------------------------------------------------
func _on_interacted(_interactable: Interactable) -> void:
	_open_ui()


func _open_ui() -> void:
	if not ResourceLoader.exists(LEADERBOARD_UI_SCENE):
		_show_hint("The record board flickers — its display is not wired up yet.")
		return
	var packed: PackedScene = load(LEADERBOARD_UI_SCENE)
	if packed == null:
		_show_hint("The record board flickers — its display is not wired up yet.")
		return
	_ui = packed.instantiate()
	# Parent to the world's HUD CanvasLayer when there is one, so the panel
	# draws over the 3D SubViewport rather than inside it.
	var host := _find_hud()
	if host != null:
		host.add_child(_ui)
	else:
		get_tree().root.add_child(_ui)
	if _ui.has_method("open"):
		_ui.open(board)


## Walk up to the world root and find its HUD CanvasLayer (same parent-walk
## idiom guild_portal.gd uses to reach _show_dialogue).
func _find_hud() -> Node:
	var n := get_parent()
	while n != null:
		var hud := n.get_node_or_null("HUD")
		if hud != null:
			return hud
		n = n.get_parent()
	return null


func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
