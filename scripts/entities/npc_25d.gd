class_name Npc25D
extends Character25D

## =============================================================================
## NPC25D — THE SIX KIN (Phase 3)
##
## A 2.5D Aetherling NPC built on Character25D (the Phase-A base class): a 3D
## body driving a billboarded AnimatedSprite3D with the shared character
## shader. Since the 2026-08 NPC-animation slice (task 3) the RENDERER defaults
## to a true-3D rigged GLB — the shared Kin NPC body `assets/stonewarren_kit/
## sw_kin_npc.glb` (authored by build_kin_npc.py in the Blender workspace:
## 1.10 m, feet on Y = 0, idle/talk/happy/wave clips, Mat_Kin_* zone materials)
## — while the procedural billboard stays live (hidden, never freed) as the
## `use_3d_model = false` fallback, mirroring AetherlingProtagonist25D's
## renderer swap. `speak()`/`emote_happy()`/`wave()` are the gameplay-facing
## animation verbs; per-nation colours route through set_part_modulate() into
## the GLB's Mat_Kin_* zones. This class is the engine-side body for the Six
## Kin lore (scripts/systems/npc_lore_data.gd):
##
##     Stonewarren Kin are root-callers · Emberhold Kin are ash-dusters
##     Mirrorfen  Kin are reed-breathers · Kitehollow Kin are plume-hoppers
##     Voltspire  Kin are spark-furred  · Dawnvault  Kin are sun-gilded
##
## SPECIES CANON: every Aetherling is 1.10 m — one people, one height. Npc25D
## hard-codes that via `world_height` so no scene can silently resize a kin.
##
## APPEARANCE: the silhouette (head, ears, torso, legs, tail) is generated
## procedurally in the nation's flat-role colours (body/ear/eye from the lore
## registry) plus a per-nation SIGIL drawn on the forehead. The sigil colour
## is NOT authored — it is read through the AccessibilityManager palette
## (nation's native element), so colourblind-mode remapping flows into every
## NPC. The same per-part colour contract the protagonist's wardrobe uses is
## exposed here as set_part_modulate("body"/"ear"/"eye"/"sigil", color) —
## tinting a part regenerates that NPC's cached frames; no other NPC is
## affected.
##
## REUSABLE: dropping any of the six nations into a scene is `Npc25D.new()`
## + `nation_id = "..."` (+ `npc_name`). The hub currently shows three of the
## six (Warden Cinder/Stonewarren, MirrorfenTrader, KitehollowScout); the
## framework is ready for all six.
## =============================================================================
##
## TRUE-3D RENDERER (this file's lower half): the GLB's AnimationPlayer clips
## are re-authored on load by _rebuild_glb_clips() because the Blender 5.2 glTF
## exporter collapses every quaternion rotation channel to 2 static rest keys
## (verified across raw/force-sampled/NLA exports — the shipped aetherling.glb
## and feral_roamer.glb carry the same quirk). The GLB supplies bone rest poses
## + clip names/lengths; _clip_curve() reproduces the build_kin_npc.py curves
## so the NPC actually moves. Same in-engine pattern as AetherlingProtagonist25D.
## =============================================================================

## Shared species height (m). ALL Aetherlings — protagonist, heroes, NPCs.
const AETHERLING_WORLD_HEIGHT := 1.10

## Preload (not class_name) so this script compiles in headless --script runs
## even when the editor's global class cache is stale. The identifier stays
## NpcLoreData so every lookup below resolves against the preload; the editor
## keeps using the registered class. Same pattern as stonewarren_elder.gd.
const NpcLoreData := preload("res://scripts/systems/npc_lore_data.gd")

## Sprite canvas size in pixels (square). Keep in sync with _SILHOUETTE below.
const CANVAS := Vector2i(160, 160)

## Outline thickness around silhouette pieces (binary alpha, like the combat
## sprite generator) so the cut-out reads crisply under alpha-scissor.
const OUTLINE := 4

## 2-frame idle bob (pixels).
const BOB := 3

