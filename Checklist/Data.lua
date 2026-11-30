-- Checklist goal data. Classic quest/item IDs (from Attune's data and Wowhead
-- Classic) are marked unverified until confirmed on Forever with /checklist dump.
-- Sources: ConquestCapped "What to do at 60 in WoW Forever" (26 Nov 2026),
-- Attune data, bytetavern / wowforever.be / wowforeverclasses (Forever reps, Dalaran).
local _, ns = ...

-- check kinds: quest, item, rep, lockout, mount, honor, manual, weeklyquest, spellcd, itemcd
-- A goal with steps and no check is done when every step is done.
-- prio: higher shows earlier in Next 3. effort: 1 quick .. 3 long.
ns.GOALS = {
    ---------------------------------------------------------------- Mount Hyjal (v0.1.2: top of the level 60 list)
    -- "Finish Mount Hyjal" is the first level 60 step in ConquestCapped's guide
    --   https://conquestcapped.com/guides/wow-forever/wow-forever-what-to-do-at-60/
    -- and is also in https://wowforeverclasses.com/articles/what-to-do-at-60-wow-forever and
    --   https://skycoach.gg/blog/wow-forever/articles/things-to-do-at-level-60
    -- There is NO Hyjal attunement: Hyjal Summit / Mount Hyjal are not gated (bytetavern, ConquestCapped FAQ)
    --   https://bytetavern.com/wow-forever-hyjal-reputation-guide/
    -- Quest names, order and IDs: https://warcraftmaps.com/quests/mount-hyjal (build 1.60.1.70938, 17 Nov 2026).
    -- Mail chain IDs and the Staff chain IDs also match the AllTheThings links listed at
    --   https://wofwforever.com/en/guides/wow-forever-mount-hyjal-access/
    -- Wild Gods steps 3-5 have names from https://khorium.pro/guide-view.html?slug=wow-forever-mount-hyjal-quests
    --   (no IDs published, so they are text-only steps).
    { id = "hyjal_post", lane = "ATTUNE", prio = 110, effort = 1, unverified = true,
      title = "Hyjal: Top of the Post",
      med = "Mail chain: Sebelia in Mount Hyjal, then Innkeeper Vizzie in Everlook. Rewards the 18-slot Hyjal Postal Satchel and the Hyjal Postal Clasp (5% run/swim speed).",
      check = { k = "quest", id = 93269 },
      steps = {
          { t = "Mending Communications (Sebelia, Mount Hyjal 70.8, 51.4)", q = 93197 },
          { t = "Unfrozen Deliveries (Innkeeper Vizzie, Winterspring 61.2, 38.8)", q = 93406 },
          { t = "Top of the Post (Innkeeper Vizzie, Winterspring 61.2, 38.8)", q = 93269 },
      } },
    { id = "hyjal_story", lane = "ATTUNE", prio = 108, effort = 3, unverified = true,
      title = "Hyjal: The Dying God (Wild Gods story)",
      med = "Main zone story: Velician, the Curious Crow, Moonglade and back to Ketharas, ending with the Wild God Jereman at the Cradle of Tranquility.",
      check = { k = "quest", id = 92335 },
      steps = {
          { t = "The Dying God (Velician, Mount Hyjal 36.6, 78.0)", q = 96321 },
          { t = "An Oldstone But An Old Friend (Curious Crow, 48.4, 85.8)", q = 96131 },
          { t = "Aid from Moonglade" },
          { t = "The Ancient, Orokai" },
          { t = "Stolen Power" },
          { t = "The Pact (Dendrite Starblaze, Moonglade 56.2, 30.4)", q = 93773 },
          { t = "The Capricious Corvid (Ketharas, 73.2, 81.4)", q = 96930 },
          { t = "Heading Up the Mountain (Curious Crow)", q = 96931 },
          { t = "A Clever Creature (Jereman, 41.4, 45.0)", q = 96964 },
          { t = "Ashes of the Legion Ascent (Renalard, 60.0, 49.2)", q = 92335 },
      } },
    { id = "hyjal_staff", lane = "ATTUNE", prio = 106, effort = 2, unverified = true,
      title = "Hyjal: The Staff of the Mountain",
      med = "Ketharas, then the elite summit quests from Tiala Whitemane against the Blackthorne Pact. Ends with Work Well Done (five rare rewards to pick from).",
      steps = {
          { t = "The Staff of the Mountain (Ketharas, Mount Hyjal 73.2, 81.4)", q = 90647 },
          { t = "Paying Back the Pact, elite (Tiala Whitemane, 68.8, 50.4)", q = 92169 },
          { t = "Ve'han's Fall, elite (Tiala Whitemane)", q = 92833 },
          -- Follow-ups after Ve'han's Fall per https://bytetavern.com/wow-forever-hyjal-reputation-guide/
          -- and https://everfor.gg/quests/mount-hyjal/ (IDs not tied to names on any page, so text only).
          { t = "Work Well Done (report to Ketharas, pick one of five rewards)" },
          { t = "Return to Jereman (Crow Effigy, Cradle of Tranquility 41.5, 45.3)" },
          { t = "Challenger of the Gods (Ve'han's Research Notes to Tiala Whitemane)" },
      } },

    ---------------------------------------------------------------- First things at 60
    -- https://conquestcapped.com/guides/wow-forever/wow-forever-what-to-do-at-60/ ("First Things to Do")
    { id = "start_train", lane = "GEAR", prio = 104, effort = 1, title = "Train and spend your 51st talent point",
      med = "Class trainer for your last ranks. Respec from a questing build if needed (1g the first time).",
      check = { k = "manual" } },
    { id = "ony_a", lane = "ATTUNE", faction = "Alliance", prio = 100, effort = 3, unverified = true,
      title = "Start the Onyxia chain",
      med = "Dragonkin Menace from Helendis Riverhorn, Morgan's Vigil (Burning Steppes 85.6, 69.0). Ends with General Drakkisath's blood in UBRS.",
      check = { k = "item", id = 16309, name = "Drakefire Amulet" },
      steps = {
          { t = "Dragonkin Menace (Burning Steppes, lvl 48)", q = 4182 },
          { t = "The True Masters (Lake Everstill, Redridge)", q = 4183 },
          { t = "The True Masters (Stormwind)", q = 4184 },
          { t = "The True Masters (Lady Prestor)", q = 4185 },
          { t = "The True Masters (back to Redridge)", q = 4186 },
          { t = "The True Masters (Burning Steppes)", q = 4223 },
          { t = "The True Masters (Ragged John)", q = 4224 },
          { t = "Marshal Windsor (Thorium Point)", q = 4241 },
          { t = "Abandoned Hope", q = 4242 },
          { t = "A Crumpled Up Note (drops in BRD)", q = 4264 },
          { t = "A Shred of Hope (Fineous's notes in BRD)", q = 4282 },
          { t = "Jail Break! (escort Windsor out of BRD)", q = 4322 },
          { t = "Stormwind Rendezvous", q = 6402 },
          { t = "The Great Masquerade", q = 6403 },
          { t = "The Dragon's Eye (Haleh, Winterspring)", q = 6501 },
          { t = "Drakefire Amulet (Drakkisath's blood, UBRS)", q = 6502 },
      } },
    { id = "ony_h", lane = "ATTUNE", faction = "Horde", prio = 100, effort = 3, unverified = true,
      title = "Start the Onyxia chain",
      med = "Warlord's Command from Warlord Goretooth, Kargath (Badlands 5.8, 47.6). Three LBRS bosses, Rexxar, four dragons, then Drakkisath in UBRS.",
      check = { k = "item", id = 16309, name = "Drakefire Amulet" },
      steps = {
          { t = "Warlord's Command (Kargath, lvl 55)", q = 4903 },
          { t = "Eitrigg's Wisdom (Orgrimmar)", q = 4941 },
          { t = "For The Horde! (Rend's head, UBRS)", q = 4974 },
          { t = "What the Wind Carries", q = 6566 },
          { t = "The Champion of the Horde (find Rexxar)", q = 6567 },
          { t = "The Testament of Rexxar", q = 6568 },
          { t = "Oculus Illusions (Black Dragonspawn eyes, UBRS)", q = 6569 },
          { t = "Emberstrife (Wyrmbog)", q = 6570 },
          { t = "The Test of Skulls, Scryer (Winterspring)", q = 6582 },
          { t = "The Test of Skulls, Somnus (Swamp of Sorrows)", q = 6583 },
          { t = "The Test of Skulls, Chronalis (Tanaris)", q = 6584 },
          { t = "The Test of Skulls, Axtroz (Wetlands)", q = 6585 },
          { t = "Ascension", q = 6601 },
          { t = "Blood of the Black Dragon Champion (UBRS)", q = 6602 },
      } },
    { id = "key_ubrs", lane = "ATTUNE", prio = 80, effort = 2, unverified = true,
      title = "Seal of Ascension (UBRS key)",
      med = "Vaelan in LBRS starts Seal of Ascension. Collect the three gemstones from LBRS bosses, then follow Vaelan's quests to forge the seal.",
      check = { k = "item", id = 12344, name = "Seal of Ascension" },
      steps = { { t = "Seal of Ascension (Vaelan, LBRS)", q = 4742 } } },
    { id = "key_dm", lane = "ATTUNE", prio = 85, effort = 1, unverified = true,
      title = "Crescent Key (Dire Maul)",
      med = "Kill Pusillin in Dire Maul East. Opens DM West and North, which the weekly quest needs.",
      check = { k = "item", id = 18249, name = "Crescent Key" } },
    { id = "key_brd", lane = "ATTUNE", prio = 40, effort = 2, unverified = true,
      title = "Shadowforge Key (BRD)",
      med = "Dark Iron Legacy: kill Fineous Darkvire in BRD for Ironfel, take it to the Shrine of Thaurissan.",
      check = { k = "item", id = 11000, name = "Shadowforge Key" },
      steps = { { t = "Dark Iron Legacy (Franclorn Forgewright)", q = 3802 } } },
    { id = "key_scholo_a", lane = "ATTUNE", faction = "Alliance", prio = 30, effort = 3, unverified = true,
      title = "Skeleton Key (Scholomance)",
      med = "Barov chain from Chillwind Camp; finish The Key to Scholomance.",
      check = { k = "item", id = 13704, name = "Skeleton Key" },
      steps = { { t = "The Key to Scholomance", q = 5505 } } },
    { id = "key_scholo_h", lane = "ATTUNE", faction = "Horde", prio = 30, effort = 3, unverified = true,
      title = "Skeleton Key (Scholomance)",
      med = "Barov chain from the Bulwark; finish The Key to Scholomance.",
      check = { k = "item", id = 13704, name = "Skeleton Key" },
      steps = { { t = "The Key to Scholomance", q = 5511 } } },
    { id = "key_strat", lane = "ATTUNE", prio = 25, effort = 2, unverified = true,
      title = "Key to the City (Stratholme)",
      med = "Drops from Magistrate Barthilas in Stratholme Live. One per group is enough.",
      check = { k = "item", id = 12382, name = "Key to the City" } },
    { id = "key_dalaran", lane = "ATTUNE", prio = 5, effort = 2, unverified = true,
      title = "Dalaran Sewer Key (new)",
      med = "Alliance: An Alarming Request (Southshore). Horde: Prison Break-In + Key to the City (Tarren Mill). Key comes when you accept Heart of Disruption.",
      check = { k = "item", name = "Dalaran Sewer Key" } },
    -- Not open on Forever yet. Hidden unless /checklist future.
    { id = "att_mc", lane = "ATTUNE", future = true, prio = 1, effort = 2,
      title = "Molten Core attunement", med = "Attunement to the Core: Core Fragment at the end of BRD. MC is not open on Forever.",
      check = { k = "quest", id = 7848 } },
    { id = "att_bwl", lane = "ATTUNE", future = true, prio = 1, effort = 2,
      title = "Blackwing Lair attunement", med = "Blackhand's Command (drops from Scarshield Quartermaster, LBRS). BWL is not open on Forever.",
      check = { k = "quest", id = 7761 } },

    ---------------------------------------------------------------- Reputation
    { id = "rep_home", lane = "REP", prio = 60, effort = 2, title = "Honored: home city",
      med = "Honored with your capital takes 10% off riding (1,080g instead of 1,200g). Cloth donations and city quests.",
      check = { k = "rep", home = true, standing = 6 } },
    { id = "rep_ad", lane = "REP", prio = 45, effort = 3, title = "Argent Dawn: Honored",
      med = "Scourgestones turn-ins and Stratholme/Scholomance runs. Recipes and Naxx later.",
      check = { k = "rep", id = 529, name = "Argent Dawn", standing = 6 } },
    { id = "rep_tb", lane = "REP", prio = 30, effort = 3, title = "Thorium Brotherhood: Friendly",
      med = "Dark Iron Ore and BRD turn-ins at Thorium Point. Unlocks fire-resistance recipes for Onyxia.",
      check = { k = "rep", id = 59, name = "Thorium Brotherhood", standing = 5 } },
    { id = "rep_tm", lane = "REP", prio = 25, effort = 3, title = "Timbermaw Hold: Honored",
      med = "Deadwood / Winterfall furbolgs in Felwood and Winterspring, feather and bead turn-ins.",
      check = { k = "rep", id = 576, name = "Timbermaw Hold", standing = 6 } },
    { id = "rep_cc", lane = "REP", prio = 20, effort = 3, title = "Cenarion Circle: Friendly",
      med = "Silithus quests and Ve'han's Fall on Mount Hyjal.",
      check = { k = "rep", id = 609, name = "Cenarion Circle", standing = 5 } },
    { id = "rep_aca", lane = "REP", faction = "Alliance", prio = 35, effort = 3, unverified = true,
      title = "Azeroth Commerce Authority: Honored",
      med = "New supply faction. Rep from Craftsman's Writs (daily per order), Merchant's Favor from Waylaid Crates. Three Corners, Redridge.",
      check = { k = "rep", name = "Azeroth Commerce Authority", standing = 6 } },
    { id = "rep_dsl", lane = "REP", faction = "Horde", prio = 35, effort = 3, unverified = true,
      title = "Durotar Supply and Logistics: Honored",
      med = "New supply faction. Rep from Craftsman's Writs, Merchant's Favor from Waylaid Crates. West of the Crossroads.",
      check = { k = "rep", name = "Durotar Supply and Logistics", standing = 6 } },
    { id = "rep_bark", lane = "REP", prio = 30, effort = 2, unverified = true,
      title = "Barkskin Burrow: Honored",
      med = "Mount Hyjal. 18 quests, then 8 Deadwood Tribal Beads per 150 rep. Honored = 18-slot Barkskin Satchel.",
      check = { k = "rep", name = "Barkskin Burrow", standing = 6 } },
    { id = "rep_goh", lane = "REP", prio = 15, effort = 3, unverified = true,
      title = "Guardians of Hyjal: Revered",
      med = "Five summit quests give 650 so far; more likely from Hyjal Summit. Revered = Rousing Seed Pod.",
      check = { k = "rep", name = "Guardians of Hyjal", standing = 7 } },
    { id = "rep_watch", lane = "REP", prio = 10, effort = 3, unverified = true,
      title = "The Watchers: Friendly",
      med = "Source not documented; probably the Barrow Deeps raid. Role signet rings.",
      check = { k = "rep", name = "The Watchers", standing = 5 } },
    { id = "rep_kt", lane = "REP", faction = "Alliance", prio = 5, effort = 2, unverified = true,
      title = "Kirin Tor: Friendly", med = "City of Dalaran quests (Alliance only on Forever).",
      check = { k = "rep", name = "Kirin Tor", standing = 5 } },

    ---------------------------------------------------------------- PvP
    { id = "pvp_honor", lane = "PVP", prio = 40, effort = 3, title = "Earn honor for gear",
      med = "Warsong Gulch, Arathi Basin, Darkspear Islands (15v15) and AV. Set your target with /checklist honor <amount>.",
      check = { k = "honor" } },
    { id = "pvp_rank", lane = "PVP", prio = 20, effort = 3, title = "Hit your rank this week",
      med = "Rank Points are capped weekly; a few evenings keeps you on the curve. Tick when done.",
      check = { k = "manual", reset = "weekly" } },
    { id = "pvp_av", lane = "PVP", prio = 25, effort = 2, title = "AV hero quest",
      med = "Hero of the Stormpike / Hero of the Frostwolf at the AV entrance: one item per win.",
      check = { k = "manual" } },
    { id = "pvp_arena", lane = "PVP", prio = 15, effort = 2, unverified = true, title = "Gurubashi Arena trinket",
      med = "Loot the Gurubashi Arena chest in Stranglethorn (every 3 hours). Arena Master trinket.",
      check = { k = "item", id = 19024, name = "Arena Master" } },
    { id = "pvp_wsg", lane = "PVP", prio = 8, effort = 3, title = "Warsong Gulch: Exalted",
      med = "Exalted with each BG faction is a Legacy Challenge.",
      check = { k = "rep", ids = { Alliance = 890, Horde = 889 }, standing = 8 } },
    { id = "pvp_ab", lane = "PVP", prio = 8, effort = 3, title = "Arathi Basin: Exalted",
      med = "League of Arathor / The Defilers. Legacy Challenge.",
      check = { k = "rep", ids = { Alliance = 509, Horde = 510 }, standing = 8 } },
    { id = "pvp_avrep", lane = "PVP", prio = 8, effort = 3, title = "Alterac Valley: Exalted",
      med = "Stormpike Guard / Frostwolf Clan. Legacy Challenge.",
      check = { k = "rep", ids = { Alliance = 730, Horde = 729 }, standing = 8 } },

    ---------------------------------------------------------------- Gear (BiS is generated per spec)
    { id = "gear_mount", lane = "GEAR", prio = 55, effort = 2, title = "Epic mount",
      med = "Journeyman Riding 1,000g + swift mount 200g (1,080g total at Honored with your home city). Paladins/Warlocks: class quest.",
      check = { k = "mount", copper = 12000000 } },
    { id = "gear_t0", lane = "GEAR", prio = 30, effort = 3, title = "Tier 0 set",
      med = "Eight-piece dungeon set from BRS, Scholomance and Stratholme (buffed on Forever). Tick when you have the pieces you want.",
      check = { k = "manual" } },
    { id = "gear_t05", lane = "GEAR", prio = 10, effort = 3, unverified = true, stub = true, title = "Tier 0.5 chain",
      med = "Starts once you own the T0 bracers; ends with Lord Valthalak in UBRS. Forever quest IDs unknown, so this is a manual card for now.",
      check = { k = "manual" }, prereq = { "gear_t0" } },
    { id = "gear_st", lane = "GEAR", prio = 20, effort = 2, title = "Sunken Temple class quest",
      med = "Your class quest in the Sunken Temple gives a trinket or weapon many classes still wear at 60.",
      check = { k = "manual" } },

    ---------------------------------------------------------------- Weekly / lockouts
    { id = "wk_indemand", lane = "WEEKLY", prio = 70, effort = 2, prereq = { "key_dm" },
      title = "Weekly: In Demand",
      med = "Pix Xizzix, Booty Bay 28.4, 75.8. Kill the last bosses of the three Dire Maul wings. Satchel worth 10-100g.",
      check = { k = "weeklyquest", name = "In Demand - Ancient Elven Curiosities" } },
    { id = "wk_writ", lane = "WEEKLY", prio = 30, effort = 1, title = "Daily Craftsman's Writ",
      med = "One delivery per order per day; gives supply faction rep.",
      check = { k = "manual", reset = "daily" } },
    { id = "lock_ony", lane = "WEEKLY", prio = 50, effort = 2, prereq = { "@ony" }, title = "Raid: Onyxia's Lair",
      med = "40 players, opens Dec 9. Needs the Drakefire Amulet and fire resistance.",
      check = { k = "lockout", name = "Onyxia" } },
    { id = "lock_hyjal", lane = "WEEKLY", prio = 50, effort = 2, title = "Raid: Hyjal Summit",
      med = "20 players, opens Dec 9. No attunement.",
      check = { k = "lockout", name = "Hyjal Summit" } },
    { id = "lock_barrow", lane = "WEEKLY", prio = 50, effort = 2, title = "Raid: The Barrow Deeps",
      med = "10 players, opens Dec 9. No attunement.",
      check = { k = "lockout", name = "Barrow Deeps" } },
    { id = "wk_prep", lane = "WEEKLY", prio = 35, effort = 1, title = "Raid night prep",
      med = "Two sets of consumables, food, repairs. World buffs do not work inside raids on Forever.",
      check = { k = "manual", reset = "weekly" } },
}

