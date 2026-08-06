extends Node3D
class_name StonewarrenElder

## =============================================================================
## STONEWARREN ELDER / WARDEN — dialogue-only NPC (opening region flavour)
##
## Built procedurally (no bespoke art yet) so the hub stays self-contained.
## Provides a single greeting line the hub surfaces when the player walks up
## and presses interact. No branching dialogue tree — that is a later pass.
##
## Reusable shape: the other five nations will drop in their own Warden variant
## (same script, different `elder_name` + greeting) — or a generic NPC script.
## =============================================================================

@export var elder_name: String = "Warden Cinder"

var _label: Label3D = null


func _ready() -> void:
	_build()
	if _label != null:
		_label.text = elder_name


func _build() -> void:
	var body := MeshInstance3D.new()
	body.name = "Body"
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.5
	body.mesh = cap
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.30, 0.19)
	body.material_override = mat
	body.position = Vector3(0, 0.85, 0)
	add_child(body)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	head.mesh = sph
	head.position = Vector3(0, 1.85, 0)
	add_child(head)

	_label = Label3D.new()
	_label.name = "Label3D"
	_label.text = elder_name
	_label.position = Vector3(0, 2.5, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	add_child(_label)


## Greeting shown when the player interacts (dialogue-only).
func greeting() -> String:
	return "%s: Welcome, little burrower. The Lantern has waited a long time for one of your kind brave enough to surface. Take your first hero, and let Stonewarren's earth shelter you." % elder_name
