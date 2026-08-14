class_name AetherlingProtagonist25D
extends Character25DSkeleton

## 2.5D Aetherling Protagonist Controller (Moplet)
## Handles 2.5D movement, gender selection (Male/Female), and the Delve Burrowing
## Stance with subterranean dirt trails and particle effects.
##
## Rebuilt in Phase A on Character25D (deliverable 2): the Sprite3D + manual
## texture swapping is replaced by an AnimatedSprite3D driven by pre-authored
## SpriteFrames, and billboarding / pixel_size / alpha-cut / shader all come from
## the base class. Input now goes through the Input Map (deliverable 7) and the
## delve-toggle bug is fixed (deliverable 8).
##
## 3D model (true-3D renderer swap target): `data/assets/aetherling/aetherling.glb`
## is the sculpt-derived protagonist build — one base model replacing the
## billboard and the male/female concept split. It is 1.10 m (the design's
## Aetherling height), feet on Y = 0 so it sits on the Stonewarren loam tiles,
## rigged with the game's cutout bone names (body/head/eyes/ear_l+r/arm_l+r/
## leg_l+r/foot_l+r/tail), split into the 2D rig's wardrobe-piece zones (body,
## head, ear_l/r, arm_l/r, eyes, tail, sigil, blush) — one `Mat_Ae_*` material
## slot per zone. Built by `build_aetherling.py` in the Blender workspace.
##
## `use_3d_model` (default OFF) swaps the RENDERER at runtime, leaving every
## gameplay path (movement, delve, climb, vigor, wardrobe) untouched:
##   * the GLB is instantiated under "Model3D" and its AnimationPlayer drives
##     the SAME idle / walk / delve / scared clip names as the 2D path, plus the
##     full 13-clip action set: idle/walk/run/delve/climb/scared/emote_happy
##     loops and jump/attack/skill_cast/hurt/death/emote_surprised one-shots
##     (play_action() plays a one-shot and auto-returns to idle on finish;
##     "attack" is a defensive swat/ward and "skill_cast" the Reliquary Lantern
##     raise, since the Aetherling can't fight directly),
##   * GAMEPLAY WIRING: run fires while sprinting (char_sprint), climb on
##     wall-delve (is_climbing), jump on char_jump, and skill_cast in
##     summon_hero() ahead of the Lantern bloom. attack/hurt/death and the two
##     emote clips have no gameplay trigger yet — they are reachable through
##     play_action() for cutscenes/emotes/scripts (2D path: no-ops).
##   * left/right facing is a ROTATION (yaw) on the model — never negative
##     scale — so the glTF skin/lighting stay well-formed,
##   * wardrobe colours route through set_part_modulate() -> the GLB's Mat_Ae_*
##     materials. Every zone material is duplicated PER INSTANCE before the
##     first tint (glTF zones share one resource across meshes), so one
##     Aetherling's colours can never bleed into another's.
## The 2D billboard/Skeleton2D path stays the default and is fully intact.

signal stance_changed(is_delving: bool)
signal gender_changed(is_female: bool)
signal eruption(encounter_data: Dictionary)   ## ferals erupt from the Delve (§14.7)
signal encounter_meter_changed(ratio: float)  ## 0..1, for HUD binding
signal delve_depth_changed(depth: int)        ## §14.3 depth stance changed
signal climb_started(zone)                    ## Wall-Delve: latched onto a face (ClimbZoneScript)
signal grip_reached(index: int, y: float)     ## paused at a ledge / grip-knot
signal climb_finished(zone)                   ## pulled over the lip onto the top (ClimbZoneScript)
signal climb_aborted                          ## dropped off / climbed back down
## Phase 1 — DELVE VIGOR forwards (the shared pool's own signals are echoed so
## callers never need to poke the pool directly).
signal vigor_changed(current: float, max_value: float)
signal vigor_exhausted                        ## pool locked at 0 — cannot delve again
signal vigor_refilled                         ## Ember Vent brought the pool back to full
signal delve_blocked                          ## toggle_delve refused while the pool is locked
## toggle_delve refused because the current region is a safe nation — delving
## is only allowed in the Guild world and the hostile wilds (see _delve_region_allowed).
signal delve_region_denied
signal slipped_off_wall                       ## wall-delve ran dry mid-climb
## Phase 1 — Dig gauge (resource gathering). Fills by distance delved; on a full
## gauge the harvest action (E) converts it into a Brick via the PlayerWallet.
signal dig_gauge_changed(ratio: float)        ## 0..1, for HUD binding
signal dig_harvested(bricks_gained: int)      ## a full gauge was harvested into Bricks

const ENCOUNTER_MEDIUM := "loam"  ## §14.4: demo plays over baseline loam
## Wall-Delve climb faces. Preloaded (not class_name) so a fresh checkout compiles
## before Godot has regenerated the global class cache for climb_zone.gd.
const ClimbZoneScript := preload("res://scripts/world/climb_zone.gd")
## Phase 1 — Delve Vigor: pool + vent classes, same preload pattern for the same
## fresh-checkout reason.
const VigorPoolScript := preload("res://scripts/systems/vigor_pool.gd")
const EmberVentScript := preload("res://scripts/world/ember_vent.gd")
## §14.2 — Courage: the Brave Walk pool, same preload pattern (fresh-checkout
## class cache doesn't know CourageMeter yet).
const CourageMeterScript := preload("res://scripts/systems/courage_meter.gd")

## §14.3 depth-stance speed scaler (Skim fastest/loudest -> Deep slowest/quietest).
## Mirrors the §14.7 DEPTH_MODIFIER ordering so depth trades speed for silence.
const DEPTH_SPEED_MULT := {
	EncounterMeter.Depth.SKIM: 1.25,
	EncounterMeter.Depth.MID: 1.0,
	EncounterMeter.Depth.DEEP: 0.6,
}

enum Gender { MALE, FEMALE }

## Locomotion state resolved every physics frame. Attack is intentionally out
## of scope (the protagonist summons heroes, it does not fight directly).
enum MoveState { IDLE, WALK, RUN, INTERACT, SCARED }

const MALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_male_frames.tres")
const FEMALE_FRAMES: SpriteFrames = preload("res://data/assets/aetherling/moplet_female_frames.tres")

## The sculpt-derived true-3D protagonist (1.10 m, feet on Y = 0, skinned,
## 13 clips: idle/walk/run/delve/scared/climb/emote_happy loops +
## jump/attack/skill_cast/hurt/death/emote_surprised one-shots,
## Mat_Ae_* zone materials). Full set authored in build_aetherling.py and
## re-authorized per-bone in _rebuild_glb_clips().
const MODEL3D_SCENE: PackedScene = preload("res://data/assets/aetherling/aetherling.glb")

## RENDERER SWAP TOGGLE (default OFF). When ON, the 2D billboard / Skeleton2D
## rig is hidden and the real 3D model is driven instead. The 2D path remains
## the default and the fallback: set this to false (or leave it false) and
## nothing about the billboard pipeline changes.
@export var use_3d_model: bool = false

## Live instance of MODEL3D_SCENE (null while use_3d_model is off).
var model: Node3D = null
## The GLB's AnimationPlayer (13 clips: idle/walk/run/delve/scared/climb/
## emote_happy loops + jump/attack/skill_cast/hurt/death/emote_surprised
## one-shots).
var model_player: AnimationPlayer = null
## Clip names authored to loop; every other authored clip is a one-shot that
## returns to idle when it finishes (play_action). Kept in one place so the
## rebuild loop-mode and _on_action_finished agree.
const _LOOP_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"delve", &"climb", &"scared", &"emote_happy",
]
## Per-instance duplicated Mat_Ae_* materials, keyed by material name, so
## tinting one Aetherling can never mutate the shared glTF materials (or any
## other instance). Built once in _setup_3d_model().
var _model_mats: Dictionary = {}

## GlTF bone rest uses the artist front (+Y in Blender -> -Z in Godot), so the
## side-view model must be yawed to face along the walk axis. Moving right
## (+X) faces +X; moving left (-X) faces -X. The two facings differ by 180° —
## facing is rotation only, never negative scale.
const MODEL_FACE_RIGHT := -PI / 2.0
const MODEL_FACE_LEFT := PI / 2.0

## Tint adapter: 2D rig part-modulate slots -> GLB zone materials. The GLB
## groups its wardrobe zones under the 2D rig's flat-role names; arms + tail
## share the body-skin colour in the authored model, so the "body" slot
## re-tints all three. Slots are the ones the wardrobe writes through
## set_part_modulate() / MOPLET_COLOR_SLOTS.
const SLOT_TO_AE_MAT := {
	"body": ["Mat_Ae_Body", "Mat_Ae_Arm", "Mat_Ae_Tail"],
	"ear": ["Mat_Ae_Ear"],
	"eye": ["Mat_Ae_Eyes"],
	"blush": ["Mat_Ae_Blush"],
	"sigil": ["Mat_Ae_Sigil"],
}

## The protagonist ships with the authored Moplet art (MALE_FRAMES/FEMALE_FRAMES),
## which is a single fixed facing driven by walk/idle + flip_h for left/right.
## The direction-aware placeholder resolver (front/back/side facings + RUN state)
## was a verified migration path, but real directional character art is still
## on hold, so that code was removed rather than kept as dead/placeholder-only
## logic. When real multi-facing art lands, re-introduce the resolver and point
## MALE_FRAMES/FEMALE_FRAMES at the new resources.

@export var current_gender: Gender = Gender.MALE
@export var surface_speed: float = 5.0
@export var delve_speed: float = 8.5
@export var is_delving: bool = false

## Wall-Delve (vertical traversal): while burrowing, walk into a climbable face
## (ClimbZone) and hold W to climb up, S to descend. The kit's ledge boxes and
## grip-knot tubes sit at the real `grips` heights, so each pause is a usable hold.
@export var climb_speed: float = 1.4       ## m/s along the face
@export var grip_pause: float = 0.5        ## seconds rested at each handhold
@export var attach_dist: float = 1.2       ## how close to the face the latch-on triggers

## True while the Aetherling is on a wall face. Movement is handed to the climb
## controller and the normal ground locomotion is skipped.
var is_climbing: bool = false
var _climb_zone: ClimbZoneScript = null
var _climb_grip: int = -1
var _climb_pause: float = 0.0

## Phase 1 — DELVE VIGOR: the SHARED player pool. All traversal — burrow-delve,
## wall-delve (climbing), glide (GlideController) and sprint — drains THIS pool
## (drain rates on VigorPool). Set by _resolve_vigor() from the GameManager
## autoload; null in unit tests where the protagonist is instanced bare.
var vigor: VigorPoolScript = null

