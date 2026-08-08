extends SceneTree
const PvpArena = preload("res://scripts/systems/pvp_arena.gd")
func _init():
	var atk=[ElementData.Element.PYRE,ElementData.Element.AQUA,ElementData.Element.TERRA]
	var def=[ElementData.Element.UMBRA,ElementData.Element.VENTUS,ElementData.Element.LUX]
	var r=PvpArena.new().resolve_battle(atk,def,1,200,1)
	print("attacker_won=",r["attacker_won"]," defender_won=",r["defender_won"]," draw=",r["draw"])
	var r2=PvpArena.new().resolve_battle(def,atk,1,1,200)
	print("reverse attacker_won=",r2["attacker_won"]," draw=",r2["draw"])
	quit()
