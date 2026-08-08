extends SceneTree

## =============================================================================
## CARD ART GENERATOR — Aetherial Chronicles
##
## Bakes REAL .png assets to disk so the hero-card UI stops relying purely on
## code-drawn placeholders. Produces, per the asset-directory READMEs:
##
##   frames/   frame_<element>_t<tier>.png   (280x400, tinted border,
##                                              transparent inner window)
##   icons/    icon_<name>.png                (64x64 element badges + stat icons)
##   icons/    card_ui_atlas.png             (2048x2048 packed atlas, 32x32 grid
##                                              of 64x64 cells, RGBA)
##   backgrounds/ bg_<element>.png           (280x400 element gradient backdrop)
##
## Run headless:
##   godot --headless --script res://scripts/tools/generate_card_art.gd
##
## Idempotent: re-running overwrites existing files. New files are picked up
## by the editor filesystem on next focus; callers that want to consume them
## should reference the res:// paths directly (see hero_card_view.gd notes).
## =============================================================================

const CardDesignData := preload("res://scripts/systems/card_design_data.gd")
const ElementData := preload("res://scripts/systems/element_data.gd")

const FRAME_W := 280
const FRAME_H := 400
const ICON_SIZE := 64
const ATLAS_COLS := 32
const ATLAS_ROWS := 32
const ATLAS_SIZE := 2048  # 32 * 64

# Element -> short key used in filenames.
const ELEMENT_KEYS := {
	ElementData.Element.PYRE: "pyre",
	ElementData.Element.AQUA: "aqua",
	ElementData.Element.TERRA: "terra",
	ElementData.Element.VENTUS: "ventus",
	ElementData.Element.FULMEN: "fulmen",
	ElementData.Element.LUX: "lux",
	ElementData.Element.UMBRA: "umbra",
	ElementData.Element.GLACIES: "glacies",
	ElementData.Element.SONA: "sona",
	ElementData.Element.AETHER: "aether",
}

# Stat icons (from icons/README).
const STAT_ICONS := ["sword", "shield", "boot", "star"]

var _written: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== CARD ART GENERATOR ===")
	_generate_frames()
	_generate_backgrounds()
	_generate_icons()
	_generate_atlas()
	print("Wrote %d asset files." % _written)
	quit(0)


func _ensure_dir(abs_dir: String) -> void:
	# DirAccess.make_dir_recursive is NOT static in this Godot build, so walk
	# the path from the drive root creating each segment as an instance.
	var parts := abs_dir.replace("\\", "/").split("/", false)
	var cur := parts[0] if parts.size() > 0 else ""
	for i in range(1, parts.size()):
		cur = cur.path_join(parts[i])
		var d := DirAccess.open(cur)
		if d == null:
			d = DirAccess.open(cur.get_base_dir())
			if d != null:
				d.make_dir(parts[i])


func _save(img: Image, path: String) -> void:
	# Image.save_png needs a filesystem path; convert res:// -> project abs path.
	var abs := ProjectSettings.globalize_path(path)
	_ensure_dir(abs.get_base_dir())
	img.save_png(abs)
	_written += 1


# ---- Frames / borders ------------------------------------------------------
func _generate_frames() -> void:
	for el in ELEMENT_KEYS.keys():
		var key: String = ELEMENT_KEYS[el]
		var colors := CardDesignData.get_color_pair(el)
		var primary: Color = colors[0]
		var accent: Color = colors[1]
		for tier in range(1, 5):
			var img := _draw_frame(primary, accent, tier)
			_save(img, "res://assets/ui/cards/frames/frame_%s_t%d.png" % [key, tier])


