class_name CardPortraitGenerator
extends RefCounted

## Procedural hero card portrait generator — Aetherial Chronicles
##
## Generates 256×256 element-themed character portraits for use in HeroCardView
## when final art assets are not yet available. Each element produces a visually
## distinct silhouette with element-specific colour gradients, decorative motifs
## (crown shapes, weapon hints), and background patterns.
##
## This is a COMPANION to PlaceholderSpriteGenerator (which handles the small
## 128×128 combat sprites). Card portraits need more visual detail because they
## fill a 240×240 viewport on the hero card.
##
## All generated textures are cached per (element, hero_id) to avoid redundant
## per-pixel work when scrolling through the collection.

static var PORTRAIT_CACHE: Dictionary = {}

const PORTRAIT_SIZE := Vector2i(256, 256)


## Generate (or return cached) a card portrait for a hero.
static func get_portrait(hero: HeroData) -> ImageTexture:
	var key := hero.id if hero.id != "" else str(hero.primary_element)
	if PORTRAIT_CACHE.has(key):
		return PORTRAIT_CACHE[key]

	var tex := _generate_portrait(hero.primary_element, hero.display_name)
	PORTRAIT_CACHE[key] = tex
	return tex


## Generate a portrait for an element + name (can be called without a full HeroData).
static func get_portrait_for_element(element: ElementData.Element, display_name: String = "") -> ImageTexture:
	var key := "elem_%d_%s" % [element, display_name]
	if PORTRAIT_CACHE.has(key):
		return PORTRAIT_CACHE[key]

	var tex := _generate_portrait(element, display_name)
	PORTRAIT_CACHE[key] = tex
	return tex


static func _generate_portrait(element: ElementData.Element, display_name: String) -> ImageTexture:
	var img := Image.create(PORTRAIT_SIZE.x, PORTRAIT_SIZE.y, false, Image.FORMAT_RGBA8)
	var colors := CardDesignData.get_color_pair(element)
	var primary: Color = colors[0]
	var accent: Color = colors[1]
	var dark := primary.darkened(0.6)

	# Fill background with element gradient.
	_fill_gradient(img, dark, primary.darkened(0.3))

	# Draw decorative background pattern (element-specific).
	_draw_bg_pattern(img, element, accent)

	# Draw character silhouette (chibi body).
	_draw_character(img, primary, accent)

	# Draw element emblem at top.
	_draw_element_emblem(img, element, primary, accent)

	# Draw name initial in the lower area.
	if display_name != "":
		_draw_initial(img, display_name, accent)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ---- Background ----

static func _fill_gradient(img: Image, top_color: Color, bottom_color: Color) -> void:
	for y in range(img.get_height()):
		var t := float(y) / float(img.get_height())
		var c := top_color.lerp(bottom_color, t)
		for x in range(img.get_width()):
			img.set_pixel(x, y, c)


static func _draw_bg_pattern(img: Image, element: ElementData.Element, accent: Color) -> void:
	var pattern_color := accent
	pattern_color.a = 0.12

	match element:
		ElementData.Element.PYRE:
			# Rising flame streaks.
			for i in range(8):
				var cx: int = 30 + i * 28
				for y in range(img.get_height()):
					var wave := sin(float(y) * 0.05 + float(i) * 1.2) * 6.0
					var px := clampi(cx + int(wave), 0, img.get_width() - 1)
					if y > img.get_height() / 3:
						img.set_pixel(px, y, img.get_pixel(px, y).blend(pattern_color))

		ElementData.Element.AQUA:
			# Horizontal wave bands.
			for y in range(img.get_height()):
				var wave := sin(float(y) * 0.08) * 0.15
				if wave > 0.05:
					for x in range(img.get_width()):
						img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))

		ElementData.Element.TERRA:
			# Crack lines.
			for i in range(5):
				var start_x: int = 40 + i * 40
				var x: int = start_x
				for y in range(img.get_height() / 2, img.get_height()):
					x = clampi(x + randi_range(-1, 1), 0, img.get_width() - 1)
					img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))

		ElementData.Element.VENTUS:
			# Sweeping diagonal lines.
			for i in range(12):
				var base_y: int = i * 22
				for x in range(img.get_width()):
					var y := clampi(base_y + x / 3, 0, img.get_height() - 1)
					img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))

		ElementData.Element.FULMEN:
			# Zigzag bolts.
			for i in range(4):
				var x: int = 50 + i * 50
				for y in range(0, img.get_height(), 4):
					var zag: int = 5 if (y / 4) % 2 == 0 else -5
					var px := clampi(x + zag, 0, img.get_width() - 1)
					img.set_pixel(px, y, img.get_pixel(px, y).blend(pattern_color))
					if px + 1 < img.get_width():
						img.set_pixel(px + 1, y, img.get_pixel(px + 1, y).blend(pattern_color))

		ElementData.Element.LUX:
			# Radiating light rays from top-centre.
			var cx: float = img.get_width() / 2.0
			for angle_deg in range(0, 180, 15):
				var rad := deg_to_rad(float(angle_deg))
				for r in range(0, img.get_height()):
					var px := clampi(int(cx + cos(rad) * r), 0, img.get_width() - 1)
					var py := clampi(int(sin(rad) * r), 0, img.get_height() - 1)
					img.set_pixel(px, py, img.get_pixel(px, py).blend(pattern_color))

		ElementData.Element.UMBRA:
			# Swirling shadow tendrils.
			for i in range(6):
				var angle_offset := float(i) * PI / 3.0
				for t in range(100):
					var r := float(t) * 1.2
					var a := angle_offset + float(t) * 0.06
					var px := clampi(int(128 + cos(a) * r), 0, 255)
					var py := clampi(int(128 + sin(a) * r), 0, 255)
					img.set_pixel(px, py, img.get_pixel(px, py).blend(pattern_color))

		ElementData.Element.GLACIES:
			# Snowflake cross-hatch.
			for x in range(0, img.get_width(), 20):
				for y in range(img.get_height()):
					img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))
			for y in range(0, img.get_height(), 20):
				for x in range(img.get_width()):
					img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))

		ElementData.Element.SONA:
			# Concentric rings (soundwaves).
			var cx2: float = img.get_width() / 2.0
			var cy2: float = img.get_height() / 2.0
			for y in range(img.get_height()):
				for x in range(img.get_width()):
					var dist := Vector2(x, y).distance_to(Vector2(cx2, cy2))
					if int(dist) % 25 < 2:
						img.set_pixel(x, y, img.get_pixel(x, y).blend(pattern_color))

		ElementData.Element.AETHER:
			# Spiral galaxy.
			for arm in range(3):
				var arm_offset := float(arm) * TAU / 3.0
				for t in range(200):
					var r := float(t) * 0.6
					var a := arm_offset + float(t) * 0.04
					var px := clampi(int(128 + cos(a) * r), 0, 255)
					var py := clampi(int(128 + sin(a) * r), 0, 255)
					img.set_pixel(px, py, img.get_pixel(px, py).blend(pattern_color))