## Texture cache: one ImageTexture per (nation, palette colours, frame). Keyed
## by colour hex so set_part_modulate() re-tints are cache hits.
static var _frame_cache: Dictionary = {}

## True-3D renderer: the shared Kin NPC body (build_kin_npc.py -> sw_kin_npc.glb).
## 1.10 m, feet on Y = 0, faces glTF -Z, rigged with the cutout bone names and
## 4 clips (idle/talk loops + happy/wave one-shots), Mat_Kin_* zone materials.
const MODEL3D_SCENE: PackedScene = preload("res://assets/stonewarren_kit/sw_kin_npc.glb")

## RENDERER SWAP TOGGLE (default ON for NPCs — task-3 deliverable). When ON, the
## 2D billboard + ShadowMesh are hidden (never freed) and the GLB is driven; the
## species height contract still holds via world_height on the 2D path.
@export var use_3d_model: bool = true

## Live instance of MODEL3D_SCENE (null while use_3d_model is off).
var model: Node3D = null
## The GLB's AnimationPlayer (4 clips rebuilt per-bone in _rebuild_glb_clips).
var model_player: AnimationPlayer = null
var _skel3d: Skeleton3D = null
## Clip names authored to loop; every other clip is a one-shot that returns to
## idle on finish (play_action). One source for loop-mode + auto-return.
const _LOOP_CLIPS: Array[StringName] = [&"idle", &"talk"]
## Per-instance duplicated Mat_Kin_* materials, keyed by name, so tinting one
## NPC never mutates the shared glTF materials. Built once in _setup_3d_model().
var _model_mats: Dictionary = {}
## Tint adapter: part-modulate slots -> GLB zone materials (tail rides body).
const SLOT_TO_KIN_MAT := {
	"body": ["Mat_Kin_Body"],
	"ear": ["Mat_Kin_Ear"],
	"eye": ["Mat_Kin_Eye"],
	"sigil": ["Mat_Kin_Sigil"],
}
## The GLB exports facing glTF -Z (artist +Y); the side-view model is yawed to
## face along the walk axis. Rotation only — never negative scale.
const MODEL_FACE_RIGHT := -PI / 2.0
const MODEL_FACE_LEFT := PI / 2.0
## glTF root + Skeleton3D names in the imported scene (armature object name).
const KIN_RIG_ROOT := "KinNpcRig"
## Clip timing spec (len s / keyframe count) — mirrors build_kin_npc.py. The
## GLB is the timing source; _rebuild_glb_clips() re-authors the tracks because
## the Blender 5.2 glTF exporter collapses quaternion rotation channels.
const KIN_CLIP_SPEC := {
	"idle": {"len": 2.0, "frames": 60},
	"talk": {"len": 2.0, "frames": 60},
	"happy": {"len": 1.4, "frames": 42},
	"wave": {"len": 1.4, "frames": 42},
}

@export_group("NPC Identity")
## RegionData nation id ("stonewarren", "mirrorfen", ...). Choose before the
## node enters the tree (or call apply_nation() later).
@export var nation_id: String = "stonewarren"
## Display name shown on the name tag (e.g. "Warden Cinder").
@export var npc_name: String = "Wanderer"

## Live per-part colours (initialised from the lore registry in _ready).
var body_color: Color = Color("#7A5C3E")
var ear_color: Color = Color("#4E3826")
var eye_color: Color = Color("#26221E")
var sigil_color: Color = Color("#8B4513")

var _label: Label3D = null


func _ready() -> void:
	_build_missing_children()
	world_height = AETHERLING_WORLD_HEIGHT
	reference_animation = &"idle"
	apply_nation(nation_id)
	if use_3d_model:
		_setup_3d_model()


