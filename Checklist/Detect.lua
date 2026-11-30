-- Checklist detectors: every game read goes through pcall + secret checks.
local _, ns = ...
local Plain = function(v) return ns.Plain(v) end

local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return unpack(res, 2)
end

local P = {}
ns.Probe = P

function P.QuestDone(id)
    if type(id) ~= "number" then return false end
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    return Plain(try(fn, id)) == true
end

function P.ItemCount(idOrName)
    if idOrName == nil then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = Plain(try(fn, idOrName, true))
    return type(n) == "number" and n or 0
end

function P.HasItem(id)
    if P.ItemCount(id) > 0 then return true end
    if type(GetInventoryItemID) == "function" then
        for slot = 1, 19 do
            if Plain(try(GetInventoryItemID, "player", slot)) == id then return true end
        end
    end
    return false
end

-- Faction lookups: by ID (C_Reputation.GetFactionDataByID) or by name scan.
local nameCache = {}
local function FactionData(id)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local d = try(C_Reputation.GetFactionDataByID, id)
        if type(d) == "table" and not ns.IsSecret(d.reaction) then return d end
    end
    if type(GetFactionInfoByID) == "function" then
        local name, _, standing, low, high, value = try(GetFactionInfoByID, id)
        if name then return { name = name, reaction = standing, currentReactionThreshold = low, nextReactionThreshold = high, currentStanding = value } end
    end
    return nil
end

