# Aetherial Chronicles — Guild System & Weekend Defense Event
### Design Addendum — Draft v1

---

## 1. Lore Integration: Unlocking the Guild Accord

**Trigger:** Discovering the third city/nation in the world map awakens the **Guild Accord** — an ancient pact between the founding nations that permits any group of Aetherlings to raise a **Guild Banner** and claim a home of their own. Narratively, this ties guild formation to *exploration progress*, not just player level, which keeps early solo players from feeling gated and gives mid-game players a clear "why now" for the feature unlocking.

Suggested flavor: the first two nations you discover are already settled and defended — you're a guest there. The third nation is the one that grants outsiders land rights, because it needs allies. That's your narrative hook for "why do I get a guild base now."

## 2. Guild House World — Solving the Map-Reuse Problem

Placing a physical guild base inside the shared main-world map is the approach big MMOs *used* to take, but it causes real problems at scale: land runs out, bases clutter shared zones, and every guild's build has to be crammed into one shared terrain. The industry has already solved this, and the solution fits your "map reuse" instinct exactly.

**Recommendation: Guild Portals → a separate, fully-sized Guild House World**, following the model Guild Wars 2 popularized with guild halls: a guild hall isn't a small instanced room, it's a genuine large map your guild claims, defends, and physically builds up over dozens of unlockable structures, and it's reached instantly from anywhere via a guild menu rather than by walking there. <cite index="32-1">A guild hall is a private region for a guild that can be built up and decorated over time, accessed quickly from anywhere in the game.</cite> <cite index="27-1">Guild halls let a guild not only claim a map but construct buildings on it to unlock upgrades, with more than 150 unique guild upgrades across many guild levels and six major structures buildable around the central hall.</cite>