## (Re)apply the lore palette for a nation and rebuild the sprite + name tag.
## Idempotent; safe at runtime (e.g. a later phase swapping a NPC's nation).
func apply_nation(nation_id_new: String) -> void:
	nation_id = nation_id_new
	body_color = NpcLoreData.get_body_color(nation_id)
	ear_color = NpcLoreData.get_ear_color(nation_id)
	eye_color = NpcLoreData.get_eye_color(nation_id)
	# Sigil colour always comes from the AccessibilityManager palette (fallback
	# ElementData) — never authored, so colourblind remaps reach the sprite.
	sigil_color = NpcLoreData.get_sigil_color(nation_id)
	_rebuild_frames()
	_update_label()
	if use_3d_model:
		_apply_model_tints()


# --------------------------------------------------------------------------
# Part-tint API (mirrors the protagonist wardrobe contract: MopletRig /
# SLOT_TO_AE_MAT use the same slot names)
# --------------------------------------------------------------------------

## Re-colour one silhouette part. "tail" maps to the body like the 3D model's
## Mat_Ae_Tail. Frames are regenerated and cached per colour, so re-tinting is
## cheap and never affects another NPC.
func set_part_modulate(slot: String, color: Color) -> bool:
	match slot:
		"body", "tail":
			body_color = color
		"ear":
			ear_color = color
		"eye":
			eye_color = color
		"sigil":
			sigil_color = color
		_:
			return false
	_rebuild_frames()
	_update_label()
	if use_3d_model:
		_tint_model_slot(slot, color)
	return true


## The kin line + name tag, e.g. "Warden Cinder — Root-Caller".
func get_name_tag() -> String:
	return "%s - %s" % [npc_name, NpcLoreData.get_kin_name(nation_id)]


## Generic greeting (lore registry line, role-agnostic). Subclasses such as
## the trader/scout override with role-flavoured lines backed by the same lore.
func greeting(index: int = 0) -> String:
	return "%s: %s" % [npc_name, NpcLoreData.get_greeting(nation_id, index)]


## The nation's soil lore line (how the Gate shaped this kin).
func get_soil_lore() -> String:
	return NpcLoreData.get_soil_lore(nation_id)


# --------------------------------------------------------------------------
# NPC animation verbs (true-3D renderer)
# --------------------------------------------------------------------------

## Speak during dialogue (talk clip, loop). No-op returning false on the 2D
## path. Call stop_speaking() when the dialogue panel closes.
func speak() -> bool:
	if not use_3d_model:
		return false
	return play_animation(&"talk")


## End dialogue talking and settle back to idle.
func stop_speaking() -> void:
	if use_3d_model and model_player != null and model_player.current_animation == &"talk":
		play_animation(&"idle")


## Quest accept/reward bounce (happy one-shot, auto-returns to idle).
func emote_happy() -> bool:
	if not use_3d_model:
		return false
	return play_action(&"happy")


## Greeting wave (wave one-shot, auto-returns to idle).
func wave() -> bool:
	if not use_3d_model:
		return false
	return play_action(&"wave")


func is_speaking() -> bool:
	return use_3d_model and model_player != null and model_player.current_animation == &"talk"


# --------------------------------------------------------------------------
# True-3D renderer (use_3d_model = true)
# --------------------------------------------------------------------------

## Swap the renderer to the shared Kin GLB: hide (never free) the 2D billboard
## and blob shadow, instantiate the model, rebuild the animation tracks (the
## glTF export collapses quaternion channels), duplicate the zone materials per
## instance, apply the stored nation tints, and start the idle loop.
func _setup_3d_model() -> void:
	var sprite_node := get_node_or_null(^"Sprite")
	if sprite_node != null:
		sprite_node.visible = false
	var shadow_node := get_node_or_null(^"ShadowMesh")
	if shadow_node != null:
		shadow_node.visible = false
	model = MODEL3D_SCENE.instantiate()
	model.name = "Model3D"
	add_child(model)
	# glTF import nests the AnimationPlayer directly under the scene root.
	model_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel3d = model.find_child("Skeleton3D", true, false) as Skeleton3D

	# The glTF export collapsed every quaternion rotation channel to 2 static
	# rest keys (see the class doc). Rebuild ALL bone tracks from the same curve
	# math as build_kin_npc.py so idle/talk/happy/wave actually animate.
	_rebuild_glb_clips()

	_duplicate_kin_materials()
	# Nation colours stored before the model existed must reach the zones.
	_apply_model_tints()
	play_animation(&"idle")


