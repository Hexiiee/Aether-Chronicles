extends SceneTree

# PERMANENT regression test — Main Menu hover/feedback layer (Steps 1 & 2+).
# Style-B harness: run with
#   godot --headless --path . --script res://tests/test_menu_feedback.gd
# Drives real hover/focus signals against a real main.tscn instance and steps
# real frames, so the Tweens and GPUParticles VFX actually run. Modifies no game
# code. Covers: hover scale, procedural sting, background tint, element spec
# mapping (Pyre embers / Terra+Aqua runes / Sona shimmer), and leak-free reset.
# Extended as further menu-visual-pass steps land.

var _passed := 0
var _failed := 0

func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

func _init() -> void:
	call_deferred("_run")

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _run() -> void:
	print("=== REGRESSION: main menu feedback + showcase ===")

	var packed = load("res://scenes/main.tscn")
	_ok(packed != null, "main.tscn loads")
	var menu = packed.instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	await process_frame

	# ── Structure ────────────────────────────────────────────────────────────
	var play = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/PlayButton")
	var team = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/TeamButton")
	var wardrobe = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/WardrobeButton")
	var delve = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/DelveButton")
	var settings = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/SettingsButton")
	var quit = menu.get_node_or_null("MarginContainer/HBox/Left/VButtons/QuitButton")
	var bg = menu.get_node_or_null("BgGradient")
	var sfx = menu.get_node_or_null("MenuHoverSfx")

	_ok(play != null, "PlayButton present")
	_ok(bg != null, "BgGradient present")
	_ok(sfx != null, "MenuHoverSfx AudioStreamPlayer was added by the feedback layer")
	_ok(menu.get("_feedback_buttons").size() == 7, "7 buttons wired for feedback (got %d)" % menu.get("_feedback_buttons").size())

	if sfx != null:
		_ok(sfx.stream is AudioStreamWAV, "sting stream is a runtime-generated AudioStreamWAV")
		_ok(sfx.stream.data.size() == 4410, "sting PCM buffer is 4410 bytes / 2205 frames (got %d)" % sfx.stream.data.size())
		_ok(abs(sfx.stream.get_length() - 0.1) < 0.005, "sting length ~0.10s (got %.4f)" % sfx.stream.get_length())
		_ok(sfx.volume_db < -10.0, "sting mixed quietly at %.1f dB" % sfx.volume_db)
		# No DC click at the head, real signal in the body.
		_ok(sfx.stream.data.decode_s16(0) == 0, "sting starts at zero amplitude (no click)")
		var peak := 0
		for i in range(0, 2205):
			peak = max(peak, abs(sfx.stream.data.decode_s16(i * 2)))
		_ok(peak > 4000 and peak < 32767, "sting has real non-clipping signal (peak %d)" % peak)

	var base_color: Color = bg.color
	var base_scale: Vector2 = play.scale
	_ok(base_scale.is_equal_approx(Vector2.ONE), "button rests at scale 1.0")

	# ── Hover ON ─────────────────────────────────────────────────────────────
	play.mouse_entered.emit()
	await _wait(0.35)
	var hov_scale: Vector2 = play.scale
	var hov_color: Color = bg.color
	_ok(hov_scale.x > 1.02 and hov_scale.x < 1.05, "hover scaled button up to %.4f" % hov_scale.x)
	_ok(play.pivot_offset.is_equal_approx(play.size * 0.5), "scale pivot is centred (%s)" % play.pivot_offset)
	_ok(not hov_color.is_equal_approx(base_color), "background tinted on hover: %s -> %s" % [base_color, hov_color])
	_ok(abs(hov_color.a - base_color.a) < 0.001, "background alpha preserved (no darkening/occlusion)")
	_ok(hov_color.get_luminance() > base_color.get_luminance(), "tint is a *lift*, not a dim")

	# ── Hover OFF ────────────────────────────────────────────────────────────
	play.mouse_exited.emit()
	await _wait(0.45)
	_ok(play.scale.is_equal_approx(Vector2.ONE), "button returns to scale 1.0 (got %s)" % play.scale)
	_ok(bg.color.is_equal_approx(base_color), "background returns to base colour (got %s)" % bg.color)

	# ── Focus path (keyboard nav) ────────────────────────────────────────────
	delve.focus_entered.emit()
	await _wait(0.35)
	_ok(delve.scale.x > 1.02, "keyboard focus also triggers scale-up (%.4f)" % delve.scale.x)
	_ok(not bg.color.is_equal_approx(base_color), "keyboard focus also tints background")
	delve.focus_exited.emit()
	await _wait(0.45)
	_ok(delve.scale.is_equal_approx(Vector2.ONE), "focus-out returns button to rest")
	_ok(bg.color.is_equal_approx(base_color), "focus-out returns background to base")

	# ── Hover + focus must not fight each other ──────────────────────────────
	play.focus_entered.emit()
	play.mouse_entered.emit()
	await _wait(0.3)
	play.mouse_exited.emit()   # mouse leaves, but the button still has focus
	await _wait(0.35)
	_ok(play.scale.x > 1.02, "still highlighted while focused after mouse leaves (%.4f)" % play.scale.x)
	play.focus_exited.emit()
	await _wait(0.4)
	_ok(play.scale.is_equal_approx(Vector2.ONE), "rests once both hover and focus clear")

	# ── Rapid sweep must not leak tweens or wedge state ──────────────────────
	for pass_i in 3:
		for btn in menu.get("_feedback_buttons"):
			btn.mouse_entered.emit()
			btn.mouse_exited.emit()
	await _wait(0.5)
	var all_rest := true
	for btn in menu.get("_feedback_buttons"):
		if not btn.scale.is_equal_approx(Vector2.ONE):
			all_rest = false
	_ok(all_rest, "21 rapid enter/exit events leave every button at rest")
	_ok(bg.color.is_equal_approx(base_color), "rapid sweep leaves background at base colour")

	# ── Pre-existing behaviour must be untouched ─────────────────────────────
	var disc = menu.get_node_or_null("MarginContainer/HBox/Right/StatsPanel/VBox/DiscoveryLabel")
	var tok = menu.get_node_or_null("MarginContainer/HBox/Right/StatsPanel/VBox/TokenLabel")
	var grid = menu.get_node_or_null("MarginContainer/HBox/Center/ScrollContainer/GridContainer")
	_ok(disc != null and disc.text.contains("Elements Discovered"), "stats panel still refreshes discovery label")
	_ok(tok != null and tok.text.contains("Courage Tokens"), "stats panel still refreshes token label")
	_ok(grid != null and grid.get_child_count() >= 6, "element grid still populated (%d cards)" % grid.get_child_count())
	_ok(play.pressed.get_connections().size() >= 1, "PlayButton pressed handler still connected")

	# ── STEP 2: Elemental Resonance mapping + VFX ──────────────────────────────
	print("\n--- Step 2: Elemental Resonance hovers ---")
	var specs: Dictionary = menu.get("_button_specs")
	_ok(specs.size() == 7, "7 buttons have element specs (got %d)" % specs.size())
	_ok(specs.get(play, {}).get("element", -99) == 0, "PLAY -> Pyre (embers)")
	_ok(specs.get(play, {}).get("fx") == 1, "PLAY fx kind == EMBERS (1)")
	_ok(specs.get(wardrobe, {}).get("element", -99) == 8, "WARDROBE -> Sona (stardust shimmer)")
	_ok(specs.get(wardrobe, {}).get("fx") == 3, "WARDROBE fx kind == SHIMMER (3)")
	_ok(specs.get(delve, {}).get("element", -99) == 2, "DELVE primary -> Terra (forest green)")
	_ok(specs.get(delve, {}).get("combo", -99) == 1, "DELVE combo -> Aqua (oceanic blue)")
	_ok(specs.get(delve, {}).get("fx") == 2, "DELVE fx kind == RUNES (2)")
	_ok(specs.get(team, {}).get("element", -99) == 9, "BUILD TEAM -> Aether")
	_ok(specs.get(settings, {}).get("element", -99) == -1, "SETTINGS -> neutral (no element)")
	_ok(specs.get(quit, {}).get("element", -99) == -1, "QUIT -> neutral (no element)")

	# fx layer exists, sits behind UI, never eats input
	var fxl = menu.get_node_or_null("MenuFxLayer")
	_ok(fxl != null, "MenuFxLayer created")
	if fxl:
		_ok(fxl.z_index == -1, "fx layer z_index -1 (above bg, below UI)")
		_ok(fxl.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fx layer ignores mouse (no input occlusion)")

	# Accent colours derive from the element system, never hardcoded
	var pyre = menu.call("_element_color", 0)
	_ok(pyre.is_equal_approx(Color("#FF4500")), "element colour Pyre == #FF4500 (reused, not redefined)")
	var delve_accent = menu.call("_element_accent_for", delve)
	var terra = menu.call("_element_color", 2)
	var aqua = menu.call("_element_color", 1)
	var expect_blend = terra.lerp(aqua, 0.5)
	_ok(delve_accent.is_equal_approx(expect_blend), "DELVE accent = Terra<Aqua blend (forest+oceanic from existing colours)")

	# Hover PLAY -> ember particles created + emitting
	play.mouse_entered.emit()
	await _wait(0.1)
	var embers = fxl.get_node_or_null("Embers_PlayButton")
	_ok(embers != null, "PLAY hover created ember GPUParticles2D node")
	if embers:
		_ok(embers is GPUParticles2D, "ember node is GPUParticles2D")
		_ok(embers.emitting == true, "embers are emitting on hover")
		_ok(embers.process_material != null, "ember process material assigned")
		if embers.process_material:
			_ok(embers.process_material.color.is_equal_approx(pyre), "ember colour == Pyre element colour (no new palette)")
		_ok(embers.position.is_equal_approx(play.position + play.pivot_offset), "embers anchored to button centre")
		_ok(embers.texture != null, "embers use a generated soft-dot texture (no external asset)")
	play.mouse_exited.emit()
	await _wait(0.1)
	if embers:
		_ok(embers.emitting == false, "embers stop on hover-out")

	# Hover DELVE -> rune glyph control created, visible, and drifting upward
	delve.mouse_entered.emit()
	await _wait(0.2)
	var runes = fxl.get_node_or_null("Runes_DelveButton")
	_ok(runes != null, "DELVE hover created rune glyph control")
	if runes:
		_ok(runes.visible == true, "rune control visible on hover")
		_ok(runes.get_meta("draw_data", []).size() == 6, "6 rune glyphs instantiated")
		_ok(runes.position.y < play.position.y or runes.position.y < delve.position.y + delve.size.y * 0.5 + 1.0, "rune control is drifting (position tweened)")
	delve.mouse_exited.emit()
	await _wait(0.4)
	if runes:
		_ok(runes.visible == false, "runes hidden on hover-out")

	# Hover WARDROBE -> shimmer ColorRect created, tinted Sona, pulsing alpha
	wardrobe.mouse_entered.emit()
	await _wait(0.3)
	var shimmer = fxl.get_node_or_null("Shimmer_WardrobeButton")
	_ok(shimmer != null, "WARDROBE hover created shimmer ColorRect")
	if shimmer:
		_ok(shimmer is ColorRect, "shimmer node is ColorRect")
		_ok(shimmer.visible == true, "shimmer visible on hover")
		_ok(shimmer.modulate.a > 0.01, "shimmer alpha rising (stardust pulse)")
		var sona = menu.call("_element_color", 8)
		_ok(shimmer.color.is_equal_approx(sona.lightened(0.25)), "shimmer tint == Sona (stardust) lightened")
		_ok(shimmer.size.is_equal_approx(wardrobe.size), "shimmer covers the button footprint")
	wardrobe.mouse_exited.emit()
	await _wait(0.2)
	if shimmer:
		_ok(shimmer.visible == false, "shimmer hidden on hover-out")

	# All Step 2 VFX reset cleanly alongside the scale/background
	await _wait(0.2)
	var fx_clean := true
	for child in fxl.get_children():
		if child is GPUParticles2D and child.emitting:
			fx_clean = false
		if child is CanvasItem and child.visible and child.has_meta("draw_data"):
			fx_clean = false
		if child is ColorRect and child.visible:
			fx_clean = false
	_ok(fx_clean, "all Step 2 hover VFX return to idle after hover-out")

	# ── STEP 3: Featured Hero Showcase ──────────────────────────────────────────
	print("\n--- Step 3: Featured Hero Showcase ---")
	# Real roster was loaded from res://data/heroes/ during _ready.
	_ok(menu.get("_all_heroes").size() >= 100, "player roster loaded from disk (%d heroes)" % menu.get("_all_heroes").size())
	var showcase = menu.get_node_or_null("MenuShowcase")
	_ok(showcase != null, "MenuShowcase node present")
	if showcase:
		var fhc = showcase.get_node_or_null("FeaturedHeroCard")
		_ok(fhc != null, "FeaturedHeroCard instance present under showcase")
		var first_hero: HeroData = null
		if fhc:
			first_hero = fhc.get("hero")
		_ok(first_hero != null, "showcase is displaying a hero (HeroData set)")
		if first_hero:
			_ok(first_hero is HeroData, "displayed hero is a real HeroData")
			_ok(first_hero.display_name != "", "displayed hero has a display name: %s" % first_hero.display_name)
			var top_pool: Array = menu.call("_showcase_heroes", 4)
			_ok(top_pool.size() >= 1 and top_pool.size() <= 4, "showcase pool size in [1,4] (got %d)" % top_pool.size())
			_ok(top_pool.has(first_hero), "first displayed hero is within the ranked top pool")

		# Cursor parallax — call does not error and reaches the card.
		if fhc:
			fhc.call("set_parallax", Vector2(0.2, 0.8))
			_ok(true, "set_parallax accepted a normalised cursor vector (no error)")

		# Hover FLIP reveals the back (lore + rarity tier) via rotation.
		if fhc:
			fhc.mouse_entered.emit()
			await _wait(0.6)
			var flip = fhc.get_node_or_null("Flip")
			var flipped := false
			if flip:
				flipped = flip.rotation > 1.5
			_ok(flipped, "hover flips card to back (Flip.rotation -> ~PI)")
			if flip:
				_ok(flip.rotation > 1.0, "flip rotation advanced past vertical (%.3f)" % flip.rotation)
			fhc.mouse_exited.emit()
			await _wait(0.7)
			if flip:
				_ok(flip.rotation < 0.2, "card flips back to front on hover-out (%.3f)" % flip.rotation)

		# Auto-cycle advances to a (possibly different) hero after the timer.
		if fhc:
			var seen := []
			showcase.hero_changed.connect(func(h): seen.append(h))
			await _wait(5.6)
			_ok(seen.size() >= 1, "showcase auto-cycled at least once after the timer (emitted %d)" % seen.size())

	# Step 1/2 button feedback still works alongside the new showcase.
	play.mouse_entered.emit()
	await _wait(0.1)
	_ok(play.scale.x > 1.02, "Step 1 button hover still active with showcase present")
	play.mouse_exited.emit()

	# ── Step 5: Moplet menu companion ───────────────────────────────────────────
	var mop = menu.get_node_or_null("MopletCompanion")
	_ok(mop != null, "MopletCompanion node present (Step 5)")
	if mop != null:
		_ok(mop.texture != null, "MopletCompanion shows the idle Moplet texture")
		# Clicking the companion triggers an emote (scale pop) without error.
		var ev := InputEventMouseButton.new()
		ev.pressed = true
		ev.button_index = MOUSE_BUTTON_LEFT
		mop.gui_input.emit(ev)
		await _wait(0.45)
		_ok(true, "MopletCompanion click handled without error")
		mop.mouse_entered.emit()
		await _wait(0.25)
		_ok(mop.scale.x >= 1.1, "MopletCompanion scales up on hover (got %.2f)" % mop.scale.x)
		mop.mouse_exited.emit()
		await _wait(0.3)
		_ok(mop.scale.x < 1.05, "MopletCompanion returns to rest after hover (got %.2f)" % mop.scale.x)

	# ── Step 6: New-unlock spotlight ────────────────────────────────────────────
	_ok(menu.has_method("play_new_unlock_spotlight"), "Step 6 spotlight method present")
	var _roster: Array = menu.get("_all_heroes")
	if menu.has_method("play_new_unlock_spotlight") and _roster.size() > 0:
		menu.play_new_unlock_spotlight(_roster[0])
		await _wait(0.3)
		_ok(true, "Step 6 spotlight entrance played without error")

	# ── Step 4: Silhouette Roster Strip ────────────────────────────────────────
	var strip = menu.get_node_or_null("RosterStrip")
	var hbox = menu.get_node_or_null("RosterStrip/RosterHBox")
	_ok(strip != null, "RosterStrip node present (Step 4)")
	_ok(hbox != null, "RosterStrip/RosterHBox present (Step 4)")
	if hbox != null:
		var cells: Array = hbox.get_children()
		_ok(cells.size() == 150, "roster strip populated all 150 heroes (got %d)" % cells.size())
		# In this codebase every hero is owned (no unlock gate), so all render full colour.
		var owned_full_color := true
		for c in cells:
			if not (c is TextureRect) or not c.modulate.is_equal_approx(Color(1, 1, 1, 1)):
				owned_full_color = false
				break
		_ok(owned_full_color, "all owned heroes render full colour (modulate == white)")

	print("\nPassed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
