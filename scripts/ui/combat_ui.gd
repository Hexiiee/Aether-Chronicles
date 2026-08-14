extends Control
class_name CombatUI

# PlayerGrid/EnemyGrid/TopPanel/BottomPanel are siblings of this CombatUI node
# under the shared HUD parent (CombatUI's parent is HUD), not children of it —
# reference them via ".." (i.e. $"../PlayerGrid").
@onready var player_grid: GridContainer = $"../PlayerGrid"
@onready var enemy_grid: GridContainer = $"../EnemyGrid"
@onready var turn_order_container: HBoxContainer = $"../TopPanel/TurnOrderContainer"
@onready var log_label: Label = $"../BottomPanel/LogLabel"
@onready var auto_fight_button: Button = $"../BottomPanel/AutoFightButton"
@onready var end_turn_button: Button = $"../BottomPanel/EndTurnButton"
# Player-turn prompt banner (TurnBanner + BannerLabel) added under the shared
# HUD in BOTH combat hosts — combat_arena_25d.tscn (HUD parent) and
# combat_arena.tscn (D3/delve arena, parented at root). Shown only while the
# player must pick an attacker + target, so the turn-in-progress state reads
# clearly instead of looking frozen. Still resolved defensively: any host scene
# that omits the node simply skips the banner instead of spamming "Node not
# found" every combat.
@onready var turn_banner: Control = get_node_or_null("../TurnBanner")
@onready var banner_label: Label = get_node_or_null("../TurnBanner/BannerLabel")
# Optional top-right combat radar/status panel (Genshin-style corner widget);
# present only in arenas that include a RadarPanel node.
@onready var radar_label: Label = get_node_or_null("../RadarPanel/RadarLabel")

var combat_manager: CombatManager
var selected_attacker: Variant = null
var unit_nodes: Dictionary = {}

func _ready() -> void:
	if auto_fight_button != null:
		auto_fight_button.pressed.connect(_on_auto_fight)
	if end_turn_button != null:
		end_turn_button.pressed.connect(_on_end_turn)

func initialize(manager: CombatManager) -> void:
	combat_manager = manager
	if not combat_manager:
		combat_manager = get_parent().get_node("CombatArena") as CombatManager
	combat_manager.turn_started.connect(_on_turn_started)
	combat_manager.turn_ended.connect(_on_turn_ended)
	combat_manager.combat_ended.connect(_on_combat_ended)
	combat_manager.damage_dealt.connect(_on_damage_dealt)
	combat_manager.hero_summoned.connect(_on_hero_summoned)
	_render_units()
	# The opening turn fires synchronously inside start_combat() — BEFORE these
	# signal connections exist — so paint the turn-order strip and prompt here to
	# cover the first unit (otherwise the player's first turn shows no indicator).
	_render_turn_order()
	_refresh_turn_prompt()
	_refresh_radar()

func _render_units() -> void:
	if not player_grid or not enemy_grid:
		return

	for child in player_grid.get_children():
		child.queue_free()
	for child in enemy_grid.get_children():
		child.queue_free()
	unit_nodes.clear()

	for unit in combat_manager.player_team:
		var card = _create_unit_card(unit, true)
		player_grid.add_child(card)
		unit_nodes[unit] = card

	for unit in combat_manager.enemy_team:
		var card = _create_unit_card(unit, false)
		enemy_grid.add_child(card)
		unit_nodes[unit] = card

func _create_unit_card(unit: Dictionary, is_player: bool) -> Control:
	var panel = preload("res://scenes/ui/unit_card.tscn").instantiate()
	if panel.has_method("set_unit"):
		panel.set_unit(unit, is_player)
		panel.selected.connect(_on_unit_selected)
	return panel

func _on_unit_selected(unit: Dictionary) -> void:
	if combat_manager.state != CombatManager.State.SELECT_TARGET:
		return
	if not unit.alive:
		return
	if unit.team == CombatManager.Team.PLAYER:
		selected_attacker = unit
		_highlight_player(unit)
	else:
		if selected_attacker and selected_attacker.alive:
			combat_manager.player_select_target(selected_attacker, unit)
			selected_attacker = null
			_clear_highlights()

func _highlight_player(unit: Dictionary) -> void:
	_clear_highlights()
	var card = unit_nodes.get(unit)
	if card and card.has_method("highlight"):
		card.highlight(true)

func _clear_highlights() -> void:
	for card in unit_nodes.values():
		if card and card.has_method("highlight"):
			card.highlight(false)