Applied to Aether & Steel:
- **One Guild Portal** appears in each of your Town Hubs once a guild is formed — walking through it loads the **Guild House World**, a large, standalone map (reuse your existing overworld tileset/biome art, just re-skinned/re-arranged — you don't need new art assets, just a new layout).
- The Guild House World can be **as large as a main-world zone** — nothing stops it from having its own biome, its own resource nodes, even its own mini-dungeon corner for guild-only content later. Since it's a separate instanced map (not physically embedded in the shared world), you can make it genuinely big without needing more space in the main world.
- Guild progression (guild level, guild currency/"Guild Favor") unlocks new buildable plots and building tiers within that world, giving guilds a long-term reason to keep returning.

## 3. Guild Base Building — Chop, Gather, Construct

To get the "they build it themselves" feeling you want, model this after the resource-gather-then-build loop popularized by base-builders like Fortnite: Save the World — trees/rocks/nodes scattered around the Guild House World that members physically harvest, which feed a **Build Menu** for placing structures anywhere on the buildable plot.

Suggested loop:
1. **Gather** — Guild House World is seeded with choppable trees, minable rock nodes, and salvageable ruins scattered around the (large) map, giving members something active to do there even outside of events.
2. **Build** — a placement-mode UI lets any guild member (with permissions) drop building pieces from your existing 2D building asset set onto open ground — walls, a guild hall centerpiece, defensive structures, decorative pieces.
3. **Freeform placement** — don't force a fixed "guild hall in the center" layout; let guilds choose where their buildings go, which directly supports your "build it themselves wherever they desire" goal and gives each guild's base a unique look worth showing off.
4. **Guild Favor** (earned via guild missions, weekend event performance, and member contributions) unlocks new building tiers/skins over time — mirroring how GW2 ties structure tiers to a guild currency and guild level rather than just gold.

## 4. Weekend Guild Defense Event (Tower-Defense Mode)

**Format:** A recurring Saturday/Sunday event, one hour long, where the guild's base in the Guild House World comes under attack from waves of spawns. Framed narratively as "the Guild Accord has a cost — the nations that granted you land expect you to hold it."

**Difficulty scaling — base it on active participants, not roster size.** A flat "guild member count" scaler punishes guilds with a big-but-mostly-inactive roster. Scale off members who actually show up. Tower Defense Simulator's approach is a useful real-world reference: it scales starting resources and enemy pressure based on how many players are actually in the match — <cite index="39-1">starting cash differs by squad size, and some difficulty multipliers reduce specifically based on player count rather than a flat amount</cite>. Adapt that directly:

- Track **active defenders** (guild members physically present in the instance when the event starts), not total guild roster.
- Wave count, enemy HP, and simultaneous spawn lanes scale up with active-defender count — more defenders means a bigger, harder assault, not an easier one, so a full guild turnout still feels appropriately epic rather than trivial.
- A minimum threshold (e.g. 1+ active defender) still lets a small or quiet guild attempt the event solo-ish, just at a much smaller scale — nobody should be locked out entirely.

**Wave-pacing model:** research into wave-based difficulty design generally lands on the same shape — waves escalate along a difficulty curve, not linearly, with periodic breathing room. <cite index="38-1">A common approach ties total wave count to a difficulty factor, with variable wave sizes and pacing between waves and enemy groups.</cite> For your one-hour window: front-load a gentle ramp (waves 1–3), a mid-event escalation (waves 4–8, introducing tougher/mixed enemy types), and a final "everything at once" assault in the last 5–10 minutes before time runs out — giving the hour a clear narrative arc rather than flat repetition.

## 5. Solo Player Track: The Supply Crate

Solo (guildless, or guild members who'd rather not group up) players get their **own personal instance** during the same weekend window — not locked out just because they're not in a guild, but also not simply dropped into someone else's guild base uninvited.

- Each solo player defends a personal **Supply Crate** (or reskinned as a "Resource Box," matching your existing item/reward iconography).
- Same wave-based structure as the guild event, scaled down to a solo-appropriate size (1 lane instead of multiple, fewer simultaneous enemies) — so it's clearly a lighter, faster version, not a diminished one.
- Completion rewards feed the *same* reward currency/track as the guild event (see §6), so solo players aren't penalized in their overall progression for playing alone — they just get there via a different flavor of the same event.
- Optional: let a solo player's crate be "adopted" mid-event if they later join a guild, so nobody's progress is wasted if their guild situation changes mid-weekend.

## 6. Loot & Reward Balancing

Principles for keeping this meaningful without being the obviously-optimal thing to always do:

- **Time-gated, not skill-gated jackpot.** Since the event only runs 1 hour, twice a week, its *total weekly reward ceiling* should be treated like a soft cap — rewarding consistent weekend participation, not out-scaling normal weekday play for a dedicated no-life player.
- **Guild Favor as the primary currency**, spendable only on Guild House World upgrades (building tiers, cosmetic guild skins) — this keeps the event's best rewards guild-progression-flavored rather than directly power-boosting individual heroes, protecting your existing "no pay-to-win" ethos from also becoming "no grind-to-win via one busted event."
- **A small chance of a cosmetic-tier item** (matching your existing rarity ladder — Common through your top tier) as a rare drop, giving the event a lottery-ticket feel without becoming the best farm spot in the game for gear.
- **Participation reward floor** — even a loss (base overrun) should grant a minimal consolation reward, so a bad night doesn't feel like wasted time, only a lesser one.
- **Guild-wide bonus multiplier** for higher active-defender turnout, to incentivize showing up together without punishing anyone who solos it.

## 7. Visual Direction for Guild House Buildings

Since you already have a 2D building asset set, the guild buildings should read as a **higher-tier extension of that same visual language**, not a separate art style:

- Reuse your existing building silhouettes/proportions as a base, then differentiate guild structures with a consistent **banner/emblem accent** (a guild's chosen color and sigil displayed on rooftops, doors, or banners) so a guild base is immediately recognizable as "owned" territory versus generic world buildings.
- Tie visual upgrade tiers to Guild Favor spend: a freshly-claimed plot looks rough/wooden (matching an early-game "just chopped these trees" aesthetic), escalating through stone/reinforced tiers, up to a top-tier "aetherial-infused" look that echoes your lantern-glow/orb motifs from the main menu redesign — giving guild progression a visible payoff that ties back into your existing elemental theme rather than introducing a new one.
- Keep placement pieces modular (wall segments, gates, towers, decorative props) rather than monolithic single buildings, so guilds get real freeform creative control without you needing to hand-author every possible base layout.

## 8. Handling Mid-Event Departures

**A guild member disconnects/leaves during the Guild Defense event:**
- Don't touch spawns that already exist. Deleting active enemies mid-wave the instant someone drops would be exploitable (a struggling group could have members "quit" on purpose to clear the field) and also just feels bad — the remaining defenders should finish what's already spawned.
- Instead, **re-lock the active-defender count only at the start of each new wave.** If someone drops mid-wave 4, waves 1–4 stay as they were; wave 5 recalculates and spawns at the (now smaller) defender count. This keeps difficulty fair without any jarring mid-wave changes, and closes the "leave right before a hard wave" exploit since the wave that was already scaled up is still coming regardless.
- If the active-defender count drops to zero mid-event (everyone disconnects), auto-end the event for that instance rather than leaving spawns running against no one — award whatever partial rewards were already earned (see §9 below) up to that point.

**The solo defender quits the Supply Crate event:**
- Reward based on **performance-so-far, not all-or-nothing.** Track kills/damage dealt/waves survived as you go, and treat quitting like an early exit from any other run: you keep what you'd already earned up to that point, but you don't get the "completion" reward tier reserved for reaching the end (win or a proper loss-by-crate-destruction).
- Distinguish **voluntary quit** from **losing normally** (crate gets destroyed by enemies): a normal loss still grants your small participation-floor reward from §6, since you played it out. A manual quit before the crate is destroyed forfeits that floor reward — you only keep what you'd already earned in loot along the way. This avoids a "farm a few easy kills, then bail before the risky part" loop while still never punishing someone who genuinely has to step away.

## 9. Cross-Guild Visibility: Guild Districts

To let guilds see and interact with each other while still giving every guild a genuinely large space, don't make each guild's world a fully isolated private instance. Instead, group multiple guilds into a shared **Guild District** — a large map (reusing your overworld tileset) divided into big, bordered plots, one per guild, all visible and walkable within the same shared instance. This is the same shape WoW's new housing system landed on for guild communities: <cite index="46-1">each neighborhood instance holds a batch of guild plots, and when a guild neighborhood fills past capacity, a new linked layer automatically spins up so everyone still gets space</cite> — the difference for you is each "plot" is a whole large guild base rather than a single house, and unlike WoW's guild neighborhoods (which are private/members-only), your District should stay walkable by other guilds so they can actually visit and see what's been built.

Applied here:
- A Guild District instance holds a small number of guild plots (start with something modest, e.g. 4–8 guilds per District, since each plot is a large base rather than a single house) — walkable paths connect the plots so members can stroll from their own base into a neighboring guild's territory.
- Add a lightweight **social/interaction layer**: a visitor can walk through and view another guild's build, maybe leave a guestbook-style marker or emote — full trading/PvP between guild territories can come later once the base system is proven out; don't scope that into the first version.
- When a District fills up, **spin up a new District instance from the same template** (same tileset, same plot layout) rather than designing a new map by hand — this is the direct reuse-your-existing-maps answer to scaling guild count.

## 10. Future-Proofing: Threshold-Based World Expansion

Design the Guild House World's plot as **expandable in sections from day one**, even if only the first section ships initially:

- Structure each guild's plot as a **grid of unlockable sub-zones** (e.g., a starting 1-zone plot, expandable to 2, 3, 4+ zones) rather than one fixed-size area. Each new zone reuses the same base tileset/assets — it's just more of the same terrain type opened up, not new art.
- Tie zone unlocks to a **Guild Favor or Guild Level threshold** (see §3/§6) — e.g., "reach Guild Level 5 to unlock your plot's second zone." This gives you a natural long-term progression hook without any new systems, and gives your AI a clean, incremental scope: build one expandable zone first, verify it works, then the "unlock zone 2" step is just instancing the same template again at a new offset.
- Because each new zone is a copy of an existing template rather than a bespoke build, this scales cheaply for a solo/small dev — you're never asking your AI (or yourself) to hand-design a unique new map per guild per threshold, just to place another instance of the same reusable chunk.

---

*This document is a design proposal for review — no implementation scope or timeline is estimated here. Recommend treating §2 (Guild House World) and §4 (event scaling) as the two systems needing the earliest technical feasibility check with your AI, since everything else builds on top of those two.*