## Phase 1 — surface sprint: hold char_sprint to move faster while drawing Vigor
## (8/s). Locked out while delving/climbing (the pool is being spent elsewhere).
@export var sprint_multiplier: float = 1.6
var is_sprinting: bool = false
const VIGOR_SPRINT_SOURCE := "sprint"

## Prereq 2 — controlled vertical traversal (Aetherfall readiness). The
## Aetherling steps up ledges up to `step_up_height` via floor snapping and
## can make a short controlled surface jump (Vigor-free, modest apex) to
## clear ravines / small obstacles / gap bridges. Delve and climb lock the
## jump so cliff faces remain ClimbZone territory; the jump never drains
## Vigor (sprint/delve/climb already spend the shared pool).
@export var jump_velocity: float = 5.4         ## ~1.5 m apex under 9.8 gravity
@export var jump_cooldown: float = 0.3         ## s between jumps (anti-spam)
@export var step_up_height: float = 1.2        ## floor snap: stairs/ledges up to this
@export var max_floor_angle_deg: float = 48.0  ## walkable slope ceiling
var is_jumping: bool = false
var _jump_cooldown_left: float = 0.0
## Persistent vertical velocity while airborne. The XZ velocity is rebuilt
## from input every frame (y zeroed), so jump/fall momentum must live here
## or a jump impulse would be wiped the next frame. Terminal cap keeps
## falls from turning into a tunnelling railgun.
var _air_vy: float = 0.0
const FALL_SPEED_MAX := -12.0
signal jump_started

## §14.2 — COURAGE: the Brave Walk resource. Distinct from Vigor (which gates
## *movement*): Courage gates *bravery* — forcing upright walking outside a safe
## zone. Resolved from the GameManager autoload by _resolve_courage(); null in
## bare unit tests.
var courage: CourageMeterScript = null
## §14.2 — Brave Walk is an upright stance (is_delving = false) held outside safe
## zones; it drains Courage and multiplies the Encounter Meter fill rate (×2.2).
var is_brave_walk: bool = false

## §14.6 Delve Verbs — state + tuning. Each verb reuses an already-built system:
##   * Periscope Peek  — freezes the Aetherling; zero movement, zero meter fill.
##   * Dive-Dash       — short speed burst + big Encounter Meter spike; spends Vigor.
##   * Burrow Ambush   — erupts beneath a *detected* feral (meter near full) with a
##                       first-strike advantage into the combat hand-off.
##   * Hold Breath     — freezes to let a hunting feral pass; drains Courage.
##   * Mound Bait      — drops a decoy that raises the meter's stealth_bonus
##                       (quieter delve) for a while; a mid-game consumable.
## All verbs are NO-OPS unless the Aetherling is actually Delving (outside a safe
## zone), mirroring how Delve Stance itself is entered.
var is_periscoping: bool = false
var is_holding_breath: bool = false
var _dash_timer: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _bait_decoy_timer: float = 0.0
var _bait_base_stealth: float = 1.0
## §14.6 Mound Bait consumable count. Defaults to a small starting stock so the
## verb is usable; future progression (§14.8 ladder) grants more. Persistable via
## the GameManager world envelope if a flag is added later.
var mound_bait_count: int = 3

## §14.6 Dive-Dash — the panic button: a short burst of speed plus a big hidden
## Encounter Meter spike (so dashing loudly is risky). Vigor-gated.
const DIVE_DASH_SPEED_MULT := 2.6
const DIVE_DASH_DURATION := 0.4
const DIVE_DASH_COOLDOWN := 1.2
const DIVE_DASH_VIGOR_COST := 6.0
const DIVE_DASH_SPIKE := 55.0            ## Encounter Meter fill added by the burst

## §14.6 Burrow Ambush — the meter must be near full (a feral "spotted" first);
## erupting beneath it grants the first-strike advantage into combat.
const AMBUSH_MIN_RATIO := 0.8
const AMBUSH_OPENING_BONUS := 1.25      ## documented flat opening-damage bonus

## §14.6 Hold Breath — drains Courage while frozen; if a feral is right on top of
## you (meter near full) when you start holding, it slips by instead of erupting.
const HOLD_BREATH_DETECT_RATIO := 0.9

## §14.6 Mound Bait — a decoy trail that makes the delve quieter (bigger
## stealth_bonus is divided into the fill rate) for a while.
const BAIT_STEALTH_MULT := 2.5
const BAIT_DURATION := 12.0

## §14.2 — fear-stagger: a brief "scared" pose played when Courage empties and
## forces the Aetherling back into Delve Stance.
signal courage_changed(current: float, max_value: float)
signal brave_walk_changed(is_brave: bool)
signal courage_depleted                       ## forced back into Delve Stance (fear-stagger)

## §14.6 Delve Verbs — player actions layered on top of Delve Stance. Each fires
## its state signal so the demo/HUD and the Codex can react without poking the
## protagonist internals.
signal periscope_changed(is_peeking: bool)    ## Periscope Peek (scout, no fill)
signal dive_dash_used(boost: float)           ## Dive-Dash (panic speed + meter spike)
signal burrow_ambush_used(first_strike: bool) ## Burrow Ambush (erupt w/ first-strike)
signal hold_breath_changed(is_holding: bool)  ## Hold Breath (freeze, drain Courage)
signal feral_passed                            ## Hold Breath let a hunting feral slip by
signal mound_bait_dropped(remaining: int)     ## Mound Bait (decoy trail, quieter delve)


## §14.3 depth stance (player-controlled risk/reward dial). Drives the
## Encounter Meter's depth modifier and the delve movement speed.
@export var delve_depth: EncounterMeter.Depth = EncounterMeter.Depth.MID

## §14.7 Encounter Meter: feeds on delving distance and erupts ferals when full.
## Null in unit tests where the protagonist is instanced without a world.
var encounter_meter: EncounterMeter = null
var _last_position: Vector3 = Vector3.ZERO

## Phase 1 — Dig gauge (resource gathering). Fills by horizontal distance delved
## (mirrors the Encounter Meter's distance feed but is a separate progress meter,
## not a stamina pool — digging already costs the shared Vigor used for climbing).
## 10m delved -> full gauge -> 1 Brick on harvest. Does NOT reset on surfacing;
## the harvest action banks it.
const DIG_FILL_PER_METER := 0.1
var dig_fill: float = 0.0

## Phase 2 — optional harvest destination override. When set (a Callable with
## no args returning bool), a full-gauge harvest calls it INSTEAD of banking a
## Brick into the personal PlayerWallet — the Guild Resource Zone uses this to
## convert delved distance into Ore for the shared guild pool. Empty Callable =
## the default Brick-to-wallet behavior (unchanged).
var dig_harvest_handler: Callable = Callable()

@onready var dirt_particles: GPUParticles3D = $DirtParticles3D
@onready var lantern_light: OmniLight3D = $LanternLight
@onready var label_3d: Label3D = $Label3D
@onready var reliquary_lantern: ReliquaryLantern3D = get_node_or_null("ReliquaryLantern3D") as ReliquaryLantern3D

# Paperdoll worn-cosmetic renderers (§20.2). One PaperdollSlot3D per slot.
# Head is the first/template slot; further slots reuse the same node class.
@onready var head_slot: PaperdollSlot3D = get_node_or_null("PaperdollHead") as PaperdollSlot3D
@onready var feet_slot: PaperdollSlot3D = get_node_or_null("PaperdollFeet") as PaperdollSlot3D
@onready var face_slot: PaperdollSlot3D = get_node_or_null("PaperdollFace") as PaperdollSlot3D

## Floating tier-tinted gear primitive (Section 27.3) — player-level slot.
var gear_visual = null

## Per-part Moplet colour slots (§20.2 free customizer). Each is stored as its
## own wardrobe slot key so the parts never share a value.
const MOPLET_COLOR_SLOTS := [
	"moplet_body_color", "moplet_ear_color", "moplet_sigil_color",
	"moplet_eye_color", "moplet_blush_color",
]

var _trail_timer: float = 0.0
var _parent: Node = null

# Per-part cosmetic colours (§20.2). Each part is its OWN field so changing one
# can never mutate another; the old single `moplet_color` mapped to body only.
var body_color: Color = Color(0.118, 0.565, 1.0)    # #1E90FF
var ear_color: Color = Color(0.118, 0.565, 1.0)
var sigil_color: Color = Color(0.62, 0.45, 0.95)
var eye_color: Color = Color(0.25, 0.35, 0.55)
var blush_color: Color = Color(1.0, 0.62, 0.66)


## Resolved per frame. Delve keeps a single facing (its animation is authored
## that way). Surface movement uses the authored walk/idle animations, mirrored
## left/right via flip_h.
var _current_state: MoveState = MoveState.IDLE

