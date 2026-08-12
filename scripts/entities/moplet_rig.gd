class_name MopletRig
extends Skeleton2D

# =============================================================================
# MOPLET CUTOUT RIG CONTROLLER
#
# Owns the Skeleton2D cutout rig for one Moplet (a bundle of rigid PNG pieces
# parented to Bone2D nodes). The bone hierarchy AND the per-part Sprite2D pieces
# are built here in code (not authored in the .tscn) so the rig scene stays free
# of fragile hand-written node data and is trivially tweakable.
#
# Responsibilities:
#   * build the Bone2D hierarchy,
#   * create the per-part Sprite2D pieces,
#   * generate placeholder textures so the pipeline is verifiable BEFORE the real
#     9-piece PNGs (male + female) are delivered,
#   * procedurally build the idle / walk AnimationPlayer clips (ear sway, gentle
#     bob, arm swing, blink) so no keyframe .tscn data is needed,
#   * expose set_part_modulate() so the 5 wardrobe slots (body / ear / eye /
#     blush / sigil) can prove they drive the right piece's modulate.
#
# When the real art lands, drop each PNG onto the matching piece via
# apply_piece_texture(); the bone hierarchy and animations are art-size agnostic
# (pieces just re-centre on their bone).
# =============================================================================

const BONE_DEFS := [
	{"name": "body_bone",  "parent": "",           "pos": Vector2(128, 150), "len": 95.0},
	{"name": "head_bone",  "parent": "body_bone",  "pos": Vector2(0, -95),  "len": 60.0},
	{"name": "eyes_bone",  "parent": "head_bone",  "pos": Vector2(0, -8),   "len": 12.0},
	{"name": "ear_l_bone", "parent": "head_bone",  "pos": Vector2(-52, 6),  "len": 60.0},
	{"name": "ear_r_bone", "parent": "head_bone",  "pos": Vector2(52, 6),   "len": 60.0},
	{"name": "arm_l_bone", "parent": "body_bone",  "pos": Vector2(-52, -52),"len": 70.0},
	{"name": "arm_r_bone", "parent": "body_bone",  "pos": Vector2(52, -52), "len": 70.0},
	{"name": "tail_bone",  "parent": "body_bone",  "pos": Vector2(0, 95),   "len": 40.0},
]

## name, parent bone, local offset (px, +y = down), placeholder size, colour,
## z-index (draw order: tail behind body, then arms/ears, head, blush/sigil, eyes).
const PIECE_DEFS := [
	{"name": "tail",  "bone": "tail_bone",  "offset": Vector2(0, 0),   "size": Vector2(32, 32),  "color": Color(0.40, 0.70, 1.00), "z": 0},
	{"name": "body",  "bone": "body_bone",  "offset": Vector2(0, -55), "size": Vector2(120, 140), "color": Color(0.20, 0.50, 0.90), "z": 10},
	{"name": "arm_l", "bone": "arm_l_bone", "offset": Vector2(0, -30), "size": Vector2(28, 74),  "color": Color(0.30, 0.55, 0.95), "z": 20},
	{"name": "arm_r", "bone": "arm_r_bone", "offset": Vector2(0, -30), "size": Vector2(28, 74),  "color": Color(0.30, 0.55, 0.95), "z": 20},
	{"name": "ear_l", "bone": "ear_l_bone", "offset": Vector2(0, 0),   "size": Vector2(34, 64),  "color": Color(0.55, 0.82, 1.00), "z": 30},
	{"name": "ear_r", "bone": "ear_r_bone", "offset": Vector2(0, 0),   "size": Vector2(34, 64),  "color": Color(0.55, 0.82, 1.00), "z": 30},
	{"name": "head",  "bone": "head_bone",  "offset": Vector2(0, -34), "size": Vector2(86, 76),  "color": Color(0.26, 0.60, 1.00), "z": 40},
	{"name": "blush", "bone": "head_bone",  "offset": Vector2(26, 18), "size": Vector2(28, 14),  "color": Color(1.00, 0.60, 0.66), "z": 50},
	{"name": "sigil", "bone": "body_bone",  "offset": Vector2(0, 18),  "size": Vector2(32, 32),  "color": Color(0.70, 0.50, 1.00), "z": 60},
	{"name": "eyes",  "bone": "eyes_bone",  "offset": Vector2(0, 0),   "size": Vector2(44, 20),  "color": Color(0.95, 0.95, 0.35), "z": 70},
]

