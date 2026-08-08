extends Node

# Minimal GameManager-shaped parent for WorldManager persistence tests.
# Exposes get/set_player_flag exactly as GameManager does, routing to an
# ElementDiscoveryManager (which owns the save file).

var disc: ElementDiscoveryManager

func _init() -> void:
	# Create in _init (not _ready) so it exists before any child Node's _ready
	# runs — WorldManager._ready -> _hydrate_visited_from_flags reads it.
	disc = ElementDiscoveryManager.new()
	disc.name = "ElementDiscoveryManager"
	add_child(disc)
	# Load on-disk progress so persist tests see the saved region flags.
	disc._load_progress()

func get_player_flag(flag_name: String, default: bool = false) -> bool:
	return disc.get_flag(flag_name, default)

func set_player_flag(flag_name: String, value: bool) -> void:
	disc.set_flag(flag_name, value)
