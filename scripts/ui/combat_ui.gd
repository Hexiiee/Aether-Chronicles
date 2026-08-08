extends Control
class_name CombatUI

const RewardManager := preload("res://scripts/systems/reward_manager.gd")

# PlayerGrid/EnemyGrid/TopPanel/BottomPanel are siblings of this CombatUI node
# under the shared HUD parent (CombatUI's parent is HUD), not children of it —
# reference them via ".." (i.e. $"../PlayerGrid").
@onready var player_grid: GridContainer = $"../PlayerGrid"
@onready var enemy_grid: GridContainer = $"../EnemyGrid"
@onready var turn_order_container: HBoxContainer = $"../TopPanel/TurnOrderContainer"
@onready var log_label: Label = $"../BottomPanel/LogLabel"
@onready var auto_fight_button: Button = $"../BottomPanel/AutoFightButton"
@onready var end_turn_button: Button = $"../BottomPanel/EndTurnButton"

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

func _on_turn_ended(_unit: Dictionary) -> void:
	pass

func _on_combat_ended(result: String) -> void:
	_add_log("Combat ended: %s" % result)
	if end_turn_button:
		end_turn_button.disabled = true
	if result == "victory":
		_grant_victory_rewards()

# Step 5/6 of the vertical slice: award kill rewards to the persisted wallet and
# save both the wallet and element-discovery progress.
func _grant_victory_rewards() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.get("wallet") == null:
		return
	var wallet = gm.wallet
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pity := {"counter": 0}
	var total := 0
	for enemy in combat_manager.enemy_team:
		# Region + active party drive both loot and EXP (Section 23 / 27.1).
		var region_id := ""
		if gm.world_manager != null:
			region_id = gm.world_manager.current_region_id
		var danger_tier: int = RegionData.get_danger_tier(region_id) if region_id != "" else 1
		var active_ids: Array = []
		if gm.team.size() > 0:
			for h in gm.team:
				if h is HeroData:
					active_ids.append(h.id)
		var is_boss: bool = bool(enemy.get("is_boss", false))
		var drop = RewardManager.roll_kill_drop(region_id if region_id != "" else "emberhold", is_boss, 1.0, [enemy.get("lck", 50)], rng, pity)
		var applied = wallet.apply_drop(drop)
		total += int(applied.get("currency_gained", 0))
		# Section 27.1 — grant EXP for this kill (Aetherling always; active heroes only).
		if gm.progression != null:
			var kill_type := "normal"
			if is_boss:
				kill_type = "boss"
			gm.progression.grant_kill_exp(active_ids, danger_tier, kill_type)
	wallet.save_progress()
	if gm.element_discovery != null:
		gm.element_discovery.save_progress()
	if gm.progression != null:
		gm.progression.save_progress()
	var prog_msg := ""
	if gm.progression != null:
		prog_msg = " (Aetherling Lv%d)" % gm.progression.aetherling_level
	_add_log("Victory! +%d currency awarded & saved.%s" % [total, prog_msg])

func _on_damage_dealt(target: Dictionary, amount: int, element: ElementData.Element) -> void:
	var card = unit_nodes.get(target)
	if card != null and card.has_method("update_hp"):
		card.update_hp(target.hp, target.max_hp)
	if card != null:
		_spawn_damage_popup(card, amount, element)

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
	for unit in combat_manager.turn_order:
		if not unit.alive:
			continue
		var icon = preload("res://scenes/ui/turn_icon.tscn").instantiate()
		if icon.has_method("set_unit"):
			icon.set_unit(unit)
		turn_order_container.add_child(icon)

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
