-- /checklist and /ckl
local _, ns = ...

local HELP = {
    "/checklist - open or close the board",
    "/checklist private on|off - this character's board (guild sees public boards)",
    "/checklist guild - guild boards   /checklist view First Surname - open one",
    "/checklist inbox - suggestions from guildies",
    "/checklist add Title // note - custom card",
    "/checklist suggest First Surname: Title // note - suggest a card to a guildie",
    "/checklist spec <spec> - gear lane spec (e.g. fury, holy, feral-tank)",
    "/checklist honor <amount> - honor target for the PvP lane",
    "/checklist pin <cardId> - pin to Next 3",
    "/checklist unpin <cardId> - tuck a card into the Unpinned strip (again to pin it back)",
    "/checklist up <cardId> | down <cardId> - move a card within its lane",
    "/checklist resetorder - default card order, unpinned cards stay unpinned",
    "/checklist future - show/hide MC and BWL cards",
    "/checklist dump - debug: check every unverified ID, list factions/currencies/lockouts",
    "/checklist probe quest <id> | item <id> - check one ID",
    "/checklist minimap - show/hide the minimap button   /checklist reset - reset window",
    "/checklist sync - announce to the guild now",
    "/checklist status - guild sync status   /checklist debug - print every sync message (on/off)",
    "/checklist edit <cardId> - edit a card (or right-click a card > Edit card)",
}

