# MASTER PROMPT — Aetherial Chronicles: Progression & Economy Expansion (v3.0 → v4.0, rev 2)

*(rev 2 changes: corrected Forge Dust F→E cost from 100 to 150 and rescaled
the rest of that table to match; extended the level cap from 500 to 1000
with a new §27.1a; added §27.8 PvP Arena, §27.9 Guild Battle, and §27.10
Account/Login System.)*

---

## ⛔ READ THIS BLOCK FIRST — SCOPE LOCK

**This is an IMPLEMENTATION task, not documentation-only.** Unlike the previous
expansion prompt, you should actually write GDScript, scenes, and tests for
everything below — this is real feature work, not a design-capture pass.

**DO NOT:**
- Do not touch existing combat math: the damage formula, the 10×10 element
  matrix, the 640-point stat budget, reaction/resonance formulas, or any
  already-passing test suite's assertions about those systems.
- Do not modify `hero_data.gd::get_total_stats(level)` — the Level 1–500
  three-tier stat curve is already correct and validated. You are adding a
  way to **earn** levels/EXP, not changing what a level is worth.
- Do not create a second currency system for anything that already has a
  home in `PlayerWallet` (soft currency/coins, per-element materials,
  per-element hero shards). Extend `PlayerWallet`, don't fork it.
- Do not remove or weaken the existing pity-floor pattern in
  `reward_manager.gd` (`PITY_THRESHOLD`, counter-reset-on-success) — reuse
  its shape for the new pity systems below instead of inventing a new one.
- Do not let any new real-money purchase path sell combat power. Every
  real-money option below must resolve to a cosmetic (a skin), never a stat
  item, never Forge Dust, never a star-up token. This preserves the
  no-power-creep rule already established for raids/guilds (Section 21).
- Do not build §27.8 (PvP Arena) or §27.9 (Guild Battle) matchmaking
  before §27.10 (Account/Login) exists — both depend on being able to see
  another real player's data, which is impossible on local-only save data.
- Do not silently gate single-player content behind a login screen without
  flagging it — §27.10 explains why and gives a recommended alternative;
  read it before deciding how the login flow actually behaves.

**DO:**
- Reuse existing systems wherever the shape already fits: `PlayerWallet`
  for all currencies/materials, `RewardManager.roll_kill_drop` as the
  pattern for new per-kill rolls, `LoginRewardManager` as the pattern for
  passive currency trickle, `FastTravel`/`WaypointRegistry` for map
  teleport logic, `DungeonManager.get_danger_tier` / `RegionData` for zone
  queries.
- Mark every constant below as a named, top-of-file constant (`const`),
  never a magic number inline — all numeric values in this prompt are
  **placeholders** the team will retune after playtesting.
- Write a live test suite for each new system, in the same style as
  `test_kill_drop_rewards.gd` / `test_reliquary_lantern_3d.gd` (assert
  counts, not just "it ran").
- After implementation, append a new `## SECTION 27` (and subsections) to
  `GAME_DESIGN_SUMMARY.md` documenting what was actually built, using the
  existing status-marker convention (✅ / 🟡 / 📋 / ❌).

**PRIORITY ORDER:**
1. Section 27.1 + 27.1a (EXP, now to Lv 1000) and 27.2 (Star-Ups) first —
   everything else depends on heroes being able to gain power at all.
   **Do not skip the 27.1a verification steps** (recompute the real peak
   multiplier, re-check the damage overflow guard) — those numbers are
   explicitly marked unverified in this prompt.
2. Section 27.3 (Item Tier Upgrades — note the corrected 150 base) and
   27.4 (Drop Table Reconciliation) next — these depend on 27.1/27.2's
   currencies existing.
3. Section 27.5 (Hollow Peddler) and 27.6 (Starlight Wish System) next.
4. Section 27.7 (Minimap & World Map) next — it's UI/UX over data the
   other sections produce, and has no combat/economy risk if delayed.