func _draw_frame(primary: Color, accent: Color, tier: int) -> Image:
	var img := Image.create(FRAME_W, FRAME_H, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Border thickness grows with tier; T4 gets a gold filigree accent.
	var thickness := 10 + tier * 4
	var outer := primary.darkened(0.25)
	var inner := primary.lightened(0.15)
	if tier >= 4:
		outer = Color(1.0, 0.84, 0.3, 1.0)  # gold
		inner = Color(1.0, 0.92, 0.55, 1.0)

	# Draw a rounded-ish rectangular border (inset rectangle stroke).
	for y in range(FRAME_H):
		for x in range(FRAME_W):
			var edge := false
			if x < thickness or x >= FRAME_W - thickness or y < thickness or y >= FRAME_H - thickness:
				edge = true
			if edge:
				var t := float(y) / float(FRAME_H)
				var col := outer.lerp(inner, t)
				# Soft inner bevel: brighten near the inner edge.
				var dist_in := mini(x, mini(y, mini(FRAME_W - 1 - x, FRAME_H - 1 - y)))
				if dist_in < thickness - 2:
					col = col.lightened(0.2)
				img.set_pixel(x, y, col)

	# Corner accents (diamond studs) for T3+.
	if tier >= 3:
		for corner in [Vector2i(thickness, thickness), Vector2i(FRAME_W - 1 - thickness, thickness),
				Vector2i(thickness, FRAME_H - 1 - thickness), Vector2i(FRAME_W - 1 - thickness, FRAME_H - 1 - thickness)]:
			_stud(img, corner, accent)

	return img


func _stud(img: Image, center: Vector2i, col: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var d := Vector2(x, y).distance_to(Vector2(center.x, center.y))
			if d <= 4.0:
				img.set_pixel(x, y, col.lightened(0.3))


# ---- Backgrounds -----------------------------------------------------------
func _generate_backgrounds() -> void:
	for el in ELEMENT_KEYS.keys():
		var key: String = ELEMENT_KEYS[el]
		var colors := CardDesignData.get_color_pair(el)
		var img := Image.create(FRAME_W, FRAME_H, false, Image.FORMAT_RGBA8)
		var top := colors[0].darkened(0.5)
		var bot := colors[1].darkened(0.2)
		for y in range(FRAME_H):
			var t := float(y) / float(FRAME_H)
			var c := top.lerp(bot, t)
			for x in range(FRAME_W):
				img.set_pixel(x, y, c)
		_save(img, "res://assets/ui/cards/backgrounds/bg_%s.png" % key)


# ---- Icons ----------------------------------------------------------------
func _generate_icons() -> void:
	for el in ELEMENT_KEYS.keys():
		var key: String = ELEMENT_KEYS[el]
		var colors := CardDesignData.get_color_pair(el)
		var img := _draw_element_badge(colors[0], colors[1])
		_save(img, "res://assets/ui/cards/icons/icon_element_%s.png" % key)
	for s in STAT_ICONS:
		var img := _draw_stat_icon(s)
		_save(img, "res://assets/ui/cards/icons/icon_%s.png" % s)


func _draw_element_badge(primary: Color, accent: Color) -> Image:
	var img := Image.create(ICON_SIZE, ICON_SIZE, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := ICON_SIZE / 2
	var cy := ICON_SIZE / 2
	var r := ICON_SIZE * 0.38
	# Filled disc with element gradient.
	for y in range(ICON_SIZE):
		for x in range(ICON_SIZE):
			var d := Vector2(x, y).distance_to(Vector2(cx, cy))
			if d <= r:
				var t := d / r
				img.set_pixel(x, y, primary.lerp(accent, 1.0 - t))
	# Accent ring.
	for a in range(0, 360, 2):
		var rad := deg_to_rad(float(a))
		var px := int(cx + cos(rad) * (r + 2))
		var py := int(cy + sin(rad) * (r + 2))
		if px >= 0 and px < ICON_SIZE and py >= 0 and py < ICON_SIZE:
			img.set_pixel(px, py, accent)
	return img


func _draw_stat_icon(kind: String) -> Image:
	var img := Image.create(ICON_SIZE, ICON_SIZE, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(0.9, 0.9, 0.95, 1.0)
	match kind:
		"sword":
			# Vertical blade + crossguard.
			for y in range(14, 50):
				for x in range(30, 34):
					img.set_pixel(x, y, col)
			for x in range(20, 44):
				img.set_pixel(x, 46, col)
				img.set_pixel(x, 47, col)
			for y in range(46, 56):
				img.set_pixel(31, y, col)
				img.set_pixel(32, y, col)
		"shield":
			for y in range(14, 52):
				var half := int(16 * (1.0 - absf(y - 14) / 40.0)) + 4
				for x in range(32 - half, 32 + half):
					if x >= 0 and x < ICON_SIZE:
						img.set_pixel(x, y, col)
		"boot":
			# L-shaped boot silhouette.
			for y in range(18, 48):
				for x in range(22, 32):
					img.set_pixel(x, y, col)
			for x in range(22, 46):
				img.set_pixel(x, 44, col)
				img.set_pixel(x, 45, col)
				img.set_pixel(x, 46, col)
		"star":
			var cx := 32
			var cy := 32
			for y in range(ICON_SIZE):
				for x in range(ICON_SIZE):
					var ang := atan2(y - cy, x - cx)
					var d := Vector2(x, y).distance_to(Vector2(cx, cy))
					var star_r := 18.0 + 6.0 * cos(5.0 * (ang + PI / 2.0))
					if d <= star_r and d >= star_r - 4:
						img.set_pixel(x, y, col)
	return img


# ---- Atlas ----------------------------------------------------------------
func _generate_atlas() -> void:
	var atlas := Image.create(ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var cells := []
	for el in ELEMENT_KEYS.keys():
		var colors := CardDesignData.get_color_pair(el)
		cells.append(_draw_element_badge(colors[0], colors[1]))
	for s in STAT_ICONS:
		cells.append(_draw_stat_icon(s))
	# Pad cell list to a multiple of ATLAS_COLS for clean grid placement.
	var idx := 0
	for cell in cells:
		var gx := idx % ATLAS_COLS
		var gy := idx / ATLAS_COLS
		var ox := gx * ICON_SIZE
		var oy := gy * ICON_SIZE
		for y in range(ICON_SIZE):
			for x in range(ICON_SIZE):
				var src: Color = cell.get_pixel(x, y)
				if src.a > 0.0:
					atlas.set_pixel(ox + x, oy + y, src)
		idx += 1
	_save(atlas, "res://assets/ui/cards/icons/card_ui_atlas.png")
	# Write a simple layout map for consumers.
	var map := ""
	var i := 0
	for el in ELEMENT_KEYS.keys():
		map += "element_%s,%d,%d\n" % [ELEMENT_KEYS[el], i % ATLAS_COLS, i / ATLAS_COLS]
		i += 1
	for s in STAT_ICONS:
		map += "%s,%d,%d\n" % [s, i % ATLAS_COLS, i / ATLAS_COLS]
		i += 1
	var dir := ProjectSettings.globalize_path("res://assets/ui/cards/icons/")
	_ensure_dir(dir)
	var f := FileAccess.open(dir.path_join("card_ui_atlas_layout.csv"), FileAccess.WRITE)
	if f:
		f.store_string(map)
		f.close()
