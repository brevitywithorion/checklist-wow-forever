-- Loads every TOC file with a fake client, opens the board and pushes a sync round trip.
local H = require("spec.helper")

local function obj(name)
    local o = { _shown = false, _w = 760, _h = 430, _name = name }
    return setmetatable(o, { __index = function(t, k)
        if k == "IsShown" then return function() return t._shown end end
        if k == "Show" then return function() t._shown = true if t._OnShow then t._OnShow(t) end end end
        if k == "Hide" then return function() t._shown = false end end
        if k == "SetShown" then return function(_, v) t._shown = v and true or false end end
        if k == "SetScript" then return function(_, ev, fn) t["_" .. ev] = fn end end
        if k == "GetWidth" then return function() return t._w end end
        if k == "GetHeight" then return function() return t._h end end
        if k == "SetSize" then return function(_, w, h) t._w, t._h = w, h end end
        if k == "SetWidth" then return function(_, w) t._w = w end end
        if k == "SetHeight" then return function(_, h) t._h = h end end
        if k == "GetStringHeight" then return function() return 12 end end
        if k == "GetFrameLevel" then return function() return rawget(t, "_level") or 1 end end
        if k == "SetFrameLevel" then return function(_, n) t._level = n end end
        if k == "SetFrameStrata" then return function(_, s) t._strata = s end end
        if k == "Raise" then return function() t._raised = (rawget(t, "_raised") or 0) + 1 end end
        if k == "GetEffectiveScale" then return function() return 1 end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if k == "GetCenter" then return function() return 100, 100 end end
        if k == "GetText" then return function() return t._text or "" end end
        if k == "SetText" then return function(_, s) t._text = s end end
        if k == "CreateFontString" or k == "CreateTexture" then return function() return obj() end end
        return function() end
    end })
end

