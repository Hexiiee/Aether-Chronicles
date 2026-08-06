@tool
extends SceneTree

## One-shot editor script to populate card visual metadata across all 150 hero resources.

const CardDesignData := preload("res://scripts/systems/card_design_data.gd")
const ElementData := preload("res://scripts/systems/element_data.gd")
const HeroDataClass := preload("res://scripts/systems/hero_data.gd")

func _init() -> void:
	print("--- Starting Hero Card Metadata Update ---")
	var dir_path := "res://data/heroes/"
	var dir := DirAccess.open(dir_path)
	if not dir:
		push_error("Failed to open " + dir_path)
		quit(1)
		return

	var count := 0
	var tier_counts := {1: 0, 2: 0, 3: 0, 4: 0}

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var full_path := dir_path + file_name
			var hero := ResourceLoader.load(full_path, "HeroData", ResourceLoader.CACHE_MODE_IGNORE) as HeroData
			if hero:
				_apply_card_metadata(hero)
				tier_counts[hero.card_frame_tier] = tier_counts.get(hero.card_frame_tier, 0) + 1
				var err := ResourceSaver.save(hero, full_path)
				if err == OK:
					count += 1
				else:
					print("Failed to save: ", full_path, " error: ", err)
		file_name = dir.get_next()

	print("Successfully updated %d hero resources with card metadata!" % count)
	print("Tier counts: ", tier_counts)
	quit(0)


func _apply_card_metadata(hero: HeroData) -> void:
	var p_elem := hero.primary_element
	var s_elem := hero.secondary_element
	var has_sec := hero.has_secondary_element()

	# Assign default VFX preset based on primary element
	hero.custom_vfx_preset = CardDesignData.get_vfx_preset_for_element(p_elem)

	# Check for Unison Dual-Aspect Pairings (Tier 4 Mythic)
	var pair_key := CardDesignData.get_unison_pair_key(p_elem, s_elem)
	if pair_key != "":
		hero.card_frame_tier = 4
		hero.unison_aspect_id = pair_key
		return

	hero.unison_aspect_id = ""

	# Hidden element heroes (Sona=8, Aether=9) get Tier 3 Holographic frames
	if ElementData.is_hidden(p_elem) or (has_sec and ElementData.is_hidden(s_elem as ElementData.Element)):
		hero.card_frame_tier = 3
		return

	# Dual-element heroes get Tier 2 Rare frames
	if has_sec:
		hero.card_frame_tier = 2
		return

	# Single-element standard heroes get Tier 1 Standard frames
	hero.card_frame_tier = 1
