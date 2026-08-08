extends Control
class_name HUDIconBar

## =============================================================================
## TOP-RIGHT HUD ICON BAR — Genshin-style quick-access rail.
##
## Wired to REAL, existing scenes:
##   - Map      → opens the World Map overlay (res://scenes/ui/world_map.tscn)
##   - Wardrobe → opens the Wardrobe Journal UI (already opened from main menu)
##   - Settings → opens the Settings UI (already opened from main menu)
##
## Shown as greyed "coming soon" placeholders (non-interactive):
##   - Quests   (quest_progression.gd exists as data only, no UI yet)
##   - Guild    (guild_manager.gd exists as logic only, no UI yet)
##
## Each icon is a Button with an emoji glyph + tooltip so it reads like a HUD
## rail without needing authored icon art. Disabled buttons render greyed via
## the disabled font color.
## =============================================================================

const WORLD_MAP_SCENE := preload("res://scenes/ui/world_map.tscn")
const WARDROBE_SCENE := preload("res://scenes/ui/wardrobe_journal_ui.tscn")
const SETTINGS_SCENE := preload("res://scenes/ui/settings_menu_ui.tscn")

@onready var _bar: HBoxContainer = $Bar

const ICON_DEFS: Array = [
	{"id": "map", "glyph": "🗺️", "tip": "World Map", "disabled": false, "action": "_open_map"},
	{"id": "wardrobe", "glyph": "👕", "tip": "Wardrobe & Boutique", "disabled": false, "action": "_open_wardrobe"},
	{"id": "settings", "glyph": "⚙️", "tip": "Settings", "disabled": false, "action": "_open_settings"},
	{"id": "quests", "glyph": "📜", "tip": "Quests — coming soon", "disabled": true, "action": ""},
	{"id": "guild", "glyph": "🛡️", "tip": "Guild — coming soon", "disabled": true, "action": ""},
]


func _ready() -> void:
	for def in ICON_DEFS:
		var btn := Button.new()
		btn.name = "Icon_%s" % def["id"]
		btn.text = def["glyph"]
		btn.tooltip_text = def["tip"]
		btn.custom_minimum_size = Vector2(46, 46)
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = def["disabled"]
		if not def["disabled"] and def["action"] != "":
			btn.pressed.connect(Callable(self, def["action"]))
		_bar.add_child(btn)


func _open_scene(scene: PackedScene) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null or scene == null:
		return
	# Guard against double-open of the same overlay.
	var guard_name := "Overlay_%s" % scene.resource_path.get_file().get_basename()
	if tree.current_scene.get_node_or_null(guard_name) != null:
		return
	var inst = scene.instantiate()
	inst.name = guard_name
	tree.current_scene.add_child(inst)


func _open_map() -> void:
	_open_scene(WORLD_MAP_SCENE)


func _open_wardrobe() -> void:
	_open_scene(WARDROBE_SCENE)


func _open_settings() -> void:
	_open_scene(SETTINGS_SCENE)
