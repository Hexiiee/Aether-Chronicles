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
}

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