5. Section 27.10 (Account/Login) before 27.8/27.9 — both of the latter
   are non-functional without it. Build the backend/login flow first.
6. Section 27.8 (PvP Arena) then 27.9 (Guild Battle) last — Guild Battle
   explicitly reuses Arena's battle-resolution code, so building Arena
   first avoids writing the same logic twice.

**After you finish, report back with:** which sections were completed,
which test suites were added and their pass counts, and a list of every
new named constant you introduced (so the team has one place to look when
retuning numbers later).

---

## 🎮 CONTEXT

This expansion adds the progression and monetization economy the game
currently lacks:

- **No EXP system exists anywhere in the codebase.** Heroes have a Level
  1–500 stat curve already coded, but nothing grants levels.
- **Hero star-ups are mentioned but unquantified.** The doc says "3
  matching shards → fuse into 1 hero card, duplicate shards feed star
  upgrades" with no numbers past that.
- **Item tiers (F→SSS+) exist only as zero-stat cosmetic skins.** This
  expansion does NOT change that — it adds a parallel merge/upgrade system
  for stat-bearing gear items, using the same tier names.
- **A new resource, "Forge Dust,"** is introduced for gear upgrades.
- **A new hidden/timed merchant, "The Hollow Peddler,"** and a new
  standalone gacha-style skin system, **"Starlight Wishes,"** are added.
- **A Genshin-style minimap + world map** is added to surface all of the
  above (plus existing beacons/dungeons/sieges) spatially.
- **The hero level cap is raised from 500 to 1000** (§27.1a), with a new
  protagonist milestone at Lv 200 unlocking it.
- **A PvP Arena (§27.8) and Guild Battle (§27.9) are added**, both using
  asynchronous "ghost battle" resolution against saved opponent data
  rather than real-time netcode.
- **An Account/Login system (§27.10) is added** to support the two systems
  above — this is a genuine reversal of Phase 6's existing "no accounts"
  decision, flagged explicitly in that section rather than done quietly.

All currency/material logic must live in `PlayerWallet`. All per-kill roll
logic must compose with (not replace) `RewardManager.roll_kill_drop`.

---

# SECTION 27 — PROGRESSION & ECONOMY EXPANSION

## 27.1 EXP System *(new — nothing like this exists yet)*

Two separate EXP pools, because they gate different things:

| Pool | Who earns it | What it's for |
|---|---|---|
| **Aetherling EXP** | The protagonist, account-wide, always earned regardless of party composition | Gates content (e.g. Freewing Mantle at Lv 100) and sets the **hero level cap** (below) |
| **Hero EXP** | Only the 3 heroes currently in the active battle party (benched heroes earn nothing) | Levels that specific hero card, 1–1000 (raised from 1–500, see §27.1a), using `get_total_stats(level)` |

**Hero level cap formula (ties account progress to power growth):**
```
hero_level_cap = min(1000, protagonist_level * 5)
```
At protagonist Lv 1, heroes cap at Lv 5. At protagonist Lv 100 (the same
level that already unlocks the Freewing Mantle, Section 16.1), heroes reach
Lv 500 — what used to be the absolute max is now the game's **midpoint**.
A new protagonist milestone at **Lv 200** unlocks the true new max of
Lv 1000, giving the game a real endgame-after-the-endgame instead of
retiring the Freewing Mantle's significance. This is intentional and
load-bearing for balance — do not let hero level exceed this cap even if
enough EXP is banked; bank the excess and auto-apply it as the cap rises.

### 27.1a Extending the Level Curve to 1000 *(new — extends §27.1's own numbers, does not touch the validated Lv 1–500 curve)*

The existing three-tier curve (Tier 1: Lv 1–100 at +1.5%/level; Tier 2:
Lv 101–300 at +0.75%/level; Tier 3: Lv 301–500 at +0.35%/level) is
**validated and must not be edited** — it already peaks at 4.679× base
stats at Lv 500, safely under the 5.0× design cap, and every existing
combat test assumes this. Extending to Lv 1000 means adding new tiers
*above* it, not changing it:

