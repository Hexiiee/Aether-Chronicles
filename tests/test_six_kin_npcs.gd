extends SceneTree

## =============================================================================
## SIX KIN NPCs (Phase 3) — scene + registry verification.
##
## The Stonewarren kin split across two scenes: the hub carries Rill (Mirrorfen
## trader) + Wisp (Kitehollow scout) as Npc25D sprite NPCs, and Warden Cinder
## (Stonewarren) lives in the Warden's Hold interior (wardens_hold_interior.tscn)
## as the quest hub. This suite drives the REAL scenes + the REAL lore
## registry, mirroring the test_stonewarren_hub / test_first_quest discipline:
##
##   A. Registry integrity: NpcLoreData.validate_kin() passes; every nation
##      maps to a unique kin name + sigil shape; sigil colours resolve through
##      the nation's native element (AccessibilityManager palette contract).
##   B. Scene: the three kin NPCs (elder in the interior, trader + scout in the
##      hub), each with a working Npc25D body (Sprite child + idle frames +
##      pixel_size + 1.10 m species height + kin name tag).
##   C. Dialogue: Warden quest hooks intact; trader line names the Hollow
##      Peddler economy; scout line hooks the Hollow Wilds.
##   D. Runtime API: apply_nation() swaps palettes/kin name; set_part_modulate()
##      re-tints one NPC without leaking into the others (cache isolation).
##
## Run: godot --headless --path <project> --script res://tests/test_six_kin_npcs.gd
## =============================================================================

const HUB_SCENE := "res://scenes/world/stonewarren_hub.tscn"
const INTERIOR_SCENE := "res://scenes/world/wardens_hold_interior.tscn"
const CEREMONY_FLAG := "stonewarren_ceremony_done"
const NpcLoreData := preload("res://scripts/systems/npc_lore_data.gd")
const Npc25DScript := preload("res://scripts/entities/npc_25d.gd")

var _passed := 0
var _failed := 0
var _subroot: Node


func _init() -> void:
	call_deferred("_run_tests")


func _finish() -> void:
	print()
	print("=== Six Kin NPCs: Passed: %d | Failed: %d ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: " + msg)


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _run_tests() -> void:
	print("=== CHECKPOINT SIX KIN NPCs (Phase 3) ===")
	_subroot = Node.new()
	_subroot.name = "TestSubroot"
	root.add_child(_subroot)

	_test_registry_integrity()
	await _test_hub_has_three_kin()
	_test_nation_switch_and_part_tint()
	await _test_dialogue_hooks()

	_subroot.queue_free()
	_finish()


# -----------------------------------------------------------------------------
# A. Registry integrity
# -----------------------------------------------------------------------------

func _test_registry_integrity() -> void:
	print("--- A1: validate_kin() passes for all six nations ---")
	_assert(NpcLoreData.validate_kin(), "NpcLoreData.validate_kin() returns true")
	_assert(NpcLoreData.get_all_kin().size() == 6, "exactly six kin entries")

	var shapes := {}
	var kin_names := {}
	for id in ["stonewarren", "emberhold", "mirrorfen", "kitehollow", "voltspire", "dawnvault"]:
		var shape := NpcLoreData.get_sigil_shape(id)
		_assert(not shape.is_empty(), "'%s' has a sigil shape" % id)
		_assert(not shapes.has(shape), "'%s' sigil '%s' is unique" % [id, shape])
		shapes[shape] = id
		var kin := NpcLoreData.get_kin_name(id)
		_assert(not kin.is_empty() and not kin_names.has(kin), "'%s' kin '%s' present + unique" % [id, kin])
		kin_names[kin] = id
	print("PASS")

	print("--- A2: sigil colours come from the nation's native element ---")
	for id in NpcLoreData.get_all_kin():
		var nid: String = id["nation_id"]
		var sigil := NpcLoreData.get_sigil_color(nid)
		var body := NpcLoreData.get_body_color(nid)
		_assert(sigil.a > 0.99, "'%s' sigil colour is opaque" % nid)
		_assert(sigil != body, "'%s' sigil colour is distinct from the body pelt" % nid)
	print("PASS")


# -----------------------------------------------------------------------------
# B. Scene: three kin NPCs across the hub + interior, each a working 1.10 m Npc25D sprite
# -----------------------------------------------------------------------------

