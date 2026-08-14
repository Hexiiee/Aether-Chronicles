extends RefCounted
class_name CodexTips

const TipData := preload("res://scripts/systems/tip_data.gd")

# =============================================================================
# AETHERWALKER'S CODEX — TIP CATALOGUE
#
# Single source of truth for every player-facing tip. Each entry is a TipData
# describing ONE system: its `covers_system` is the exact `class_name` (or
# script filename when the script has no class_name) of the script it
# documents.
#
# tests/test_codex_coverage.gd scans scripts/systems/, scripts/managers/ and
# scripts/systems/ for every class_name and cross-references against
# covers_system. A class-named system with NO matching tip is reported as a
# WARNING by name — so forgetting a tip for a new system fails loudly in CI
# instead of silently.
#
# SCOPE: every shippable, player-encounterable system in the catalogue — major
# systems AND small features (stamina meter, waypoint registry, signal counter
# helpers, region data, cadence timing, meme tier, etc.). Cosmetic-only and
# design-only systems are excluded on purpose; see `is_player_facing()`.
#
# FORMAT NOTE: this engine's GDScript parser mishandles large multiline
# Dictionary literals, so each entry is built via _mk() on one line.
# Do not reformat the calls onto multiple lines — it will not parse.
# =============================================================================

static var TIPS: Dictionary = {}


# Build the catalogue at class-load time so static queries (all_tips(),
# get_tip(), has_entry()) work without instantiating CodexTips. _static_init
# runs automatically the first time the class is accessed.
static func _static_init() -> void:
	_build()


func _init() -> void:
	_build()


# ── Population ────────────────────────────────────────────────────────────────

