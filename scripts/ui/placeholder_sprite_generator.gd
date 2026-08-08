class_name PlaceholderSpriteGenerator
extends RefCounted

## Utility to generate procedural 2.5D character and monster sprite textures
## for elemental heroes and enemies in the 3D environment.
##
## PHASE A CHANGES (deliverable 6 / alpha-cut):
##   * Alpha is now BINARY. The sprite is either fully opaque or fully
##     transparent - no partial-alpha edge pixels. That is what makes the
##     Character25D alpha-cut shader lossless: with `alpha_scissor = 0.5`,
##     a fragment is either kept whole or discarded, with no fringe or bleed.
##     The old soft aura (alpha < 1.0) simply vanished under the cut and made
##     the glow look broken, so it was replaced by a solid outline ring.
##   * Generated images get mipmaps so they survive heavy minification on the
##     1920x1080 3D stage without shimmering.
##   * `create_hero_texture` / `create_monster_texture` now accept a `frame`
##     index (0..1) so a 2-frame idle bob can be built as real animation frames
##     (AnimatedSprite3D migration, deliverable 2).
##   * Results are cached per (element, kind, frame) so spawning a full combat
##     arena does not re-run the per-pixel loop for every unit.

static var CACHE: Dictionary = {}


static func get_element_color(element_name: String) -> Color:
	match element_name.to_upper():
		"PYRE": return Color(1.0, 0.27, 0.0)      # #FF4500
		"AQUA": return Color(0.12, 0.56, 1.0)     # #1E90FF
		"TERRA": return Color(0.55, 0.27, 0.07)    # #8B4513
		"VENTUS": return Color(0.53, 0.81, 0.92)   # #87CEEB
		"FULMEN": return Color(1.0, 0.84, 0.0)     # #FFD700
		"LUX": return Color(1.0, 0.98, 0.8)       # #FFFACD
		"UMBRA": return Color(0.29, 0.0, 0.51)     # #4B0082
		"GLACIES": return Color(0.0, 1.0, 1.0)     # #00FFFF
		"SONA": return Color(0.86, 0.08, 0.24)    # #DC143C
		"AETHER": return Color(0.93, 0.51, 0.93)   # #EE82EE
		_: return Color(0.7, 0.7, 0.7)


## Build a 2-frame idle SpriteFrames for a hero of `element_name`.
static func create_hero_frames(element_name: String) -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.add_animation(&"idle")
	sf.set_animation_speed(&"idle", 2)
	sf.add_frame(&"idle", create_hero_texture(element_name, 0))
	sf.add_frame(&"idle", create_hero_texture(element_name, 1))
	sf.set_animation_loop(&"idle", true)
	return sf


## Build a 2-frame idle SpriteFrames for a monster of `element_name`.
static func create_monster_frames(element_name: String) -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.add_animation(&"idle")
	sf.set_animation_speed(&"idle", 2)
	sf.add_frame(&"idle", create_monster_texture(element_name, 0))
	sf.add_frame(&"idle", create_monster_texture(element_name, 1))
	sf.set_animation_loop(&"idle", true)
	return sf


static func create_hero_texture(element_name: String, frame: int = 0, size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key := "%s|hero|%d|%d" % [element_name.to_upper(), frame, size.x]
	if CACHE.has(key):
		return CACHE[key]

	# Idle bob: frame 1 lifts the body by a couple of pixels + a tiny squash.
	var bob: int = 3 if frame == 1 else 0
	var squash: float = 0.97 if frame == 1 else 1.0

	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0)) # Transparent background

	var base_col := get_element_color(element_name)
	var border_col := base_col.lightened(0.35)
	var center := Vector2(size.x / 2.0, size.y / 2.0 + bob * 0.5)
	var head_center := Vector2(size.x / 2.0, size.y * 0.28 + float(bob))
	var head_radius := size.x * 0.18
	var body_width := size.x * 0.35 * squash
	var body_top := size.y * 0.42 + float(bob)
	var body_bottom := size.y * 0.85

	# Draw an outer outline ring first (binary alpha), then the fill on top, so
	# the silhouette keeps a crisp dark edge under alpha-cut rendering.
	_draw_outline_border(img, head_center, head_radius, center, body_width, body_top, body_bottom, base_col.darkened(0.55), 6)
	_draw_fill(img, head_center, head_radius, center, body_width, body_top, body_bottom, base_col, border_col)
	# Simple eyes so the silhouette reads as a face.
	_draw_eyes(img, head_center, head_radius)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	tex.resource_local_to_scene = false
	CACHE[key] = tex
	return tex