# Ear secondary motion (3D + 2D): a damped-spring offset layered on top of the
# authored ear tracks so the ears TRAIL behind the travel direction instead of
# rigidly following the body. Smoothed lean (yaw) + pitch, re-applied every
# frame after the AnimationPlayer poses the bones (no compounding: the anim
# resets the pose from scratch each frame, we just add the lag on top).
var _ear_lean: float = 0.0
var _ear_pitch: float = 0.0
var _ear_l_bone: Node3D = null
var _ear_r_bone: Node3D = null
var _skel3d: Skeleton3D = null
var _last_delve_dir: Vector2 = Vector2.ZERO
## Last resolved horizontal move direction, for ear secondary motion (applied
## in _process after the AnimationPlayer poses the bones so it can't be
## overwritten by the mixer).
var _last_move_dir: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Prereq 2 — traversal floor config: step-up for stairs/ledges and a
	# walkable slope ceiling (steeper faces become walls for ClimbZones).
	floor_snap_length = step_up_height
	floor_max_angle = deg_to_rad(max_floor_angle_deg)

	world_height = 1.1
	# The Moplet source art is cropped per pose, so each animation is sized
	# against its own opaque height rather than inheriting idle's pixels/m.
	animation_heights = {
		"idle": 1.10,
		"walk": 1.10,
		"scared": 1.02,
		"delve": 0.85,
	}
	reference_animation = &"idle"

	if use_3d_model:
		# True-3D renderer: the GLB replaces the billboard/rig. The 2D nodes are
		# hidden (not freed) so the toggle stays reversible.
		_setup_3d_model()
	else:
		configure_character25d()
		apply_gender_frames()

	_parent = get_parent()

	# Ensure ReliquaryLantern3D node exists
	if reliquary_lantern == null:
		var lantern_scene = load("res://scenes/entities/reliquary_lantern_3d.tscn")
		if lantern_scene:
			reliquary_lantern = lantern_scene.instantiate() as ReliquaryLantern3D
			add_child(reliquary_lantern)

	# Ensure PaperdollSlot3D nodes exist (one per worn-cosmetic slot).
	if head_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			head_slot = slot_scene.instantiate() as PaperdollSlot3D
			head_slot.name = "PaperdollHead"
			head_slot.slot_name = "Head"
			add_child(head_slot)

	# Feet slot mirrors the Head slot exactly (§20.2 template reuse).
	if feet_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			feet_slot = slot_scene.instantiate() as PaperdollSlot3D
			feet_slot.name = "PaperdollFeet"
			feet_slot.slot_name = "Feet"
			# Anchor at the Moplet's feet (bottom of the ~1.1m body).
			feet_slot.position = Vector3(0.0, 0.05, 0.0)
			add_child(feet_slot)

	# Face slot mirrors the Head slot exactly (§20.2 template reuse). Rides the
	# head anchor, so no extra offset is needed.
	if face_slot == null:
		var slot_scene = load("res://scenes/entities/paperdoll_slot_3d.tscn")
		if slot_scene:
			face_slot = slot_scene.instantiate() as PaperdollSlot3D
			face_slot.name = "PaperdollFace"
			face_slot.slot_name = "Face"
			add_child(face_slot)

	# Connect Wardrobe equipment changes
	var wardrobe = get_node_or_null("/root/WardrobeManager")
	if wardrobe:
		if not wardrobe.is_connected("equipment_changed", Callable(self, "_on_equipment_changed")):
			wardrobe.connect("equipment_changed", Callable(self, "_on_equipment_changed"))
		var equipped_lantern: String = wardrobe.get_equipped_cosmetic("lantern")
		if equipped_lantern != "" and reliquary_lantern != null:
			reliquary_lantern.apply_skin_by_id(equipped_lantern)
		# Paperdoll (§20.2): equip whatever Head/Feet/Face cosmetics are stored.
		if head_slot != null:
			var equipped_head: String = wardrobe.get_equipped_cosmetic("Head")
			head_slot.equip(equipped_head)
		if feet_slot != null:
			var equipped_feet: String = wardrobe.get_equipped_cosmetic("Feet")
			feet_slot.equip(equipped_feet)
		if face_slot != null:
			face_slot.blush_enabled = wardrobe.get_equipped_cosmetic("moplet_blush") == "on"
			var equipped_face: String = wardrobe.get_equipped_cosmetic("Face")
			face_slot.equip(equipped_face)
		# Re-apply each stored per-part colour independently.
		for slot_key in MOPLET_COLOR_SLOTS:
			var hex: String = wardrobe.get_equipped_cosmetic(slot_key)
			if hex != "":
				apply_part_color(slot_key, Color(hex))

		# Equipped gear (Section 27.3): the Aetherling is a player-level concept,
		# so its gear lives on ProgressionManager (get_player_gear), not in
		# hero_records. Shown as a floating tier-tinted primitive; bare by default.
		if gear_visual == null:
			var gear_scene = load("res://scenes/entities/protagonist_gear_3d.tscn")
			if gear_scene:
				gear_visual = gear_scene.instantiate()
				gear_visual.name = "ProtagonistGear"
				add_child(gear_visual)
		if gear_visual != null:
			var pgear: String = ""
			var gm = get_node_or_null("/root/GameManager")
			if gm != null and gm.get("progression") != null:
				pgear = gm.progression.get_player_gear()
			gear_visual.set_gear_tier(pgear)

	update_visuals()

	# §14.7 — spin up the Encounter Meter and forward its HUD/eruption signals
	# so the demo (and any caller) can react without knowing the meter internals.
	encounter_meter = EncounterMeter.new()
	encounter_meter.medium = ENCOUNTER_MEDIUM
	encounter_meter.eruption.connect(_on_encounter_meter_eruption)
	encounter_meter.meter_changed.connect(_on_encounter_meter_changed)

	_resolve_courage()
	_resolve_vigor()
	_restore_dive_state()


## §14.7 — the meter erupted: forward the encounter and tell the Codex this
## player-facing moment happened (once-only tip), then mirror the reset fill
## into the GameManager dive-state so a save mid-run resumes the right ratio.
func _on_encounter_meter_eruption(data: Dictionary) -> void:
	if is_instance_valid(self):
		eruption.emit(data)
	_notify_codex("first_encounter_eruption")
	_sync_dive_state_to_game_manager()


func _on_encounter_meter_changed(ratio: float) -> void:
	if is_instance_valid(self):
		encounter_meter_changed.emit(ratio)
	_sync_dive_state_to_game_manager()


## Phase 4 save sync — mirror the live dive state into the GameManager world
## envelope fields (dive_run_active lives on the DiveGate; depth + fill push
## from here so `save_game()` writes a truthful resume point).
func _sync_dive_state_to_game_manager() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	gm.set("dive_depth", delve_depth)
	if encounter_meter != null:
		gm.set("encounter_meter_fill", encounter_meter.get_ratio())


## Phase 4 save restore — a reload resumes depth + meter fill (only when a dive
## run was actually in progress, so a surface save stays a surface spawn).
func _restore_dive_state() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	var run_active: bool = gm.get("dive_run_active") == true
	var saved_depth: int = int(gm.get("dive_depth"))
	if saved_depth > 0:
		delve_depth = clampi(saved_depth, 0, 2)
	if run_active and encounter_meter != null:
		encounter_meter.fill = clampf(float(gm.get("encounter_meter_fill")), 0.0, 1.0) \
			* encounter_meter.MAX_FILL
		encounter_meter.meter_changed.emit(encounter_meter.get_ratio())


func _notify_codex(key: String) -> void:
	var tm := get_node_or_null("/root/TutorialManager")
	if tm != null and tm.has_method("notify"):
		tm.notify(key)


# ── True-3D renderer (use_3d_model) ───────────────────────────────────────────

func _setup_3d_model() -> void:
	# Hide the 2D billboard machinery (keep the nodes so the toggle is
	# reversible). The RigViewport stops rendering once hidden.
	var sprite_node := get_node_or_null(^"Sprite")
	if sprite_node != null:
		sprite_node.visible = false
	var viewport_node := get_node_or_null(^"RigViewport")
	if viewport_node != null:
		# Godot 4 removed Viewport.visible; stopping the render target is the
		# SubViewport-native way to drop the rig's rendering cost.
		viewport_node.render_target_update_mode = SubViewport.UPDATE_DISABLED

	model = MODEL3D_SCENE.instantiate()
	model.name = "Model3D"
	add_child(model)
	# glTF import nests the AnimationPlayer directly under the scene root.
	model_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel3d = model.find_child("Skeleton3D", true, false) as Skeleton3D
	_ear_l_bone = model.find_child("ear_l_bone", true, false) as Node3D
	_ear_r_bone = model.find_child("ear_r_bone", true, false) as Node3D

	# The glTF export of aetherling.glb silently dropped every bone track
	# except body(pos) + arm_l/r(rot) — so the legs/feet/head/ears/tail never
	# moved and the character read as gliding. Rebuild the missing tracks
	# directly from each bone's rest pose (same keyframe math as
	# build_aetherling.py) so the exported clips are complete. (No Blender
	# rebuild needed; this runs on load.)
	_rebuild_glb_clips()

	_duplicate_ae_materials()
	# Wardrobe colours stored before the model existed must reach the zones.
	_apply_stored_tints()
	play_animation(&"idle")


## Rebuild the GLB animation clips so they drive EVERY rig bone. The original
## glTF export only carried body(pos) + arm_l/r(rot) tracks; leg/foot/head/ear/
## tail tracks were dropped, so the walk/delve clips animated nothing below the
## arms and the model read as gliding. We re-author those tracks here from the
## bone rest poses (identical keyframe math to build_aetherling.py), appending
## to a parallel "__rebuilt" AnimationLibrary and remapping the clips to it.
## Every authored clip in build_aetherling.py must appear in the spec below and
## in _clip_curve() — the GLB is the single source of timing (len/frames), the
## in-engine rebuild reproduces the per-bone curves. The 2D path is untouched.
func _rebuild_glb_clips() -> void:
	if model_player == null or _skel3d == null:
		return
	# Augment the EXISTING clips in the default library (keeping their names so
	# play_animation(&"walk") still resolves by the plain name). The glTF export
	# only carried body(pos)+arm_l/r(rot) tracks; we append the dropped
	# leg/foot/head/ear/tail tracks from each bone's rest pose, and mark the
	# clip's loop mode (the export defaulted every clip to LOOP_NONE). Loops
	# play continuously; one-shots return to idle on finish (play_action).
	var spec := {
		"idle": {"len": 2.583, "frames": 63},
		"walk": {"len": 0.583, "frames": 15},
		"run": {"len": 0.5, "frames": 13},
		"delve": {"len": 1.0, "frames": 25},
		"climb": {"len": 2.0, "frames": 49},
		"scared": {"len": 0.5, "frames": 13},
		"emote_happy": {"len": 1.0, "frames": 25},
		"jump": {"len": 0.75, "frames": 19},
		"attack": {"len": 0.625, "frames": 16},
		"skill_cast": {"len": 1.25, "frames": 31},
		"hurt": {"len": 0.5, "frames": 13},
		"death": {"len": 1.5, "frames": 37},
		"emote_surprised": {"len": 0.7, "frames": 18},
	}
	for clip in spec.keys():
		var s: Dictionary = spec[clip]
		var anim := model_player.get_animation(clip)
		if anim == null:
			continue
		anim.loop_mode = Animation.LOOP_LINEAR if _is_loop_clip(clip) else Animation.LOOP_NONE
		var data: Dictionary = _clip_curve(clip, 0.0)
		var n: int = s.frames
		for bname in data.keys():
			var track_path := "AetherlingRig/Skeleton3D:%s" % bname
			var exists := false
			for ti in anim.get_track_count():
				if anim.track_get_path(ti) == NodePath(track_path):
					exists = true
					break
			if exists:
				continue
			var d: Dictionary = data[bname]
			if d.has("rot"):
				var ti := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(ti, track_path)
				for f in n:
					var t := float(f) / float(n - 1)
					var dd: Dictionary = _clip_curve(clip, t)[bname]
					var ax: Vector3 = dd["rot"][0]
					var ang: float = dd["rot"][1]
					anim.track_insert_key(ti, t * s.len, _q_world_skel(bname, ax, ang))
			if d.has("pos"):
				var ti := anim.add_track(Animation.TYPE_POSITION_3D)
				anim.track_set_path(ti, track_path)
				for f in n:
					var t := float(f) / float(n - 1)
					var dd: Dictionary = _clip_curve(clip, t)[bname]
					anim.track_insert_key(ti, t * s.len, Vector3(0, 0, dd["pos"]))


