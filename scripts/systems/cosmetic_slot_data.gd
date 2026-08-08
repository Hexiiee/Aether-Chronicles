class_name CosmeticData
extends Resource

## =============================================================================
## COSMETIC SLOT DATA  (Paperdoll §20.2)
##
## Describes ONE worn cosmetic for a single paperdoll slot (Head, Face, etc.).
## This is the data half of a paperdoll slot: the WardrobeManager stores only an
## equipped cosmetic_id per slot, and this resource tells the renderer what to
## draw. Cosmetic geometry is procedurally built from `mesh_type` so no authored
## 3D model is required; each Head/Ears/etc. cosmetic is just a colour + shape
## variant. (Zero-Stat Guarantee: never carries combat fields.)
##
## This is the TEMPLATE slot. The Head slot is implemented first; every other
## slot (Face, Neck, Body, ...) reuses this same resource + PaperdollSlot3D.
## =============================================================================

## Shape the renderer builds for this cosmetic.
enum MeshType {
	NONE,        # no visible geometry (used by moplet_color, etc.)
	CIRCLET,     # thin band that rides on the head (Head slot)
	HALO,        # floating ring above the head (Head slot)
	DIadem,      # pointed crown with a gem (Head slot)
	BOOTS,       # worn footwear that rides at the feet (Feet slot)
	FACE,        # eye/brow/mouth shape set that reads at 64px (Face slot)
}

## Face-preset shape parameters (Face slot only; ignored by every other slot).
## The Moplet face is authored to read at 64px, so a preset is a handful of big
## shapes rather than a continuous slider rig: eye silhouette, eye tilt, pupil
## size, and brow angle. A preset is therefore just a named bundle of these.
enum EyeShape {
	ROUND,       # wide friendly circle (content / curious)
	TALL,        # vertically stretched oval (worried)
	NARROW,      # squashed horizontal oval (content, relaxed)
	SPARKLE,     # round + highlight wedge (excited)
}

@export var eye_shape: EyeShape = EyeShape.ROUND
## Outer-corner tilt of the eyes in radians. Negative droops (worried),
## positive lifts (mischievous).
@export var eye_tilt: float = 0.0
## Pupil radius as a fraction of the eye radius. Bigger = softer/cuter.
@export var pupil_scale: float = 0.55
## Brow angle in radians. Negative = furrowed inward, positive = raised.
@export var brow_angle: float = 0.0
## Whether this preset draws brows at all (some faces are browless by design).
@export var has_brows: bool = true
## Iris colour for this preset. Overridden at runtime by the player's
## per-part `moplet_eye_color` pick, so this is only the catalog default.
@export var iris_color: Color = Color(0.25, 0.35, 0.55, 1.0)

@export var cosmetic_id: String = ""
@export var slot: String = ""
@export var display_name: String = ""
@export var mesh_type: MeshType = MeshType.NONE
@export var color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var emissive: Color = Color(0.0, 0.0, 0.0, 1.0)
@export var emissive_energy: float = 0.0

## Local anchor offset on the host character, in the host's local space.
## Positioned for the Head slot by default (top of the ~1.1m Moplet). Other
## slots override this in their own scene setup.
@export var anchor_offset: Vector3 = Vector3(0.0, 1.02, 0.0)