## Rebuild every GLB clip so each one drives ALL rig bones (and the body bob).
## The Blender 5.2 glTF exporter collapses quaternion rotation channels to 2
## static rest keys regardless of export config, so the exported tracks are
## thrown away and re-authored from _clip_curve() — identical keyframe math to
## build_kin_npc.py — with the correct loop mode. The GLB remains the source of
## timing (clip length + frame count) and bone rest poses.
func _rebuild_glb_clips() -> void:
	if model_player == null or _skel3d == null:
		return
	for clip in KIN_CLIP_SPEC.keys():
		var s: Dictionary = KIN_CLIP_SPEC[clip]
		var anim := model_player.get_animation(clip)
		if anim == null:
			continue
		anim.loop_mode = Animation.LOOP_LINEAR if _is_loop_clip(clip) else Animation.LOOP_NONE
		while anim.get_track_count() > 0:
			anim.remove_track(0)
		var n: int = s.frames
		var sample0: Dictionary = _clip_curve(clip, 0.0)
		for bname in sample0.keys():
			var track_path := "%s/Skeleton3D:%s" % [KIN_RIG_ROOT, bname]
			var d: Dictionary = sample0[bname]
			if d.has("rot"):
				var ti := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(ti, track_path)
				for f in n:
					var t := float(f) / float(n - 1)
					var dd: Dictionary = _clip_curve(clip, t)[bname]
					var ax: Vector3 = dd["rot"][0]
					var ang: float = dd["rot"][1]
					anim.track_insert_key(ti, t * s.len, _q_world_skel(bname, ax, ang))
			if d.has("pos"):
				var ti := anim.add_track(Animation.TYPE_POSITION_3D)
				anim.track_set_path(ti, track_path)
				for f in n:
					var t := float(f) / float(n - 1)
					var dd: Dictionary = _clip_curve(clip, t)[bname]
					anim.track_insert_key(ti, t * s.len, Vector3(0, 0, dd["pos"]))