## Keyframe curves for the rebuilt GLB clips (same math as build_aetherling.py).
## Returns { bone_name: {"rot":[axis,angle], "pos":z} } at normalized t in [0,1].
static func _clip_curve(clip: String, t: float) -> Dictionary:
	var w := 2 * PI * t
	var w2 := 4 * PI * t
	match clip:
		"idle":
			return {
				"body_bone": {"pos": 0.012 * sin(2 * w), "rot": [Vector3(0, 1, 0), 0.015 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.012 * sin(w + 0.5)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.05 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.05 * sin(w)]},
				"arm_l_bone": {"rot": [Vector3(0, 1, 0), 0.03 * sin(w + 1.0)]},
				"arm_r_bone": {"rot": [Vector3(0, 1, 0), -0.03 * sin(w + 1.0)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.10 * sin(w + 1.2)]},
			}
		"walk":
			return {
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.35 * sin(w)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -0.35 * sin(w)]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), -0.40 * sin(w)]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.40 * sin(w)]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), -0.12 * sin(w)]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.12 * sin(w)]},
				"body_bone": {"pos": 0.032 * abs(sin(w2)) - 0.018, "rot": [Vector3(0, 1, 0), 0.05 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), -0.03 * sin(w)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.12 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.12 * sin(w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.18 * sin(w2)]},
			}
		"delve":
			var s := sin(w / 2)
			return {
				"body_bone": {"pos": -0.13 * s * s, "rot": [Vector3(0, 1, 0), 0.06 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.05 * s]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.5 * s]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -0.5 * s]},
				"ear_l_bone": {"rot": [Vector3(1, 0, 0), 0.25 * s]},
				"ear_r_bone": {"rot": [Vector3(1, 0, 0), 0.25 * s]},
			}
		"scared":
			return {
				"body_bone": {"pos": 0.13 * abs(sin(w))},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.30 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.30 * sin(w)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.4 * sin(w)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -0.4 * sin(w)]},
			}
		"run":
			return {
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.55 * sin(w)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -0.55 * sin(w)]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), -0.55 * sin(w)]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.55 * sin(w)]},
				"foot_l_bone": {"rot": [Vector3(1, 0, 0), -0.15 * sin(w)]},
				"foot_r_bone": {"rot": [Vector3(1, 0, 0), 0.15 * sin(w)]},
				"body_bone": {"pos": 0.050 * abs(sin(w2)) - 0.025, "rot": [Vector3(0, 1, 0), 0.07 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), -0.04 * sin(w)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.16 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.16 * sin(w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.22 * sin(w2)]},
			}
		"climb":
			return {
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.55 + 0.55 * sin(w)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), 0.55 - 0.55 * sin(w)]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.30 + 0.22 * sin(w + 0.8)]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.30 - 0.22 * sin(w + 0.8)]},
				"body_bone": {"pos": 0.07 * sin(w + 0.5), "rot": [Vector3(0, 1, 0), 0.05 * sin(w + 0.5)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.08 * sin(w + 0.3)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.10 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.10 * sin(w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.20 * sin(w + 0.6)]},
			}
		"emote_happy":
			return {
				"body_bone": {"pos": 0.06 * abs(sin(w)), "rot": [Vector3(0, 1, 0), 0.04 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), -0.05 * sin(w + 0.5)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), 0.15 * sin(w + 0.5)]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), 0.80 * sin(w)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.20 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.20 * sin(w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.30 * sin(w)]},
			}
		"jump":
			var body_z: float
			var arm: float
			var leg: float
			var rot_y: float
			if t < 0.25:
				var u := t / 0.25
				body_z = -0.10 * u
				arm = 0.45 * u
				leg = 0.35 * u
				rot_y = -0.06 * u
			elif t < 0.60:
				var u := (t - 0.25) / 0.35
				var arc := sin(PI * u)
				body_z = -0.10 + 0.34 * arc
				arm = 0.45 - 0.85 * arc
				leg = 0.35 - 0.60 * arc
				rot_y = -0.06 + 0.12 * arc
			elif t < 0.80:
				var u := (t - 0.60) / 0.20
				body_z = 0.24 - 0.26 * u
				arm = -0.40 + 0.35 * u
				leg = -0.25 + 0.45 * u
				rot_y = 0.06 * (1.0 - u)
			else:
				var u := (t - 0.80) / 0.20
				body_z = -0.02 * (1.0 - u)
				arm = -0.05 * (1.0 - u)
				leg = 0.20 * (1.0 - u)
				rot_y = 0.0
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), rot_y]},
				"head_bone": {"rot": [Vector3(1, 0, 0), -0.10 * sin(PI * t)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -arm]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), leg]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), -leg]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.15 * sin(PI * t)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.15 * sin(PI * t)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.25 * sin(PI * t)]},
			}
		"attack":
			var arm_r: float
			var arm_l: float
			var body_y: float
			var rot_y: float
			if t < 0.12:
				var u := t / 0.12
				arm_r = -0.5 * u
				arm_l = 0.20 * u
				body_y = 0.10 * u
				rot_y = -0.08 * u
			elif t < 0.45:
				var u := (t - 0.12) / 0.33
				var sw := sin(PI * u / 2.0)
				arm_r = -0.5 + 1.4 * sw
				arm_l = 0.20 - 0.15 * sw
				body_y = 0.10 - 0.05 * sw
				rot_y = -0.08 + 0.16 * sw
			else:
				var u := (t - 0.45) / 0.55
				arm_r = 0.90 * (1.0 - u)
				arm_l = 0.05 * (1.0 - u)
				body_y = 0.05 * (1.0 - u)
				rot_y = 0.08 * (1.0 - u)
			return {
				"body_bone": {"pos": 0.0, "rot": [Vector3(0, 1, 0), rot_y]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.06 * sin(PI * t)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm_l]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), arm_r]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.12 * sin(PI * t)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.12 * sin(PI * t)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.40 * sin(PI * t)]},
			}
		"skill_cast":
			var arm: float
			var body_z: float
			var head_x: float
			var shimmer: float
			if t < 0.30:
				var u := t / 0.30
				arm = 0.9 * u
				body_z = -0.02 * u
				head_x = -0.12 * u
				shimmer = 0.0
			elif t < 0.70:
				var u := (t - 0.30) / 0.40
				arm = 0.90 + 0.05 * sin(2.0 * w)
				body_z = -0.02 + 0.03 * sin(2.0 * w)
				head_x = -0.12 + 0.02 * sin(2.0 * w)
				shimmer = 1.0
			else:
				var u := (t - 0.70) / 0.30
				arm = 0.95 * (1.0 - u)
				body_z = 0.01 * (1.0 - u)
				head_x = -0.10 * (1.0 - u)
				shimmer = 1.0 - u
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), 0.03 * sin(w)]},
				"head_bone": {"rot": [Vector3(1, 0, 0), head_x]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -arm]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.20 * shimmer * sin(2.0 * w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.20 * shimmer * sin(2.0 * w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.30 * sin(w)]},
			}
		"hurt":
			var body_z: float
			var lean: float
			var arm: float
			if t < 0.30:
				var u := t / 0.30
				body_z = 0.06 * sin(PI * u / 2.0)
				lean = -0.15 * u
				arm = 0.60 * u
			else:
				var u := (t - 0.30) / 0.70
				body_z = 0.06 * (1.0 - u)
				lean = -0.15 * (1.0 - u)
				arm = 0.60 * (1.0 - u)
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), lean]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.10 * sin(PI * t)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -arm]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.25 * sin(w)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.25 * sin(w)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), -0.25 * sin(PI * t)]},
			}
		"death":
			var body_z: float
			var rot_y: float
			var arm: float
			var head_x: float
			var tail: float
			if t < 0.40:
				var u := t / 0.40
				body_z = 0.05 * sin(PI * u)
				rot_y = -0.25 * u
				arm = 0.40 * u
				head_x = 0.30 * u
				tail = -0.3 * u
			elif t < 0.75:
				var u := (t - 0.40) / 0.35
				body_z = 0.05 * (1.0 - u) - 0.55 * u
				rot_y = -0.25 - 0.15 * u
				arm = 0.40 * (1.0 - u) + 0.20 * u
				head_x = 0.30 + 0.40 * u
				tail = -0.3 - 0.2 * u
			else:
				var u := (t - 0.75) / 0.25
				body_z = -0.50 * (1.0 - u)
				rot_y = -0.40 * (1.0 - u)
				arm = 0.20 * (1.0 - u)
				head_x = 0.70 * (1.0 - u)
				tail = -0.5 * (1.0 - u)
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), rot_y]},
				"head_bone": {"rot": [Vector3(1, 0, 0), head_x]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -arm]},
				"leg_l_bone": {"rot": [Vector3(1, 0, 0), 0.20 * sin(PI * t)]},
				"leg_r_bone": {"rot": [Vector3(1, 0, 0), 0.20 * sin(PI * t)]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), 0.10 * sin(PI * t)]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -0.10 * sin(PI * t)]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), tail]},
			}
		"emote_surprised":
			var body_z: float
			var arm: float
			var ear: float
			var rot_y: float
			if t < 0.15:
				var u := t / 0.15
				body_z = 0.10 * u
				arm = 0.50 * u
				ear = 0.40 * u
				rot_y = -0.08 * u
			elif t < 0.55:
				var u := (t - 0.15) / 0.40
				body_z = 0.10 * abs(cos(PI * u))
				arm = 0.50 + 0.20 * sin(PI * u)
				ear = 0.40
				rot_y = -0.08 + 0.04 * sin(PI * u)
			else:
				var u := (t - 0.55) / 0.45
				body_z = 0.10 * (1.0 - u)
				arm = 0.70 * (1.0 - u)
				ear = 0.40 * (1.0 - u)
				rot_y = -0.04 * (1.0 - u)
			return {
				"body_bone": {"pos": body_z, "rot": [Vector3(0, 1, 0), rot_y]},
				"head_bone": {"rot": [Vector3(1, 0, 0), 0.10 * sin(PI * t)]},
				"arm_l_bone": {"rot": [Vector3(1, 0, 0), arm]},
				"arm_r_bone": {"rot": [Vector3(1, 0, 0), -arm]},
				"ear_l_bone": {"rot": [Vector3(0, 1, 0), ear]},
				"ear_r_bone": {"rot": [Vector3(0, 1, 0), -ear]},
				"tail_bone": {"rot": [Vector3(0, 1, 0), 0.35 * sin(PI * t)]},
			}
	return {}