local function ScanFactions()
    local out = {}
    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        local n = Plain(try(C_Reputation.GetNumFactions)) or 0
        for i = 1, math.min(n, 300) do
            local d = try(C_Reputation.GetFactionDataByIndex, i)
            if type(d) == "table" and type(Plain(d.name)) == "string" and not d.isHeader then out[#out + 1] = d end
        end
    elseif type(GetNumFactions) == "function" and type(GetFactionInfo) == "function" then
        local n = Plain(try(GetNumFactions)) or 0
        for i = 1, math.min(n, 300) do
            local name, _, standing, low, high, value, _, _, isHeader, _, _, _, _, factionID = try(GetFactionInfo, i)
            if type(name) == "string" and not isHeader then
                out[#out + 1] = { name = name, factionID = factionID, reaction = standing,
                    currentReactionThreshold = low, nextReactionThreshold = high, currentStanding = value }
            end
        end
    end
    return out
end
P.ScanFactions = ScanFactions

function P.Rep(id, name)
    local d = id and FactionData(id)
    if not d and type(name) == "string" then
        local cachedId = nameCache[name]
        if cachedId then d = FactionData(cachedId) end
        if not d then
            for _, row in ipairs(ScanFactions()) do
                if Plain(row.name) == name then
                    d = row
                    if type(row.factionID) == "number" then nameCache[name] = row.factionID end
                    break
                end
            end
        end
    end
    if not d then return nil end
    local standing = Plain(d.reaction)
    local low, high, value = Plain(d.currentReactionThreshold), Plain(d.nextReactionThreshold), Plain(d.currentStanding)
    local cur, max
    if type(low) == "number" and type(high) == "number" and type(value) == "number" then
        cur, max = value - low, high - low
    end
    return standing, cur, max, Plain(d.name)
end

-- Skill lines: { [name] = rank }. Cached; refreshed on SKILL_LINES_CHANGED.
local skillCache
function P.Skills()
    if skillCache then return skillCache end
    local out = {}
    local n = Plain(try(GetNumSkillLines)) or 0
    for i = 1, math.min(n, 100) do
        local name, isHeader, _, rank = try(GetSkillLineInfo, i)
        name, rank = Plain(name), Plain(rank)
        if type(name) == "string" and not isHeader and type(rank) == "number" then out[name] = rank end
    end
    skillCache = out
    return out
end

-- Saved instances: name match, returns saved, secondsLeft.
local savedCache
local function ScanSaved()
    local out = {}
    local n = Plain(try(GetNumSavedInstances)) or 0
    for i = 1, math.min(n, 50) do
        local name, _, reset, _, locked = try(GetSavedInstanceInfo, i)
        name, reset, locked = Plain(name), Plain(reset), Plain(locked)
        if type(name) == "string" and locked then out[#out + 1] = { name = name, reset = reset } end
    end
    savedCache = out
    return out
end
P.ScanSaved = ScanSaved
function P.Saved(match)
    for _, row in ipairs(savedCache or ScanSaved()) do
        if row.name:lower():find(match:lower(), 1, true) then return true, row.reset end
    end
    return false
end

function P.InGuild() return Plain(try(IsInGuild)) == true end
ns.On("PLAYER_GUILD_UPDATE", function() ns.RequestRefresh(1) end)

function P.Money() return Plain(try(GetMoney)) or 0 end

-- Honor on Forever is a currency. Find it by name once, then read by ID.
local honorId
function P.Honor()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        if not honorId and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo then
            local n = Plain(try(C_CurrencyInfo.GetCurrencyListSize)) or 0
            for i = 1, math.min(n, 200) do
                local info = try(C_CurrencyInfo.GetCurrencyListInfo, i)
                if type(info) == "table" and Plain(info.name) == "Honor" then
                    local link = C_CurrencyInfo.GetCurrencyListLink and try(C_CurrencyInfo.GetCurrencyListLink, i)
                    local id = link and C_CurrencyInfo.GetCurrencyIDFromLink and try(C_CurrencyInfo.GetCurrencyIDFromLink, link)
                    if type(id) == "number" then honorId = id else return Plain(info.quantity) end
                    break
                end
            end
        end
        if honorId then
            local info = try(C_CurrencyInfo.GetCurrencyInfo, honorId)
            if type(info) == "table" then return Plain(info.quantity) end
        end
    end
    local h = Plain(try(UnitHonor, "player"))
    return type(h) == "number" and h or nil
end

function P.SecondsUntilWeekly()
    return C_DateAndTime and Plain(try(C_DateAndTime.GetSecondsUntilWeeklyReset)) or nil
end
function P.SecondsUntilDaily()
    local s = C_DateAndTime and Plain(try(C_DateAndTime.GetSecondsUntilDailyReset))
    return s or Plain(try(GetQuestResetTime))
end

local function Remaining(start, duration)
    start, duration = Plain(start), Plain(duration)
    if type(start) ~= "number" or type(duration) ~= "number" or start <= 0 or duration <= 1.5 then return 0 end
    local now = Plain(try(GetTime)) or 0
    return math.max(start + duration - now, 0)
end

function P.SpellCD(spell)
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = try(C_Spell.GetSpellCooldown, spell)
        if type(info) == "table" then return Remaining(info.startTime, info.duration) end
    end
    local start, duration = try(GetSpellCooldown, spell)
    return Remaining(start, duration)
end

function P.ItemCD(item)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, duration = try(fn, item)
    return Remaining(start, duration)
end

function P.KnowsSpell(spell)
    return Plain(try(IsPlayerSpell, spell)) == true or Plain(try(IsSpellKnown, spell)) == true
end

function P.QuestTitle(id)
    local fn = (C_QuestLog and C_QuestLog.GetTitleForQuestID) or nil
    return Plain(try(fn, id))
end

---------------------------------------------------------------------------
-- Context for the current character
---------------------------------------------------------------------------
function ns.MyContext()
    local char, key = ns.Me()
    local faction = Plain(try(UnitFactionGroup, "player"))
    local _, class = try(UnitClass, "player")
    local _, race = try(UnitRace, "player")
    return { char = char, key = key, faction = faction, class = Plain(class), race = Plain(race),
             level = Plain(try(UnitLevel, "player")),
             future = ns.db and ns.db.options.showFuture }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Changed() ns.RequestRefresh(0.5) end
ns.On("SKILL_LINES_CHANGED", function() skillCache = nil Changed() end)
ns.On("UPDATE_INSTANCE_INFO", function() savedCache = nil Changed() end)
ns.On("UPDATE_FACTION", Changed)
ns.On("BAG_UPDATE_DELAYED", Changed)
ns.On("PLAYER_MONEY", Changed)
ns.On("QUEST_ACCEPTED", Changed)
ns.On("CURRENCY_DISPLAY_UPDATE", Changed)
ns.On("PLAYER_EQUIPMENT_CHANGED", Changed)
ns.On("SPELL_UPDATE_COOLDOWN", function() if ns.frame and ns.frame:IsShown() then ns.RequestRefresh(2) end end)
ns.On("TRADE_SKILL_SHOW", Changed)

-- Learn quest IDs we don't know yet (weekly quest, T0.5, Forever-only quests).
ns.On("QUEST_TURNED_IN", function(questID)
    questID = Plain(questID)
    if type(questID) ~= "number" or not ns.db then return end
    local title = P.QuestTitle(questID) or (ns.questTitles and ns.questTitles[questID])
    ns.db.seenQuests[questID] = { title = title or "?", ts = ns.Now() }
    local char = ns.Me()
    if char and title then
        for _, g in ipairs(ns.GOALS) do
            if g.check and g.check.k == "weeklyquest" and g.check.name == title then
                char.weekly[title] = ns.Now()
            end
        end
    end
    Changed()
end)
-- Remember titles while the quest is in the log (turn-in can lose the title).
ns.On("QUEST_ACCEPTED", function(a, b)
    local id = Plain(b) or Plain(a)
    if type(id) == "number" then
        ns.questTitles = ns.questTitles or {}
        ns.questTitles[id] = P.QuestTitle(id)
    end
end)

ns.On("PLAYER_LOGIN", function()
    if not ns.db then ns.InitDB() end
    try(RequestRaidInfo)
    if C_Timer and C_Timer.After then
        C_Timer.After(5, function() try(RequestRaidInfo) end)
    end
end)