var pieces := {}            # name -> Sprite2D
var _anim_player: AnimationPlayer = null
var use_placeholders: bool = true
@export var gender: String = "male"   # which rig PNG set to load (male / female)
const ART_SCALE := 0.05               # real PNGs are ~3000-4000px; scale into the 256px viewport

## Full node paths (relative to this Skeleton2D, the AnimationPlayer's root) for
## every bone. The AnimationPlayer resolves track paths against its root (the
## Skeleton2D parent), so nested bones need their full chain, not just the name.
## Without this, clips silently fail to resolve ("couldn't resolve track") and
## the rig renders static — the AnimationPlayer plays but moves nothing.
const BONE_PATH := {
	"body_bone": "body_bone",
	"head_bone": "body_bone/head_bone",
	"eyes_bone": "body_bone/head_bone/eyes_bone",
	"ear_l_bone": "body_bone/head_bone/ear_l_bone",
	"ear_r_bone": "body_bone/head_bone/ear_r_bone",
	"arm_l_bone": "body_bone/arm_l_bone",
	"arm_r_bone": "body_bone/arm_r_bone",
	"tail_bone": "body_bone/tail_bone",
}


func _ready() -> void:
	# Build the entire Bone2D + piece subtree detached, then attach the finished
	# root bone to `self` via a deferred call. Attaching inside _ready (or
	# bone-by-bone) makes the Skeleton2D solver recompute rests on an incomplete
	# hierarchy and emit a benign det==0 affine_invert ERROR that would otherwise
	# unwind this _ready. Deferring keeps that solver pass out of our call stack
	# (the rig still assembles and animates correctly afterwards).
	var root: Node2D = _build_bones()
	_collect_pieces(root)
	if use_placeholders:
		_generate_placeholder_textures()
	_apply_real_textures()
	_anim_player = get_node_or_null("AnimationPlayer")
	if _anim_player == null:
		_anim_player = get_parent().find_child("AnimationPlayer", true, false) as AnimationPlayer
	build_animations()
	if root != null:
		call_deferred("add_child", root)


# ── Bones (built in code) ─────────────────────────────────────────────────────

func _build_bones() -> Node2D:
	# Build the whole Bone2D chain detached (bones parented only to other bones),
	# returning the root bone. It is attached to `self` later (deferred) so the
	# skeleton solver runs once, on a complete hierarchy.
	var made := {}
	for d in BONE_DEFS:
		var b := Bone2D.new()
		b.name = d.name
		b.position = d.pos
		b.length = d.len
		made[d.name] = b
	var root: Node2D = null
	for d in BONE_DEFS:
		var b: Node2D = made[d.name]
		if d.parent == "":
			root = b
		else:
			var p: Node2D = made.get(d.parent)
			if p != null:
				p.add_child(b)
	return root


# ── Pieces ───────────────────────────────────────────────────────────────────

func _collect_pieces(bone_root: Node2D) -> void:
	# Index every Bone2D by name (find_child only searches descendants, so it
	# misses the root bone itself). Pieces attach to their named bone.
	var by_name := {}
	_index_bones(bone_root, by_name)
	for d in PIECE_DEFS:
		var bone: Node2D = by_name.get(d.bone)
		if bone == null:
			push_warning("MopletRig: bone '%s' missing for piece '%s'." % [d.bone, d.name])
			continue
		var sp := Sprite2D.new()
		sp.name = d.name
		sp.centered = true
		sp.position = d.offset
		sp.z_as_relative = false
		sp.z_index = int(d.z)
		bone.add_child(sp)
		pieces[d.name] = sp


func _index_bones(node: Node, by_name: Dictionary) -> void:
	if node is Bone2D:
		by_name[node.name] = node
	for c in node.get_children():
		_index_bones(c, by_name)


func _generate_placeholder_textures() -> void:
	for d in PIECE_DEFS:
		var sp: Sprite2D = pieces.get(d.name)
		if sp == null:
			continue
		var w := int(d.size.x)
		var h := int(d.size.y)
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(d.color)
		sp.texture = ImageTexture.create_from_image(img)