## Local-quaternion for a rotation track given the bone's glTF rest pose, so the
## clip rotates the bone relative to its authored rest (matches build_aetherling).
func _q_world_skel(bone_name: String, axis: Vector3, angle: float) -> Quaternion:
	var bi := _skel3d.find_bone(bone_name)
	var rest := _skel3d.get_bone_rest(bi)
	# Guard degenerate rest bases (a bone with a zero/non-uniform-scale rest has a
	# zero-determinant basis; get_rotation_quaternion() would print "det == 0" and
	# yield a garbage rotation). Skip the rest inversion for those bones so the
	# authored rotation still applies without the error spam.
	if rest.basis.determinant() < 0.0001:
		return Quaternion(axis, angle)
	var rest_q := rest.basis.get_rotation_quaternion()
	return rest_q.inverse() * Quaternion(axis, angle)


func _duplicate_ae_materials() -> void:
	_model_mats.clear()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := child as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		for s in mesh_inst.mesh.get_surface_count():
			var mat := mesh_inst.get_active_material(s)
			if mat == null or not String(mat.resource_name).begins_with("Mat_Ae_"):
				continue
			var key := String(mat.resource_name)
			var dup: StandardMaterial3D = _model_mats.get(key)
			if dup == null:
				# The imported glTF zones SHARE one material resource across
				# meshes, so duplicate per instance before the first tint —
				# mutating the shared material would bleed across instances
				# and across L/R meshes.
				dup = mat.duplicate() as StandardMaterial3D
				_model_mats[key] = dup
			mesh_inst.set_surface_override_material(s, dup)


func _apply_stored_tints() -> void:
	_tint_model_slot("body", body_color)
	_tint_model_slot("ear", ear_color)
	_tint_model_slot("eye", eye_color)
	_tint_model_slot("blush", blush_color)
	_tint_model_slot("sigil", sigil_color)


## Re-tint the GLB zone material(s) for one wardrobe slot. Idempotent: always
## writes the same per-instance duplicated materials.
func _tint_model_slot(slot: String, color: Color) -> void:
	for key in SLOT_TO_AE_MAT.get(slot, []):
		var mat: StandardMaterial3D = _model_mats.get(key)
		if mat != null:
			mat.albedo_color = color


## Public part-modulate contract (mirrors MopletRig.set_part_modulate): routes
## to the live renderer — the GLB's Mat_Ae_* zones in 3D mode, the Skeleton2D
## rig otherwise. 2D slot names map 1:1 onto the authored zone roles.
func set_part_modulate(slot: String, color: Color) -> void:
	if use_3d_model:
		_tint_model_slot(slot, color)
	elif rig != null and rig.has_method("set_part_modulate"):
		rig.set_part_modulate(slot, color)


func play_animation(anim: StringName, restart: bool = false) -> bool:
	if use_3d_model:
		if model_player == null:
			return false
		if not model_player.has_animation(anim):
			if model_player.has_animation(reference_animation):
				model_player.play(reference_animation)
			return false
		# Clips are rebuilt complete + loopable in _rebuild_glb_clips(); play.
		if restart or model_player.current_animation != anim:
			model_player.play(anim)
		elif not model_player.is_playing():
			model_player.play(anim)
		return true
	return super.play_animation(anim, restart)


## True if the clip is authored to loop (idle/walk/run/delve/climb/scared/
## emote_happy). One-shots return to idle on finish.
func _is_loop_clip(clip: StringName) -> bool:
	return clip in _LOOP_CLIPS


## One-shot action playback (3D path): plays a non-looping clip (jump/attack/
## skill_cast/hurt/death/emote_surprised) and automatically returns to idle
## when it finishes. Returns false — and falls back to idle — if the model path
## is off or the clip doesn't exist. Loops passed in here just play as-is.
func play_action(anim: StringName) -> bool:
	if not use_3d_model or model_player == null:
		return false
	if not model_player.has_animation(anim):
		play_animation(&"idle")
		return false
	if not model_player.is_connected("animation_finished", _on_action_finished):
		model_player.animation_finished.connect(_on_action_finished)
	if _is_loop_clip(anim):
		play_animation(anim)
	else:
		model_player.play(anim)
	return true


## Auto-return to idle after a one-shot clip finishes (loops never fire
## animation_finished, so this only triggers for one-shots).
func _on_action_finished(anim_name: StringName) -> void:
	if use_3d_model and not _is_loop_clip(anim_name):
		play_animation(&"idle")


## Rotation-based facing for the 3D path: a 180° yaw flips the model left/
## right. Negative scale would mirror the skinned glTF normals, so the 3D
## path never uses it. The 2D billboard keeps its flip_h.
func face_direction(dir_x: float) -> void:
	if use_3d_model:
		if model == null or is_zero_approx(dir_x):
			return
		model.rotation.y = MODEL_FACE_LEFT if dir_x < 0.0 else MODEL_FACE_RIGHT
		return
	super.face_direction(dir_x)


## Phase 1 — Delve Vigor: pull the SHARED player pool from the GameManager
## autoload (the same object gameplay drains) and forward its signals so
## callers only ever listen to the protagonist. A pool injected before _ready
## (tests / deterministic suites) is respected and never overwritten.
func _resolve_vigor() -> void:
	if vigor != null:
		return
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("vigor") is VigorPoolScript:
		vigor = gm.vigor
		if not vigor.is_connected("changed", _on_vigor_changed):
			vigor.changed.connect(_on_vigor_changed)
		if not vigor.is_connected("exhausted", _on_vigor_exhausted):
			vigor.exhausted.connect(_on_vigor_exhausted)
		if not vigor.is_connected("refilled", _on_vigor_refilled):
			vigor.refilled.connect(_on_vigor_refilled)


## §14.2 — resolve the shared Courage pool from the GameManager autoload (the same
## instance gameplay drains). Connects its signals so the demo/HUD can react; an
## injected test/demo pool is respected but still wired (the forced-delve
## reaction is signal-driven, unlike Vigor's polled exhaustion).
func _resolve_courage() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if courage == null and gm != null and gm.get("courage") is CourageMeterScript:
		courage = gm.courage
	if courage != null:
		if not courage.is_connected("changed", _on_courage_changed):
			courage.changed.connect(_on_courage_changed)
		if not courage.is_connected("forced_delve", _on_courage_forced_delve):
			courage.forced_delve.connect(_on_courage_forced_delve)


func _on_courage_changed(current: float, max_value: float) -> void:
	courage_changed.emit(current, max_value)


## §14.2 — Courage emptied while Brave Walking: force the Aetherling back into
## Delve Stance and play the fear-stagger ("scared") pose. The pool has already
## dropped its own is_brave_walk flag, so here we just stand down + stagger.
func _on_courage_forced_delve() -> void:
	if is_brave_walk:
		is_brave_walk = false
		brave_walk_changed.emit(false)
	if is_holding_breath:
		is_holding_breath = false
		hold_breath_changed.emit(false)
	if is_periscoping:
		is_periscoping = false
		periscope_changed.emit(false)
	if encounter_meter != null:
		encounter_meter.stance_is_brave_walk = false
	if not is_delving:
		is_delving = true
		emit_signal("stance_changed", is_delving)
	update_visuals()
	_play_fear_stagger()
	courage_depleted.emit()
	_notify_codex("first_courage_depleted")


## §14.2 — brief "scared" pose (fear-stagger) before resuming the delve crouch.
func _play_fear_stagger() -> void:
	_current_state = MoveState.SCARED
	play_animation(&"scared")
	get_tree().create_timer(0.8).timeout.connect(func():
		if is_instance_valid(self) and is_delving and not is_climbing:
			_current_state = MoveState.IDLE
			play_animation(&"delve"))


func _on_vigor_changed(current: float, max_value: float) -> void:
	vigor_changed.emit(current, max_value)
	# Phase 4 §14.10 sync — the lantern flame follows the shared pool: full
	# brightness above the 25% threshold, guttering down to DIM_FLOOR as the
	# pool empties. One call site keeps the dim fresh on every pool tick.
	if reliquary_lantern != null and max_value > 0.0:
		reliquary_lantern.set_vigor_ratio(current / max_value)


func _on_vigor_exhausted() -> void:
	vigor_exhausted.emit()
	_notify_codex("first_vigor_exhausted")


func _on_vigor_refilled() -> void:
	vigor_refilled.emit()
	_notify_codex("first_ember_vent_refill")


func _on_equipment_changed(slot: String, cosmetic_id: String) -> void:
	if slot == "lantern" and reliquary_lantern != null:
		reliquary_lantern.apply_skin_by_id(cosmetic_id)
	elif slot == "Head" and head_slot != null:
		head_slot.equip(cosmetic_id)
	elif slot == "Feet" and feet_slot != null:
		feet_slot.equip(cosmetic_id)
	elif slot == "Face" and face_slot != null:
		face_slot.equip(cosmetic_id)
	elif slot == "moplet_blush" and face_slot != null:
		face_slot.blush_enabled = cosmetic_id == "on"
	elif slot in MOPLET_COLOR_SLOTS and cosmetic_id != "":
		apply_part_color(slot, Color(cosmetic_id))


## Apply ONE per-part colour. Each part writes to its own target and never
## touches another part's colour, so the five pickers are fully independent.
## The colour reaches the LIVE renderer through set_part_modulate(): the GLB
## Mat_Ae_* zones in 3D mode, the Skeleton2D rig otherwise.
func apply_part_color(slot_key: String, color: Color) -> void:
	match slot_key:
		"moplet_body_color":
			body_color = color
			set_part_modulate("body", color)
			# Bare-AnimatedSprite3D fallback (shared shader API), used only
			# when there is neither rig nor 3D model.
			if not use_3d_model and rig == null and sprite != null:
				sprite_modulate = color
		"moplet_ear_color":
			ear_color = color
			set_part_modulate("ear", color)
		"moplet_sigil_color":
			sigil_color = color
			set_part_modulate("sigil", color)
			if lantern_light != null:
				lantern_light.light_color = color
		"moplet_eye_color":
			eye_color = color
			set_part_modulate("eye", color)
			if face_slot != null:
				face_slot.set_part_color("iris", color)
		"moplet_blush_color":
			blush_color = color
			set_part_modulate("blush", color)
			if face_slot != null:
				face_slot.set_part_color("blush", color)


func summon_hero(hero_data = null) -> void:
	# 3D path: the Lantern-raise one-shot accompanies the bloom (no-op on the
	# 2D path). Played before summon_bloom() so the raise leads the petals.
	play_action(&"skill_cast")
	if reliquary_lantern != null:
		reliquary_lantern.summon_bloom()



func apply_gender_frames() -> void:
	var anim: StringName = &"delve" if is_delving else &"idle"
	if use_3d_model:
		# ONE base model replaces the male/female concept split; gender is a
		# colour/wardrobe concept on it, not a second model.
		play_animation(anim)
	elif rig != null and rig.has_method("set_gender"):
		# Skeleton-rig renderer: gender selects the male/female piece PNG set and
		# the rig's AnimationPlayer drives the pose (idle/walk/delve/scared).
		rig.set_gender("female" if current_gender == Gender.FEMALE else "male")
		play_animation(anim)
	elif sprite != null:
		var frames := FEMALE_FRAMES if current_gender == Gender.FEMALE else MALE_FRAMES
		set_sprite_frames(frames, anim)


