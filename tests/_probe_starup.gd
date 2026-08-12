extends SceneTree
const TeamBuilderClass := preload("res://scripts/ui/team_builder.gd")
const ProgressionClass := preload("res://scripts/systems/progression_manager.gd")
const WalletClass := preload("res://scripts/systems/player_wallet.gd")
class TestTB extends TeamBuilder:
	var _t_pm; var _t_wallet
	func _get_pm(): return _t_pm
	func _get_wallet(): return _t_wallet
func _init():
	var pm = ProgressionClass.new(); var wallet = WalletClass.new()
	pm.spend_shards_callback = func(e,c): return wallet.spend_shard(e,c)
	var tb = TestTB.new(); tb._t_pm = pm; tb._t_wallet = wallet
	var hero = load("res://data/heroes/hero_ember.tres"); tb.focused_hero = hero
	pm.fuse_hero(hero.id, int(hero.primary_element))
	var sb = Button.new(); tb.star_up_button = sb
	print("is_inside_tree: ", tb.is_inside_tree())
	print("wallet null? ", tb._get_wallet() == null)
	tb._refresh_star_up()
	print("disabled@0: ", tb.star_up_button.disabled)
	quit(0)