-- v0.1.2 additions merged from other level 60 guides (de-duplicated against the list above):
--   [CC]  https://conquestcapped.com/guides/wow-forever/wow-forever-what-to-do-at-60/
--   [WFC] https://wowforeverclasses.com/articles/what-to-do-at-60-wow-forever
--   [MOB] https://mobalytics.gg/wow-forever/guides/what-to-do-at-level-60
--   [SKY] https://skycoach.gg/blog/wow-forever/articles/things-to-do-at-level-60
local MORE = {
    -- [CC] [MOB] [WFC]
    { id = "start_dualspec", lane = "GEAR", prio = 20, effort = 1, title = "Dual Specialization (50g)",
      med = "Keep a second build for dungeons or PvP.", check = { k = "manual" } },
    -- [CC] [MOB] [SKY]
    { id = "gear_reals", lane = "GEAR", prio = 40, effort = 2, title = "Spend Tarnished Undermine Reals",
      med = "Endgame dungeon bosses drop Reals (once per boss per day). Pix Xizzix, Booty Bay, sells pre-raid rings, cloaks, belts and trinkets for 50-125. Cap 250.",
      check = { k = "manual" } },
    -- [CC] [WFC]
    { id = "gear_newdungeons", lane = "GEAR", prio = 38, effort = 2, title = "Run Blackmaw Hold and Shaper's Terrace",
      med = "The two new level 60 dungeons: Blackmaw Hold (Azshara, 55-60) and Shaper's Terrace (Un'Goro Crater, 58-60).",
      check = { k = "manual" } },
    -- [CC] ("Getting Ready for the Raids")
    { id = "gear_fireres", lane = "GEAR", prio = 34, effort = 2, title = "Fire resistance set for Onyxia",
      med = "ConquestCapped's raid prep list calls for fire resistance before Onyxia.",
      check = { k = "manual" } },
    -- [CC] [MOB] [WFC]
    { id = "start_guild", lane = "WEEKLY", prio = 62, effort = 1, title = "Join a raiding guild",
      med = "Onyxia is 40 players; there's no group finder for raids.", check = { k = "guild" } },
    -- [CC] [WFC]
    { id = "legacy_dungeons", lane = "WEEKLY", prio = 30, effort = 3, title = "Legacy: every 46-60 dungeon final boss",
      med = "One Legacy Point for killing the final boss of every dungeon in the 46-60 band.", check = { k = "manual" } },
    -- [CC]
    { id = "legacy_explore", lane = "WEEKLY", prio = 5, effort = 3, title = "Legacy: explore the whole world map",
      med = "An Adventure Legacy Challenge. Levelling an alt of another class to 25 is the cheapest extra point.", check = { k = "manual" } },
    -- [MOB]
    { id = "legacy_talents", lane = "WEEKLY", prio = 15, effort = 1, title = "Swap Legacy talents to endgame perks",
      med = "Drop levelling perks (rested XP) for ones that fit raiding, PvP or rep farming.", check = { k = "manual" } },
    -- [WFC]
    { id = "pvp_foh", lane = "PVP", prio = 22, effort = 2, title = "Weekly Field of Honor tasks",
      med = "Three weekly PvP tasks of the season count toward Legacy Points.", check = { k = "manual", reset = "weekly" } },
    -- [MOB] [SKY] Darkspear Islands battleground reputations
    { id = "pvp_dsi", lane = "PVP", prio = 8, effort = 3, unverified = true, title = "Darkspear Islands rep",
      med = "Theramore Expeditionary Force or Darkspear Raiders, from the new 15v15 battleground.",
      check = { k = "rep", names = { Alliance = "Theramore Expeditionary Force", Horde = "Darkspear Raiders" }, standing = 6 } },
    -- [CC] [SKY]
    { id = "prof_favor", lane = "PROF", prio = 25, effort = 2, title = "Fill Waylaid Crates for Merchant's Favor",
      med = "Waylaid Crates drop everywhere; Favor buys recipes, the Pack Kodo (6,000) and titles from your supply faction.",
      check = { k = "manual" } },
    -- [SKY]
    { id = "prof_secondary", lane = "PROF", prio = 10, effort = 2, title = "Cooking, First Aid and Fishing",
      med = "Secondary professions for buff food, bandages and gold; they don't use a profession slot.",
      check = { k = "manual" } },
}
for _, g in ipairs(MORE) do ns.GOALS[#ns.GOALS + 1] = g end

-- Holy Water example card from Orion's brief, as a Gear/consumable helper.
ns.GOALS[#ns.GOALS + 1] = { id = "gear_water", lane = "GEAR", prio = 12, effort = 1, unverified = true,
    title = "Get 5 Holy Water", med = "Run Stratholme Live or Dead and loot the supply crates.",
    check = { k = "item", id = 13180, name = "Stratholme Holy Water", n = 5 },
    steps = { { t = "Go to Stratholme (north Eastern Plaguelands), either side." },
              { t = "Open every Stratholme Supply Crate; Holy Water is a random crate drop." },
              { t = "Keep 5 in your bags (counted automatically)." } } }

-- Home capital faction per race token.
ns.HOME_FACTION = { Human = 72, Dwarf = 47, NightElf = 69, Gnome = 54,
                    Orc = 76, Tauren = 81, Scourge = 68, Undead = 68, Troll = 530 }

-- Professions: one goal per known primary profession, generated at runtime.
ns.PROFESSIONS = { Alchemy = 1, Blacksmithing = 1, Enchanting = 1, Engineering = 1, Leatherworking = 1,
                   Tailoring = 1, Herbalism = 2, Mining = 2, Skinning = 2 }
ns.PROF_ICON = { Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Enchanting = "Trade_Engraving",
                 Engineering = "Trade_Engineering", Leatherworking = "Trade_LeatherWorking", Tailoring = "Trade_Tailoring",
                 Herbalism = "Trade_Herbalism", Mining = "Trade_Mining", Skinning = "INV_Misc_Pelt_Wolf_01" }
-- Profession cooldowns (Classic spell/item IDs, unverified on Forever).
ns.COOLDOWNS = {
    { id = "cd_mooncloth", prof = "Tailoring", title = "Mooncloth cooldown", spell = 18560, check = { k = "spellcd", spell = 18560 } },
    { id = "cd_arcanite", prof = "Alchemy", title = "Transmute: Arcanite", spell = 17187, check = { k = "spellcd", spell = 17187 } },
    { id = "cd_salt", prof = "Leatherworking", title = "Refined Salt Shaker", item = 15846, check = { k = "itemcd", id = 15846 } },
}