func set_gender(gender: Gender) -> void:
	current_gender = gender
	apply_gender_frames()
	update_visuals()
	emit_signal("gender_changed", current_gender == Gender.FEMALE)


func toggle_delve() -> void:
	# Region gate: delving is only for the Guild world and the hostile wilds —
	# never in a safe nation. Scene-path allowlist covers the guild scenes (which
	# are not WorldManager regions); the three wilds pass on region id; and when
	# there is no GameManager (headless unit contexts) the gate stays open.
	if not is_delving and not _delve_region_allowed():
		delve_region_denied.emit()
		return
	# Phase 1 — exhaustion lock: an empty pool CANNOT re-enter the delve. The
	# Vent (enforced in _physics_process) is the only unlock.
	if not is_delving and vigor != null and not vigor.can_delve():
		delve_blocked.emit()
		return
	# §14.2 — entering Delve Stance exits Brave Walk (the stances are exclusive;
	# the pool swaps back to regen, the Encounter Meter drops the ×2.2 flag).
	if is_brave_walk:
		is_brave_walk = false
		if courage != null:
			courage.exit_brave_walk()
		if encounter_meter != null:
			encounter_meter.stance_is_brave_walk = false
		brave_walk_changed.emit(false)
	is_delving = not is_delving
	# §14.6 — surfacing cancels any in-progress delve verb (peek/hold breath/dash).
	if not is_delving:
		if is_periscoping:
			is_periscoping = false
			periscope_changed.emit(false)
		if is_holding_breath:
			is_holding_breath = false
			if courage != null:
				courage.is_hold_breath = false
			hold_breath_changed.emit(false)
		_dash_timer = 0.0
	update_visuals()
	emit_signal("stance_changed", is_delving)


## Region gate for delving. The Guild world (guild house / resource zone /
## district) and the delve demo are always delve-legal (scene-based, since they
## are not WorldManager regions); the three wilds zones pass by region id.
## Safe nations and any other region refuse. With no GameManager/WorldManager
## (headless unit tests) the gate stays open so standalone rig tests still pass.
func _delve_region_allowed() -> bool:
	var scene := get_tree().current_scene
	if scene != null:
		var p := scene.scene_file_path
		if p.ends_with("guild_house.tscn") or p.ends_with("guild_resource_zone.tscn") \
				or p.ends_with("guild_district_world.tscn")				or p.ends_with("aetherling_delve_demo.tscn") \
				or p.ends_with("delve_grassland.tscn") or p.ends_with("delve_snow.tscn") \
				or p.ends_with("delve_aetherfall.tscn"):
			return true
	var gm := get_node_or_null("/root/GameManager")
	if gm == null or gm.world_manager == null:
		return true
	var region: String = gm.world_manager.current_region_id
	return region in ["hollow_wilds", "ash_reaches", "root_fen", "aetherfall"]


## §14.2 — toggle Brave Walk: force upright walking outside a safe zone. Burns
## Courage (drained in _physics_process) and multiplies the Encounter Meter fill
## rate (EncounterMeter.stance_is_brave_walk -> ×2.2). Refused while climbing or
## when Courage is empty; emptying Courage force-stands the Aetherling down
## (see _on_courage_forced_delve). Re-entering Delve Stance exits Brave Walk.
func toggle_brave_walk() -> void:
	if is_climbing:
		return
	if is_brave_walk:
		is_brave_walk = false
		if courage != null:
			courage.exit_brave_walk()
		if encounter_meter != null:
			encounter_meter.stance_is_brave_walk = false
		brave_walk_changed.emit(false)
		return
	# Entering Brave Walk requires some Courage to spend.
	if courage != null and not courage.enter_brave_walk():
		courage_depleted.emit()  # surface "no Courage" feedback
		return
	is_brave_walk = true
	if encounter_meter != null:
		encounter_meter.stance_is_brave_walk = true
	# Brave Walk is an upright stance: stand the Aetherling up.
	if is_delving:
		is_delving = false
		emit_signal("stance_changed", is_delving)
	update_visuals()
	brave_walk_changed.emit(true)
	_notify_codex("first_brave_walk")


## §14.3 — cycle the depth stance (Skim -> Mid -> Deep -> Skim). Depth trades
## speed for silence, so it is the player's core risk/reward dial while delving.
func cycle_delve_depth() -> void:
	delve_depth = (delve_depth + 1) % 3
	emit_signal("delve_depth_changed", delve_depth)
	_update_encounter_context()
	_sync_dive_state_to_game_manager()


# ── §14.6 Delve Verbs ────────────────────────────────────────────────────────
# Each verb is a public method (callable from input OR from HUD buttons/tests).
# They are deliberately NO-OPs unless Delving, and never touch combat/balance
# directly — they only drive the Encounter Meter, Vigor, and Courage systems.

## §14.6 Periscope Peek — surface just the head to scout. Zero movement, zero
## Encounter Meter fill. A toggle: press again (or another verb) to stand down.
func periscope_peek() -> void:
	if not is_delving or is_climbing or is_holding_breath:
		return
	if is_periscoping:
		end_periscope()
		return
	is_periscoping = true
	periscope_changed.emit(true)
	_notify_codex("first_periscope_peek")


func end_periscope() -> void:
	if not is_periscoping:
		return
	is_periscoping = false
	periscope_changed.emit(false)


## §14.6 Dive-Dash — short burst of speed + a big Encounter Meter spike (the panic
## button). Vigor-gated: no Vigor (or an empty pool) means no dash. Has a cooldown.
func dive_dash() -> void:
	if not is_delving or is_climbing or is_periscoping:
		return
	if _dash_cooldown > 0.0:
		return
	if vigor != null and not vigor.can_delve():
		delve_blocked.emit()
		return
	if vigor != null and vigor.current < DIVE_DASH_VIGOR_COST:
		delve_blocked.emit()
		return
	if vigor != null:
		vigor.spend(DIVE_DASH_VIGOR_COST)
	_dash_timer = DIVE_DASH_DURATION
	_dash_cooldown = DIVE_DASH_COOLDOWN
	_dash_dir = Vector3(_last_move_dir.x, 0.0, _last_move_dir.z)
	if _dash_dir.length() < 0.1:
		_dash_dir = Vector3(1.0, 0.0, 0.0) if current_gender == Gender.MALE else Vector3(-1.0, 0.0, 0.0)
	dive_dash_used.emit(DIVE_DASH_SPEED_MULT)
	# The panic button spikes the hidden meter — dashing loudly is risky. Done
	# BEFORE _notify_codex so a Codex/notify failure can never block the verb.
	if encounter_meter != null:
		encounter_meter.spike(DIVE_DASH_SPIKE)
	_notify_codex("first_dive_dash")


## §14.6 Burrow Ambush — erupt beneath a *detected* feral (the meter must be near
## full so the player "spotted it first"). Grants the first-strike advantage into
## the combat hand-off, then forces the eruption.
func burrow_ambush() -> void:
	if not is_delving or is_climbing or is_periscoping:
		return
	if encounter_meter == null or encounter_meter.is_in_grace():
		return
	if encounter_meter.get_ratio() < AMBUSH_MIN_RATIO:
		return
	encounter_meter.queue_first_strike()
	burrow_ambush_used.emit(true)
	# Force the eruption (spike past full) BEFORE _notify_codex, so a Codex/notify
	# failure can never swallow the verb's core action. _trigger_eruption reads
	# the queued first_strike flag.
	encounter_meter.spike(EncounterMeter.MAX_FILL)
	_notify_codex("first_burrow_ambush")


## §14.6 Hold Breath — freeze in place to let a hunting feral pass. Drains Courage
## (via CourageMeter.is_hold_breath). If a feral is right on top of you when you
## start holding (meter near full), it slips by instead of erupting. A toggle.
func hold_breath() -> void:
	if not is_delving or is_climbing or is_periscoping:
		return
	if is_holding_breath:
		release_hold_breath()
		return
	if courage == null or courage.is_depleted():
		return
	is_holding_breath = true
	if courage != null:
		courage.is_hold_breath = true
	hold_breath_changed.emit(true)
	# A feral right on top of you: it passes instead of erupting. Done BEFORE
	# _notify_codex so a Codex/notify failure can never swallow the verb.
	if encounter_meter != null and not encounter_meter.is_in_grace() \
			and encounter_meter.get_ratio() >= HOLD_BREATH_DETECT_RATIO:
		encounter_meter.suppress_eruption()
		feral_passed.emit()
	_notify_codex("first_hold_breath")


func release_hold_breath() -> void:
	if not is_holding_breath:
		return
	is_holding_breath = false
	if courage != null:
		courage.is_hold_breath = false
	hold_breath_changed.emit(false)


## §14.6 Mound Bait — drop a decoy trail that makes the delve quieter (raises the
## meter's stealth_bonus, which is divided into the fill rate) for a while. A
## mid-game consumable; refused when none remain.
func drop_mound_bait() -> void:
	if not is_delving or mound_bait_count <= 0:
		return
	mound_bait_count -= 1
	if encounter_meter != null:
		_bait_base_stealth = encounter_meter.stealth_bonus
		encounter_meter.stealth_bonus = _bait_base_stealth * BAIT_STEALTH_MULT
		_bait_decoy_timer = BAIT_DURATION
	mound_bait_dropped.emit(mound_bait_count)
	_notify_codex("first_mound_bait")


## Push the current §14.3 depth stance and the active world region (§14.4
## medium + §14.7 zone danger tier) into the Encounter Meter. Called on depth
## change and every physics frame so the meter always reflects where/when the
## Aetherling is burrowing. `region_id_override` forces a region (used by tests
## and future explicit region transitions); when empty the active GameManager
## region is read.
func _update_encounter_context(region_id_override: String = "") -> void:
	if encounter_meter == null:
		return
	encounter_meter.depth = delve_depth
	var region_id := region_id_override
	if region_id == "":
		var gm := get_node_or_null("/root/GameManager")
		if gm != null and gm.world_manager != null:
			region_id = gm.world_manager.current_region_id
	encounter_meter.apply_region_context(region_id)