## Replace a piece's texture with the real, delivered PNG for the current
## `gender` (res://assets/moplet_rig_source/moplet_<gender>_<piece>.png).
## Each piece is anchored so its opaque-art centre sits on its bone (pieces
## just re-centre on their bone), and scaled by ART_SCALE so the ~3000-4000px
## source art fits the 256px rig viewport. Missing/!loadable PNGs keep their
## placeholder, so the rig never errors.
func _apply_real_textures() -> void:
	for d in PIECE_DEFS:
		var sp: Sprite2D = pieces.get(d.name)
		if sp == null:
			continue
		var path := _real_piece_path(d.name)
		if not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		var rel := Vector2.ZERO
		var img := tex.get_image()
		if img != null:
			var used := img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				var canvas_center := Vector2(img.get_width(), img.get_height()) * 0.5
				rel = Vector2(used.get_center()) - canvas_center
		sp.texture = tex
		sp.centered = true
		sp.scale = Vector2(ART_SCALE, ART_SCALE)
		sp.position = -rel * ART_SCALE


func _real_piece_path(piece: String) -> String:
	# Real cutout Moplet PNGs live in assets/moplet_rig_source
	# (moplet_<gender>_<piece>.png). Pieces without a delivered PNG keep their
	# placeholder, so the rig never errors.
	return "res://assets/moplet_rig_source/moplet_%s_%s.png" % [gender, piece]


## Swap a real PNG onto a piece (called once the 9 art files are delivered).
func apply_piece_texture(name: String, tex: Texture2D) -> void:
	var sp: Sprite2D = pieces.get(name)
	if sp != null:
		sp.texture = tex


func get_piece(name: String) -> Sprite2D:
	return pieces.get(name)


## Swap the rig's gender and reload the matching real piece PNGs (male/female).
## Safe to call repeatedly; pieces are rebuilt from the (now-current) gender path.
func set_gender(g: String) -> void:
	gender = g
	_apply_real_textures()


# ── Wardrobe proof (body / ear / eye / blush / sigil) ─────────────────────────

func set_part_modulate(slot: String, color: Color) -> void:
	match slot:
		"body":  _set_mod("body", color)
		"ear":   _set_mod("ear_l", color); _set_mod("ear_r", color)
		"eye":   _set_mod("eyes", color)
		"blush": _set_mod("blush", color)
		"sigil": _set_mod("sigil", color)


func _set_mod(name: String, color: Color) -> void:
	var sp: Sprite2D = pieces.get(name)
	if sp != null:
		sp.modulate = color


## Ear secondary motion (diven from AetherlingProtagonist25D._update_ear_spring).
## The walk/idle animations already rotate the ear bones; this adds a trailing
## lag (lean about Z, the 2D ear pivot axis) on top so the ears physically trail
## behind the travel direction rather than rigidly following the body. Called
## every frame from _process after the AnimationPlayer has posed the bones, so
## it does not accumulate.
func apply_ear_lag(lean: float, _pitch: float) -> void:
	for bname in ["ear_l_bone", "ear_r_bone"]:
		var bone: Node2D = find_child(bname, true, false)
		if bone != null:
			bone.rotation += lean


# ── Procedural animations ─────────────────────────────────────────────────────