## Keyframe curves for the Kin clips (same math as build_kin_npc.py). Returns
## { bone_name: {"rot":[axis,angle], "pos":z} } at normalized t in [0,1].
static func _clip_curve(clip: String, t: float) -> Dictionary:
	var w := 2.0 * PI * t
	var w2 := 4.0 * PI * t
	match clip:
		"idle":
			return {
				"body_bone": {"pos": 0.012 * sin(2.0 * w), "rot": [Vector3(0, 1, 0), 0.015 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.015 * sin(w + 0.5)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.06 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.06 * sin(w)]},
				"arm_l_bone": {"rot": [Vector3(0, 1, 0), 0.03 * sin(w + 1.0)]},
				"arm_r_bone": {"rot": [Vector3(0, 1, 0), -0.03 * sin(w + 1.0)]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.12 * sin(w + 1.2)]},
			}
		"talk":
			return {
				"body_bone": {"pos": 0.020 * abs(sin(w2)), "rot": [Vector3(0, 1, 0), 0.03 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.07 * sin(w2) + 0.02 * sin(w)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.09 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.09 * sin(w)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.12 * sin(w2 + 1.0)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), 0.35 * sin(w2)]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.18 * sin(w2)]},
			}
		"happy":
			var body_z: float
			var arm_l: float
			var arm_r: float
			var head_x: float
			var ear: float
			var tail: float
			var yaw: float
			if t < 0.25:
				var u := t / 0.25
				body_z = -0.05 * u
				arm_l = 0.25 * u
				arm_r = -0.25 * u
				head_x = 0.10 * u
				ear = 0.15 * u
				tail = 0.10 * u
				yaw = -0.04 * u
			elif t < 0.60:
				var u := (t - 0.25) / 0.35
				var arc := sin(PI * u)
				body_z = -0.05 + 0.20 * arc
				arm_l = 0.25 + 0.75 * arc
				arm_r = -0.25 - 0.85 * arc
				head_x = 0.10 - 0.16 * arc
				ear = 0.15 + 0.25 * arc
				tail = 0.10 + 0.30 * arc
				yaw = -0.04 + 0.08 * arc
			elif t < 0.85:
				var u := (t - 0.60) / 0.25
				var arc := cos(PI * u)
				body_z = 0.15 - 0.12 * arc
				arm_l = 1.00 - 0.10 * u
				arm_r = -1.10 + 0.10 * u
				head_x = -0.06 + 0.03 * u
				ear = 0.40 * (1.0 - u)
				tail = 0.40 - 0.10 * u
				yaw = 0.04 * (1.0 - u)
			else:
				var u := (t - 0.85) / 0.15
				body_z = 0.03 * (1.0 - u)
				arm_l = 0.90 * (1.0 - u)
				arm_r = -1.00 * (1.0 - u)
				head_x = -0.03 * (1.0 - u)
				ear = 0.30 * (1.0 - u)
				tail = 0.30 * (1.0 - u)
				yaw = 0.0
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), yaw]},
				"head_bone": {"rot": [Vector3(1, 0, 0), head_x]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), ear]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -ear]},
				"arm_l_bone": {"rot": [Vector3(0, 1, 0), arm_l]},
				"arm_r_bone": {"rot": [Vector3(0, 1, 0), arm_r]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), tail]},
			}
		"wave":
			var arm_r: float
			var arm_l: float
			var head_x: float
			var ear: float
			var tail: float
			var yaw: float
			var body_z: float
			if t < 0.28:
				var u := t / 0.28
				arm_r = -1.30 * u
				arm_l = 0.10 * u
				head_x = 0.04 * u
				yaw = 0.03 * u
				body_z = 0.02 * u
				ear = 0.0
				tail = 0.0
			elif t < 0.78:
				var u := (t - 0.28) / 0.50
				var wob := sin(6.0 * PI * u)
				arm_r = -1.30 + 0.30 * wob
				arm_l = 0.10
				head_x = 0.04 + 0.03 * wob
				yaw = 0.03 * (1.0 - u)
				body_z = 0.02 + 0.015 * abs(wob)
				ear = 0.20 * wob
				tail = 0.25 * wob
			else:
				var u := (t - 0.78) / 0.22
				arm_r = -1.30 * (1.0 - u)
				arm_l = 0.10 * (1.0 - u)
				head_x = 0.04 * (1.0 - u)
				yaw = 0.0
				body_z = 0.02 * (1.0 - u)
				ear = 0.0
				tail = 0.0
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), yaw]},
				"head_bone": {"rot": [Vector3(1, 0, 0), head_x]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), ear]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -ear]},
				"arm_l_bone": {"rot": [Vector3(0, 1, 0), arm_l]},
				"arm_r_bone": {"rot": [Vector3(0, 1, 0), arm_r]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.0]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), tail]},
			}
	return {}


## Local-quaternion for a rotation track given the bone's glTF rest pose, so the
## clip rotates the bone relative to its authored rest (matches build_kin_npc.py).
func _q_world_skel(bone_name: String, axis: Vector3, angle: float) -> Quaternion:
	var bi := _skel3d.find_bone(bone_name)
	var rest := _skel3d.get_bone_rest(bi)
	# Guard degenerate rest bases (zero/non-uniform-scale rest -> "det == 0" error
	# from get_rotation_quaternion()). Skip the rest inversion for those bones.
	if rest.basis.determinant() < 0.0001:
		return Quaternion(axis, angle)
	var rest_q := rest.basis.get_rotation_quaternion()
	return rest_q.inverse() * Quaternion(axis, angle)