| Tier | Level range | Growth per level (proposed) |
|---|---|---|
| Tier 1 (unchanged) | 1–100 | +1.5% |
| Tier 2 (unchanged) | 101–300 | +0.75% |
| Tier 3 (unchanged) | 301–500 | +0.35% |
| **Tier 4 (new)** | 501–750 | +0.15% |
| **Tier 5 (new)** | 751–1000 | +0.05% |

These Tier 4/5 percentages are a **starting guess, not a computed
result** — I have not run the actual compounding math against your live
stat tables, so do not trust these as final. Before wiring this in:
1. Have the implementing AI compute the actual peak multiplier at Lv 1000
   using these percentages against the real `hero_data.gd` curve function.
2. Adjust Tier 4/5 percentages up or down so the Lv 1000 peak lands under
   a **new design cap you choose** (recommend somewhere in the 6.0×–7.0×
   base-stat range — high enough that Lv 1000 feels meaningfully stronger
   than the old Lv 500 cap, but not so high it breaks the existing damage
   overflow guard).
3. **Re-run and extend `test_level_500_and_world_scaling`** (rename or
   duplicate it to cover Lv 1000) to confirm live combat damage at Lv 1000
   still stays under the existing `< 100,000` overflow guard — this is a
   hard technical ceiling already baked into the damage system, not a
   design choice, and raising the level cap without checking it risks a
   real integer/float overflow, not just a balance problem.
4. Re-run the full `_balance_report.gd` / `_star_gear_matrix.gd` sweep at
   the new cap. Expect the existing 28.5→33pt win-rate gap (already an
   accepted, deferred known limitation per the doc's own
   KNOWN BALANCE LIMITATION note) to widen further at Lv 1000 — this is
   the single biggest reason the doc recommends treating that gap as a
   final-polish-pass item rather than fixing it piecemeal now. Doubling
   the level ceiling before that pass happens will make the eventual fix
   larger, not smaller — worth being aware of, not necessarily a reason
   to stop.

**EXP grant per kill (placeholder values, scale like existing currency
does with `danger_tier`):**

| Kill type | Aetherling EXP | Hero EXP (split across active party) |
|---|---|---|
| Minion/Creep | `2 * danger_tier` | `10 * danger_tier` |
| Normal monster | `5 * danger_tier` | `15 * danger_tier` |
| Boss | `5 * danger_tier * 6` | `15 * danger_tier * 8` |

**Implementation notes:**
- Add `aetherling_level`, `aetherling_exp` to `PlayerWallet` (or wherever
  persistent player identity already lives per Phase 6).
