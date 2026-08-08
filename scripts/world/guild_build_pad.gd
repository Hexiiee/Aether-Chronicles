extends Interactable
class_name GuildBuildPad

# =============================================================================
# GUILD BUILD PAD (Section 21 — Guild slice, v1)
#
# Minimal build-placement stub. Not the full freeform builder yet — it proves
# a player can place ONE piece of building geometry (a bench) in the world.
# Reuses the reusable Interactable pattern. Once placed, the pad is consumed so
# a single-pad scene can't spam benches; a real placement system (grid snapping,
# multiple footprints, persistence) is a later slice.
# =============================================================================

const BUILD_MESH := preload("res://scenes/world/guild_bench.tscn")

func _ready() -> void:
	add_to_group("interactable")
	prompt_text = "[E] Place a Guild Bench"
	interacted.connect(_on_interacted)

func _on_interacted(_interactable: Interactable) -> void:
	if not enabled:
		return
	var stage = get_parent()
	if stage == null or not stage.has_method("add_child"):
		return
	var bench = BUILD_MESH.instantiate()
	bench.global_position = global_position + Vector3(0, 0, 2.5)
	stage.add_child(bench)
	enabled = false
	prompt_text = "Guild Bench placed"
	_show_hint("Placed a Guild Bench. (Freeform building arrives in a later slice.)")

func _show_hint(text: String) -> void:
	var world = get_parent()
	while world != null and not world.has_method("_show_dialogue"):
		world = world.get_parent()
	if world != null and world.has_method("_show_dialogue"):
		world._show_dialogue(text)