## Duplicate every Mat_Kin_* zone material PER INSTANCE before the first tint.
## The imported glTF zones share one material resource across meshes; mutating
## it would bleed tints across instances and across L/R meshes.
func _duplicate_kin_materials() -> void:
	_model_mats.clear()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := child as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		for s in mesh_inst.mesh.get_surface_count():
			var mat := mesh_inst.get_active_material(s)
			if mat == null or not String(mat.resource_name).begins_with("Mat_Kin_"):
				continue
			var key := String(mat.resource_name)
			var dup: StandardMaterial3D = _model_mats.get(key)
			if dup == null:
				dup = mat.duplicate() as StandardMaterial3D
				_model_mats[key] = dup
			mesh_inst.set_surface_override_material(s, dup)


## Push the current nation palette into the GLB zone materials (idempotent).
func _apply_model_tints() -> void:
	if not use_3d_model:
		return
	_tint_model_slot("body", body_color)
	_tint_model_slot("ear", ear_color)
	_tint_model_slot("eye", eye_color)
	_tint_model_slot("sigil", sigil_color)


## Re-tint the GLB zone material(s) for one part-modulate slot.
func _tint_model_slot(slot: String, color: Color) -> void:
	for key in SLOT_TO_KIN_MAT.get(slot, []):
		var mat: StandardMaterial3D = _model_mats.get(key)
		if mat != null:
			mat.albedo_color = color


## 3D-path play_animation override: drive the GLB AnimationPlayer (clips rebuilt
## complete + loopable); 2D path falls back to the billboard.
func play_animation(anim: StringName, restart: bool = false) -> bool:
	if use_3d_model:
		if model_player == null:
			return false
		if not model_player.has_animation(anim):
			if model_player.has_animation(reference_animation):
				model_player.play(reference_animation)
			return false
		if restart or model_player.current_animation != anim:
			model_player.play(anim)
		elif not model_player.is_playing():
			model_player.play(anim)
		return true
	return super.play_animation(anim, restart)


## True if the clip is authored to loop (idle/talk). One-shots return to idle.
func _is_loop_clip(clip: StringName) -> bool:
	return clip in _LOOP_CLIPS


## One-shot action playback (3D path): plays a non-looping clip (happy/wave) and
## automatically returns to idle when it finishes. Loops passed in here just play
## as-is. Returns false — and falls back to idle — if the model path is off.
func play_action(anim: StringName) -> bool:
	if not use_3d_model or model_player == null:
		return false
	if not model_player.has_animation(anim):
		play_animation(&"idle")
		return false
	if not model_player.is_connected("animation_finished", _on_action_finished):
		model_player.animation_finished.connect(_on_action_finished)
	if _is_loop_clip(anim):
		play_animation(anim)
	else:
		model_player.play(anim)
	return true


## Auto-return to idle after a one-shot clip finishes (loops never fire
## animation_finished, so this only triggers for one-shots).
func _on_action_finished(anim_name: StringName) -> void:
	if use_3d_model and not _is_loop_clip(anim_name):
		play_animation(&"idle")


## Rotation-based facing for the 3D path: a yaw flips the model left/right.
## Negative scale would mirror the skinned glTF normals, so the 3D path never
## uses it. The 2D billboard keeps its flip_h.
func face_direction(dir_x: float) -> void:
	if use_3d_model:
		if model == null or is_zero_approx(dir_x):
			return
		model.rotation.y = MODEL_FACE_LEFT if dir_x < 0.0 else MODEL_FACE_RIGHT
		return
	super.face_direction(dir_x)


# --------------------------------------------------------------------------
# Procedural silhouette
# --------------------------------------------------------------------------