- Add `exp_required_for_level(level)` to `hero_data.gd`, following the same
  three-tier-band spirit as the existing stat curve (cost should *increase*
  per level, unlike the stat curve's diminishing *returns* — these are
  inverses of each other, don't reuse the same formula for both).
- Hook the EXP grant into the same combat-resolution path that
  `RewardManager.roll_kill_drop` already uses, so it fires from one place.
- Write `test_exp_and_leveling.gd`: assert the level-cap formula clamps
  correctly at several protagonist levels, assert benched heroes gain 0
  EXP, assert Aetherling EXP accrues regardless of party state.

## 27.2 Hero Star-Up System *(fills in the missing numbers from §17.4)*

| Star | Cumulative shards needed | Shards spent this step |
|---|---|---|
| ★1 (initial fusion/unlock) | 3 | 3 |
| ★2 | 9 | 6 |
| ★3 | 27 | 18 |
| ★4 | 81 | 54 |
| ★5 (max) | 243 | 162 |

- Shards are element-locked and already drop 100%/kill per §23.1 — no
  change to drop logic needed, only the consumption/star-up logic.
- Star upgrades scale power via multipliers within the existing 640-point
  framework per §17.4 — do **not** raise a hero's peak base stats, only
  apply the existing star-scaling multiplier path (reuse whatever
  `_star_gear_matrix.gd` already models for star tiers, don't reinvent it).
- Implementation: add `star_up(hero_id)` to whatever manages owned heroes
  (likely alongside `PlayerWallet`'s shard storage); it should consume the
  shards for the *next* step only (i.e. going ★1→★2 costs 6, not 9) and
  reject the call if the player doesn't have enough banked.
- Write `test_star_up_system.gd`: assert each step's shard cost, assert a
  hero cannot exceed ★5, assert insufficient shards correctly rejects with
  no partial deduction.

## 27.3 Item Tier Upgrade System *(new resource: "Forge Dust")*

Applies to **stat-bearing gear items** using the existing F→SSS+ tier
names from Section 18 — this is a parallel system to the zero-stat
cosmetic lantern skins already using those same tier names; do not conflate
the two item types in code (keep them on separate data classes/resources).

| Upgrade | Items consumed | Forge Dust needed |
|---|---|---|
| F + F → E | 2× F | **150** |
| E + E → D | 2× E | 300 |
| D + D → C | 2× D | 600 |
| C + C → B | 2× C | 1,200 |
| B + B → A | 2× B | 2,400 |
| A + A → S | 2× A | 4,800 |
| S + S → SS | 2× S | 9,600 |
| SS + SS → SSS+ | 2× SS | 19,200 |

*(Note on provenance: 150 for F→E was specified directly — this corrects
an earlier draft of this table that had 100, which was a transcription
error, not a deliberate value. Every step above it continues the same ×2
doubling pattern starting from the corrected 150 base, so E→D through
SS→SSS+ are all extrapolated, not explicit numbers. This table is the one
to edit first if the upgrade curve ever needs retuning — the doubling
shape is a placeholder, not a locked decision.)*

- Note for the team: this doubling curve means one SSS+ item requires 256
  F-tier drops merged all the way up. That's intentional steepness matching
  "SSS+ is deliberately a lottery" language already in §18.1, but flag it
  for playtesting — if it feels too brutal, the retune point is capping the
  ×2 item requirement (e.g. flat "2 of previous tier" only past tier D,
  dust-only below that) without touching this file's structure.
- Cross-check against §27.5: the Hollow Peddler sells a 150 Forge Dust
  bundle, which is now exactly one F→E upgrade's worth, not a fraction of
  one — a clean, legible relationship worth preserving if either number is
  retuned later.
- Add `forge_dust` to `PlayerWallet` alongside existing materials.
- Add `upgrade_item(item_a, item_b, dust_cost)` logic that validates both
  items are the same tier, consumes both + the dust, and returns a new item
  instance one tier higher (does not carry over substats automatically —
  substat rerolling, if wanted, is out of scope for this pass).
- Write `test_item_tier_upgrade.gd`: assert each of the 8 steps' costs,
  assert mismatched-tier inputs are rejected, assert insufficient dust
  rejects with no item consumption.

## 27.4 Drop Table Reconciliation *(extends existing §23.1, does not replace it)*

The existing soft-currency formula (`8 * danger_tier * difficulty_reward_mult
* luck_multiplier`) stays exactly as-is — do not add a second currency for
"coins," the term "coins" in all following sections refers to this same
existing `PlayerWallet.soft_currency`. Only Forge Dust is new:

| Kill type | Hero Shard (unchanged) | Forge Dust (new) |
|---|---|---|
| Minion/Creep | 1, element-based, 100% | 10–20 |
| Normal monster | 1, element-based, 100% | 15–30 |
| Boss | 1 (+bonus full-card chance, unchanged) | 30–50 |

- Add Forge Dust rolling into `RewardManager.roll_kill_drop` as an
  additional field on the existing reward result, gated by monster type,
  not by the pity system (Forge Dust should be unconditional like currency,
  not subject to §23.2's pity floor).
- Write/extend `test_kill_drop_rewards.gd`: assert Forge Dust range per
  monster type over a large sample.

## 27.5 The Hollow Peddler *(new hidden/timed merchant)*

- **Duration:** 3.5 real-world hours from spawn (real timestamp, not
  game-time, so it expires even if the player is offline).
- **Spawn location:** fully random, anywhere within hostile-land zones
  (any `RegionData` zone outside the 6 Nation safe zones) — reroll each
  time it spawns.
- **Visible countdown:** an on-screen `HH:MM:SS` timer when the player is
  near/interacting, plus a draining ring on its map icon (see §27.7) at
  all times once discovered.

**Stock — all 4 slots, real-money is ONLY ever used for the skin slot:**

| Slot | 1st purchase | 2nd purchase (same visit) |
|---|---|---|
| Random gear item (F–SSS+) | Coins, placeholder 150–3,000 by tier rolled | Same coin cost, 50% off |
| Forge Dust bundle (150 — this exact amount was specified directly, not derived) | Coins, placeholder 500 | 50% off (250) |
| Umbral Star Shard *(new item, +1★ to ANY hero regardless of element)* | Coins, placeholder 800, **+150 Forge Dust** | 50% off coins (400) **+150 Forge Dust again** |
| Legendary+ Skin *(random, from protagonist/lantern/hero-card skin pools)* | **Real money only**, placeholder $2.99–$6.99 | *(not repeatable — once per visit)* |

- Each of the first 3 slots caps at 2 purchases per visit; the skin slot
  caps at 1. Slots lock individually once their cap is hit, they don't
  force-close the whole Peddler.
- Add `owned_umbral_star_shards` (or similar) to `PlayerWallet`; an Umbral
  Star Shard consumes 1 to call the same `star_up()` path from §27.2 but
  bypasses the element-match check.
- Write `test_hollow_peddler.gd`: assert despawn at exactly 3.5 real hours,
  assert spawn location is always outside the 6 Nation zones, assert each
  slot's purchase cap and discount math, assert the skin slot rejects a
  coin-payment attempt.

## 27.6 Starlight Wish System *(new standalone currency + gacha-style pull, separate from the Peddler)*

- New currency `starlight` in `PlayerWallet`, distinct from coins/dust.
- **Sources:** small passive amounts via `LoginRewardManager`-style streaks
  and quests/achievements (placeholder: 10–30/day equivalent), purchasable
  in bundles with real money, **and** a 50% chance of 15–30 Starlight on
  boss kills only (never minions/normal monsters — keeps it a secondary
  path, not the primary one).
- **Wish cost:** placeholder 160 Starlight per pull, player selects which
  of 3 pools to pull from: **Protagonist Skins**, **Lantern Skins**, **Hero
  Card Skins** — each pool contains Legendary-tier-or-higher skins only.
- **Pity:** mirror `reward_manager.gd`'s existing pity-counter pattern —
  placeholder `PITY_THRESHOLD = 80` per pool; force a hit on the 80th pull
  since the last one, then reset that pool's counter. Track pity per pool
  independently (3 counters, not 1 shared).
- Write `test_starlight_wish_system.gd`: assert a boss-kill sample lands
  close to 50% Starlight drop rate over e.g. 1000 simulated kills, assert
  a wish correctly deducts 160 Starlight and returns a skin from only the
  selected pool, assert pity forces a hit at pull 80 and resets after.

## 27.7 Minimap & World Map *(Genshin-style, surfaces everything above spatially)*

**Icon set:**

| Icon concept | Represents | Click behavior |
|---|---|---|
| Lit lantern | Discovered Shard Beacon | Fast travel via existing `FastTravel.travel_to` |
| Dim/grayed lantern | Undiscovered Shard Beacon | Directional ping only, no teleport |
| Tinted shard crystal (color per element) | Elemental hero-shard hunting ground | Hover shows element + danger tier |
| Cracked gate rune | Dungeon entrance (grayscale until discovered) | Shows dungeon name/tier once found |
| Horned skull sigil | Boss/Calamity spawn | Pulses while that boss is currently up |
| Hooded figure, pulsing, countdown ring | The Hollow Peddler (only visible once spawned) | Info + directional ping only, no teleport — it's meant to require a real trip |
| Swirling breach portal | Weekend Feral Siege entrance | Grayed Mon–Fri, clickable Sat/Sun only |
| Small chest | One-time cosmetic discovery | Fades to a checkmark once looted, permanently |

**Behavior:**
- **Minimap** (fixed HUD corner, always visible): shows discovered POIs
  within a radius of the player, plus screen-edge directional arrows for
  anything off-screen and currently time-sensitive (specifically: an
  active Hollow Peddler, regardless of distance).
- **World Map** (fullscreen menu, separate scene): full pan/zoom over the
  whole world, all discovered icons clickable, undiscovered-but-visible
  POIs shown as vague silhouettes, filter toggles (e.g. show only
  dungeons / only beacons / only the Peddler) so it stays readable as the
  icon count grows toward 150 heroes' worth of hunting grounds.
- Reuse `WaypointRegistry`/`FastTravel` for beacon teleport — do not
  duplicate that logic in the map scene.
- Write `test_map_system.gd`: assert icon state transitions (undiscovered
  → discovered, chest → looted), assert Peddler icon only exists while it
  is actually spawned, assert Feral Siege icon is non-interactive outside
  Sat/Sun.

## 27.8 PvP Arena *(new — nothing like this exists yet)*

**Design choice worth understanding before building this:** a real-time
synchronous 1v1 arena would require new netcode beyond what Phase 6
already proves (host-authoritative, ≤4 players, same-session only). To
avoid that scope, this uses the pattern most F2P turn-based gacha games
actually ship (RAID: Shadow Legends, Epic Seven, AFK Arena): an
**asynchronous "ghost battle" arena**. You never fight a live opponent —
you fight a *saved snapshot* of their defense team, simulated entirely
offline using the existing single-player `BattleSimulator`. This means
**zero new netcode**, and 100% reuse of the already-validated combat math.

- **Defense Team:** each player sets a 3-hero defense team (mirrors the
  existing single-player `GameManager.team` shape) that represents them
  while offline. Changing it doesn't retroactively affect battles already
  fought against the old version.
- **Matchmaking — same level only, as specified:** a player can only be
  matched against defense teams belonging to protagonist accounts at the
  **exact same Aetherling level** (§27.1). Note this is stricter than
  every reference example found (they typically use a rating/bracket
  system, not exact level match) — exact-level matching is simpler to
  implement but will produce empty queues at level values few players are
  currently sitting at, especially early and very late in the curve.
  Recommend flagging this as a launch-time risk rather than solving it
  now: the fallback most of these games use is widening the match window
  (e.g. ±5 levels) only when no exact match exists after a short wait,
  which is straightforward to add later without restructuring anything.
- **Battle resolution:** attacker's live team vs. defender's saved
  snapshot, run through the existing `BattleSimulator`/`CombatManager`
  headless (no defender device involved — they can be offline). Result
  and combat log stored for both players to review.
- **Rewards:** coins only (no new currency needed) plus a small amount of
  Forge Dust, scaled by whether the attacker won. No stat-item rewards —
  same no-power-creep rule as raids/guilds.
- **⚠️ Infrastructure dependency — flag this explicitly:** matching a
  player against *another real player's* saved team requires storing and
  querying other players' data somewhere both players can reach — this is
  not achievable with only local save data. This directly depends on
  §27.10 (Account/Login System) existing first; do not attempt to build
  Arena matchmaking before that backend exists, or you'll end up building
  it twice.
- Write `test_pvp_arena.gd` (using two locally-constructed mock defense
  teams, no real network needed to test the battle-resolution logic
  itself): assert same-level-only matching rejects a level-mismatched
  opponent, assert battle resolution reuses `BattleSimulator` and produces
  a deterministic result given a fixed seed, assert rewards scale
  correctly on win vs. loss.

## 27.9 Guild Battle *("Enclave War" — extends the existing §21.3 Guild system)*

Your guild system (`guild_manager.gd`, "Aether Enclaves") already has
leveling, a tech tree, a bounty board, and a shop — but no guild-vs-guild
mode. This reuses the Arena's async battle engine from §27.8 rather than
inventing a second one:

- **Format:** weekly event (mirrors the existing Weekend Feral Siege's
  real-calendar-day gating pattern from §26). Each guild member submits
  their existing §27.8 Defense Team as their guild's entry.
- **Resolution:** every member of Guild A is matched against a member of
  Guild B (paired by protagonist level where possible, same as Arena) and
  battles resolve async via the same `BattleSimulator` path — no live
  netcode here either.
- **Scoring:** aggregate win count across all matched pairs determines
  the winning guild. Reuse the existing guild-leveling formula's spirit
  (§21.3: "explicitly not single-player-driven, so a guild only
  progresses when members play together") — an individual member sitting
  out should not tank the whole guild's result, so consider scoring as a
  percentage of *participating* members' wins, not a flat headcount.
- **Rewards:** feed into the existing Guild Tech Tree's pooled currency
  (§21.3) — convenience/economy bonuses only, same no-power-creep rule
  already established for the guild shop.
- **⚠️ Same infrastructure dependency as §27.8** — needs the account
  backend from §27.10 to see other guilds' members' teams at all.
- Write `test_guild_battle.gd`: assert pairing logic handles an odd number
  of participants (bye rounds) or a guild with 0 opted-in members
  gracefully, assert scoring uses participation-adjusted percentage not
  raw win count, assert the reward hook correctly feeds the existing
  pooled guild currency rather than creating a new one.

## 27.10 Account / Login System *(⚠️ reverses an existing, deliberate design decision — read this whole section before building)*

**Flagging this clearly because it's a real reversal, not just an
addition:** Phase 6 Networking (verified 2026-08-05/06) explicitly chose
**"No accounts, no hosting cost (Q1–Q3)"** as a deliberate constraint —
`PlayerProfile` currently uses a local anonymous id specifically to avoid
needing an account backend. Building the login system below means taking
on that backend and its ongoing hosting cost. This isn't wrong to do —
§27.8 and §27.9 above both genuinely need it — but it should be a
conscious decision, not something that quietly happens as a side effect
of wanting PvP.

**Recommended flow — guest-first, not login-gated:**
Rather than hard-blocking the player behind a login screen before they've
even seen the game (which measurably hurts new-player retention in most
F2P data, since it adds friction before the player has any reason to
trust the game yet), the recommended flow is:

1. **First launch:** player is auto-assigned the existing local anonymous
   `PlayerProfile` id and can start playing immediately — single-player
   content (Delve, dungeons, wardrobe, shops) never requires login.
2. **A login/link prompt appears** at the point it actually becomes
   necessary — attempting to enter Arena (§27.8), Guild Battle (§27.9), or
   opening a dedicated "Account" tab from the main menu. This is also
   where a returning player would log back into an existing account to
   restore cross-device progress.
3. **Login options:** at minimum, email+password or a platform-linked
   guest-upgrade (Google Play Games / Game Center, since both are already
   the free, no-extra-backend-cost standard on mobile). Once linked, the
   existing local `PlayerProfile` data uploads to become that account's
   server-side record.

If you specifically want the login screen to appear **before** the main
menu regardless (as originally requested) rather than the guest-first
flow above, that's a legitimate product decision too — it just trades
some new-player friction for having every player's data backed up from
minute one. Either way, the main menu's existing nav (Play/Build
Team/Wardrobe & Boutique/Delve World/Settings/Quit, §"Main Menu Rebuild")
stays exactly as-is; a login screen (if forced) becomes a new *scene*
shown once before `scenes/main.tscn`, not a rebuild of the menu itself.

- **Backend note (open technical decision, not fully specified here):**
  storing accounts, defense teams, and guild rosters server-side needs an
  actual backend — a lightweight custom REST service, or an existing
  BaaS (Firebase, PlayFab, GameSparks) are all reasonable defaults. This
  prompt does not pick one; that's an infrastructure decision for your
  team, not a design decision this document should make for you.
- Add `account_id`, `login_state` to `PlayerProfile` (or wherever it can
  cleanly extend without breaking the existing local-anonymous-id path
  for players who never log in).
- Write `test_account_login.gd`: assert a fresh install can play
  single-player content with zero login prompts, assert attempting Arena
  or Guild Battle without a linked account correctly prompts login rather
  than silently failing, assert an existing local profile's data survives
  the upgrade-to-account flow without data loss (test against a mock
  backend, not a real one).

---

## Appendix — All new constants introduced by this section (for retuning later)

```
# Section 27.1 — EXP
AETHERLING_EXP_PER_KILL_BASE = 2   # ×danger_tier, minion
AETHERLING_EXP_PER_KILL_NORMAL = 5 # ×danger_tier
AETHERLING_EXP_BOSS_MULT = 6
HERO_EXP_PER_KILL_MINION = 10      # ×danger_tier
HERO_EXP_PER_KILL_NORMAL = 15      # ×danger_tier
HERO_EXP_BOSS_MULT = 8
HERO_LEVEL_CAP_RATIO = 5           # hero_cap = min(500, aetherling_level * 5)

# Section 27.1a — Level 1000 extension (UNVERIFIED — see §27.1a before use)
LEVEL_TIER_4_GROWTH = 0.0015  # +0.15%/level, Lv 501-750, PLACEHOLDER
LEVEL_TIER_5_GROWTH = 0.0005  # +0.05%/level, Lv 751-1000, PLACEHOLDER
HERO_LEVEL_CAP_MAX = 1000     # raised from 500
PROTAGONIST_LEVEL_FOR_MAX_HERO_CAP = 200  # new milestone (Freewing Mantle stays at 100)

# Section 27.2 — Star-Ups
STAR_UP_SHARD_COSTS = [3, 6, 18, 54, 162]  # cumulative: 3, 9, 27, 81, 243

# Section 27.3 — Item Tier Upgrades (CORRECTED: base is 150, was mistakenly 100)
FORGE_DUST_COSTS = [150, 300, 600, 1200, 2400, 4800, 9600, 19200]

# Section 27.4 — Drops
FORGE_DUST_DROP_MINION = [10, 20]
FORGE_DUST_DROP_NORMAL = [15, 30]
FORGE_DUST_DROP_BOSS = [30, 50]

# Section 27.5 — Hollow Peddler
PEDDLER_LIFESPAN_HOURS = 3.5
PEDDLER_GEAR_COIN_COST = [150, 3000]   # range by tier
PEDDLER_DUST_BUNDLE_COIN_COST = 500
PEDDLER_DUST_BUNDLE_AMOUNT = 150
PEDDLER_UMBRAL_SHARD_COIN_COST = 800
PEDDLER_UMBRAL_SHARD_DUST_COST = 150
PEDDLER_SECOND_PURCHASE_DISCOUNT = 0.5
PEDDLER_SKIN_PRICE_USD = [2.99, 6.99]

# Section 27.6 — Starlight
WISH_COST_STARLIGHT = 160
WISH_PITY_THRESHOLD = 80
STARLIGHT_BOSS_DROP_CHANCE = 0.5
STARLIGHT_BOSS_DROP_AMOUNT = [15, 30]

# Section 27.8 — PvP Arena
ARENA_MATCH_LEVEL_EXACT = true   # no bracket tolerance yet, see §27.8 note
ARENA_FALLBACK_LEVEL_WINDOW = 5  # not active yet — recommended future fallback only

# Section 27.9 — Guild Battle
GUILD_BATTLE_FREQUENCY = "weekly"

# Section 27.10 — Account/Login
LOGIN_REQUIRED_FOR = ["pvp_arena", "guild_battle", "account_tab"]  # NOT single-player content
```

*(All values above are placeholders. Nothing here should be treated as
final balance — it is a consistent starting point for implementation and
playtesting.)*