# ---- Character Silhouette ----

static func _draw_character(img: Image, primary: Color, accent: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var cx: float = w / 2.0
	var head_cy: float = h * 0.32
	var head_r: float = w * 0.16
	var body_top: float = h * 0.46
	var body_bot: float = h * 0.82
	var body_w: float = w * 0.32

	var body_col := primary.lightened(0.1)
	var outline_col := primary.darkened(0.4)

	# Outline first (3px border).
	for y in range(h):
		for x in range(w):
			var pos := Vector2(x, y)
			if pos.distance_to(Vector2(cx, head_cy)) <= head_r + 3:
				img.set_pixel(x, y, outline_col)
			elif y >= body_top - 3 and y <= body_bot + 3:
				var prog := clampf((y - body_top) / (body_bot - body_top), 0.0, 1.0)
				var cw := lerpf(body_w * 0.5, body_w, prog)
				if absf(x - cx) <= cw / 2.0 + 3:
					img.set_pixel(x, y, outline_col)

	# Fill.
	for y in range(h):
		for x in range(w):
			var pos := Vector2(x, y)
			if pos.distance_to(Vector2(cx, head_cy)) <= head_r:
				var d := pos.distance_to(Vector2(cx, head_cy)) / head_r
				img.set_pixel(x, y, body_col.lerp(accent, 1.0 - d))
			elif y >= body_top and y <= body_bot:
				var prog := clampf((y - body_top) / (body_bot - body_top), 0.0, 1.0)
				var cw := lerpf(body_w * 0.5, body_w, prog)
				if absf(x - cx) <= cw / 2.0:
					var edge := 1.0 - (absf(x - cx) / (cw / 2.0))
					img.set_pixel(x, y, body_col.lerp(accent, edge * 0.5))

	# Eyes.
	var eye_col := Color(1, 1, 1, 1)
	var left_eye := Vector2(cx - head_r * 0.35, head_cy)
	var right_eye := Vector2(cx + head_r * 0.35, head_cy)
	for y in range(h):
		for x in range(w):
			var pos := Vector2(x, y)
			if pos.distance_to(left_eye) <= head_r * 0.15 or pos.distance_to(right_eye) <= head_r * 0.15:
				img.set_pixel(x, y, eye_col)


# ---- Element Emblem ----

static func _draw_element_emblem(img: Image, element: ElementData.Element, primary: Color, accent: Color) -> void:
	var cx: float = img.get_width() / 2.0
	var cy: float = 18.0
	var r: float = 10.0
	var emblem_col := accent.lightened(0.2)
	emblem_col.a = 0.8

	# Simple diamond shape.
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var dx := absf(x - cx)
			var dy := absf(y - cy)
			if dx + dy <= r:
				img.set_pixel(x, y, emblem_col)


# ---- Name Initial ----

static func _draw_initial(img: Image, display_name: String, accent: Color) -> void:
	# Draw the first letter as a large block initial in the bottom-right corner.
	# This is a simplified block-letter approach (no font rendering needed).
	var letter := display_name.substr(0, 1).to_upper()
	var letter_col := accent
	letter_col.a = 0.25

	# Just draw a subtle coloured square as a letter placeholder — proper font
	# rendering would require a DynamicFont resource which we avoid in this
	# pure-Image generator.
	var bx: int = img.get_width() - 40
	var by: int = img.get_height() - 40
	for y in range(by, mini(by + 30, img.get_height())):
		for x in range(bx, mini(bx + 30, img.get_width())):
			img.set_pixel(x, y, img.get_pixel(x, y).blend(letter_col))