## Build the AnimatedSprite3D "Sprite" (the base class's contract), the blob
## shadow and the name tag — all created at runtime so scenes only need the
## script node.
func _build_missing_children() -> void:
	if get_node_or_null(^"Sprite") == null:
		var sp := AnimatedSprite3D.new()
		sp.name = "Sprite"
		add_child(sp)
	if get_node_or_null(^"ShadowMesh") == null:
		var sm := MeshInstance3D.new()
		sm.name = "ShadowMesh"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.4
		cyl.bottom_radius = 0.5
		cyl.height = 0.05
		sm.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0, 0, 0, 0.3)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material_override = mat
		sm.position = Vector3(0, 0.02, 0)
		add_child(sm)
	if _label == null or not is_instance_valid(_label):
		_label = Label3D.new()
		_label.name = "Label3D"
		_label.position = Vector3(0, 1.6, 0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 26
		_label.outline_size = 8
		_label.outline_modulate = Color(0.1, 0.08, 0.05, 0.9)
		add_child(_label)


func _update_label() -> void:
	if _label == null:
		return
	_label.text = get_name_tag()
	_label.modulate = sigil_color


func _rebuild_frames() -> void:
	if sprite == null:
		# Configure lazily: idempotent in the base class, so it is safe both
		# from _ready (before any explicit configure) and at runtime.
		configure_character25d()
	if sprite == null:
		return
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.set_animation_speed(&"idle", 2)
	frames.add_frame(&"idle", _make_frame(0))
	frames.add_frame(&"idle", _make_frame(1))
	frames.set_animation_loop(&"idle", true)
	set_sprite_frames(frames, &"idle")


func _frame_key(frame: int) -> String:
	return "npc|%s|%s|%s|%s|%s|%d" % [
		NpcLoreData.get_sigil_shape(nation_id),
		body_color.to_html(true), ear_color.to_html(true),
		eye_color.to_html(true), sigil_color.to_html(true), frame,
	]


## One idle-bob frame of the chibi Aetherling silhouette. All pixels are
## binary-alpha (a = 1.0) so the Character25D alpha-scissor pipeline is lossless.
func _make_frame(frame: int) -> ImageTexture:
	var key := _frame_key(frame)
	if _frame_cache.has(key):
		return _frame_cache[key]

	var img := Image.create(CANVAS.x, CANVAS.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var bob := BOB if frame == 1 else 0
	var squash: float = 0.97 if frame == 1 else 1.0
	var outline := body_color.darkened(0.5)
	var shape := NpcLoreData.get_sigil_shape(nation_id)

	# Ears (behind the head) — tall rounded stalks, tilted outward.
	_ellipse(img, Vector2(52, 26 - bob), 12 + OUTLINE, 24 + OUTLINE, outline, -0.18)
	_ellipse(img, Vector2(52, 26 - bob), 12, 24, ear_color, -0.18)
	_ellipse(img, Vector2(108, 26 - bob), 12 + OUTLINE, 24 + OUTLINE, outline, 0.18)
	_ellipse(img, Vector2(108, 26 - bob), 12, 24, ear_color, 0.18)

	# Head (round, the species' soft chibi face).
	_ellipse(img, Vector2(80, 56 - bob), 34 + OUTLINE, 34 + OUTLINE, outline)
	_ellipse(img, Vector2(80, 56 - bob), 34, 34, body_color)

	# Tail nub (peeks out behind the torso, body colour like the 3D rig).
	_ellipse(img, Vector2(108, 116 - bob), 12 + OUTLINE, 9 + OUTLINE, outline, -0.35)
	_ellipse(img, Vector2(108, 116 - bob), 12, 9, body_color, -0.35)

	# Torso + stubby legs.
	var body_cy := 108.0 - float(bob) * 0.5
	var ry: float = 32.0 * squash
	_ellipse(img, Vector2(80, body_cy), 30 + OUTLINE, ry + OUTLINE, outline)
	_ellipse(img, Vector2(80, body_cy), 30, ry, body_color)
	_ellipse(img, Vector2(66, 140), 9 + OUTLINE, 7 + OUTLINE, outline)
	_ellipse(img, Vector2(66, 140), 9, 7, body_color)
	_ellipse(img, Vector2(94, 140), 9 + OUTLINE, 7 + OUTLINE, outline)
	_ellipse(img, Vector2(94, 140), 9, 7, body_color)

	# Eyes (dark; the face reads through any colourblind palette).
	_circle(img, Vector2(66, 54 - bob), 4.5, eye_color)
	_circle(img, Vector2(94, 54 - bob), 4.5, eye_color)

	# Nation sigil on the forehead (above the eyes, between the ears).
	_draw_sigil(img, shape, Vector2(80, 32 - bob), sigil_color)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	tex.resource_local_to_scene = false
	_frame_cache[key] = tex
	return tex


# ---- drawing helpers (all binary alpha) -------------------------------------

static func _circle(img: Image, c: Vector2, r: float, col: Color) -> void:
	_ellipse(img, c, r, r, col)


static func _ellipse(img: Image, c: Vector2, rx: float, ry: float, col: Color, rot: float = 0.0) -> void:
	var cosr := cos(rot)
	var sinr := sin(rot)
	var x0 := maxi(0, int(c.x - rx) - 1)
	var x1 := mini(img.get_width() - 1, int(c.x + rx) + 1)
	var y0 := maxi(0, int(c.y - ry) - 1)
	var y1 := mini(img.get_height() - 1, int(c.y + ry) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) - c.x
			var dy := float(y) - c.y
			var lx := dx * cosr + dy * sinr
			var ly := -dx * sinr + dy * cosr
			if (lx * lx) / (rx * rx) + (ly * ly) / (ry * ry) <= 1.0:
				img.set_pixel(x, y, col)


static func _stroke(img: Image, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var steps := maxi(2, int(a.distance_to(b)))
	for i in range(steps + 1):
		_circle(img, a.lerp(b, float(i) / float(steps)), width * 0.5, col)


## Per-nation sigil marks, drawn ~2px stroked on the forehead.
static func _draw_sigil(img: Image, shape: String, c: Vector2, col: Color) -> void:
	match shape:
		"root":  # earthen branch with a taproot — the root-callers' mark
			_stroke(img, c + Vector2(0, -6), c + Vector2(0, 8), 2.4, col)
			_stroke(img, c + Vector2(0, -2), c + Vector2(-7, -6), 2.0, col)
			_stroke(img, c + Vector2(0, -2), c + Vector2(7, -6), 2.0, col)
			_stroke(img, c + Vector2(0, 8), c + Vector2(-4, 12), 2.0, col)
		"flame":  # teardrop hearth-flame — the ash-dusters' ember
			_circle(img, c + Vector2(0, 4), 5.0, col)
			_stroke(img, c + Vector2(-4, 4), c + Vector2(0, -7), 2.0, col)
			_stroke(img, c + Vector2(4, 4), c + Vector2(0, -7), 2.0, col)
		"reed":  # two swaying reeds — the reed-breathers' mark
			_stroke(img, c + Vector2(-5, -6), c + Vector2(-3, 8), 2.0, col)
			_stroke(img, c + Vector2(5, -6), c + Vector2(3, 8), 2.0, col)
		"plume":  # three stacked chevrons — the plume-hoppers' flight mark
			_stroke(img, c + Vector2(-8, -5), c + Vector2(0, -9), 2.0, col)
			_stroke(img, c + Vector2(0, -9), c + Vector2(8, -5), 2.0, col)
			_stroke(img, c + Vector2(-8, 0), c + Vector2(0, -4), 2.0, col)
			_stroke(img, c + Vector2(0, -4), c + Vector2(8, 0), 2.0, col)
			_stroke(img, c + Vector2(-8, 5), c + Vector2(0, 1), 2.0, col)
			_stroke(img, c + Vector2(0, 1), c + Vector2(8, 5), 2.0, col)
		"spark":  # storm zigzag — the spark-furred' charge
			_stroke(img, c + Vector2(-4, -8), c + Vector2(4, -2), 2.2, col)
			_stroke(img, c + Vector2(4, -2), c + Vector2(-3, 2), 2.2, col)
			_stroke(img, c + Vector2(-3, 2), c + Vector2(4, 8), 2.2, col)
		"sun":  # disc with rays — the sun-gilded' first-light mark
			_circle(img, c, 4.0, col)
			for i in range(8):
				var ang := TAU * float(i) / 8.0
				_stroke(img, c + Vector2(cos(ang), sin(ang)) * 5.5,
					c + Vector2(cos(ang), sin(ang)) * 9.0, 2.0, col)
		_:
			_circle(img, c, 4.0, col)
