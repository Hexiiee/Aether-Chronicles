extends Node3D
class_name HollowWildsGradient

## =============================================================================
## HOLLOW WILDS — SOUTH→NORTH DANGER GRADIENT (band material override)
##
## The Hollow Wilds hunting ground (hollow_wilds_env.tscn) is laid out as a
## RADIAL ring by gen_hollow_wilds_scene.py: four directional fringes
## (FringeN/S/E/W — one per Stonewarren gate, the last safe edge), a Mid ring,
## a central Deep ring and the BreachScar eye at the very center. This script
## makes the *look* escalate with the danger exactly like the layout does:
##
##   * FringeN/S/E/W — untouched kit palette (calm loam at each entry).
##   * Mid            — darker, slightly deader tones.
##   * Deep           — near-black earth/rock, desaturated toward the wild tint.
##   * BreachScar     — darkest of all; the land the Hollow Gate's breath
##                      blighted (GAME_DESIGN_SUMMARY §13.4: land touched by the
##                      Gate comes back "hollowed out, feral, hungry").
##
## It is a per-instance SURFACE OVERRIDE: the shared kit GLB meshes are never
## mutated, so the same kit assets stay correct everywhere else. Emission is
## preserved (the Ember vent keeps burning — the scar's eye still glows).
## No new art style: same kit palette, pushed darker/wilder.
## =============================================================================

## Albedo multiplier per band. 1.0 = untouched. The Hollow Wilds env is a
## RADIAL ring now (gen_hollow_wilds_scene.py): four directional fringes at the
## field edge (one per hub gate / return-gate side), a Mid ring inward, then a
## central Deep ring and the BreachScar eye at the very center. Every way into
## the field starts calm and darkens toward the middle.
const BAND_FACTOR: Dictionary = {
	"FringeN": 1.0,
	"FringeS": 1.0,
	"FringeE": 1.0,
	"FringeW": 1.0,
	"Mid": 0.8,
	"Deep": 0.62,
	"BreachScar": 0.5,
}

## How strongly each band desaturates (lerp toward its own gray — brightness
## unchanged, only chroma drains). Desaturating BEFORE the darkening factor
## keeps the south→north luminance monotonic: the wild tint must never lift a
## deeper band back above a nearer one.
const WILD_MIX: Dictionary = {
	"Mid": 0.35,
	"Deep": 0.6,
	"BreachScar": 0.75,
}

## Per-zone overrides — an env scene can darken its bands without touching the
## shared tables (the Ash Reaches, tier 3, is darker than the Hollow Wilds).
## Empty = use the shared BAND_FACTOR / WILD_MIX defaults; the generator emits
## these on the env root when a zone config supplies them.
@export var band_factors: Dictionary = {}
@export var wild_mix: Dictionary = {}

## True once the gradient has been applied (idempotence guard).
var _applied: bool = false


func _ready() -> void:
	apply_gradient()


## Apply the band gradient to every MeshInstance3D under each band group.
## Idempotent — safe to call again (e.g. after a test re-instances children).
func apply_gradient() -> void:
	if _applied:
		return
	_applied = true
	var factors: Dictionary = band_factors if not band_factors.is_empty() else BAND_FACTOR
	var mixes: Dictionary = wild_mix if not wild_mix.is_empty() else WILD_MIX
	for band in factors.keys():
		var group := get_node_or_null(band)
		if group == null:
			continue
		var factor: float = float(factors.get(band, 1.0))
		var mix: float = float(mixes.get(band, 0.0))
		for node in group.find_children("*", "MeshInstance3D", true, false):
			_darken_mesh(node as MeshInstance3D, factor, mix)


## Darken one mesh instance's surfaces via per-instance overrides. Emission is
## left alone so Ember vents and glowing eyes stay lit in the dark bands.
func _darken_mesh(mi: MeshInstance3D, factor: float, mix: float) -> void:
	if mi == null or mi.mesh == null:
		return
	var mesh := mi.mesh
	var count := mesh.get_surface_count()
	for s in count:
		var mat := mesh.surface_get_material(s) as Material
		if mat == null or not (mat is BaseMaterial3D):
			continue
		var dup := (mat.duplicate() as BaseMaterial3D)
		var c: Color = dup.albedo_color
		if mix > 0.0:
			# Desaturate toward the color's own gray (drain chroma, keep value),
			# then apply the band factor — never the other way around, so a
			# deeper band is always darker, never lifted by a tint.
			var lum := c.get_luminance()
			var gray := Color(lum, lum, lum)
			c = c.lerp(gray, mix) * factor
		else:
			c = c * factor
		dup.albedo_color = c
		mi.set_surface_override_material(s, dup)
