extends Resource
class_name SkillData

enum SkillType { ACTIVE, PASSIVE }
enum TargetType { SELF, ALLY_SINGLE, ALLY_AOE, ENEMY_SINGLE, ENEMY_AOE, ALL }

@export var id: String
@export var display_name: String
@export var description: String
@export var skill_type: SkillType = SkillType.ACTIVE
@export var target_type: TargetType = TargetType.ENEMY_SINGLE
@export var element: ElementData.Element = ElementData.Element.PYRE
@export var coefficient: float = 1.0
@export var cooldown: int = 0
@export var charges: int = 1
@export var icon_texture: Texture2D
@export var vfx_scene: PackedScene

# Phase 2b — reaction skill tags. Consumed verbatim by
# ReactionSystem.check_reaction's `incoming_skill_tags` argument. Used to
# distinguish reaction-triggering skill shapes (AoE / buff / pull) from a
# plain hit. Mirrors the mapping recorded in GAME_DESIGN_SUMMARY §3.1.
@export var tags: Array = []

func get_display_name() -> String:
	return display_name if not display_name.is_empty() else id
