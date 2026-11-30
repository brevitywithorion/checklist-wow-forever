local H = require("spec.helper")
local NOW = 1795100000
_G.time = function() return NOW end

local FILES = { "Core.lua", "Data.lua", "DataGear.lua", "Logic.lua" }

local function fresh()
    local ns = H.load(FILES)
    ns.db = { guild = {}, seenQuests = {}, chars = {}, options = {} }
    return ns
end

-- Marks the three Mount Hyjal chains done, hides the "train" card and joins a guild, so the older
-- order tests still check the rest of the list.
local function pastHyjal(state, char)
    for _, q in ipairs({ 93269, 92335, 90647, 92169, 92833 }) do state.quests[q] = true end
    char.hidden.start_train = true
    state.guild = true
end

local function ids(list)
    local out = {}
    for i, c in ipairs(list) do out[i] = c.id end
    return out
end

describe("Next 3 plan", function()
    local ns, state, char, ctx
    before_each(function()
        ns = fresh()
        ns.Probe, state = H.probe()
        char = ns.NewChar()
        ctx = { char = char, faction = "Alliance", class = "WARRIOR", race = "Human", now = NOW }
    end)

    it("puts the Mount Hyjal chains first, in order", function()
        local cards = ns.BuildBoard(ctx)
        assert.same({ "hyjal_post", "hyjal_story", "hyjal_staff" }, ids(ns.NextThree(cards)))
    end)

    it("Hyjal chains tick off from quest flags and the train card follows", function()
        local _, byId = ns.BuildBoard(ctx)
        assert.equal(10, #byId.hyjal_story.goal.steps)
        state.quests[93197] = true
        local _, b2 = ns.BuildBoard(ctx)
        assert.is_true(b2.hyjal_post.goal.steps[1]._done)
        state.quests[93269] = true; state.quests[92335] = true
        state.quests[90647] = true; state.quests[92169] = true; state.quests[92833] = true
        local cards = ns.BuildBoard(ctx)
        assert.same({ "start_train", "ony_a", "key_dm" }, ids(ns.NextThree(cards)))
    end)

    it("starts with the highest priority unblocked goals after Hyjal", function()
        pastHyjal(state, char)
        local cards = ns.BuildBoard(ctx)
        assert.same({ "ony_a", "key_dm", "key_ubrs" }, ids(ns.NextThree(cards)))
    end)

    it("checks guild membership and per-faction rep names", function()
        local _, byId = ns.BuildBoard(ctx)
        assert.equal(ns.TODO, byId.start_guild.state)
        state.guild = true
        state.reps["Theramore Expeditionary Force"] = { 6, 0, 1 }
        local _, b2 = ns.BuildBoard(ctx)
        assert.equal(ns.DONE, b2.start_guild.state)
        assert.equal(ns.DONE, b2.pvp_dsi.state)
    end)

    it("never shows the other faction's chain", function()
        local _, byId = ns.BuildBoard(ctx)
        assert.is_nil(byId.ony_h)
        assert.is_not_nil(byId.ony_a)
    end)

    it("keeps blocked goals out until the prerequisite is done", function()
        local _, byId = ns.BuildBoard(ctx)
        assert.equal("Crescent Key (Dire Maul)", byId.wk_indemand.blocked)
        pastHyjal(state, char)
        state.items[18249] = 1                     -- Crescent Key in bags
        local cards = ns.BuildBoard(ctx)
        assert.same({ "ony_a", "key_ubrs", "wk_indemand" }, ids(ns.NextThree(cards)))
    end)

    it("puts a pinned card first", function()
        pastHyjal(state, char)
        ns.TogglePin(char, "rep_tm", NOW)
        local cards = ns.BuildBoard(ctx)
        assert.same({ "rep_tm", "ony_a", "key_dm" }, ids(ns.NextThree(cards)))
    end)

    it("drops done and hidden cards", function()
        pastHyjal(state, char)
        state.items[16309] = 1                     -- Drakefire Amulet
        char.hidden.key_dm = true
        local cards = ns.BuildBoard(ctx)
        assert.same({ "key_ubrs", "rep_home", "gear_mount" }, ids(ns.NextThree(cards)))
    end)

    it("shows chain progress from quest flags", function()
        state.quests[4182], state.quests[4183] = true, true
        local _, byId = ns.BuildBoard(ctx)
        assert.equal(ns.DOING, byId.ony_a.state)
        assert.equal("2/16", byId.ony_a.text)
    end)

    it("builds a per-spec BiS gear goal with item IDs", function()
        char.spec = "fury"
        state.items[12640] = 1                     -- Lionheart Helm
        local _, byId = ns.BuildBoard(ctx)
        local g = byId.gear_bis
        assert.truthy(g.goal.title:find("Fury"))
        assert.equal(12640, g.goal.steps[1].i)
        assert.equal(ns.DOING, g.state)
    end)

    it("resets weekly manual ticks", function()
        ns.ToggleManual(char, "wk_prep", NOW - 5 * 86400)   -- before this week's reset (4 days ago)
        local _, byId = ns.BuildBoard(ctx)
        assert.equal(ns.TODO, byId.wk_prep.state)
        ns.ToggleManual(char, "wk_prep") ns.ToggleManual(char, "wk_prep", NOW - 3600)
        _, byId = ns.BuildBoard(ctx)
        assert.equal(ns.DONE, byId.wk_prep.state)
    end)
end)

describe("private toggle", function()
    it("is per character and defaults to public", function()
        local ns = fresh()
        local a, b = ns.NewChar(), ns.NewChar()
        assert.is_true(ns.CanShare(a))
        ns.SetPrivate(a, true)
        assert.is_false(ns.CanShare(a))
        assert.is_true(ns.CanShare(b))
        ns.SetPrivate(a, false)
        assert.is_true(ns.CanShare(a))
    end)
end)

describe("suggestion inbox", function()
    local ns, char
    before_each(function()
        ns = fresh()
        ns.Probe = H.probe()
        char = ns.NewChar()
    end)

    it("lands in the inbox, not on the board", function()
        local s = assert(ns.AddSuggestion(char, "Asha Brightvale", "Farm Thorium for me", "need 20", "CUSTOM", NOW))
        assert.equal(1, #char.inbox)
        assert.equal(0, #char.custom)
        assert.equal("Asha Brightvale", s.from)
    end)

    it("rejects duplicates and bad senders", function()
        assert.truthy(ns.AddSuggestion(char, "Asha Brightvale", "Run Strat", "", nil, NOW))
        local ok, err = ns.AddSuggestion(char, "Asha Brightvale", "run strat", "", nil, NOW)
        assert.is_nil(ok) assert.equal("duplicate", err)
        ok, err = ns.AddSuggestion(char, "", "x", "", nil, NOW)
        assert.is_nil(ok) assert.equal("bad sender", err)
    end)

    it("accept adds a custom card with its sender; decline just removes", function()
        local s1 = ns.AddSuggestion(char, "Asha Brightvale", "Run Strat", "dead side", nil, NOW)
        local s2 = ns.AddSuggestion(char, "Thalen Brightvale", "Get Seal", "", nil, NOW)
        local card = assert(ns.AcceptSuggestion(char, s1.id))
        assert.equal("Run Strat", card.title)
        assert.equal("Asha Brightvale", card.from)
        assert.equal(1, #char.inbox)
        assert.truthy(ns.DeclineSuggestion(char, s2.id))
        assert.equal(0, #char.inbox)
        assert.equal(1, #char.custom)
        local _, byId = ns.BuildBoard({ char = char, faction = "Horde", class = "MAGE", now = NOW })
        assert.equal("CUSTOM", byId[card.id].lane)
        assert.equal("Asha Brightvale", byId[card.id].goal.from)
    end)
end)

describe("board encoding", function()
    it("round-trips states and strips separators from custom titles", function()
        local ns = fresh()
        local state
        ns.Probe, state = H.probe()
        state.quests[4182] = true
        local char = ns.NewChar()
        ns.AddCustom(char, "Buy: mats, ~lots^", "")
        local cards = ns.BuildBoard({ char = char, faction = "Alliance", class = "PRIEST", race = "Dwarf", now = NOW })
        local str = ns.EncodeBoard(cards, { class = "PRIEST", spec = "holy", level = 60 })
        assert.is_true(#str < 2000)
        local b = assert(ns.DecodeBoard(str))
        assert.equal("PRIEST", b.class)
        assert.equal(60, b.level)
        assert.equal(1, b.states.ony_a.s)
        assert.equal(6, b.states.ony_a.p)
        assert.equal("Buy mats lots", b.custom[1].title)
        assert.is_nil(ns.DecodeBoard("v2;x;y;1^a:1^"))
        assert.is_nil(ns.DecodeBoard("garbage"))
    end)
end)

describe("Forever names", function()
    it("keeps both parts of First Surname", function()
        local ns = fresh()
        assert.equal("Asha Brightvale", ns.PlayerName("Asha Brightvale-Area52", { "Area52" }))
        assert.equal("Asha Bright-Vale", ns.PlayerName("Asha Bright-Vale", { "Area52" }))
        assert.equal("Maela", ns.PlayerName("Maela", {}))
        assert.is_true(ns.IsFullName("Asha Brightvale"))
        assert.is_false(ns.IsFullName("Asha"))
    end)

    it("builds my name from UnitName's (first, surname) when GetUnitName is short", function()
        local ns = fresh()
        _G.GetUnitName = function() return "Orion" end
        _G.UnitName = function() return "Orion", "Wills" end
        local name, full = ns.MyName()
        assert.equal("Orion Wills", name)
        assert.is_true(full)
        _G.GetUnitName, _G.UnitName = nil, nil
    end)
end)

describe("Editing cards", function()
    local ns, state, char, ctx
    before_each(function()
        ns = fresh()
        ns.Probe, state = H.probe()
        char = ns.NewChar()
        ctx = { char = char, faction = "Alliance", class = "WARRIOR", race = "Human", now = NOW }
    end)

    it("saves a built-in edit as a per-character override and keeps auto-detection", function()
        local _, byId = ns.BuildBoard(ctx)
        local default = byId.ony_a.goal.title
        assert.is_not_nil(ns.EditCard(char, byId.ony_a.goal, { title = "Ony with the guild", note = "Thursday", lane = "WEEKLY" }, NOW))
        local _, b2 = ns.BuildBoard(ctx)
        assert.equal("Ony with the guild", b2.ony_a.goal.title)
        assert.equal("Thursday", b2.ony_a.goal.med)
        assert.equal("WEEKLY", b2.ony_a.goal.lane)
        assert.is_true(b2.ony_a.goal.edited)
        for _, g in ipairs(ns.GOALS) do if g.id == "ony_a" then assert.equal(default, g.title) end end
        state.items[16309] = 1                     -- Drakefire Amulet: still auto-ticks
        local _, b3 = ns.BuildBoard(ctx)
        assert.equal(ns.DONE, b3.ony_a.state)
        -- edit again from the edited copy, changing only the note; title override stays
        ns.EditCard(char, b3.ony_a.goal, { note = "Friday" }, NOW)
        assert.equal("Ony with the guild", char.edits.ony_a.title)
        assert.equal("Friday", char.edits.ony_a.note)
    end)

    it("ticks done from the editor and resets to default", function()
        local _, byId = ns.BuildBoard(ctx)
        ns.EditCard(char, byId.rep_tm.goal, { title = "Timbermaw for the cape", done = true }, NOW)
        local _, b2 = ns.BuildBoard(ctx)
        assert.equal(ns.DONE, b2.rep_tm.state)
        assert.is_true(ns.ResetCard(char, "rep_tm"))
        local _, b3 = ns.BuildBoard(ctx)
        assert.is_nil(b3.rep_tm.goal.edited)
        assert.are_not.equal(ns.DONE, b3.rep_tm.state)
        assert.is_nil(char.edits.rep_tm)
    end)

    it("stores nothing when the edit matches the default", function()
        local _, byId = ns.BuildBoard(ctx)
        local g = byId.key_dm.goal
        ns.EditCard(char, g, { title = g.title, note = g.med or "", lane = g.lane }, NOW)
        assert.is_nil(char.edits.key_dm)
    end)

    it("edits custom cards and accepted suggestions in place", function()
        local card = ns.AddCustom(char, "Farm herbs", "")
        local s = ns.AddSuggestion(char, "Asha Brightvale", "Craft me a Lionheart", "have mats", "GEAR", NOW)
        local accepted = ns.AcceptSuggestion(char, s.id)
        local _, byId = ns.BuildBoard(ctx)
        ns.EditCard(char, byId[card.id].goal, { title = "Farm Black Lotus", note = "Winterspring", lane = "PROF" }, NOW)
        ns.EditCard(char, byId[accepted.id].goal, { title = "Lionheart Helm", done = true }, NOW)
        local _, b2 = ns.BuildBoard(ctx)
        assert.equal("Farm Black Lotus", b2[card.id].goal.title)
        assert.equal("PROF", b2[card.id].goal.lane)
        assert.equal("Lionheart Helm", b2[accepted.id].goal.title)
        assert.equal(ns.DONE, b2[accepted.id].state)
        assert.is_nil(next(char.edits))
        local _, err = ns.EditCard(char, b2[card.id].goal, { title = "  " }, NOW)
        assert.equal("empty title", err)
    end)
end)

local function laneIds(ns, ctx, lane)
    local cards = ns.BuildBoard(ctx)
    local list = {}
    for _, c in ipairs(cards) do
        if c.lane == lane then list[#list + 1] = c end
    end
    ns.SortCards(ctx.char, lane, list)
    return ids(list)
end

describe("unpin and order", function()
    local ns, state, char, ctx
    before_each(function()
        ns = fresh()
        ns.Probe, state = H.probe()
        char = ns.NewChar()
        ctx = { char = char, faction = "Alliance", class = "WARRIOR", race = "Human", now = NOW }
    end)

    it("tucks a card without dropping it or its progress, and stays off the guild packet", function()
        state.items[16309] = 1
        local before = ns.EncodeBoard(ns.BuildBoard(ctx), { class = "WARRIOR", spec = "", level = 60 })
        assert.is_true(ns.SetUnpinned(char, "ony_a", true))
        assert.is_true(ns.IsUnpinned(char, "ony_a"))
        local cards, byId = ns.BuildBoard(ctx)
        assert.equal(ns.DONE, byId.ony_a.state)
        assert.is_true(byId.ony_a.hidden)
        assert.is_not_nil(byId.ony_a.goal)
        local plan = ids(ns.NextThree(cards))
        for _, id in ipairs(plan) do assert.not_equal("ony_a", id) end
        local after = ns.EncodeBoard(ns.BuildBoard(ctx), { class = "WARRIOR", spec = "", level = 60 })
        assert.equal(before, after)
        assert.is_false(ns.ToggleUnpinned(char, "ony_a"))
        assert.is_nil(char.hidden.ony_a)
        local other = ns.NewChar()
        assert.is_false(ns.IsUnpinned(other, "ony_a"))
    end)

    local function attune(ns2, ctx2)
        local lane = {}
        for _, c in ipairs(ns2.BuildBoard(ctx2)) do
            if c.lane == "ATTUNE" then lane[#lane + 1] = c end
        end
        return lane
    end

    it("keeps a tucked card's slot when the cards around it move", function()
        local before = laneIds(ns, ctx, "ATTUNE")
        assert.equal("hyjal_post", before[1])
        assert.equal("hyjal_story", before[2])
        assert.equal("hyjal_staff", before[3])
        ns.SetUnpinned(char, "hyjal_story", true)
        assert.truthy(ns.MoveCard(char, "ATTUNE", attune(ns, ctx), "hyjal_post", 1, false))
        local order = char.order.ATTUNE
        assert.equal("hyjal_staff", order[1])
        assert.equal("hyjal_story", order[2])
        assert.equal("hyjal_post", order[3])
        assert.is_nil(ns.MoveCard(char, "ATTUNE", attune(ns, ctx), "hyjal_story", 1, false))
        assert.is_true(ns.ResetOrder(char))
        assert.is_nil(next(char.order))
        assert.is_true(ns.IsUnpinned(char, "hyjal_story"))
        local _, byId = ns.BuildBoard(ctx)
        assert.is_true(byId.hyjal_story.hidden)
        assert.not_equal(ns.DONE, byId.hyjal_story.state)
        assert.equal("hyjal_post", laneIds(ns, ctx, "ATTUNE")[1])
        assert.is_nil(ns.MoveCard(char, "ATTUNE", attune(ns, ctx), "hyjal_post", -1, false))
    end)

    it("reorders a custom card among built-in cards", function()
        local custom = assert(ns.AddCustom(char, "Bring oils", "", nil, "ATTUNE"))
        assert.truthy(ns.PlaceCard(char, "ATTUNE", attune(ns, ctx), custom.id, 1, false))
        assert.equal(custom.id, laneIds(ns, ctx, "ATTUNE")[1])
        ns.SetUnpinned(char, "hyjal_post", true)
        assert.is_true(ns.ResetOrder(char))
        assert.is_true(ns.IsUnpinned(char, "hyjal_post"))
        local restored = laneIds(ns, ctx, "ATTUNE")
        assert.equal("hyjal_post", restored[1])
        local at
        for i, id in ipairs(restored) do if id == custom.id then at = i end end
        assert.is_true(at ~= nil and at > 1)
    end)

    it("drops junk from a saved order and forgets a deleted custom card", function()
        local c = ns.FixChar({ order = { ATTUNE = { "ony_a", "ony_a", 4, "nope!", "hyjal_post" }, GEAR = "x", CUSTOM = { "c1" } } })
        assert.same({ "ony_a", "hyjal_post" }, c.order.ATTUNE)
        assert.is_nil(c.order.GEAR)
        assert.same({ "c1" }, c.order.CUSTOM)
        c.seq = 5
        local card = assert(ns.AddCustom(c, "Temp", ""))
        assert.not_equal("c1", card.id)
        c.order.CUSTOM = { card.id, "c1" }
        c.hidden[card.id] = true
        assert.is_true(ns.RemoveCustom(c, card.id))
        assert.is_nil(c.hidden[card.id])
        assert.same({ "c1" }, c.order.CUSTOM)
    end)
end)
