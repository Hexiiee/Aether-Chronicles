class_name Npc25D
extends Character25D

## =============================================================================
## NPC25D — THE SIX KIN (Phase 3)
##
## A 2.5D Aetherling NPC built on Character25D (the Phase-A base class): a 3D
## body driving a billboarded AnimatedSprite3D with the shared character
## shader. NPCs STAY SPRITES by canon — ARCHITECTURE_25D.md renders every
## character as a billboard, and Blender builds their props/banners, not their
## bodies. This class is the engine-side body for the Six Kin lore
## (scripts/systems/npc_lore_data.gd):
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