func update_visuals() -> void:
	if reliquary_lantern != null:
		reliquary_lantern.set_delve_stance(is_delving)
	if head_slot != null:
		head_slot.is_delving = is_delving
	if feet_slot != null:
		feet_slot.is_delving = is_delving
	if gear_visual != null:
		gear_visual.set_delving(is_delving)

	# Wall-Delve: cling pose (the delve crouch reads as gripping the face).
	# 3D path uses the dedicated climb clip (2D rig has no climb clip; the
	# delve crouch reads as the cling there).
	if is_climbing:
		play_animation(&"climb" if use_3d_model else &"delve")
		ground_offset = 0.0
		if shadow_mesh:
			shadow_mesh.visible = true
		if dirt_particles:
			dirt_particles.emitting = false
		if label_3d:
			label_3d.text = "Aetherling (Wall Delve)"
			label_3d.modulate = Color(0.8, 0.6, 0.4)
		return


	if is_delving:
		play_animation(&"delve")
		ground_offset = -0.1
		if shadow_mesh:
			shadow_mesh.visible = false
		if dirt_particles:
			dirt_particles.emitting = true
		if label_3d:
			label_3d.text = "Aetherling (Delve Stance)"
			label_3d.modulate = Color(0.8, 0.6, 0.4)
	else:
		play_animation(&"idle")
		ground_offset = 0.0
		if shadow_mesh:
			shadow_mesh.visible = true
		if dirt_particles:
			dirt_particles.emitting = false
		if label_3d:
			var gender_name := "Female" if current_gender == Gender.FEMALE else "Male"
			label_3d.text = "Moplet (%s Aetherling)" % gender_name
			label_3d.modulate = Color(0.75, 0.6, 0.95)


## Phase 1 — Dig gauge feed. Accumulates by distance delved; caps at a full
## gauge (1.0). Emits dig_gauge_changed for HUD binding. Called from the same
## delve-and-moving block as the Encounter Meter update.
func _add_dig_distance(distance_moved: float) -> void:
	if dig_fill >= 1.0:
		return
	dig_fill = minf(1.0, dig_fill + distance_moved * DIG_FILL_PER_METER)
	dig_gauge_changed.emit(dig_fill)


## Phase 1 — harvest a full Dig gauge into 1 Brick via the PlayerWallet (which
## auto-combines 4 Bricks -> 1 Floor piece). Returns true only if a harvest
## actually happened (gauge full + wallet reachable). Resets the gauge on success.
func _try_harvest_brick() -> bool:
	if dig_fill < 1.0:
		return false
	var gm := get_node_or_null("/root/GameManager")
	var ok := false
	if dig_harvest_handler.is_valid():
		# Phase 2: a hosting zone routes the harvest to its own sink (e.g. Ore
		# into the guild pool). The handler returns whether it actually banked.
		ok = bool(dig_harvest_handler.call())
	elif gm != null and gm.wallet != null:
		gm.wallet.add_bricks(1)
		ok = true
	if not ok:
		return false
	dig_fill = 0.0
	dig_gauge_changed.emit(0.0)
	dig_harvested.emit(1)
	return true


func _physics_process(delta: float) -> void:
	if is_climbing:
		_physics_climb(delta)
		return

	var move_dir := Vector3.ZERO
	move_dir.x = Input.get_axis("char_left", "char_right")
	move_dir.z = Input.get_axis("char_forward", "char_back")

	# Phase 1 — Ember Vent refill runs every physics frame so the pool refills
	# the instant the Aetherling steps into a vent (also clears the exhaustion
	# lock, which only the vent may do).
	_check_ember_vent_refill(delta)

	# Wall-Delve: while burrowing, walk into a climbable face to latch on.
	if is_delving and move_dir.length() > 0.2 and _try_start_climb(move_dir):
		return

	# Delve toggle: edge-triggered (just_pressed) so holding the key cannot
	# re-fire every frame. (deliverable 8)
	if Input.is_action_just_pressed("char_delve"):
		toggle_delve()
	if Input.is_action_just_pressed("char_depth"):
		cycle_delve_depth()
	# §14.2 — Brave Walk toggle (edge-triggered): force upright walking outside a
	# safe zone, burning Courage and multiplying the Encounter Meter fill rate.
	if Input.is_action_just_pressed("char_brave"):
		toggle_brave_walk()

	# §14.6 Delve Verbs (edge-triggered so holding the key cannot re-fire).
	if Input.is_action_just_pressed("char_peek"):
		periscope_peek()
	if Input.is_action_just_pressed("char_dash"):
		dive_dash()
	if Input.is_action_just_pressed("char_ambush"):
		burrow_ambush()
	if Input.is_action_just_pressed("char_hold"):
		hold_breath()
	if Input.is_action_just_pressed("char_bait"):
		drop_mound_bait()
	if Input.is_action_just_pressed("char_interact"):
		# Phase 1 — a full Dig gauge harvests into a Brick (the wallet then
		# auto-combines 4 Bricks -> 1 Floor piece). This reuses the existing
		# interact binding; only fires when the gauge is full, so normal surface
		# interact (the scared-pose flavour) is untouched.
		if _try_harvest_brick():
			pass
		elif not is_delving:
			_current_state = MoveState.SCARED
			play_animation(&"scared")
			get_tree().create_timer(0.8).timeout.connect(func():
				if is_instance_valid(self) and not is_delving:
					_current_state = MoveState.IDLE
					play_animation(&"idle"))

	move_dir = move_dir.normalized()

	# §14.6 — advance verb timers (Dive-Dash burst + Mound Bait decoy window).
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
	if _dash_cooldown > 0.0:
		_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	if _bait_decoy_timer > 0.0:
		_bait_decoy_timer -= delta
		if _bait_decoy_timer <= 0.0 and encounter_meter != null:
			encounter_meter.stealth_bonus = _bait_base_stealth

	var current_speed := surface_speed
	var dashing := false

	# §14.6 Dive-Dash burst overrides normal locomotion while it lasts (panic speed).
	if _dash_timer > 0.0 and is_delving:
		dashing = true
		if _dash_dir.length() > 0.1:
			move_dir = _dash_dir.normalized()
		current_speed = delve_speed * DIVE_DASH_SPEED_MULT

	# §14.6 Periscope Peek / Hold Breath freeze the Aetherling in place (no fill).
	if is_periscoping or is_holding_breath:
		move_dir = Vector3.ZERO
		current_speed = 0.0
		dashing = false

	# Phase 1 — surface sprint: hold char_sprint while moving to spend Vigor
	# (8/s) on speed. Locked out while delving (the pool is being spent
	# underground) and while the pool is dry.
	is_sprinting = false
	if not is_delving and not is_climbing and not dashing:
		if Input.is_action_pressed("char_sprint") and move_dir.length() > 0.1 and _can_sprint():
			is_sprinting = true
			current_speed = surface_speed * sprint_multiplier

	if not dashing and is_delving:
		# §14.3 — depth stance scales delve speed (Skim fastest, Deep slowest).
		current_speed = delve_speed * float(DEPTH_SPEED_MULT.get(delve_depth, 1.0))
	velocity = move_dir * current_speed

	if not is_on_floor():
		_air_vy = maxf(_air_vy - 9.8 * delta, FALL_SPEED_MAX)
		velocity.y = _air_vy
	else:
		_air_vy = 0.0
		velocity.y = 0.0

	# Prereq 2 — controlled surface jump (edge-triggered). Runs AFTER the
	# floor velocity zero so the jump impulse is not wiped same-frame.
	var can_jump := is_on_floor() and not is_delving and not is_climbing
	can_jump = can_jump and not is_periscoping and not is_holding_breath
	if Input.is_action_just_pressed("char_jump") and can_jump and _jump_cooldown_left <= 0.0:
		_air_vy = jump_velocity
		velocity.y = _air_vy
		is_jumping = true
		_jump_cooldown_left = jump_cooldown
		play_action(&"jump")  # 3D one-shot; no-op (false) on the 2D path
		jump_started.emit()
	if _jump_cooldown_left > 0.0:
		_jump_cooldown_left -= delta

	var xz_before := Vector2(global_position.x, global_position.z)
	move_and_slide()
	# Landing clears the airborne flag (kept true during flight).
	if is_on_floor():
		is_jumping = false
	# Step-up: when grounded and horizontally blocked, a lift onto a low
	# ledge/step (stair riser) if the space at step height is clear.
	if is_on_floor() and move_dir.length() > 0.05:
		var xz_after := Vector2(global_position.x, global_position.z)
		var moved := xz_before.distance_to(xz_after)
		var expected := current_speed * delta
		if moved < expected * 0.6:
			_try_step_up(move_dir, step_up_height)



	# Phase 1 — shared pool tick. Sources this frame: "delve" (burrowing),
	# "sprint" (surface sprint), "wall" (climbing — handled in _physics_climb
	# where the grip pauses pause the drain too). When nothing is drawn the
	# pool takes natural regen (capped at the 25% breath reserve). Exhaustion
	# mid-delve force-stands the Aetherling up.
	var sources: Array = []
	var moving := move_dir.length() > 0.1
	if is_delving and moving:
		sources.append("delve")
	elif is_sprinting:
		sources.append(VIGOR_SPRINT_SOURCE)
	if vigor != null:
		vigor.tick(delta, sources, sources.is_empty())
		if is_delving and vigor.is_exhausted():
			toggle_delve()  # forced out of the earth — find an Ember Vent

	# §14.2 — Courage tick: drains while Brave Walking (the pool drops its own
	# is_brave_walk on depletion and emits forced_delve, which stands the
	# Aetherling down via _on_courage_forced_delve). Regen toward full otherwise.
	if courage != null:
		courage.tick(delta)

	# Skeleton-rig path: walk/idle only, flip_h for left/right via the rig.
	# Delve stays single-facing (its animation is authored that way). The 3D
	# path swaps to the run clip while sprinting (is_sprinting); the 2D rig
	# has no run clip, so it keeps walking. The is_jumping gate keeps the jump
	# one-shot visible through the arc (it only plays via play_action on the
	# 3D path; is_jumping is false on the 2D path).
	if not is_delving and not is_climbing and not is_jumping:
		if move_dir.length() > 0.1:
			if _current_state != MoveState.WALK:
				_current_state = MoveState.WALK
			if use_3d_model and is_sprinting:
				play_animation(&"run")
			else:
				play_animation(&"walk")
			face_direction(move_dir.x)
		elif _current_state == MoveState.WALK:
			_current_state = MoveState.IDLE
			play_animation(&"idle")

	if is_delving and move_dir.length() > 0.1:
		_trail_timer += delta
		if _trail_timer >= 0.15:
			_trail_timer = 0.0
			spawn_dirt_trail_mound()

	# Ear secondary motion is applied in _process (after the AnimationPlayer
	# poses the bones) so the spring offset isn't immediately overwritten.
	_last_move_dir = move_dir

	# §14.7 — every meter delved fills the Encounter Meter. Only horizontal
	# travel counts (burrowing forward, not bobbing in place); surface walking
	# never fills it.
	if encounter_meter != null:
		_update_encounter_context()
		if is_delving:
			var moved := Vector2(global_position.x - _last_position.x,
				global_position.z - _last_position.z).length()
			if moved > 0.0:
				encounter_meter.add_distance(moved, delta)
				_add_dig_distance(moved)
		_last_position = global_position


