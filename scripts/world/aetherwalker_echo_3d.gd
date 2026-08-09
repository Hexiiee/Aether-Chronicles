extends Node3D
class_name AetherwalkerEcho3D

# =============================================================================
# WANDERING AETHERWALKER — ECHO VISUAL NODE (Feature 1, UI/placement pass)
#
# The on-screen translucent Moplet "echo" of another real player. It is purely
# cosmetic: it re-renders the data from an AetherwalkerEcho record and HONOURS
# that record's hard guarantees:
#   - interactive is FALSE  -> no click, no menu, no chat (drive this node from
#     a Node3D, NOT an Area3D/Interactable, so it is never pollable/pressable)
#   - collision_layer is 0   -> it cannot be touched, blocked, or collided with
#   - only cosmetics + idle/walk anim are shown (the record carries no combat)
#
# The node is created by AetherwalkerSpawner, drifts for `lifetime_sec`, then
# calls queue_free(). It never holds a reference to the live snapshot source.
# =============================================================================

const AetherwalkerManager = preload("res://scripts/systems/aetherwalker_manager.gd")

# Slate-blue translucent recall of a wandering Moplet.
const ECHO_TINT := Color(0.6, 0.78, 1.0, 0.42)

## Seconds the echo lingers before fading out. The spawner also tells the
## manager echo_dismissed() when this expires so the concurrent cap frees.
@export var lifetime_sec: float = 12.0

var _time_left: float = 0.0
var _drift_dir: Vector3 = Vector3.ZERO
var _body_mat: StandardMaterial3D = null
var _label: Label3D = null


func _ready() -> void:
	_build()
	_time_left = lifetime_sec
	# A gentle, non-committal drift so it reads as "passing through".
	var r := randf_range(0.0, TAU)
	_drift_dir = Vector3(cos(r), 0, sin(r)) * 0.4


## Populate this node from a manager echo record. The record's `interactive`
## and `collision_layer` guarantee flags are RE-FORCED here so a renderer cannot
## accidentally present an interactive/collidable echo even if a hostile source
## dict lied. No assert() is used (a lying record must be normalized, never blow
## up the frame), but the values are always overwritten to the safe contract.
func apply_echo(echo: RefCounted) -> void:
	if echo == null:
		return
	# GUARANTEE ENFORCEMENT — overwrite any lying flags with the safe contract.
	echo.interactive = false
	echo.collision_layer = 0

	if _label != null and echo.display_name != "":
		_label.text = echo.display_name

	if _body_mat != null:
		# Tint toward the echo's equipped body cosmetic when one is recorded,
		# else the default slate-blue recall colour.
		var body: String = echo.cosmetics.get("body", "")
		if body != "" and body in _KNOWN_BODY_TINTS:
			_body_mat.albedo_color = _KNOWN_BODY_TINTS[body]
		else:
			_body_mat.albedo_color = ECHO_TINT

	# Anim is idle/walk only; anything else was already forced to idle upstream.
	var anim: String = echo.allowed_anim()
	if _body_mat != null:
		_body_mat.emission_enabled = true
		_body_mat.emission = (_body_mat.albedo_color) * (0.6 if anim == "walk" else 0.3)


# A few body-cosmetic ids mapped to tints so echoes are distinguishable without
# shipping per-cosmetic art. This is cosmetic-only (no gameplay meaning).
const _KNOWN_BODY_TINTS: Dictionary = {
	"stonefur": Color(0.55, 0.5, 0.42, 0.42),
	"ember_circlet": Color(1.0, 0.6, 0.25, 0.42),
	"mud_treader_boots": Color(0.4, 0.5, 0.35, 0.42),
}


func _build() -> void:
	# Translucent capsule body (no per-part Moplet art for echoes).
	var body := MeshInstance3D.new()
	body.name = "Body"
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.5
	body.mesh = cap
	_body_mat = StandardMaterial3D.new()
	_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_body_mat.albedo_color = ECHO_TINT
	_body_mat.flags_unshaded = true
	body.material_override = _body_mat
	body.position = Vector3(0, 0.85, 0)
	# collision_layer stays 0 (Node3D default) — we never assign a layer.
	add_child(body)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	head.mesh = sph
	var hmat := StandardMaterial3D.new()
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = ECHO_TINT
	hmat.flags_unshaded = true
	head.material_override = hmat
	head.position = Vector3(0, 1.85, 0)
	add_child(head)

	_label = Label3D.new()
	_label.name = "NameTag"
	_label.position = Vector3(0, 2.5, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 24
	_label.modulate = Color(0.8, 0.9, 1.0, 0.7)
	add_child(_label)


func _process(delta: float) -> void:
	_time_left -= delta
	# Drift + gentle bob.
	position += _drift_dir * delta
	position.y = 0.0 + 0.08 * sin(Time.get_ticks_msec() / 350.0)
	if _time_left <= 0.0:
		queue_free()
