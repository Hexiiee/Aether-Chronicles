## Element icon post-processor (Godot headless, no external deps).
##
## Fixes two real defects in generated element badge art:
##   1. Black/near-black backgrounds -> made transparent (badges are tinted +
##      overlaid on cards, so a black square would render as a black box).
##   2. Emblems that fill the frame edge-to-edge -> padded so the circular
##      element-grid masks don't clip them ("zoom out").
##
## Usage:
##   1. Drop source PNGs into  assets/elements/_incoming/  using the element
##      slugs: pyre.png aqua.png terra.png ventus.png fulmen.png lux.png
##      umbra.png glacies.png sona.png aether.png  (any resolution, square).
##   2. Run from the project root:
##        godot --headless --script res://tools/process_element_icons.gd
##   3. Clean PNGs land in  assets/elements/icons/<element>.png  (1024x1024, RGBA).
##
## Tunables:
extends SceneTree

const SRC_DIR  := "res://assets/elements/_incoming/"
const OUT_DIR  := "res://assets/elements/icons/"
const OUT_SIZE := 1024          # final square edge
const PAD      := 0.82         # emblem scale within frame (0.82 = ~18% padding)
const BLACK_TH := 18            # pixels with r,g,b all <= this become transparent

func _init() -> void:
	if not DirAccess.dir_exists_absolute(OUT_DIR):
		DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var elems := ["pyre","aqua","terra","ventus","fulmen","lux","umbra","glacies","sona","aether"]
	var done := 0
	for e in elems:
		var src: String = SRC_DIR + e + ".png"
		if not FileAccess.file_exists(src):
			continue
		var img := Image.load_from_file(src) as Image
		img.convert(Image.FORMAT_RGBA8)
		_strip_black(img)
		var squared := _square_crop(img)
		var padded := _pad(squared, OUT_SIZE, PAD)
		padded.save_png(OUT_DIR + e + ".png")
		print("processed ", e)
		done += 1
	print("DONE: ", done, "/10 icons written to ", OUT_DIR)
	quit()

# Set near-black pixels transparent.
static func _strip_black(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r * 255.0 <= BLACK_TH and c.g * 255.0 <= BLACK_TH and c.b * 255.0 <= BLACK_TH:
				img.set_pixel(x, y, Color(0, 0, 0, 0))

# Crop to the largest centered square (handles non-square inputs safely).
static func _square_crop(img: Image) -> Image:
	var s := mini(img.get_width(), img.get_height())
	var ox := (img.get_width() - s) / 2
	var oy := (img.get_height() - s) / 2
	return img.get_region(Rect2i(ox, oy, s, s))

# Place the emblem on a transparent square, scaled so it has padding.
static func _pad(src: Image, size: int, scale: float) -> Image:
	var out := Image.create(size, size, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var es := int(size * scale)
	var eimg := src.duplicate()
	eimg.resize(es, es, Image.INTERPOLATE_LANCZOS)
	var off := (size - es) / 2
	out.blit_rect(eimg, Rect2i(0, 0, es, es), Vector2i(off, off))
	return out
