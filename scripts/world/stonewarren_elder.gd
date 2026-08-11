extends Node3D
class_name StonewarrenElder

## =============================================================================
## STONEWARREN ELDER / WARDEN — dialogue NPC (opening region flavour) +
## "First Roamer" quest-giver (2026-08-11, L2 quest slice)
##
## Built procedurally (no bespoke art yet) so the hub stays self-contained.
## The hub surfaces one greeting line when the player walks up and presses
## interact — and the greeting is STATE-AWARE: it hooks the player toward the
## Hollow Wilds and offers the "First Roamer" quest, tracks progress once
## accepted, and on report-back names the reward and foreshadows the
## Stonewarding questline (the design doc's planned §14.8 traversal gate).
##
## Quest state lives in GameManager.player_flags (three booleans, see consts
## below) so it rides the unified save envelope exactly like every other flag.
## The accept choice and the reward grant live in the hub (stonewarren_hub.gd);
## the victory listener lives in feral_roamer.gd. The Elder only owns its
## dialogue and the flag names — one source of truth.
##
## Reusable shape: the other five nations will drop in their own Warden variant
## (same script, different `elder_name` + greeting) — or a generic NPC script.
## =============================================================================

@export var elder_name: String = "Warden Cinder"

## "First Roamer" quest state flags (persisted via GameManager.player_flags).
const QUEST_FLAG_ACCEPTED := "quest_first_roamer_accepted"
const QUEST_FLAG_DONE := "quest_first_roamer_done"
const QUEST_FLAG_REWARDED := "quest_first_roamer_rewarded"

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


## Greeting shown when the player interacts. State-aware "First Roamer" quest:
## pre-accept it hooks the player toward the Hollow Wilds; once accepted it
## tracks progress; once a wilds roamer has been bested it names the reward
## and foreshadows the Stonewarding questline (design doc §14.8).
func greeting() -> String:
	var gm := _get_gm()
	var accepted: bool = gm != null and gm.get_player_flag(QUEST_FLAG_ACCEPTED, false)
	if not accepted:
		return "%s: Welcome, little burrower. The Hollow Wilds stir past the north wall - the Gate's breath made them hungry. Best one of their feral roamers and the warren's hoard will remember you. Will you face them?" % elder_name
	var done: bool = gm != null and gm.get_player_flag(QUEST_FLAG_DONE, false)
	if not done:
		return "%s: The north gate stands open, little burrower. Find the feral prowling the wilds, best it, and bring the tale back to me." % elder_name
	return "%s: You bested one of the Gate's feral! The loam hums with your first hunt. Take the warren's hoard - and when you are ready, the Stonewarding way waits beyond the cliffs." % elder_name


func _get_gm() -> Node:
	return get_node_or_null("/root/GameManager")