func _on_turn_started(unit: Dictionary) -> void:
	_add_log("%s's turn" % unit.hero_data.display_name)
	_render_turn_order()
	_refresh_turn_prompt()
	_refresh_radar()

func _on_turn_ended(_unit: Dictionary) -> void:
	pass

func _on_combat_ended(result: String) -> void:
	_hide_banner()
	_add_log("Combat ended: %s" % result)
	if end_turn_button:
		end_turn_button.disabled = true
	# Reward payout now happens centrally in CombatManager._end_combat(), so it
	# fires for every combat host regardless of which screen is showing. This
	# listener is cosmetic only (UI state + victory log line).
	if result == "victory":
		_add_log("Victory! Rewards granted by CombatManager.")

func _on_damage_dealt(target: Dictionary, amount: int, element: ElementData.Element) -> void:
	var card = unit_nodes.get(target)
	if card != null and card.has_method("update_hp"):
		card.update_hp(target.hp, target.max_hp)
	if card != null:
		_spawn_damage_popup(card, amount, element)
	_refresh_radar()

func _on_hero_summoned(_hero: Dictionary, _slot: int, _team: String) -> void:
	pass

func _spawn_damage_popup(target: Node2D, amount: int, element: ElementData.Element) -> void:
	var popup = preload("res://scenes/ui/damage_popup.tscn").instantiate()
	if popup.has_method("show_damage"):
		popup.show_damage(target.global_position, amount, element)
	get_tree().current_scene.add_child(popup)

func _render_turn_order() -> void:
	if not turn_order_container:
		return
	for child in turn_order_container.get_children():
		child.queue_free()
	var active_unit: Dictionary = combat_manager.get_current_unit()
	for unit in combat_manager.turn_order:
		if not unit.alive:
			continue
		var icon = preload("res://scenes/ui/turn_icon.tscn").instantiate()
		if icon.has_method("set_unit"):
			icon.set_unit(unit)
		if icon.has_method("set_active"):
			# Light up the unit whose turn is currently pending.
			icon.set_active(unit == active_unit)
		turn_order_container.add_child(icon)

## Live enemy count for the top-right radar/status panel. No-op when the
## arena has no RadarPanel (guarded), so non-combat hosts are unaffected.
func _refresh_radar() -> void:
	if radar_label == null or combat_manager == null:
		return
	var alive := 0
	for u in combat_manager.enemy_team:
		if u.alive:
			alive += 1
	radar_label.text = "ENEMIES: %d" % alive
## target; otherwise the on-screen combat reads as frozen. Driven from
## turn_started / initialize / combat_ended.
func _refresh_turn_prompt() -> void:
	if combat_manager == null or turn_banner == null:
		return
	var cur: Dictionary = combat_manager.get_current_unit()
	if cur.is_empty():
		_hide_banner()
		return
	if cur.team == CombatManager.Team.PLAYER and combat_manager.state == CombatManager.State.SELECT_TARGET:
		_show_banner("YOUR TURN — tap a hero, then an enemy")
	else:
		_hide_banner()

func _show_banner(text: String) -> void:
	if turn_banner == null:
		return
	if banner_label != null:
		banner_label.text = text
	turn_banner.visible = true
	# Quick fade-in so a new player turn is noticeable without being flashy.
	turn_banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(turn_banner, "modulate:a", 1.0, 0.18)

func _hide_banner() -> void:
	if turn_banner != null:
		turn_banner.visible = false

func _add_log(message: String) -> void:
	if log_label:
		log_label.text = message

func _on_auto_fight() -> void:
	if not combat_manager:
		push_warning("CombatUI._on_auto_fight: combat_manager not initialized; ignoring.")
		return
	if combat_manager.state == CombatManager.State.ENDED:
		return
	for unit in combat_manager.player_team:
		if unit.alive and unit.team == CombatManager.Team.PLAYER:
			var targets = combat_manager.enemy_team.filter(func(u): return u.alive)
			if targets.is_empty():
				break
			var target = targets.pick_random()
			combat_manager.player_select_target(unit, target)

func _on_end_turn() -> void:
	if not combat_manager:
		push_warning("CombatUI._on_end_turn: combat_manager not initialized; ignoring.")
		return
	if combat_manager.state == CombatManager.State.SELECT_TARGET:
		var current = combat_manager.get_current_unit()
		if current and current.team == CombatManager.Team.PLAYER:
			combat_manager.turn_ended.emit(current)
			combat_manager.state = CombatManager.State.IDLE
			combat_manager.current_turn_index = (combat_manager.current_turn_index + 1) % combat_manager.turn_order.size()
			combat_manager._advance_turn()