# --- Wall-Delve (vertical traversal) ------------------------------------------
# The Aetherling burrows into a climbable face (ClimbZone) and climbs hand-over-
# hand. Each real ledge / grip-knot in the kit geometry is a pause point; the
# top of the face pulls the character over onto the landing. SPACE drops off.

## Prereq 2 — step/ledge support. When grounded and the horizontal sweep was
## blocked (a step riser / ledge face), lift the body by up to `step_height`
## IF a small sphere at that height clears the way and a landing spot is
## free. Gravity + floor snapping then settle the hero onto the top. The
## casts make the lift safe (no clipping into terrain), and it only fires
## when actually blocked, so open-ground walking never bobs.
func _try_step_up(move_dir: Vector3, step_height: float) -> void:
	var space := get_world_3d().direct_space_state
	# Confirm the block is a near-vertical face (step riser / ledge face), not a
	# steep slope: ray forward at shin height. A 60 deg ramp reads as a non-wall
	# (normal.y high) and keeps its floor_max_angle behaviour — no climb-by-lift.
	var from := global_position + Vector3(0, 0.05, 0)
	var to := from + move_dir.normalized() * 0.7
	var ray := PhysicsRayQueryParameters3D.create(from, to)
	ray.collision_mask = collision_mask
	ray.exclude = [self]
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return
	if (hit["normal"] as Vector3).y >= 0.35:
		return
	var sphere := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	sphere.shape = shape
	sphere.collision_mask = collision_mask
	sphere.exclude = [self]
	# Clearance at step height (directly above the body).
	sphere.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, step_height + 0.45, 0))
	if not space.intersect_shape(sphere, 8).is_empty():
		return
	# Landing spot at step height, half a metre ahead.
	sphere.transform = Transform3D(Basis.IDENTITY,
		global_position + move_dir.normalized() * 0.5 + Vector3(0, step_height + 0.45, 0))
	if not space.intersect_shape(sphere, 8).is_empty():
		return
	global_position.y += step_height
func _can_sprint() -> bool:
	return vigor == null or vigor.can_sprint()


## Phase 1 — standing inside an Ember Vent fast-refills the shared pool; the
## vent (not natural regen) is the ONLY thing that clears the exhaustion lock.
func _check_ember_vent_refill(delta: float) -> void:
	if vigor == null:
		return
	for node in get_tree().get_nodes_in_group("ember_vents"):
		var vent := node as EmberVentScript
		if vent != null and vent.is_charging:
			vigor.vent_refill(delta)
			return


func _try_start_climb(move_dir: Vector3) -> bool:
	# Phase 1 — wall-delve draws the same pool as burrow-delve; a locked pool
	# cannot start a climb.
	if vigor != null and not vigor.can_delve():
		delve_blocked.emit()
		return false
	if get_tree() == null:
		return false
	var best: ClimbZoneScript = null
	var best_d := attach_dist
	var m2 := Vector2(move_dir.x, move_dir.z).normalized()
	for node in get_tree().get_nodes_in_group("climbable"):
		var zone := node as ClimbZoneScript
		if zone == null:
			continue
		var to_face := Vector2(zone.grab.x - global_position.x, zone.grab.z - global_position.z)
		var d := to_face.length()
		if d > attach_dist:
			continue
		# Only latch when the player is actually walking toward the face.
		if d > 0.05 and to_face.normalized().dot(m2) < 0.3:
			continue
		if d < best_d:
			best_d = d
			best = zone
	if best == null:
		return false
	_start_climb(best)
	return true


func _start_climb(zone: ClimbZoneScript) -> void:
	is_climbing = true
	_climb_zone = zone
	_climb_grip = -1
	_climb_pause = 0.0
	velocity = Vector3.ZERO
	climb_started.emit(zone)
	update_visuals()


func _physics_climb(delta: float) -> void:
	# SPACE drops off the wall; the fall back to the ground resumes normal physics.
	if Input.is_action_just_pressed("char_delve"):
		_abort_climb()
		return
	var zone := _climb_zone
	if zone == null:
		_abort_climb()
		return

	var dir := Input.get_axis("char_back", "char_forward")  # S = -1 (down), W = +1 (up)
	var moving := absf(dir) > 0.01
	if _climb_pause > 0.0:
		_climb_pause -= delta
		dir = 0.0
		moving = false

	# Phase 1 — climbing grips drain the shared pool ("wall": 12/s); pausing at
	# a real handhold lets the pool breathe (natural regen, capped at the 25%
	# breath reserve). Run dry mid-climb -> slip off the wall.
	if vigor != null:
		if moving:
			vigor.tick(delta, ["wall"])
			if vigor.is_exhausted():
				_slip_off_wall()
				return
		else:
			vigor.tick(delta, [], true)

	var y := global_position.y + dir * climb_speed * delta
	if dir > 0.0:
		# Pause at each real ledge / grip-knot (the kit's actual handhold heights).
		for i in zone.grips.size():
			var gy: float = zone.grips[i]
			if gy > global_position.y + 0.02 and gy <= y + 0.02:
				y = gy
				_climb_grip = i
				_climb_pause = grip_pause
				grip_reached.emit(i, gy)
				break
		if y >= zone.top_y - 0.05:
			_finish_climb(zone)
			return
	elif dir < 0.0:
		if y <= 0.06:
			_abort_climb()
			return

	velocity = Vector3.ZERO
	global_position = Vector3(zone.grab.x, y, zone.grab.z)


func _finish_climb(zone: ClimbZoneScript) -> void:
	global_position = zone.landing
	is_climbing = false
	_climb_zone = null
	_climb_grip = -1
	_climb_pause = 0.0
	velocity = Vector3.ZERO
	if is_delving:
		toggle_delve()  # stand up on top of the face
	climb_finished.emit(zone)
	update_visuals()


func _abort_climb() -> void:
	is_climbing = false
	_climb_zone = null
	_climb_grip = -1
	_climb_pause = 0.0
	climb_aborted.emit()
	update_visuals()


## Phase 1 — the wall-delve pool ran dry mid-climb: the Aetherling slips off
## the face (same landing as a manual drop) and the lock means only an Ember
## Vent lets them delve again.
func _slip_off_wall() -> void:
	_abort_climb()
	slipped_off_wall.emit()


func spawn_dirt_trail_mound() -> void:
	if _parent == null:
		_parent = get_parent()
	if _parent == null:
		return
	var mound := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.18
	mound.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.26, 0.15)
	mat.roughness = 0.9
	mound.material_override = mat

	_parent.add_child(mound)
	mound.global_position = global_position - Vector3(0, 0.05, 0)

	var tw := create_tween()
	tw.tween_interval(1.8)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
	tw.tween_callback(mound.queue_free)


## Ear secondary motion. A damped spring tracks the travel velocity into a yaw
## lean (ears trail behind horizontal motion) and a pitch (dip when moving). It
## is layered on top of the authored ear animation every frame — the
## AnimationPlayer resets the bone pose from scratch each frame, so we only ADD
## the lag, never accumulate. Works on the 3D Skeleton3D ears and the 2D
## MopletRig Bone2D ears. Tuned to read as loose, physical ears, not a rigid
## follow. (§ — secondary motion, both renderers.)
func _update_ear_spring(delta: float, move_dir: Vector3) -> void:
	# Horizontal speed 0..~1.6 (sprint). Normalize the lean by it.
	var hv := Vector2(move_dir.x, move_dir.z)
	var speed := hv.length()
	var target_lean := 0.0
	var target_pitch := 0.0
	if speed > 0.05:
		# Ears trail OPPOSITE the travel direction: moving +X swings ears toward
		# -X (and the model faces +X, so "behind" = negative yaw on the ears).
		# Use the model's facing to map world travel into local ear yaw.
		var world_yaw := 0.0
		if use_3d_model and model != null:
			world_yaw = model.rotation.y
		# Local travel direction (rotate world velocity by -facing).
		var local := hv.rotated(-world_yaw)
		# Trail behind: ears lag toward the -local.x side -> negative yaw. While
		# delving the ears flop harder (the head is free above the earth), so the
		# target lean/pitch are pushed a bit further before the looser spring.
		var lag := 0.62 if is_delving else 0.5
		var flop := 0.5 if is_delving else 0.35
		target_lean = clampf(-local.x * lag, -0.75, 0.75)
		target_pitch = clampf(-local.y * flop - 0.2, -0.62, 0.3)
	# Critically-ish damped spring toward the target (snappy but with overshoot).
	# While DELVING the ears get floppier — the head pokes up alone, so the ears
	# trail with looser, bouncier physics (lower stiffness, more overshoot).
	var k := 20.0 if is_delving else 26.0
	var c := 4.5 if is_delving else 7.0
	var accel_lean := k * (target_lean - _ear_lean) - c * _ear_vel_lean
	var accel_pitch := k * (target_pitch - _ear_pitch) - c * _ear_vel_pitch
	_ear_vel_lean += accel_lean * delta
	_ear_vel_pitch += accel_pitch * delta
	_ear_lean += _ear_vel_lean * delta
	_ear_pitch += _ear_vel_pitch * delta

	if use_3d_model:
		_apply_ear_spring_3d()
	else:
		_apply_ear_spring_2d()


var _ear_vel_lean: float = 0.0
var _ear_vel_pitch: float = 0.0


func _apply_ear_spring_3d() -> void:
	if _skel3d == null:
		return
	for b in [_ear_l_bone, _ear_r_bone]:
		if b == null:
			continue
		var bi := _skel3d.find_bone(b.name)
		# Authoring has ears along -Y; lean about local Y, pitch about local X.
		var q := Quaternion(Vector3(0, 1, 0), _ear_lean) * Quaternion(Vector3(1, 0, 0), _ear_pitch)
		_skel3d.set_bone_pose_rotation(bi, _skel3d.get_bone_pose_rotation(bi) * q)


func _apply_ear_spring_2d() -> void:
	if rig == null or not rig.has_method("apply_ear_lag"):
		return
	rig.call("apply_ear_lag", _ear_lean, _ear_pitch)


func _process(delta: float) -> void:
	# Apply ear secondary motion AFTER the AnimationPlayer blends the bones this
	# frame. Order matters: the mixer writes the authored pose, then we layer
	# the trailing spring offset on top. (Idle/walk/delve all benefit.)
	_update_ear_spring(delta, _last_move_dir)
