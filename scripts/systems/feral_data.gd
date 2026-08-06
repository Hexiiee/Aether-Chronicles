extends Resource
class_name FeralData

## =============================================================================
## FERAL DATA RESOURCE — Aetherial Chronicles
## Represents a wild Feral monster erupting from the Delve.
## Simpler than HeroData: no card presentation shaders, no cosmetics, no secondary
## element, no fusion/rarity frames.
## =============================================================================

@export var id: String = ""
@export var display_name: String = ""
@export var primary_element: ElementData.Element = ElementData.Element.TERRA
@export var danger_tier: int = 1  ## Difficulty scalar (1=Early encounter, 2=Moderate, 3=Dangerous, etc.)

# Base stats matching STAT_KEYS: HP, ATK, DEF, SPD, EVA, CRT, LCK
@export var base_hp: int = 80
@export var base_atk: int = 15
@export var base_def: int = 8
@export var base_spd: int = 12
@export var base_eva: int = 50
@export var base_crt: int = 50
@export var base_lck: int = 50

@export var skills: Array[SkillData] = []
@export var portrait_texture: Texture2D

## Compute scaled stats for combat matching HeroData interface
func get_total_stats(level: int = 1) -> Dictionary:
	var lvl: int = int(clamp(level, 1, 500))
	var growth: float = 1.0 + (lvl - 1) * 0.02
	var tier_scalar: float = 1.0 + (danger_tier - 1) * 0.2
	var total_mult := growth * tier_scalar
	
	return {
		"HP": int(base_hp * HeroData.HP_POOL_SCALE * total_mult),
		"ATK": int(base_atk * total_mult),
		"DEF": int(base_def * total_mult),
		"SPD": int(base_spd * total_mult),
		"EVA": int(base_eva * total_mult),
		"CRT": int(base_crt * total_mult),
		"LCK": int(base_lck * total_mult)
	}

func is_hidden() -> bool:
	return ElementData.is_hidden(primary_element)