local function Dump()
    local out = {}
    local function add(line) out[#out + 1] = line ns.Print(line) end
    local P = ns.Probe
    local name, full = ns.MyName()
    add("name=" .. tostring(name) .. " full=" .. tostring(full))
    local ok, a, b = pcall(UnitName, "player")
    add("UnitName -> " .. tostring(a) .. " / " .. tostring(b))
    ok, a, b = pcall(UnitFullName, "player")
    add("UnitFullName -> " .. tostring(a) .. " / " .. tostring(b))
    add("GetUnitName -> " .. tostring(select(2, pcall(GetUnitName, "player", true))))
    add("realm -> " .. tostring(select(2, pcall(GetRealmName))) .. " | normalized " .. tostring(select(2, pcall(GetNormalizedRealmName))))
    add("RegionalUniqueNamesEnabled -> " .. tostring(select(2, pcall(RegionalUniqueNamesEnabled))))
    add("prefix " .. ns.PREFIX .. " registered=" .. tostring(ns.prefixOk))
    add("-- unverified goals")
    for _, g in ipairs(ns.GOALS) do
        if g.unverified then
            local c = g.check or {}
            local res
            if c.k == "item" then res = "count=" .. tostring(P.ItemCount(c.id or c.name))
            elseif c.k == "rep" then res = "rep=" .. tostring((P.Rep(c.id, c.name)))
            elseif c.k == "quest" then res = "done=" .. tostring(P.QuestDone(c.id)) end
            local steps = {}
            for _, s in ipairs(g.steps or {}) do
                if s.q then steps[#steps + 1] = s.q .. (P.QuestDone(s.q) and "+" or "-") end
            end
            add(g.id .. " [" .. tostring(c.k) .. " " .. tostring(c.id or c.name or "") .. "] " .. tostring(res or "") ..
                (#steps > 0 and (" quests " .. table.concat(steps, " ")) or ""))
        end
    end
    add("-- factions (name = id standing)")
    for _, f in ipairs(P.ScanFactions()) do
        add(tostring(ns.Plain(f.name)) .. " = " .. tostring(ns.Plain(f.factionID)) .. " " .. tostring(ns.Plain(f.reaction)))
    end
    add("-- currencies")
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize then
        local n = select(2, pcall(C_CurrencyInfo.GetCurrencyListSize)) or 0
        for i = 1, math.min(tonumber(n) or 0, 100) do
            local okI, info = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
            if okI and type(info) == "table" and not info.isHeader then
                local okL, link = pcall(C_CurrencyInfo.GetCurrencyListLink, i)
                local id = okL and link and select(2, pcall(C_CurrencyInfo.GetCurrencyIDFromLink, link))
                add(tostring(info.name) .. " = " .. tostring(id) .. " qty " .. tostring(info.quantity))
            end
        end
    end
    add("-- saved instances")
    for _, s in ipairs(P.ScanSaved()) do add(s.name .. " reset " .. ns.FormatTime(s.reset)) end
    add("-- skills")
    for k, v in pairs(P.Skills()) do add(k .. " " .. v) end
    add("-- quests seen turned in this install")
    for id, q in pairs(ns.db.seenQuests) do add(id .. " " .. tostring(q.title)) end
    ns.db.debugDump = { ts = ns.Now(), version = ns.VERSION, lines = out }
    ns.Print("Saved to ChecklistDB.debugDump. /reload, then send WTF/Account/<acct>/SavedVariables/Checklist.lua.")
end

function ns.Slash(msg)
    msg = ns.Trim(msg or "")
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = (cmd or ""):lower()
    local char = ns.Me()
    if cmd == "" or cmd == "show" or cmd == "toggle" then
        ns.ToggleWindow(cmd == "show" or nil)
    elseif cmd == "hide" then
        if ns.frame then ns.frame:Hide() end
    elseif cmd == "private" then
        if not char then return ns.Print("Character name not ready yet.") end
        local arg = rest:lower()
        local on = (arg == "on") or (arg ~= "off" and not char.private)
        ns.SetPrivate(char, on)
        ns.Print(on and "This character's board is private." or "This character's board is public.")
        ns.Hello()
        ns.Refresh()
    elseif cmd == "guild" then
        ns.ToggleWindow(true) ns.ToggleGuildList()
    elseif cmd == "view" then
        local name = ns.PlayerName(rest)
        if not name or not ns.db.guild[name] then return ns.Print("No board stored for " .. tostring(rest) .. ". Try /checklist guild.") end
        ns.viewing = name
        ns.ToggleWindow(true) ns.Render()
    elseif cmd == "inbox" then
        ns.ToggleWindow(true) ns.ToggleInbox()
    elseif cmd == "add" then
        if not char then return end
        local title, note = rest:match("^(.-)%s*//%s*(.*)$")
        local card, err = ns.AddCustom(char, title or rest, note or "")
        ns.Print(card and ("Added: " .. card.title) or ("Not added: " .. tostring(err)))
        ns.Refresh()
    elseif cmd == "suggest" then
        local target, text = rest:match("^(.-)%s*:%s*(.+)$")
        if not target then return ns.Print("Use: /checklist suggest First Surname: Title // note") end
        local title, note = text:match("^(.-)%s*//%s*(.*)$")
        local ok, err = ns.SendSuggestion(target, title or text, note or "", "CUSTOM")
        ns.Print(ok and ("Suggestion sent to " .. target) or ("Not sent: " .. tostring(err)))
    elseif cmd == "spec" then
        if not char then return end
        local ctx = ns.MyContext()
        local spec = rest:lower():gsub("%s+", "-")
        if ns.GEAR[(ctx.class or ""):lower() .. "-" .. spec] then
            char.spec = spec
            ns.Print("Gear lane spec: " .. spec)
            ns.Refresh()
        else
            ns.Print("Specs for your class: " .. table.concat(ns.GEAR_SPECS[ctx.class or ""] or {}, ", "))
        end
    elseif cmd == "honor" then
        local n = tonumber(rest)
        if not char or not n or n < 0 then return ns.Print("Use: /checklist honor 12000") end
        char.honorTarget = math.floor(n)
        ns.Print("Honor target: " .. char.honorTarget)
        ns.Refresh()
    elseif cmd == "pin" then
        if not char or rest == "" then return end
        ns.Print(ns.TogglePin(char, rest) and ("Pinned " .. rest .. " to Next 3") or ("Unpinned " .. rest .. " from Next 3"))
        ns.Refresh()
    elseif cmd == "unpin" then
        if not char or rest == "" then return ns.Print("Use: /checklist unpin <cardId>") end
        local ctx = ns.MyContext()
        local _, byId = ns.BuildBoard(ctx)
        if not byId[rest] then return ns.Print("No card " .. tostring(rest) .. ". Right-click a card > Show ID to find one.") end
        local unpinned = ns.ToggleUnpinned(char, rest)
        ns.Print(unpinned and ("Unpinned " .. rest .. ". It is in the Unpinned strip; progress is unchanged.")
            or ("Pinned " .. rest .. " back onto the board."))
        ns.Refresh()
    elseif cmd == "up" or cmd == "down" then
        if not char or rest == "" then return ns.Print("Use: /checklist " .. cmd .. " <cardId>") end
        local _, byId = ns.BuildBoard(ns.MyContext())
        local card = byId[rest]
        if not card then return ns.Print("No card " .. tostring(rest) .. ". Right-click a card > Show ID to find one.") end
        ns.ToggleWindow(true)
        ns.NudgeCard(card, cmd == "up" and -1 or 1)
    elseif cmd == "resetorder" then
        if not char then return end
        ns.ResetOrder(char)
        ns.Print("Card order reset. Unpinned cards stay unpinned.")
        ns.Refresh()
    elseif cmd == "future" then
        ns.db.options.showFuture = not ns.db.options.showFuture
        ns.Refresh()
    elseif cmd == "dump" then
        Dump()
    elseif cmd == "probe" then
        local kind, id = rest:match("^(%a+)%s+(%d+)$")
        id = tonumber(id)
        if kind == "quest" and id then
            ns.Print("quest " .. id .. " done=" .. tostring(ns.Probe.QuestDone(id)) .. " title=" .. tostring(ns.Probe.QuestTitle(id)))
        elseif kind == "item" and id then
            ns.Print("item " .. id .. " count=" .. ns.Probe.ItemCount(id) .. " owned/equipped=" .. tostring(ns.Probe.HasItem(id)))
        else
            ns.Print("Use: /checklist probe quest 4182  or  /checklist probe item 16309")
        end
    elseif cmd == "minimap" then
        ns.db.options.hideMinimap = not ns.db.options.hideMinimap
        if ns.minimapButton then ns.minimapButton:SetShown(not ns.db.options.hideMinimap) end
    elseif cmd == "reset" then
        ns.ResetFrame()
    elseif cmd == "sync" then
        ns.Hello()
        ns.Print("Announced to the guild.")
    elseif cmd == "debug" then
        local arg = rest:lower()
        local on = (arg == "on") or (arg ~= "off" and not ns.db.options.debug)
        ns.db.options.debug = on
        ns.Print("Sync debug " .. (on and "on: every addon message is printed as [Checklist sync]." or "off."))
        if on then ns.SyncDebug("prefix " .. ns.PREFIX .. " registered: " .. tostring(ns.sync.prefixResult or ns.prefixOk)) end
    elseif cmd == "status" then
        for _, line in ipairs(ns.SyncStatusLines()) do ns.Print(line) end
    elseif cmd == "edit" then
        if not char then return end
        local ctx = ns.MyContext()
        local _, byId = ns.BuildBoard(ctx)
        local card = byId[rest]
        if not card then return ns.Print("No card " .. tostring(rest) .. ". Right-click a card > Show ID to find one.") end
        ns.ToggleWindow(true)
        ns.OpenEditor(card)
    else
        for _, line in ipairs(HELP) do ns.Print(line) end
    end
end

SLASH_CHECKLIST1 = "/checklist"
SLASH_CHECKLIST2 = "/ckl"
SlashCmdList = SlashCmdList or {}
SlashCmdList["CHECKLIST"] = function(msg)
    local ok, err = pcall(ns.Slash, msg)
    if not ok then
        ns.lastError = tostring(err)
        ns.Print("Something went wrong: " .. tostring(err))
    end
end
