extends RefCounted
class_name SkillLoadoutManager

## Resolves a hero's default combat skill loadout.
##
## Rule (decided 2026-08-04): one skill, matched to the hero's PRIMARY
## element, with a fallback to the first available skill of any element if no
## matching element skill exists. If the HeroData already carries explicit
## skills (authored loadout / already assigned), those win.
##
## This is deliberately NON-MUTATING: it returns a fresh Array and never writes
## to the passed HeroData. Callers (CombatManager.start_combat) own where the
## result is stored, so the shared cached .tres resource is never contaminated
## across battles the way the old main_menu._ensure_skills hack did.

const SKILL_DIR := "res://data/skills/"

static var _element_skill_cache: Dictionary = {}
static var _any_skill_fallback: SkillData = null
static var _loaded := false

static func _ensure_loaded() -> void:
	if _loaded:
		return
	var dir := DirAccess.open(SKILL_DIR)
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "":
			if file.ends_with(".tres"):
				var res = load(SKILL_DIR + file)
				if res is SkillData:
					var el := int(res.element)
					if not _element_skill_cache.has(el):
						_element_skill_cache[el] = res
					if _any_skill_fallback == null:
						_any_skill_fallback = res
			file = dir.get_next()
	_loaded = true

## Returns the default skill loadout (Array[SkillData]) for a hero or feral.
## Explicitly-authored skills on the resource take precedence.
static func get_skills_for(hero: Resource) -> Array[SkillData]:
	_ensure_loaded()
	var result: Array[SkillData] = []
	if hero == null:
		return result
	# Authored loadout wins — never override explicit data.
	if not hero.skills.is_empty():
		return hero.skills
	var primary := int(hero.primary_element)
	if _element_skill_cache.has(primary):
		result.append(_element_skill_cache[primary])
	elif _any_skill_fallback != null:
		result.append(_any_skill_fallback)
	return result