static func _build() -> void:
	TIPS.clear()
	# ---- COMBAT ─────────────────────────────────────────────────────────────
	TIPS["battle_calculator"] = _mk(
		"battle_calculator", "Element Damage",
		"Hits scale with the 10×10 element matrix and a proportional defense term. Match your heroes' elements to the foe's for stronger strikes.",
		"first_combat_started", TipData.Category.COMBAT, "BattleCalculator")
	TIPS["combat_manager"] = _mk(
		"combat_manager", "Turn-Based Combat",
		"Your Reliquary Lantern calls hero cards into battle. Pick an active team, then resolve turns; enemies scale to your squad's average level.",
		"first_combat_started", TipData.Category.COMBAT, "CombatManager")
	TIPS["element_matrix"] = _mk(
		"element_matrix", "Element Matchups",
		"Each element is strong against two and weak against two others. The matrix is symmetric, so a weakness cuts both ways.",
		"first_element_grid_viewed", TipData.Category.COMBAT, "ElementMatrix")
	TIPS["element_data"] = _mk(
		"element_data", "The Ten Elements",
		"Six elements are known from the start; four hidden ones unlock through story and exploration. Hover a card to see its element.",
		"first_element_grid_viewed", TipData.Category.COMBAT, "ElementData")
	TIPS["reaction_system"] = _mk(
		"reaction_system", "Elemental Reactions",
		"Apply a status, then hit with the right element to trigger a reaction — Burn, Freeze, Magnetize, Echo, Void Crush or Shadow Veil.",
		"first_reaction_triggered", TipData.Category.COMBAT, "ReactionSystem")
	TIPS["feral_data"] = _mk(
		"feral_data", "Ferals & Encounters",
		"Ferals pour from the Hollow Gate. Delving through terrain generates encounters; clear them for progression and rewards.",
		"first_encounter_started", TipData.Category.COMBAT, "FeralData")
	TIPS["cadence_timing"] = _mk(
		"cadence_timing", "Cadence Timing",
		"Time your press as an attack lands for a bonus hit; brace on the enemy's turn to reduce damage. A perfect brace can negate a blow.",
		"first_cadence_window_opened", TipData.Category.COMBAT, "CadenceTiming")
	TIPS["enemy_level_scaler"] = _mk(
		"enemy_level_scaler", "Adaptive Enemy Level",
		"Enemy level tracks your deployed squad's average level, clamped to the zone's danger tier — low zones stay easy farms.",
		"first_enemy_scaled", TipData.Category.COMBAT, "EnemyLevelScaler")
	TIPS["battle_simulator"] = _mk(
		"battle_simulator", "Async Combat Engine",
		"Arena and guild battles are simulated headlessly from saved teams, so no real-time opponent is needed.",
		"first_async_battle_simulated", TipData.Category.COMBAT, "BattleSimulator")

	# ---- PROGRESSION ───────────────────────────────────────────────────────
	TIPS["progression_manager"] = _mk(
		"progression_manager", "Levels & Stars",
		"Heroes gain Aetherling and Hero EXP, and can be star-upgraded with element-locked shards to grow their power.",
		"first_hero_leveled", TipData.Category.PROGRESSION, "ProgressionManager")
	TIPS["star_up"] = _mk(
		"star_up", "Star-Up",
		"Raise a hero's star tier by spending element-locked shards — each tier lifts base stats. A same-element team gets the biggest boost.",
		"first_star_up", TipData.Category.PROGRESSION, "StarUp")
	TIPS["hero_data"] = _mk(
		"hero_data", "Hero Cards",
		"Each hero has a base stat block and a level curve up to 500 (1000 at endgame). Collect, fuse and empower your roster.",
		"first_hero_added_to_team", TipData.Category.PROGRESSION, "HeroData")
	TIPS["skill_data"] = _mk(
		"skill_data", "Hero Skills",
		"Every hero carries two signature skills tied to its element. Skills carry tags that plug into the reaction system.",
		"first_skill_used", TipData.Category.PROGRESSION, "SkillData")
	TIPS["skill_loadout_manager"] = _mk(
		"skill_loadout_manager", "Skill Loadout",
		"A hero's authored skills win; otherwise a fallback skill matches its primary element. Loadouts are computed, never mutated.",
		"first_skill_used", TipData.Category.PROGRESSION, "SkillLoadoutManager")
	TIPS["element_discovery_manager"] = _mk(
		"element_discovery_manager", "Element Discovery",
		"Hidden elements begin as '???' and are revealed by milestones and secret dungeons. Discovery unlocks new world regions.",
		"first_element_discovered", TipData.Category.PROGRESSION, "ElementDiscoveryManager")
	TIPS["difficulty_manager"] = _mk(
		"difficulty_manager", "Difficulty Tiers",
		"Pick Easy/Normal/Hard/Nightmare (Philippines). Hard unlocks after a Normal clear; Nightmare+Philippines after Hard.",
		"first_difficulty_selected", TipData.Category.PROGRESSION, "DifficultyManager")
	TIPS["dungeon_manager"] = _mk(
		"dungeon_manager", "Dungeons",
		"Dungeons scale hazard by how many hidden elements you've unlocked. Clear them to unlock harder tiers and loot.",
		"first_dungeon_entered", TipData.Category.PROGRESSION, "DungeonManager")
	TIPS["region_data"] = _mk(
		"region_data", "Nations & Regions",
		"Six nations each buff their native element at home. Four hidden-element zones expand the open world.",
		"first_region_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["world_manager"] = _mk(
		"world_manager", "World Travel",
		"Enter regions to change your surroundings and native-element buff. Safe zones are calm; hostile lands hold the dangers.",
		"first_region_entered", TipData.Category.PROGRESSION, "WorldManager")
	# ---- REGION LORE (fired per region on first entry via
	#      GameManager._on_region_entered -> TutorialManager.notify). ----------
	TIPS["region_stonewarren_entered"] = _mk(
		"region_stonewarren_entered", "Stonewarren",
		"The nation of burrows and lanterns — the last ground the Hollow Gate's breath hasn't soured. The elders say the quiet ends at the north wall.",
		"region_stonewarren_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["region_hollow_wilds_entered"] = _mk(
		"region_hollow_wilds_entered", "The Hollow Wilds",
		"Land the Gate's breath touched first — hollowed out, feral, hungry. The Gate does not conquer; it eats. The deeper you walk, the hungrier it gets.",
		"region_hollow_wilds_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["region_ash_reaches_entered"] = _mk(
		"region_ash_reaches_entered", "The Ash Reaches",
		"Past the scar's eye, the Gate's breath pooled and hardened to ash. Nothing grows here that isn't hungry — the ferals of the Reaches are the Gate's own.",
		"region_ash_reaches_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["region_root_fen_entered"] = _mk(
		"region_root_fen_entered", "The Root Fen",
		"The western roots drink the seep — blighted water rising from below. The mud drinks the light, and the things that nest here came up with the water.",
		"region_root_fen_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["region_wardens_hold_interior_entered"] = _mk(
		"region_wardens_hold_interior_entered", "The Warden's Hold",
		"The great hall inside the Stone Stronghold - root-beamed, Ember-lit, where Warden Cinder keeps the warren's heart. Safe ground in the shadow of the Gate.",
		"region_wardens_hold_interior_entered", TipData.Category.PROGRESSION, "RegionData")
	TIPS["quest_progression"] = _mk(
		"quest_progression", "Quests & Unlocks",
		"Story milestones and dungeon clears drive unlocks. Progress is tracked per save, so it survives across sessions.",
		"first_quest_advanced", TipData.Category.PROGRESSION, "quest_progression.gd")
	TIPS["glide_controller"] = _mk(
		"glide_controller", "Glide",
		"Once unlocked, glide slows your fall and gives limited air control — a Metroidvania gate to reach high places.",
		"first_glide_unlocked", TipData.Category.PROGRESSION, "GlideController")
	TIPS["stamina_meter"] = _mk(
		"stamina_meter", "Stamina",
		"Glide and dash draw from a stamina meter that drains and regenerates. Watch it before a long descent.",
		"first_glide_unlocked", TipData.Category.PROGRESSION, "StaminaMeter")
	TIPS["freewing_flight"] = _mk(
		"freewing_flight", "Freewing Mantle (Flight)",
		"At Aetherling Level 100 the Freewing Mantle grants true flight — full ascend and air control, drawn from the shared Vigor pool. Settlements keep a low ceiling so their layouts stay intact, and the Weekend Feral Siege forbids flight so tower defense stays grounded.",
		"first_freewing_unlocked", TipData.Category.PROGRESSION, "FreewingFlight")
	TIPS["fast_travel"] = _mk(
		"fast_travel", "Fast Travel",
		"Teleport between discovered waypoints from the map. Blocked while a battle or raid is in progress.",
		"first_fast_travel_used", TipData.Category.PROGRESSION, "FastTravel")
	TIPS["waypoint_registry"] = _mk(
		"waypoint_registry", "Waypoints",
		"Waypoints only become selectable after you physically reach them. Explore to expand your travel network.",
		"first_waypoint_discovered", TipData.Category.PROGRESSION, "WaypointRegistry")
	TIPS["meme_tier_manager"] = _mk(
		"meme_tier_manager", "??? Meme Difficulty",
		"A secret, cosmetic-only tier unlocked after a Hard clear. Pure playful atmosphere — zero stat effect.",
		"first_meme_tier_selected", TipData.Category.PROGRESSION, "MemeTierManager")
	TIPS["player_profile"] = _mk(
		"player_profile", "Your Profile",
		"Your local anonymous profile carries your id and login state. Linking an account keeps records across sessions.",
		"first_profile_loaded", TipData.Category.PROGRESSION, "PlayerProfile")

	# ---- ECONOMY ────────────────────────────────────────────────────────────
	TIPS["player_wallet"] = _mk(
		"player_wallet", "Wallet",
		"Your coins, forge dust, shards and owned cosmetics live here. Currency persists across sessions via one shared wallet.",
		"first_wallet_opened", TipData.Category.ECONOMY, "PlayerWallet")
	TIPS["reward_manager"] = _mk(
		"reward_manager", "Kill Drops",
		"Defeating foes yields currency, shards and forge dust, scaled by region danger and difficulty. A pity floor guarantees progress.",
		"first_drop_received", TipData.Category.ECONOMY, "RewardManager")
	TIPS["forge_manager"] = _mk(
		"forge_manager", "Forge Upgrades",
		"Merge two same-tier gear items with forge dust to raise an item one tier (F→SSS+). Substats reroll on merge.",
		"first_forge_screen_opened", TipData.Category.ECONOMY, "ForgeManager")
	TIPS["gear_item"] = _mk(
		"gear_item", "Gear Items",
		"Stat-bearing gear is tiered F through SSS+. Upgrading keeps base stats intact and reuses the star×gear curve.",
		"first_gear_viewed", TipData.Category.ECONOMY, "GearItem")
	TIPS["gear_passive_data"] = _mk(
		"gear_passive_data", "Gear Passives",
		"Gear can carry passive effects applied on equip. Passives are data only — the wardrobe decides what is safe to wear.",
		"first_gear_viewed", TipData.Category.ECONOMY, "GearPassiveData")
	TIPS["cosmetic_shop_manager"] = _mk(
		"cosmetic_shop_manager", "Boutique",
		"A weekly 50-item rotating shop plus a wishlist slot. It sells cosmetics only — never stats, shards or stamina.",
		"first_shop_opened", TipData.Category.ECONOMY, "cosmetic_shop_manager.gd")
	TIPS["login_reward_manager"] = _mk(
		"login_reward_manager", "Daily Login",
		"Claim a monthly streak of Courage Tokens and skins. The streak tracks per calendar month and can be claimed once a day.",
		"first_login_claimed", TipData.Category.ECONOMY, "login_reward_manager.gd")
	TIPS["hollow_peddler"] = _mk(
		"hollow_peddler", "Hollow Peddler",
		"A travelling merchant appears on a fixed schedule in hostile lands. Visit before it leaves for rare stock.",
		"first_peddler_seen", TipData.Category.ECONOMY, "HollowPeddler")
	TIPS["starlight_wish"] = _mk(
		"starlight_wish", "Starlight Wish",
		"A gacha for protagonist, lantern and hero-card skins using Starlight. Hard pity at 80 pulls per pool.",
		"first_wish_made", TipData.Category.ECONOMY, "StarlightWish")
	TIPS["account_manager"] = _mk(
		"account_manager", "Account & Login",
		"Guest-first play is always available. Linking an account unlocks ranked Arena and Guild Battle; casual play never requires it.",
		"first_account_screen_opened", TipData.Category.ECONOMY, "AccountManager")
	TIPS["account_backend_config"] = _mk(
		"account_backend_config", "Backend Config",
		"The single provider-agnostic config block for accounts. Swap providers by editing config, never consumer code.",
		"first_account_screen_opened", TipData.Category.ECONOMY, "AccountBackendConfig")
	TIPS["account_backend_http"] = _mk(
		"account_backend_http", "Backend Adapter",
		"The HTTP adapter that reads backend config to talk to the account service. Swappable without touching callers.",
		"first_account_screen_opened", TipData.Category.ECONOMY, "AccountBackendHttp")
	TIPS["courier_cache_manager"] = _mk(
		"courier_cache_manager", "Courier Caches",
		"Hidden caches along trade routes, unlocked with regional keystones and refreshed weekly with materials and tokens.",
		"first_cache_found", TipData.Category.ECONOMY, "CourierCacheManager")
	TIPS["favor_ledger"] = _mk(
		"favor_ledger", "Nation Favor",
		"Assist townsfolk and uphold customs to earn favor across the six nations. Higher favor unlocks regional cosmetics.",
		"first_favor_gained", TipData.Category.ECONOMY, "FavorLedger")
	TIPS["ritual_calendar"] = _mk(
		"ritual_calendar", "Ritual Calendar",
		"Seasonal ceremonies and festivals rotate monthly with unique atmospheric effects and participation rewards.",
		"first_ritual_viewed", TipData.Category.ECONOMY, "RitualCalendar")

	# ---- COSMETICS ────────────────────────────────────────────────────────────
	TIPS["wardrobe_manager"] = _mk(
		"wardrobe_manager", "Wardrobe",
		"Cosmetics are cultural courage for a frightened people. Equip lantern and hero flair — purely visual, never stats.",
		"first_wardrobe_opened", TipData.Category.COSMETICS, "wardrobe_manager.gd")
	TIPS["cosmetic_slot_data"] = _mk(
		"cosmetic_slot_data", "Cosmetics & Tiers",
		"A ladder from Common to SSS+. Rarer is never stronger — only rarer. Every cosmetic carries a zero-stat guarantee.",
		"first_wardrobe_opened", TipData.Category.COSMETICS, "CosmeticData")
	TIPS["hero_skin_data"] = _mk(
		"hero_skin_data", "Hero Skins",
		"Each hero can wear multiple skins per tier. Skins never read or modify combat stats — they are presentation only.",
		"first_skin_equipped", TipData.Category.COSMETICS, "HeroSkinData")
	TIPS["wardrobe_inventory_data"] = _mk(
		"wardrobe_inventory_data", "Cosmetic Inventory",
		"Tracks which cosmetics you own and where they're equipped across slots. Owning is separate from equipping.",
		"first_wardrobe_opened", TipData.Category.COSMETICS, "WardrobeInventoryData")
	TIPS["reliquary_lantern_skin_data"] = _mk(
		"reliquary_lantern_skin_data", "Lantern Skins",
		"Your Reliquary Lantern can be reskinned across the F→SSS+ tier ladder — cosmetic only, like every other flair.",
		"first_lantern_skin_equipped", TipData.Category.COSMETICS, "ReliquaryLanternSkinData")
	TIPS["reliquary_lantern_3d"] = _mk(
		"reliquary_lantern_3d", "The Reliquary Lantern",
		"The lantern is how Aetherlings call hero cards into battle. Its flame follows your Vigor — full above a quarter tank, guttering out as the pool runs dry — so a dimming light warns you to find an Ember Vent.",
		"first_wardrobe_opened", TipData.Category.COSMETICS, "ReliquaryLantern3D")
	TIPS["paperdoll_slot_3d"] = _mk(
		"paperdoll_slot_3d", "Paperdoll Slots",
		"Equipped cosmetics render on your character via paperdoll slots (lantern, head, feet, face and more).",
		"first_skin_equipped", TipData.Category.COSMETICS, "PaperdollSlot3D")
	TIPS["card_design_data"] = _mk(
		"card_design_data", "Card Presentation",
		"Hero cards carry frame tiers, foil/parallax VFX and portrait metadata. It is the look layer, never the stat source.",
		"first_hero_added_to_team", TipData.Category.COSMETICS, "CardDesignData")

	# ---- SOCIAL ────────────────────────────────────────────────────────────────
	TIPS["guild_manager"] = _mk(
		"guild_manager", "Guilds (Enclaves)",
		"Join an Aether Enclave for async guild battles and a shared message board. Guild state merges across members.",
		"first_guild_joined", TipData.Category.SOCIAL, "guild_manager.gd")
	TIPS["guild_data"] = _mk(
		"guild_data", "Guild Roster",
		"Guild rosters merge by id and guard against cross-guild leakage. Members are unioned, never overwritten.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildData")
	TIPS["guild_battle"] = _mk(
		"guild_battle", "Guild Battle",
		"Weekly enclave war reuses the async defense engine. Participation counts even on a loss, so idle members can't tank you.",
		"first_guild_battle_joined", TipData.Category.SOCIAL, "GuildBattle")
	TIPS["guild_board_manager"] = _mk(
		"guild_board_manager", "Guild Board",
		"A guild-private wall of member notes and system notices. Non-members see nothing.",
		"first_guild_board_opened", TipData.Category.SOCIAL, "GuildBoardManager")
	TIPS["bond_manager"] = _mk(
		"bond_manager", "Bonds",
		"Party affinity grows through gifting and shared play. Break a bond and its level is lost, so choose carefully.",
		"first_bond_formed", TipData.Category.SOCIAL, "bond_manager.gd")
	TIPS["bond_data"] = _mk(
		"bond_data", "Bond Data",
		"Bond levels and gift history persist per pair. Like guilds, bonds survive beyond a single session.",
		"first_bond_formed", TipData.Category.SOCIAL, "BondData")
	TIPS["party"] = _mk(
		"party", "Parties & Squads",
		"Up to four players form a party for co-op. The host is authoritative; ready-checks gate a shared run.",
		"first_party_joined", TipData.Category.SOCIAL, "Party")
	TIPS["network_manager"] = _mk(
		"network_manager", "Networking",
		"Real-time co-op rides a transport-agnostic listen-server. Host-authoritative RPCs keep every peer in sync.",
		"first_party_joined", TipData.Category.SOCIAL, "network_manager.gd")
	TIPS["pvp_arena"] = _mk(
		"pvp_arena", "PvP Arena",
		"Test your team against another player's saved defense, fought offline. Ranked and level-matched; rewards are coins and dust only.",
		"first_arena_match", TipData.Category.SOCIAL, "PvpArena")
	TIPS["raid_boss"] = _mk(
		"raid_boss", "Co-op Raids",
		"Team up for the Aether Wardens — a three-phase boss. Break the resistant crystal to open the burst window.",
		"first_raid_joined", TipData.Category.SOCIAL, "RaidBoss")
	TIPS["raid_rewards"] = _mk(
		"raid_rewards", "Raid Rewards",
		"Raid loot is hero shards, cosmetics and soft currency only — no materials or power items, by competitive-integrity rule.",
		"first_raid_joined", TipData.Category.SOCIAL, "RaidRewards")
	TIPS["location_message_manager"] = _mk(
		"location_message_manager", "Location Messages",
		"Leave a curated phrase where you stand for others to find. No free-text chat anywhere — by design.",
		"first_location_message_posted", TipData.Category.SOCIAL, "LocationMessageManager")
	TIPS["aetherwalker_manager"] = _mk(
		"aetherwalker_manager", "Wandering Aetherwalkers",
		"A faded echo of another player may drift past. It is a silent, non-interactive snapshot — capped so it stays special.",
		"first_aetherwalker_seen", TipData.Category.SOCIAL, "AetherwalkerManager")
	TIPS["leaderboard_board"] = _mk(
		"leaderboard_board", "Leaderboards",
		"Voltspire lives for records, measured to three decimals. Your times post automatically; ranks reset weekly.",
		"first_leaderboard_viewed", TipData.Category.SOCIAL, "LeaderboardBoard")
	TIPS["defense_schedule_manager"] = _mk(
		"defense_schedule_manager", "Defense Scheduling",
		"Each Friday the Aether Beacon asks when you'll stand your ground. It's a preference that queues a reminder.",
		"first_defense_schedule_opened", TipData.Category.SOCIAL, "DefenseScheduleManager")
	TIPS["supply_crate_defense"] = _mk(
		"supply_crate_defense", "Solo Crate Defense",
		"On the weekend, hold a crate against the tide on your own. Scales with opted-in guild members; no networking needed.",
		"first_crate_defense", TipData.Category.SOCIAL, "SupplyCrateDefense")
	TIPS["dare_duel_manager"] = _mk(
		"dare_duel_manager", "Dare Duels",
		"Challenge fellow travellers to friendly, non-lethal dares across the six nations. Honor only — no gear lost.",
		"first_dare_issued", TipData.Category.SOCIAL, "DareDuelManager")

	# ---- PROTAGONIST / TRAVERSAL / UI FEATURES ───────────────────────────────
	TIPS["aetherling_protagonist_25d"] = _mk(
		"aetherling_protagonist_25d", "The Aetherling",
		"Your chibi Aetherling can't fight directly — it delves and calls heroes via the lantern. Movement is its only tool.",
		"first_protagonist_spawned", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")
	TIPS["character_25d"] = _mk(
		"character_25d", "2.5D Characters",
		"Characters render in a 2.5D style with idle, walk and delve animations. The burrow offsets sell the delve-stance feel.",
		"first_protagonist_spawned", TipData.Category.PROGRESSION, "Character25D")
	TIPS["map_system"] = _mk(
		"map_system", "World & Minimap",
		"Open the map for beacons, dungeons and the weekend Siege gate. The Siege entrance is greyed out Monday–Friday.",
		"first_map_opened", TipData.Category.PROGRESSION, "MapSystem")
	TIPS["accessibility_manager"] = _mk(
		"accessibility_manager", "Accessibility",
		"Colorblind modes, text size, simplified controls and high contrast are in Settings. They persist across sessions.",
		"first_settings_opened", TipData.Category.PROGRESSION, "accessibility_manager.gd")
	TIPS["element_discovery_notification"] = _mk(
		"element_discovery_notification", "Discovery Fanfare",
		"When you uncover a hidden element, a flashing reveal animation plays on its card. Reopen the element grid to admire it.",
		"first_element_discovered", TipData.Category.COMBAT, "ElementDiscoveryNotification")
	TIPS["hud_icon_bar"] = _mk(
		"hud_icon_bar", "HUD Icons",
		"The corner HUD shows quick status — wallet, map and active buffs. Tap an icon to jump to that system.",
		"first_hud_shown", TipData.Category.PROGRESSION, "HUDIconBar")
	TIPS["minimap_hud"] = _mk(
		"minimap_hud", "Minimap",
		"A live minimap of nearby landmarks and beacons. Discovered waypoints show as fast-travel anchors.",
		"first_minimap_shown", TipData.Category.PROGRESSION, "MiniMapHUD")
	TIPS["turn_icon"] = _mk(
		"turn_icon", "Turn Indicator",
		"The turn icon shows whose move it is in combat. Watch it to time cadence presses and braces.",
		"first_combat_started", TipData.Category.COMBAT, "TurnIcon")
	TIPS["damage_popup"] = _mk(
		"damage_popup", "Damage Numbers",
		"Floating numbers show how much each hit dealt, tinted by element. Colorblind mode remaps the hues for clarity.",
		"first_combat_started", TipData.Category.COMBAT, "DamagePopup")
	TIPS["combat_ui"] = _mk(
		"combat_ui", "Combat Interface",
		"The combat UI shows teams, HP, skill buttons and the battle log. The 2.5D arena renders units in your world.",
		"first_combat_started", TipData.Category.COMBAT, "CombatUI")
	TIPS["combat_arena_25d"] = _mk(
		"combat_arena_25d", "2.5D Arena",
		"The 2.5D combat arena stages hero and feral units physically. Open it from the main menu to fight a quick battle.",
		"first_combat_started", TipData.Category.COMBAT, "CombatArena25D")
	TIPS["featured_hero_card"] = _mk(
		"featured_hero_card", "Featured Hero",
		"The main menu spotlights a hero card in rotation. It's a showcase, not a gacha — tapping it opens the team builder.",
		"first_main_menu_opened", TipData.Category.COSMETICS, "FeaturedHeroCard")
	TIPS["element_card"] = _mk(
		"element_card", "Element Cards",
		"Each card in the grid is an element: known ones show their name, hidden ones show '???' until discovered.",
		"first_element_grid_viewed", TipData.Category.COMBAT, "ElementCard")
	TIPS["element_grid"] = _mk(
		"element_grid", "Element Grid",
		"The centre grid lists all ten elements and your discovery progress. Discoveries animate the cards open.",
		"first_element_grid_viewed", TipData.Category.COMBAT, "ElementGrid")
	TIPS["hero_card"] = _mk(
		"hero_card", "Hero Card View",
		"Hero cards display stats, frame tier and skills. The card-presentation system keeps look and stats cleanly separated.",
		"first_hero_added_to_team", TipData.Category.COSMETICS, "HeroCard")
	TIPS["hero_card_view"] = _mk(
		"hero_card_view", "Hero Card Detail",
		"The detailed hero card renders portrait, foil and frame VFX. It is presentation only — base stats come from HeroData.",
		"first_hero_added_to_team", TipData.Category.COSMETICS, "HeroCardView")
	TIPS["unit_card"] = _mk(
		"unit_card", "Unit Cards",
		"Combat unit cards show a hero or feral's live HP and status. They update each turn as the battle resolves.",
		"first_combat_started", TipData.Category.COMBAT, "UnitCard")
	TIPS["unit_25d"] = _mk(
		"unit_25d", "2.5D Units",
		"Combatants are staged as 2.5D units on the arena floor, reflecting their HP and status through the fight.",
		"first_combat_started", TipData.Category.COMBAT, "Unit25D")
	TIPS["team_builder"] = _mk(
		"team_builder", "Team Builder",
		"Pick up to three heroes for battle, watching resonance bonuses. A same-element pair buffs Elemental Damage and HP.",
		"first_team_builder_opened", TipData.Category.PROGRESSION, "TeamBuilder")
	TIPS["menu_showcase"] = _mk(
		"menu_showcase", "Main Menu Showcase",
		"The menu rotates your strongest owned heroes in a spotlight. It's pure presentation layered over the main menu.",
		"first_main_menu_opened", TipData.Category.PROGRESSION, "MenuShowcase")
	TIPS["aetherling_delve_demo"] = _mk(
		"aetherling_delve_demo", "Delve Demo",
		"The delve prototype shows the Aetherling burrowing through terrain to generate encounters. It is a prototype of the stance.",
		"first_delve_demo_opened", TipData.Category.PROGRESSION, "AetherlingDelveDemo")
	TIPS["dive_gate"] = _mk(
		"dive_gate", "The Dive Gate",
		"A gate marks where a dive run begins. Diving resets the Encounter Meter and keeps it in sync: a full meter erupts a Feral, its grace locks the gate shut, and an exhausted Vigor pool refuses the dive.",
		"first_dive_gate_used", TipData.Category.PROGRESSION, "DiveGate")
	TIPS["encounter_meter"] = _mk(
		"encounter_meter", "Encounter Meter",
		"Burrowing distance fills the Encounter Meter. Deeper, riskier terrain fills it faster; at 100% a Feral erupts and the meter enters a short ambush grace before it refills.",
		"first_encounter_eruption", TipData.Category.COMBAT, "EncounterMeter")
	TIPS["vigor_pool"] = _mk(
		"vigor_pool", "Vigor",
		"One shared pool feeds delving, wall-climbing, gliding and sprinting. At zero it locks — an exhausted Aetherling cannot dive again until an Ember Vent refills it.",
		"first_vigor_exhausted", TipData.Category.PROGRESSION, "VigorPool")
	TIPS["ember_vent"] = _mk(
		"ember_vent", "Ember Vents",
		"Ember Vents are the only way to clear the Vigor exhaustion lock. Stand in one to refill fast — and watch your lantern brighten as the pool returns.",
		"first_ember_vent_refill", TipData.Category.PROGRESSION, "EmberVent")
	TIPS["card_portrait_generator"] = _mk(
		"card_portrait_generator", "Card Portraits",
		"Hero portraits are generated procedurally from part data, keeping the 150-hero roster consistent without 150 art passes.",
		"first_hero_added_to_team", TipData.Category.COSMETICS, "CardPortraitGenerator")
	TIPS["placeholder_sprite_generator"] = _mk(
		"placeholder_sprite_generator", "Placeholder Sprites",
		"While final art is in progress, placeholder sprites fill slots so systems stay testable end-to-end.",
		"first_protagonist_spawned", TipData.Category.PROGRESSION, "PlaceholderSpriteGenerator")
	TIPS["menu_burrow_theme"] = _mk(
		"menu_burrow_theme", "Burrow Theme",
		"The menu's dirt, lantern glow and carved-wood look. Strictly presentational; it never changes navigation or data.",
		"first_main_menu_opened", TipData.Category.COSMETICS, "MenuBurrowTheme")
	TIPS["world_3d_stage"] = _mk(
		"world_3d_stage", "World Stage",
		"The 3D world stage hosts hubs and outdoor scenes where traversal and encounters play out.",
		"first_region_entered", TipData.Category.PROGRESSION, "World3DStage")
	TIPS["stonewarren_hub"] = _mk(
		"stonewarren_hub", "Stonewarren Hub",
		"Your opening safe zone. Enter it from the main menu to meet the Elder and begin the world.",
		"first_region_entered", TipData.Category.PROGRESSION, "stonewarren_hub.gd")
	TIPS["shard_beacon"] = _mk(
		"shard_beacon", "Shard Beacons",
		"Beacons act as teleport waypoints once discovered. They are the in-world form of the fast-travel network.",
		"first_waypoint_discovered", TipData.Category.PROGRESSION, "ShardBeacon")
	TIPS["stonewarren_elder"] = _mk(
		"stonewarren_elder", "The Elder",
		"The Stonewarren Elder gives early guidance and region context. Talk to them when you arrive in the hub.",
		"first_region_entered", TipData.Category.PROGRESSION, "StonewarrenElder")
	TIPS["stonewarren_first_roamer"] = _mk(
		"stonewarren_first_roamer", "Warden Cinder's First Roamer",
		"The Elder's first task: best one of the Hollow Wilds' feral roamers beyond the north wall, then bring the tale back for the warren's hoard.",
		"first_roamer_victory", TipData.Category.PROGRESSION, "StonewarrenElder")
	TIPS["interactable"] = _mk(
		"interactable", "Interactables",
		"World objects you can interact with (peddlers, beacons, posters) highlight when in range. Press interact to use them.",
		"first_interactable_used", TipData.Category.PROGRESSION, "Interactable")
	TIPS["location_message_poster"] = _mk(
		"location_message_poster", "Message Posts",
		"Post a curated phrase at a message post for other travellers. Rate others' posts to shift their prominence.",
		"first_location_message_posted", TipData.Category.SOCIAL, "LocationMessagePoster")
	TIPS["leaderboard_billboard"] = _mk(
		"leaderboard_billboard", "Leaderboard Billboard",
		"In-world billboards mirror the Voltspire leaderboards. They update on the same weekly reset.",
		"first_leaderboard_viewed", TipData.Category.SOCIAL, "LeaderboardBillboard")
	TIPS["defense_schedule_notification"] = _mk(
		"defense_schedule_notification", "Defense Reminder",
		"A reminder appears when your guild's preferred defense slot is near. It's a nudge, not a requirement.",
		"first_defense_schedule_opened", TipData.Category.SOCIAL, "DefenseScheduleNotification")
	TIPS["guild_district"] = _mk(
		"guild_district", "Guild District",
		"The shared guild world where members build and defend together. It is the home of enclave activities.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildDistrict")
	TIPS["guild_district_portal"] = _mk(
		"guild_district_portal", "District Portal",
		"Portals travel you between the open world and your guild district. They respect the in-combat gate.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildDistrictPortal")
	TIPS["guild_district_world"] = _mk(
		"guild_district_world", "District World",
		"The loaded scene for a guild district. It hosts benches, boards and build pads for enclave play.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildDistrictWorld")
	TIPS["guild_portal"] = _mk(
		"guild_portal", "Guild Portal",
		"A portal to a specific guild's district. Entering requires membership so boards stay guild-private.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildPortal")
	TIPS["guild_bench"] = _mk(
		"guild_bench", "Guild Bench",
		"Benches are where guild members spend pooled tech currency on shared upgrades. They read the guild wallet.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildBench")
	TIPS["guild_board_post"] = _mk(
		"guild_board_post", "Guild Posts",
		"Individual board posts are keyed by author and guild id, so they never leak across enclaves when merged.",
		"first_guild_board_opened", TipData.Category.SOCIAL, "GuildBoardPost")
	TIPS["guild_build_pad"] = _mk(
		"guild_build_pad", "Build Pad",
		"A pad where the guild constructs district structures. Builds consume resources gathered by members.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildBuildPad")
	TIPS["guild_build_trigger"] = _mk(
		"guild_build_trigger", "Build Trigger",
		"Interacting with a build trigger starts or advances a district construction. It is the player entry point to builds.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildBuildTrigger")
	TIPS["guild_builder"] = _mk(
		"guild_builder", "Guild Builder",
		"The logic that places and upgrades district structures from gathered resources. Pure build rules, no networking.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildBuilder")
	TIPS["guild_defense"] = _mk(
		"guild_defense", "Guild Defense",
		"Defend your district during the weekend window. Failure costs participation, not your cosmetics.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildDefense")
	TIPS["guild_defense_trigger"] = _mk(
		"guild_defense_trigger", "Defense Trigger",
		"The world object that opens the guild defense minigame during the siege window. Inactive outside the weekend.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildDefenseTrigger")
	TIPS["guild_resource_node"] = _mk(
		"guild_resource_node", "Resource Nodes",
		"District nodes grant materials members gather for builds and tech. They respawn on a schedule.",
		"first_guild_joined", TipData.Category.SOCIAL, "GuildResourceNode")
	TIPS["hero_gift_logic"] = _mk(
		"hero_gift_logic", "Hero Gifts",
		"Gifting heroes raises bonds. The logic resolves gift acceptance and bond growth without touching combat stats.",
		"first_bond_formed", TipData.Category.SOCIAL, "HeroGiftLogic")
	TIPS["hero_gift_ceremony"] = _mk(
		"hero_gift_ceremony", "Gift Ceremony",
		"The in-world ceremony that plays when you present a gift to a hero. It is the presentation of HeroGiftLogic.",
		"first_bond_formed", TipData.Category.SOCIAL, "hero_gift_ceremony.gd")
	TIPS["aetherwalker_echo_3d"] = _mk(
		"aetherwalker_echo_3d", "Aetherwalker Echo",
		"The 3D form of a wandering echo — translucent and non-interactive. It shows another player's cosmetics, not combat.",
		"first_aetherwalker_seen", TipData.Category.SOCIAL, "AetherwalkerEcho3D")
	TIPS["aetherwalker_spawner"] = _mk(
		"aetherwalker_spawner", "Echo Spawner",
		"Spawns wandering echoes on a capped cadence (~1 per 10 min, max 1 concurrent) from a stale presence snapshot.",
		"first_aetherwalker_seen", TipData.Category.SOCIAL, "AetherwalkerSpawner")
	TIPS["world_map"] = _mk(
		"world_map", "World Map Scene",
		"The fullscreen world map renders nations, hazards and the Siege gate. Open it from the map icon.",
		"first_map_opened", TipData.Category.PROGRESSION, "WorldMap")
	TIPS["map_view"] = _mk(
		"map_view", "Map View",
		"The map view draws beacons, hunt grounds and dungeons. It is the data-driven render of MapSystem.",
		"first_map_opened", TipData.Category.PROGRESSION, "MapView")

	# ---- ADDITIONAL PLAYER-FACING SYSTEMS (audit-coverage pass) ----------------
	# Systems that ship and are player-encounterable but had no catalogue entry.
	# trigger_condition is intentionally empty for now; the trigger-wiring pass
	# (see test_codex_coverage.gd T4) will fire these as the matching events land.
	TIPS["aetherfall_shrine"] = _mk("aetherfall_shrine", "Aetherfall Shrines", "Roadside shrines of the valley that hum with residual Aether. Interact to draw a small boon or a lore echo.", "", TipData.Category.PROGRESSION, "AetherfallShrine")
	TIPS["aetherfall_treasure"] = _mk("aetherfall_treasure", "Aetherfall Treasure", "Buried caches glint in the valley's underlayer. Dig them up for materials and tokens.", "", TipData.Category.PROGRESSION, "AetherfallTreasure")
	TIPS["climb_zone"] = _mk("climb_zone", "Wall-Climb Zones", "Marked cliff faces let the Aetherling scramble upward when Vigor allows. Find a ClimbZone to scale vertical terrain.", "", TipData.Category.PROGRESSION, "ClimbZone")
	TIPS["combat_result_screen"] = _mk("combat_result_screen", "Battle Results", "After a fight the result screen tallies wins, drops and progress. Review it before returning to the world.", "", TipData.Category.COMBAT, "CombatResultScreen")
	TIPS["courage_meter"] = _mk("courage_meter", "Courage", "Courage is the nerve that steadies a frightened people. Some delve verbs and interactions spend it; it refills as you press on.", "", TipData.Category.PROGRESSION, "CourageMeter")
	TIPS["delve_surface_gate"] = _mk("delve_surface_gate", "Surface Gate", "The gate that pulls you back to the surface after a dive. Use it to return to the zone you dove from.", "", TipData.Category.PROGRESSION, "DelveSurfaceGate")
	TIPS["feral_roamer"] = _mk("feral_roamer", "Feral Roamers", "Wild ferals wander the open world beyond the walls. Best one to prove yourself and earn the warren's hoard.", "", TipData.Category.COMBAT, "FeralRoamer")
	TIPS["guild_commission_board"] = _mk("guild_commission_board", "Commission Board", "Guild commissions post tasks for members. Complete them for shared guild progress and rewards.", "", TipData.Category.SOCIAL, "GuildCommissionBoard")
	TIPS["guild_district_expander"] = _mk("guild_district_expander", "District Expander", "Grows your guild district's buildable footprint as the enclave invests resources.", "", TipData.Category.SOCIAL, "GuildDistrictExpander")
	TIPS["guild_plot_expander"] = _mk("guild_plot_expander", "Plot Expander", "Unlocks additional build plots in the guild district for more structures.", "", TipData.Category.SOCIAL, "GuildPlotExpander")
	TIPS["guild_resource_zone_portal"] = _mk("guild_resource_zone_portal", "Resource Zone Portal", "A portal to a guild resource zone where members gather materials for builds and tech.", "", TipData.Category.SOCIAL, "GuildResourceZonePortal")
	TIPS["guild_zone_return_portal"] = _mk("guild_zone_return_portal", "Zone Return Portal", "Returns you from a guild resource zone to the open world or district.", "", TipData.Category.SOCIAL, "GuildZoneReturnPortal")
	TIPS["kitehollow_scout"] = _mk("kitehollow_scout", "Kitehollow Scouts", "Scouts of the Kitehollow settlement relay warnings and rumor across the wilds.", "", TipData.Category.PROGRESSION, "KitehollowScout")
	TIPS["mirrorfen_trader"] = _mk("mirrorfen_trader", "Mirrorfen Trader", "A trader of the Mirrorfen who deals in rare goods. Visit to browse a limited, regional stock.", "", TipData.Category.ECONOMY, "MirrorfenTrader")
	TIPS["npc_25d"] = _mk("npc_25d", "Townsfolk", "The 2.5D characters who populate hubs and settlements. Talk to them for guidance, favors and lore.", "", TipData.Category.PROGRESSION, "Npc25D")
	TIPS["npc_lore_data"] = _mk("npc_lore_data", "NPC Lore", "Background and dialogue data for the world's characters. It carries the story, never stats.", "", TipData.Category.PROGRESSION, "NpcLoreData")
	TIPS["siege_field"] = _mk("siege_field", "Siege Field", "The battlefield the Weekend Feral Siege is fought on. Hold the line here against the tide each weekend.", "", TipData.Category.SOCIAL, "SiegeField")
	TIPS["vigor_bar"] = _mk("vigor_bar", "Vigor Bar", "The on-screen readout of your shared Vigor pool. Watch it — at empty, delving, climbing and gliding all lock.", "", TipData.Category.PROGRESSION, "VigorBar")
	TIPS["weekend_feral_siege"] = _mk("weekend_feral_siege", "Weekend Feral Siege", "Each weekend the Feral Siege gate opens: hold the line against a tide of ferals. Scales with opted-in guild members.", "", TipData.Category.SOCIAL, "WeekendFeralSiege")
	TIPS["wilds_gate"] = _mk("wilds_gate", "The Wilds Gate", "The gateway into the Hollow Wilds beyond the north wall. Step through to begin your first roamer task.", "", TipData.Category.PROGRESSION, "WildsGate")

	# ---- §14.6 DELVE VERBS (player actions on the Delve Stance) ----------------
	# All five cover the AetherlingProtagonist25D system; each fires on first use
	# via TutorialManager.notify so the coverage audit's trigger-wiring gate passes.
	TIPS["delve_verb_periscope"] = _mk(
		"delve_verb_periscope", "Periscope Peek",
		"Press P to surface just your head: scout landmarks and read the danger tint. Zero movement, zero encounter fill — safe scouting.",
		"first_periscope_peek", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")
	TIPS["delve_verb_dive_dash"] = _mk(
		"delve_verb_dive_dash", "Dive-Dash",
		"Press F for a short speed burst — the panic button. It spikes the Encounter Meter (loud = risky) and spends Vigor.",
		"first_dive_dash", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")
	TIPS["delve_verb_burrow_ambush"] = _mk(
		"delve_verb_burrow_ambush", "Burrow Ambush",
		"Press G when the Encounter Meter is nearly full (you spotted the feral first) to erupt beneath it — your team strikes first in the fight.",
		"first_burrow_ambush", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")
	TIPS["delve_verb_hold_breath"] = _mk(
		"delve_verb_hold_breath", "Hold Breath",
		"Press H to freeze and let a hunting feral pass. Drains Courage; if a feral is right on top of you, it slips by instead of erupting.",
		"first_hold_breath", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")
	TIPS["delve_verb_mound_bait"] = _mk(
		"delve_verb_mound_bait", "Mound Bait",
		"Press V to drop a decoy trail that pulls a patrol off your route, making the delve quieter for a while. A consumable (mid-game item).",
		"first_mound_bait", TipData.Category.PROGRESSION, "AetherlingProtagonist25D")

	# Note: scripts with NO class_name that are internal test/debug tooling
	# (signal_counter) are excluded — they are not player-facing systems.
	# The coverage audit only flags class_named systems. signal_counter has no
	# class_name; it is intentionally uncovered and is excluded from the audit's
	# scan scope (it is a test harness helper).


## Local tip factory. Defined as a regular (non-static) method so it can resolve
## the TipData type from the preload const; called only from _build().
static func _mk(p_id: String, p_title: String, p_explanation: String,
		p_trigger: String, p_category: int, p_covers: String,
		p_icon: Texture2D = null) -> TipData:
	var tip := TipData.new()
	tip.id = p_id
	tip.title = p_title
	tip.explanation = p_explanation
	tip.trigger_condition = p_trigger
	tip.category = p_category
	tip.covers_system = p_covers
	tip.icon = p_icon
	return tip


# ── Query API ─────────────────────────────────────────────────────────────────

static func has_entry(system_name: String) -> bool:
	return TIPS.has(system_name)


static func known_entries() -> Array:
	return TIPS.keys()


## Returns the TipData for a covers_system key, or null if none.
static func get_tip(system_name: String) -> TipData:
	if not TIPS.has(system_name):
		return null
	return (TIPS[system_name] as TipData).duplicate(true) as TipData


## Every authored TipData, as an array (used by the Codex UI grid and tests).
static func all_tips() -> Array[TipData]:
	var out: Array[TipData] = []
	for key in TIPS.keys():
		out.append(TIPS[key] as TipData)
	return out


## A system is considered player-facing (and therefore must have a tip) if it
## has a class_name and is not a known internal-only helper. Keeps the coverage
## audit honest: it flags real player systems, not test scaffolding.
# Internal/visual scaffolding classes that are not player-facing systems. The
# audit must not require tips for them (mirrors the original SignalCounter/Codex*
# exclusions). Kept as a list so the audit stays honest as more rig/FX/util
# classes are added.
const _NON_PLAYER_FACING := [
	"SignalCounter", "CodexTips", "TipData", "TutorialManager",
	# Rig / skeleton helpers (no player-facing UI or behaviour).
	"Character25DSkeleton", "MopletRig", "ProtagonistGear3D",
	# Pure visual FX / gradients / water.
	"HollowWildsGradient", "RegionCrossingFx", "WaterFlow",
	# Camera helper + traversal/util logic.
	"ExploratoryCamera3D", "StepUpUtil",
	# Internal siege/raid logic sibling (the player-facing event is WeekendFeralSiege).
	"WeekendFeralSiegeLogic",
]

static func is_player_facing(cn: String) -> bool:
	# Internal Codex/infra classes and test helpers are not player-facing
	# systems, so the audit must not require tips for them.
	if cn == "" or cn in _NON_PLAYER_FACING:
		return false
	return true
