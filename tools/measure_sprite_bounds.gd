extends SceneTree

## One-shot calibration tool for the 2.5D character pipeline.
##
## Prints, for every source sprite, the full canvas size and the OPAQUE bounding
## box (Image.get_used_rect()). Those two numbers are what Character25D uses to
## derive `pixel_size` and the ground-alignment offset, so this is the tool you
## run when new character art lands and the silhouette scale looks wrong.
##
##   & <godot> --headless --path . --script "res://tools/measure_sprite_bounds.gd"

const TARGETS := [
	"res://data/assets/aetherling/moplet_male_idle.png",
	"res://data/assets/aetherling/moplet_male_front.png",
	"res://data/assets/aetherling/moplet_male_delve.png",
	"res://data/assets/aetherling/moplet_male_scared.png",
	"res://data/assets/aetherling/moplet_female_idle.png",
	"res://data/assets/aetherling/moplet_female_front.png",
	"res://data/assets/aetherling/moplet_female_delve.png",
	"res://data/assets/aetherling/moplet_female_scared.png",
]


func _init() -> void:
	print("name                        canvas      opaque_rect                opaque_hpx  pad_bottom_px")
	print("--------------------------------------------------------------------------------------------")
	for path in TARGETS:
		if not ResourceLoader.exists(path):
			print("%-27s MISSING" % path.get_file())
			continue
		var tex: Texture2D = load(path)
		var img: Image = tex.get_image()
		var rect: Rect2i = img.get_used_rect()
		var pad_bottom: int = img.get_height() - (rect.position.y + rect.size.y)
		print("%-27s %4dx%-4d  pos(%3d,%3d) size(%3dx%3d)  %4d        %4d" % [
			path.get_file(),
			img.get_width(), img.get_height(),
			rect.position.x, rect.position.y, rect.size.x, rect.size.y,
			rect.size.y, pad_bottom,
		])

	print("")
	print("ALPHA HISTOGRAM + SCISSORED BOUNDS (threshold 0.5)")
	print("name                        corner_a  a=0%%   a<50%%  a>=50%%  cut_rect(x,y,w,h)")
	print("--------------------------------------------------------------------------------------------")
	for path in TARGETS:
		if not ResourceLoader.exists(path):
			continue
		var tex2: Texture2D = load(path)
		var img2: Image = tex2.get_image()
		var w := img2.get_width()
		var h := img2.get_height()
		var zero := 0
		var faint := 0
		var solid := 0
		var min_x := w
		var min_y := h
		var max_x := -1
		var max_y := -1
		for y in h:
			for x in w:
				var a := img2.get_pixel(x, y).a
				if a <= 0.0:
					zero += 1
				elif a < 0.5:
					faint += 1
				else:
					solid += 1
					min_x = mini(min_x, x)
					min_y = mini(min_y, y)
					max_x = maxi(max_x, x)
					max_y = maxi(max_y, y)
		var total := w * h
		var corner := img2.get_pixel(0, 0).a
		print("%-27s %.3f     %5.1f%% %5.1f%% %5.1f%%   (%d,%d,%d,%d)" % [
			path.get_file(), corner,
			100.0 * float(zero) / float(total),
			100.0 * float(faint) / float(total),
			100.0 * float(solid) / float(total),
			min_x, min_y, maxi(0, max_x - min_x + 1), maxi(0, max_y - min_y + 1),
		])
	quit(0)