static func create_monster_texture(element_name: String, frame: int = 0, size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key := "%s|monster|%d|%d" % [element_name.to_upper(), frame, size.x]
	if CACHE.has(key):
		return CACHE[key]

	var wobble: float = 8.0 if frame == 1 else 0.0

	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var base_col := get_element_color(element_name).darkened(0.2)
	var accent_col := get_element_color(element_name).lightened(0.4)
	var center := Vector2(size.x / 2.0, size.y / 2.0)
	var radius := size.x * 0.38

	# Outline + fill, spiky silhouette.
	_draw_monster_outline(img, center, radius, wobble, base_col.darkened(0.6))
	_draw_monster_fill(img, center, radius, wobble, base_col, accent_col)

	# Eyes glow (binary red).
	if img.get_pixel(size.x * 0.35, size.y * 0.4).a > 0.5 or _in_spiky(center, radius, wobble, Vector2(size.x * 0.35, size.y * 0.4)):
		img.set_pixel(int(size.x * 0.35), int(size.y * 0.4), Color(1, 0.1, 0.1, 1))
	if _in_spiky(center, radius, wobble, Vector2(size.x * 0.62, size.y * 0.4)):
		img.set_pixel(int(size.x * 0.62), int(size.y * 0.4), Color(1, 0.1, 0.1, 1))

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	CACHE[key] = tex
	return tex


static func _draw_single_eye(img: Image, head_center: Vector2, head_r: float, side: int) -> void:
	var eye_col := Color(1.0, 1.0, 1.0, 1.0)
	var pos := Vector2(head_center.x + head_r * 0.45 * float(side), head_center.y + head_r * 0.1)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if Vector2(x, y).distance_to(pos) <= head_r * 0.2:
				img.set_pixel(x, y, eye_col)


# ---- internal drawing helpers (all binary-alpha) --------------------------

static func _draw_outline_border(img: Image, head_center: Vector2, head_r: float, center: Vector2, body_w: float, body_top: float, body_bottom: float, col: Color, thickness: int) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				continue # already filled; don't overdraw
			var pos := Vector2(x, y)
			if pos.distance_to(head_center) <= head_r + thickness:
				img.set_pixel(x, y, col)
				continue
			if y >= body_top - thickness and y <= body_bottom + thickness:
				var progress := (y - body_top) / (body_bottom - body_top)
				var w := lerpf(body_w * 0.6, body_w, progress)
				if abs(x - center.x) <= w / 2.0 + thickness:
					img.set_pixel(x, y, col)


static func _draw_fill(img: Image, head_center: Vector2, head_r: float, center: Vector2, body_w: float, body_top: float, body_bottom: float, base_col: Color, border_col: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var pos := Vector2(x, y)
			if pos.distance_to(head_center) <= head_r:
				var dist := pos.distance_to(head_center) / head_r
				var c := base_col.lerp(border_col, 1.0 - dist)
				img.set_pixel(x, y, c)
				continue
			if y >= body_top and y <= body_bottom:
				var progress := (y - body_top) / (body_bottom - body_top)
				var current_w := lerpf(body_w * 0.6, body_w, progress)
				if absf(x - center.x) <= current_w / 2.0:
					var edge_dist := 1.0 - (absf(x - center.x) / (current_w / 2.0))
					var c := base_col.lerp(border_col, edge_dist)
					img.set_pixel(x, y, c)


static func _draw_eyes(img: Image, head_center: Vector2, head_r: float) -> void:
	var eye_col := Color(1.0, 1.0, 1.0, 1.0)
	var left := Vector2(head_center.x - head_r * 0.4, head_center.y)
	var right := Vector2(head_center.x + head_r * 0.4, head_center.y)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var pos := Vector2(x, y)
			if pos.distance_to(left) <= head_r * 0.18 or pos.distance_to(right) <= head_r * 0.18:
				img.set_pixel(x, y, eye_col)


static func _in_spiky(center: Vector2, radius: float, wobble: float, pos: Vector2) -> bool:
	var angle := (pos - center).angle()
	var spike := sin(angle * 6.0) * 8.0 + wobble
	var r_mod := radius + spike
	return pos.distance_to(center) <= r_mod


static func _draw_monster_outline(img: Image, center: Vector2, radius: float, wobble: float, col: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				continue
			var pos := Vector2(x, y)
			if _in_spiky(center, radius, wobble, pos) and not _in_spiky(center, radius - 4.0, wobble, pos):
				img.set_pixel(x, y, col)


static func _draw_monster_fill(img: Image, center: Vector2, radius: float, wobble: float, base_col: Color, accent_col: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var pos := Vector2(x, y)
			var dist := pos.distance_to(center)
			var r_mod := radius + sin((pos - center).angle() * 6.0) * 8.0 + wobble
			if dist <= r_mod - 4.0:
				var norm_dist := dist / maxf(0.001, r_mod)
				var c := base_col.lerp(accent_col, 1.0 - norm_dist)
				img.set_pixel(x, y, c)
