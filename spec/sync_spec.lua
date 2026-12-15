-- v0.1.3 sync: debug output, status, sender names, guild checks, byte limit, throttling.
local H = require("spec.helper")

local function setup()
    local env = { sent = {}, prints = {}, codes = {}, inGuild = true, now = 1795100000, timers = {} }
    _G.time = function() return env.now end
    _G.GetServerTime = nil
    _G.CreateFrame = nil
    _G.SlashCmdList = {} -- the game provides this global; the addon no longer creates it
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) env.prints[#env.prints + 1] = s end }
    -- timers run when the test calls env.run(), so retries can be stepped through
    _G.C_Timer = { After = function(_, fn) env.timers[#env.timers + 1] = fn end, NewTicker = function() return {} end }
    function env.run()
        for _ = 1, 50 do
            local list = env.timers
            if #list == 0 then return end
            env.timers = {}
            for _, fn in ipairs(list) do fn() end
        end
    end
    _G.GetUnitName = function() return "Orion Wills" end
    _G.UnitName = function() return "Orion", "Wills" end
    _G.UnitFactionGroup = function() return "Horde" end
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    _G.UnitRace = function() return "Orc", "Orc" end
    _G.UnitLevel = function() return 60 end
    _G.GetRealmName = function() return "Ashfall" end
    _G.GetNormalizedRealmName = function() return "Ashfall" end
    _G.IsInGuild = function() return env.inGuild end
    _G.GetNumGuildMembers = function() return 3 end
    _G.GetGuildRosterInfo = function(i) return ({ "Orion Wills", "Asha Brightvale-Camelot", "Bren Holt" })[i] end
    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return env.regResult end,
        SendAddonMessage = function(prefix, msg, channel, target)
            assert.is_true(#msg <= 255)
            local code = table.remove(env.codes, 1) or 0
            env.sent[#env.sent + 1] = { msg = msg, channel = channel, target = target, code = code }
            return code
        end,
    }
    env.regResult = 0
    local ns = H.load({ "Core.lua", "Data.lua", "DataGear.lua", "Logic.lua", "Detect.lua", "Comms.lua", "Slash.lua" })
    ns.Refresh = function() end
    ns.ToggleWindow = function() end
    ns.Fire("ADDON_LOADED", "Checklist")
    env.ns = ns
    function env.printed(pat)
        for _, s in ipairs(env.prints) do if s:find(pat, 1, true) then return true end end
        return false
    end
    function env.ok() local out = {} for _, m in ipairs(env.sent) do if m.code == 0 then out[#out + 1] = m end end return out end
    return env
end

describe("sync debug and status", function()
    local env, ns
    before_each(function() env = setup() ns = env.ns end)

    it("reads numeric prefix results correctly", function()
        env.regResult = 2
        assert.is_false(ns.RegisterPrefix())
        env.regResult = 1
        assert.is_true(ns.RegisterPrefix())
        env.regResult = true
        assert.is_true(ns.RegisterPrefix())
        env.regResult = 0
        assert.is_true(ns.RegisterPrefix())
    end)

    it("/checklist debug toggles a saved per-account option and prints sends and receives", function()
        SlashCmdList.CHECKLIST("debug")
        assert.is_true(ChecklistDB.options.debug)
        ns.Fire("PLAYER_LOGIN")
        assert.is_true(env.printed("[Checklist sync] prefix CHKLST registered: ok"))
        env.run()
        assert.is_true(env.printed("[Checklist sync] sent H to GUILD"))
        ns.HandleMessage("CHKLST", "B\031Bren Holt\031abc\0312\0313\031xx", "WHISPER", "Bren Holt")
        assert.is_true(env.printed("[Checklist sync] got B 2/3 from Bren Holt"))
        SlashCmdList.CHECKLIST("debug")
        assert.is_false(ChecklistDB.options.debug)
        local n = #env.prints
        ns.HandleMessage("CHKLST", "H\0310.1.3\031Bren Holt\031-\0311", "GUILD", "Bren Holt")
        assert.equal(n, #env.prints)
    end)

    it("retries throttled and restricted sends and prints the reason", function()
        ns.db.options.debug = true
        env.codes = { 8, 11, 0 }
        ns.Send({ "R", "Bren Holt" }, "WHISPER", "Bren Holt")
        env.run()
        assert.equal(3, #env.sent)
        assert.equal(1, #env.ok())
        assert.is_true(env.printed("send failed R to Bren Holt: throttled (channel) (will retry)"))
        assert.is_true(env.printed("restricted"))
        assert.equal("restricted (combat, encounter or map)", ns.sync.lastFail.reason)
    end)

    it("never uses GUILD outside a guild", function()
        env.inGuild = false
        ns.Hello()
        local ok, why = ns.Send({ "H", "x" }, "GUILD")
        env.run()
        assert.is_false(ok)
        assert.equal("not in a guild", why)
        assert.equal(0, #env.sent)
    end)

    it("refuses messages over the byte limit and chunks on character boundaries", function()
        local ok, why = ns.Send({ "S", string.rep("a", 300) }, "WHISPER", "Bren Holt")
        assert.is_false(ok)
        assert.equal("too long", why)
        local s = string.rep("é", 200)          -- 2 bytes each
        local parts = ns.ChunkUtf8(s, 171)
        assert.equal(s, table.concat(parts))
        for _, p in ipairs(parts) do
            assert.is_true(#p <= 171)
            assert.is_true(p:byte(1) == 0xC3)   -- every chunk starts on a whole character
        end
    end)

    it("accepts a guildie arriving as First Surname-Realm and whispers back to that name", function()
        ns.HandleMessage("CHKLST", "H\0310.1.3\031Asha Brightvale\031h1\0310", "GUILD", "Asha Brightvale-Camelot")
        env.run()
        local req
        for _, m in ipairs(env.sent) do if m.msg:sub(1, 1) == "R" then req = m end end
        assert.is_not_nil(req)
        assert.equal("Asha Brightvale-Camelot", req.target)
        -- a two-part board from the same sender
        ns.HandleMessage("CHKLST", "B\031Asha Brightvale\031h1\0311\0312\031v1;WARRIOR;fury;60^ony_h:0", "WHISPER", "Asha Brightvale-Camelot")
        assert.equal(1, (function() local n = 0 for _ in pairs(ns._partial) do n = n + 1 end return n end)())
        ns.HandleMessage("CHKLST", "B\031Asha Brightvale\031h1\0312\0312\031,key_dm:1^", "WHISPER", "Asha Brightvale-Camelot")
        local rec = ChecklistDB.guild["Asha Brightvale"]
        assert.is_not_nil(rec and rec.board)
        assert.equal("0.1.3", rec.version)
        assert.equal("Asha Brightvale-Camelot", rec.reply)
        -- a stranger can't claim her name
        ns.HandleMessage("CHKLST", "H\0310.1.3\031Asha Brightvale\031h2\0310", "GUILD", "Someone Else")
        assert.equal("h1", ChecklistDB.guild["Asha Brightvale"].hash)
        -- suggestions from the realm-suffixed roster name are accepted
        ns.HandleMessage("CHKLST", "S\031Orion Wills\031Help with Ony\031\031CUSTOM", "WHISPER", "Asha Brightvale-Camelot")
        assert.equal(1, #ns.Me().inbox)
    end)

    it("status shows prefix, hello, last message, guildies and partial boards; stale partials expire", function()
        ns.Fire("PLAYER_LOGIN")
        env.run()
        ns.HandleMessage("CHKLST", "H\0310.1.2\031Bren Holt\031-\0311", "GUILD", "Bren Holt")
        ns.HandleMessage("CHKLST", "B\031Cara Moss\031zz\0311\0313\031abc", "WHISPER", "Cara Moss")
        env.now = env.now + 30
        local text = table.concat(ns.SyncStatusLines(), "\n")
        assert.truthy(text:find("Prefix CHKLST: registered", 1, true))
        assert.truthy(text:find("last hello sent: 30s ago", 1, true))
        assert.truthy(text:find("Last received: B 1/3 from Cara Moss", 1, true))
        assert.truthy(text:find("Bren Holt  v0.1.2  private", 1, true))
        assert.truthy(text:find("partial board from Cara Moss: 1/3", 1, true))
        SlashCmdList.CHECKLIST("status")
        assert.is_true(env.printed("Guildies seen:"))
        env.now = env.now + 200
        ns.HandleMessage("CHKLST", "H\0310.1.3\031Bren Holt\031-\0311", "GUILD", "Bren Holt")
        assert.is_nil(next(ns._partial))
    end)

    it("leaves unpin and card order out of the guild board payload", function()
        local char = ns.Me()
        local function lane(key)
            local list = {}
            for _, c in ipairs(ns.BuildBoard(ns.MyContext())) do
                if c.lane == key then list[#list + 1] = c end
            end
            return list
        end
        local base, baseHash = ns.MyShare()
        assert.is_true(ns.SetUnpinned(char, "hyjal_post", true))
        assert.truthy(ns.PlaceCard(char, "ATTUNE", lane("ATTUNE"), "hyjal_staff", 1, false))
        local same, sameHash = ns.MyShare()
        assert.equal(base, same)
        assert.equal(baseHash, sameHash)
        assert.is_false(ns.SetUnpinned(char, "hyjal_post", false))
        assert.equal(base, ns.MyShare())

        local custom = assert(ns.AddCustom(char, "Bring oils", "", nil, "ATTUNE"))
        local withCustom = ns.MyShare()
        assert.not_equal(base, withCustom)
        assert.truthy(ns.PlaceCard(char, "ATTUNE", lane("ATTUNE"), custom.id, 1, false))
        assert.is_true(ns.SetUnpinned(char, custom.id, true))
        local afterReorder = ns.MyShare()
        assert.equal(withCustom, afterReorder)
        assert.is_nil(afterReorder:find("hidden", 1, true))
        assert.is_true(char.hidden[custom.id])
        assert.equal(custom.id, char.order.ATTUNE[1])

        local from = #env.sent + 1
        ns.HandleMessage("CHKLST", "R\031Orion Wills", "WHISPER", "Asha Brightvale")
        env.run()
        local parts = {}
        for i = from, #env.sent do
            local kind, idx, data = env.sent[i].msg:match("^([A-Z])\031[^\031]*\031[^\031]*\031(%d+)\031%d+\031(.*)$")
            if kind == "B" then parts[tonumber(idx)] = data end
        end
        local wire = table.concat(parts)
        assert.equal(withCustom, wire)
        assert.is_nil(wire:find("hidden", 1, true))
        local decoded = assert(ns.DecodeBoard(wire))
        assert.is_nil(decoded.hidden)
        assert.is_nil(decoded.order)
        assert.is_not_nil(decoded.states.hyjal_post)
    end)
end)