func build_animations() -> void:
	var rest_body_y: float = _bone_y("body_bone")
	var idle_tracks := [
		_anim_track("body_bone", "position", [0.0, 0.65, 1.3, 1.95, 2.6],
			[Vector2(128, rest_body_y), Vector2(128, rest_body_y - 4), Vector2(128, rest_body_y),
			 Vector2(128, rest_body_y - 4), Vector2(128, rest_body_y)]),
		_anim_track("body_bone", "rotation", [0.0, 0.65, 1.3, 1.95, 2.6], [0.0, 0.02, 0.0, -0.02, 0.0]),
		_anim_track("head_bone", "rotation", [0.0, 0.65, 1.3, 1.95, 2.6], [0.0, 0.015, 0.0, -0.015, 0.0]),
		_anim_track("ear_l_bone", "rotation", [0.0, 0.65, 1.3, 1.95, 2.6], [0.0, 0.08, 0.0, 0.08, 0.0]),
		_anim_track("ear_r_bone", "rotation", [0.0, 0.65, 1.3, 1.95, 2.6], [0.0, -0.08, 0.0, -0.08, 0.0]),
		_anim_track("eyes_bone", "scale", [0.0, 1.6, 1.9, 2.0, 2.6],
			[Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 0.1), Vector2(1, 1)]),
	]
	_add_animation("idle", 2.6, true, idle_tracks)

	var walk_tracks := [
		_anim_track("arm_l_bone", "rotation", [0.0, 0.3, 0.6], [0.3, -0.3, 0.3]),
		_anim_track("arm_r_bone", "rotation", [0.0, 0.3, 0.6], [-0.3, 0.3, -0.3]),
		_anim_track("body_bone", "position", [0.0, 0.3, 0.6],
			[Vector2(128, rest_body_y - 5), Vector2(128, rest_body_y + 5), Vector2(128, rest_body_y - 5)]),
		_anim_track("body_bone", "rotation", [0.0, 0.3, 0.6], [0.03, -0.03, 0.03]),
		_anim_track("ear_l_bone", "rotation", [0.0, 0.3, 0.6], [0.12, -0.12, 0.12]),
		_anim_track("ear_r_bone", "rotation", [0.0, 0.3, 0.6], [-0.12, 0.12, -0.12]),
		_anim_track("eyes_bone", "scale", [0.0, 0.6], [Vector2(1, 1), Vector2(1, 1)]),
	]
	_add_animation("walk", 0.6, true, walk_tracks)

	# Delve: burrowed crouch (body lowers, arms tuck, ears drop). Loops so the
	# stance reads as a steady underground hunch while delving.
	var delve_tracks := [
		_anim_track("body_bone", "position", [0.0, 0.5, 1.0],
			[Vector2(128, rest_body_y), Vector2(128, rest_body_y + 28), Vector2(128, rest_body_y)]),
		_anim_track("body_bone", "rotation", [0.0, 0.5, 1.0], [0.0, 0.06, 0.0]),
		_anim_track("head_bone", "rotation", [0.0, 0.5, 1.0], [0.0, 0.05, 0.0]),
		_anim_track("arm_l_bone", "rotation", [0.0, 0.5, 1.0], [0.0, 0.5, 0.0]),
		_anim_track("arm_r_bone", "rotation", [0.0, 0.5, 1.0], [0.0, -0.5, 0.0]),
		_anim_track("ear_l_bone", "rotation", [0.0, 0.5, 1.0], [0.0, 0.25, 0.0]),
		_anim_track("ear_r_bone", "rotation", [0.0, 0.5, 1.0], [0.0, -0.25, 0.0]),
	]
	_add_animation("delve", 1.0, true, delve_tracks)

	# Scared: quick vertical hop + ear flail + eye pop. Loops during the brief
	# surface "spooked" beat before settling back to idle.
	var scared_tracks := [
		_anim_track("body_bone", "position", [0.0, 0.25, 0.5],
			[Vector2(128, rest_body_y), Vector2(128, rest_body_y - 12), Vector2(128, rest_body_y)]),
		_anim_track("ear_l_bone", "rotation", [0.0, 0.25, 0.5], [0.0, 0.3, 0.0]),
		_anim_track("ear_r_bone", "rotation", [0.0, 0.25, 0.5], [0.0, -0.3, 0.0]),
		_anim_track("eyes_bone", "scale", [0.0, 0.25, 0.5], [Vector2(1, 1), Vector2(1, 1.3), Vector2(1, 1)]),
	]
	_add_animation("scared", 0.5, true, scared_tracks)


func _bone_y(bone_name: String) -> float:
	var b := find_child(bone_name, true, false) as Node2D
	return b.position.y if b != null else 150.0


static func _anim_track(bone: String, prop: String, times: Array, values: Array) -> Dictionary:
	var path: String = BONE_PATH.get(bone, bone)
	return {"bone": bone, "path": path, "prop": prop, "times": times, "values": values}


func _lib() -> AnimationLibrary:
	if _anim_player == null:
		return null
	if _anim_player.has_animation_library(""):
		return _anim_player.get_animation_library("")
	var lib := AnimationLibrary.new()
	_anim_player.add_animation_library("", lib)
	return lib


func _add_animation(name: String, length: float, loop: bool, tracks: Array) -> void:
	var lib := _lib()
	if lib == null:
		return
	var anim := Animation.new()
	anim.resource_name = name
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for t in tracks:
		var idx := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(idx, "%s:%s" % [t.path, t.prop])
		anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_LINEAR)
		for k in t.times.size():
			anim.track_insert_key(idx, float(t.times[k]), t.values[k])
	if lib.has_animation(name):
		lib.remove_animation(name)
	lib.add_animation(name, anim)