describe("smoke", function()
    local ns, sent
    setup(function()
        sent = {}
        _G.time = os.time
        _G.CreateFrame = function(_, name) local f = obj(name) if name then _G[name] = f end return f end
        _G.UIParent, _G.Minimap, _G.GameTooltip = obj(), obj(), obj()
        _G.UISpecialFrames, _G.SlashCmdList, _G.StaticPopupDialogs = {}, {}, {}
        _G.StaticPopup_Show = function() end
        _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
        _G.C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return {} end }
        _G.GetUnitName = function() return "Orion Wills" end
        _G.UnitName = function() return "Orion", "Wills" end
        _G.UnitFactionGroup = function() return "Horde" end
        _G.UnitClass = function() return "Warrior", "WARRIOR" end
        _G.UnitRace = function() return "Orc", "Orc" end
        _G.UnitLevel = function() return 60 end
        _G.IsInGuild = function() return true end
        _G.GetNumGuildMembers = function() return 2 end
        _G.GetGuildRosterInfo = function(i) return i == 1 and "Orion Wills" or "Asha Brightvale" end
        _G.GetCursorPosition = function() return 0, 0 end
        _G.IsShiftKeyDown = function() return false end
        _G.GetMoney = function() return 5000000 end
        _G.C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(prefix, msg, channel, target)
                assert.is_true(#msg <= 255)
                sent[#sent + 1] = { msg = msg, channel = channel, target = target }
                return 0
            end,
        }
        ns = H.load({ "Core.lua", "Data.lua", "DataGear.lua", "Logic.lua", "Detect.lua", "Comms.lua", "UI.lua", "Minimap.lua", "Slash.lua" })
        ns.Fire("ADDON_LOADED", "Checklist")
        ns.Fire("PLAYER_LOGIN")
    end)

    it("loads, keys the character by First Surname and opens the board", function()
        assert.is_nil(ns.lastError)
        local char, key = ns.Me()
        assert.equal("Orion Wills", key)
        assert.is_not_nil(char)
        SlashCmdList.CHECKLIST("")
        assert.is_true(ns.frame:IsShown())
        ns.detail.ony_h = 3
        ns.Render()
        assert.is_nil(ns.lastError)
        -- v0.1.1 layering: board is HIGH strata, raised on show, children above its backdrop
        assert.equal("HIGH", ns.frame._strata)
        assert.is_true((rawget(ns.frame, "_raised") or 0) >= 1)
        local col = ns.frame.lanes[1]
        assert.is_true(col:GetFrameLevel() > ns.frame:GetFrameLevel())
        assert.is_true(col.content:GetFrameLevel() > col:GetFrameLevel())
        assert.is_true(col.cards[1]:GetFrameLevel() > col.content:GetFrameLevel())
        assert.is_true(ns.frame.plan:GetFrameLevel() > ns.frame:GetFrameLevel())
        SlashCmdList.CHECKLIST("dump")
        assert.is_not_nil(ChecklistDB.debugDump)
    end)

    it("announces with the full name and serves a board in chunks", function()
        local hello
        for _, m in ipairs(sent) do if m.msg:sub(1, 1) == "H" then hello = m end end
        assert.is_not_nil(hello)
        assert.truthy(hello.msg:find("Orion Wills", 1, true))
        local before = #sent
        ns.HandleMessage("CHKLST", "R\031Orion Wills", "WHISPER", "Asha Brightvale")
        local chunks = {}
        for i = before + 1, #sent do chunks[#chunks + 1] = sent[i] end
        assert.is_true(#chunks >= 1)
        assert.equal("Asha Brightvale", chunks[1].target)
        -- feed our own chunks back as if they came from Asha to test reassembly
        for _, m in ipairs(chunks) do
            local msg = m.msg:gsub("Orion Wills", "Asha Brightvale")
            ns.HandleMessage("CHKLST", msg, "WHISPER", "Asha Brightvale")
        end
        local rec = ChecklistDB.guild["Asha Brightvale"]
        assert.is_not_nil(rec and rec.board)
        assert.equal("WARRIOR", rec.board.class)
        ns.viewing = "Asha Brightvale"
        ns.Render()
        assert.is_nil(ns.lastError)
        ns.viewing = nil
    end)

    it("answers P when private and files suggestions from guildies", function()
        local char = ns.Me()
        SlashCmdList.CHECKLIST("private on")
        assert.is_true(char.private)
        local before = #sent
        ns.HandleMessage("CHKLST", "R\031Orion Wills", "WHISPER", "Asha Brightvale")
        assert.equal("P\031Orion Wills", sent[before + 1].msg)
        ns.HandleMessage("CHKLST", "S\031Orion Wills\031Craft me a Lionheart\031have mats\031GEAR", "WHISPER", "Asha Brightvale")
        ns.HandleMessage("CHKLST", "S\031Orion Wills\031Spam\031\031CUSTOM", "WHISPER", "Random Stranger")
        assert.equal(1, #char.inbox)
        assert.equal("GEAR", char.inbox[1].lane)
        ns.ToggleInbox()
        assert.is_nil(ns.lastError)
        assert.equal("HIGH", ns.inbox._strata)
        assert.is_true(ns.inbox:GetFrameLevel() > ns.frame:GetFrameLevel())
        SlashCmdList.CHECKLIST("private off")
        assert.is_false(char.private)
    end)

    it("opens the card editor prefilled for a built-in card and saves an override", function()
        local char = ns.Me()
        SlashCmdList.CHECKLIST("edit key_dm")
        local p = ns.editor
        assert.is_not_nil(p)
        assert.is_nil(ns.lastError)
        assert.equal("Crescent Key (Dire Maul)", p.titleBox:GetText())
        assert.is_true(p.reset._shown ~= false)
        p.titleBox:SetText("DM key with Bren")
        p.save._OnClick(p.save, "LeftButton")
        assert.equal("DM key with Bren", char.edits.key_dm.title)
        p.reset._OnClick(p.reset, "LeftButton")
        assert.is_nil(char.edits.key_dm)
        ns.ToggleGuildList()
        assert.truthy(ns.guildList.statusText:GetText():find("Prefix CHKLST", 1, true))
    end)

    it("unpins from the editor and the slash command, and reorders with up/down", function()
        local char = ns.Me()
        SlashCmdList.CHECKLIST("edit key_dm")
        assert.equal("Unpin", ns.editor.pinBtn.label:GetText())
        ns.editor.pinBtn._OnClick(ns.editor.pinBtn, "LeftButton")
        assert.is_true(char.hidden.key_dm)
        assert.equal("Pin", ns.editor.pinBtn.label:GetText())
        ns.Render()
        assert.is_nil(ns.lastError)
        assert.is_true(ns.frame.strip._shown)
        SlashCmdList.CHECKLIST("unpin key_dm")
        assert.is_nil(char.hidden.key_dm)
        ns.Render()
        assert.is_false(ns.frame.strip._shown)
        SlashCmdList.CHECKLIST("down hyjal_post")
        assert.equal("hyjal_story", char.order.ATTUNE[1])
        SlashCmdList.CHECKLIST("resetorder")
        assert.is_nil(next(char.order))
        assert.is_nil(char.hidden.key_dm)
        ns.Render()
        assert.is_nil(ns.lastError)
    end)
end)
