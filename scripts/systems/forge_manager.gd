extends RefCounted
class_name ForgeManager

const GearPassiveData = preload("res://scripts/systems/gear_passive_data.gd")
# =============================================================================
# SECTION 27.3 — ITEM TIER UPGRADE (Forge Dust)
#
# Merge two SAME-TIER stat-bearing gear items into one item one tier higher,
# consuming Forge Dust. Substats are NOT carried over (out of scope). The dust
# is spent via a callback so the single PlayerWallet.forge_dust pool is used
# (the MASTER_PROMPT "extend PlayerWallet, don't fork it" rule).
#
# Dust costs (CORRECTED per MASTER_PROMPT: F->E base is 150, not 100; the rest
# continue the x2 doubling from 150): F->E 150, E->D 300, D->C 600, C->B 1200,
# B->A 2400, A->S 4800, S->SS 9600, SS->SSS+ 19200.
# =============================================================================

const FORGE_DUST_COSTS := [150, 300, 600, 1200, 2400, 4800, 9600, 19200]

# Spend callback: func(amount: int) -> bool. Wired to PlayerWallet.spend_forge_dust.
var spend_dust_callback: Callable = Callable()

## Dust cost to merge FROM `tier` to the next tier. Returns -1 if not mergeable
## (unknown tier or already SSS+).
static func dust_cost_for(tier: String) -> int:
	var idx: int = GearItem.tier_rank(tier)
	if idx < 0 or idx >= FORGE_DUST_COSTS.size():
		return -1
	return FORGE_DUST_COSTS[idx]


## Merge two same-tier items into one higher-tier item.
## Returns the new GearItem on success, or null on failure (mismatched tiers,
## already-max tier, or insufficient dust — with NO consumption on failure).
func upgrade_item(item_a: GearItem, item_b: GearItem, dust_cost: int = -1) -> GearItem:
	if item_a == null or item_b == null:
		return null
	if item_a.tier != item_b.tier:
		return null
	var next: String = GearItem.next_tier(item_a.tier)
	if next == "":
		return null
	var cost: int = dust_cost if dust_cost >= 0 else dust_cost_for(item_a.tier)
	if cost < 0:
		return null
	# Spend dust only on a valid, affordable merge.
	if spend_dust_callback.is_valid():
		if not spend_dust_callback.call(cost):
			return null
	else:
		return null
	var merged := GearItem.new()
	merged.item_id = item_a.item_id + "+" + item_b.item_id
	merged.display_name = item_a.display_name + " + " + item_b.display_name
	merged.tier = next
	# Stats/passive come from the NEXT tier's seed (GearPassiveData), NOT the max
	# of the two inputs. Two same-tier items each already carry that tier's seed,
	# so a max-merge would preserve the LOWER tier's stats and defeat the curve.
	# Writing the next tier's seed makes an upgrade actually deliver growth.
	var seed: Dictionary = GearPassiveData.stat_seed(next)
	merged.base_atk = int(seed.get("atk", 0))
	merged.base_def = int(seed.get("def", 0))
	merged.base_hp = int(seed.get("hp", 0))
	merged.passive_id = GearPassiveData.passive_id_for(next)
	return merged