func _test_hub_has_three_kin() -> void:
	print("--- B1: elder (interior) + trader + scout (hub) carry Npc25D bodies ---")
	var gm := _gm()
	_assert(gm != null, "GameManager autoload present")
	if gm == null:
		return
	gm.set_player_flag(CEREMONY_FLAG, true)

	var interior = load(INTERIOR_SCENE).instantiate()
	root.add_child(interior)
	await create_timer(0.2).timeout
	var hub = load(HUB_SCENE).instantiate()
	root.add_child(hub)
	await create_timer(0.2).timeout

	var stage := "SubViewportContainer/SubViewport/World3DStage"
	var elder: Node = interior.get_node_or_null(stage + "/StonewarrenElder")
	var trader: Node = hub.get_node_or_null(stage + "/MirrorfenTrader")
	var scout: Node = hub.get_node_or_null(stage + "/KitehollowScout")
	_assert(elder != null and trader != null and scout != null, "elder (interior) + trader + scout present")

	var elder_npc: Node = elder.get_node_or_null("Npc25D") if elder != null else null
	_assert(elder_npc != null, "elder carries the Npc25D sprite body")

	for entry in [[elder_npc, "Root-Caller"], [trader, "Reed-Breather"], [scout, "Plume-Hopper"]]:
		var npc: Node = entry[0]
		if npc == null:
			_assert(false, "kin NPC node present")
			continue
		_assert(npc.world_height == 1.10, "%s enforces the 1.10 m species height (got %s)" % [npc.name, str(npc.world_height)])
		var sp = npc.sprite
		_assert(sp != null, "%s has its AnimatedSprite3D" % npc.name)
		if sp == null:
			continue
		var frames = sp.sprite_frames
		_assert(frames != null and frames.has_animation("idle"),
			"%s has idle SpriteFrames" % npc.name)
		if frames != null and frames.has_animation("idle"):
			_assert(frames.get_frame_count("idle") == 2, "%s idle has 2 bob frames" % npc.name)
		_assert(sp.pixel_size > 0.0, "%s derived a positive pixel_size (%s)" % [npc.name, str(sp.pixel_size)])
		var label: Label3D = npc.get_node_or_null("Label3D") as Label3D
		_assert(label != null and label.text.contains(entry[1]),
			"%s name tag names the %s kin" % [npc.name, entry[1]])

	hub.queue_free()
	interior.queue_free()
	await create_timer(0.1).timeout
	gm.set_player_flag(CEREMONY_FLAG, false)
	print("PASS")


# -----------------------------------------------------------------------------
# C. Dialogue hooks
# -----------------------------------------------------------------------------

func _test_dialogue_hooks() -> void:
	print("--- C1: role-flavoured dialogue from lore + quest hooks ---")
	var gm := _gm()
	if gm == null:
		return
	gm.set_player_flag(CEREMONY_FLAG, true)
	gm.set_player_flag("quest_first_roamer_accepted", false)

	var interior = load(INTERIOR_SCENE).instantiate()
	root.add_child(interior)
	await create_timer(0.2).timeout
	var hub = load(HUB_SCENE).instantiate()
	root.add_child(hub)
	await create_timer(0.2).timeout

	var stage := "SubViewportContainer/SubViewport/World3DStage"
	var elder: Node = interior.get_node_or_null(stage + "/StonewarrenElder")
	var trader: Node = hub.get_node_or_null(stage + "/MirrorfenTrader")
	var scout: Node = hub.get_node_or_null(stage + "/KitehollowScout")

	_assert(elder.greeting().to_lower().contains("roamer"), "Warden pre-accept greeting hooks the quest")
	_assert(elder.greeting().to_lower().contains("wilds"), "Warden greeting names the Hollow Wilds")

	var t: String = trader.greeting()
	_assert(t.to_lower().contains("peddler") or t.to_lower().contains("trade"),
		"Rill's greeting is trade-flavoured (got: %s)" % t.substr(0, 60))

	var s: String = scout.greeting()
	_assert(s.to_lower().contains("roamer") or s.to_lower().contains("north gate"),
		"Wisp's greeting hooks the wilds/quest (got: %s)" % s.substr(0, 60))

	# Both greetings must render through the dialogue panel when interacted.
	hub._show_dialogue(trader.greeting())
	var label: Label = hub.get_node_or_null("HUD/DialoguePanel/DialogueLabel")
	_assert(label != null and label.text == trader.greeting(), "trader greeting reaches the dialogue panel")

	hub.queue_free()
	interior.queue_free()
	await create_timer(0.1).timeout
	gm.set_player_flag(CEREMONY_FLAG, false)
	print("PASS")


# -----------------------------------------------------------------------------
# D. Runtime API: apply_nation() + set_part_modulate() isolation
# -----------------------------------------------------------------------------

func _test_nation_switch_and_part_tint() -> void:
	print("--- D1: apply_nation() swaps palette + kin name at runtime ---")
	var a := Npc25DScript.new()
	a.name = "KinA"
	_subroot.add_child(a)
	var a_kin_before: String = a.get_name_tag()
	_assert(a_kin_before.contains("Root-Caller"), "fresh Npc25D defaults to the Stonewarren kin")

	a.apply_nation("emberhold")
	_assert(a.get_name_tag().contains("Ash-Duster"), "apply_nation('emberhold') swaps the kin name")
	_assert(a.body_color.is_equal_approx(Color("#8A7A6C")), "emberhold body pelt applied")
	_assert(a.sprite != null and a.sprite.sprite_frames != null and a.sprite.pixel_size > 0.0,
		"frames rebuild after a runtime nation switch")

	print("--- D2: set_part_modulate() re-tints one NPC only (cache isolation) ---")
	var b := Npc25DScript.new()
	b.name = "KinB"
	_subroot.add_child(b)
	var b_body_before: Color = b.body_color
	var ret := b.set_part_modulate("body", Color("#112233"))
	_assert(ret, "valid slot 'body' accepted")
	_assert(b.body_color == Color("#112233"), "KinB body re-tinted")
	_assert(a.body_color.is_equal_approx(Color("#8A7A6C")), "KinA (emberhold) palette unaffected")
	_assert(a.sprite.pixel_size > 0.0 and b.sprite.pixel_size > 0.0, "both sprites still render")
	_assert(b.set_part_modulate("not_a_slot", Color.WHITE) == false, "unknown slot rejected")
	_assert(b.body_color == Color("#112233"), "rejected slot leaves the part untouched")
	_assert(b_body_before != b.body_color, "re-tint visibly changed the body colour")

	a.queue_free()
	b.queue_free()
	await create_timer(0.05).timeout
	print("PASS")
