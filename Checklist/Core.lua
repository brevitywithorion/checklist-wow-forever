-- Checklist core: namespace, saved data, Forever "First Surname" names, events.
local addonName, ns = ...
ns.ADDON = addonName or "Checklist"
ns.VERSION = "0.1.4"
ns.DATA_VERSION = 1
ns.NAME_MAX = 48
ns.TITLE_MAX = 40
ns.NOTE_MAX = 80
ns.EDIT_NOTE_MAX = 255
ns.CUSTOM_MAX = 20
ns.INBOX_MAX = 30
ns.GUILD_MAX = 50
ns.GUILD_PRUNE_DAYS = 30

ns.LANES = {
    { key = "ATTUNE", label = "Attunements", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
    { key = "REP",    label = "Reputation",  icon = "Interface\\Icons\\INV_Misc_Note_02" },
    { key = "PROF",   label = "Professions", icon = "Interface\\Icons\\Trade_Tailoring" },
    { key = "PVP",    label = "PvP",         icon = "Interface\\Icons\\INV_BannerPVP_02" },
    { key = "GEAR",   label = "Gear",        icon = "Interface\\Icons\\INV_Chest_Plate06" },
    { key = "WEEKLY", label = "Weekly / Lockouts", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { key = "CUSTOM", label = "Custom",      icon = "Interface\\Icons\\INV_Misc_Note_01" },
}
ns.LANE_INDEX = {}
for i, lane in ipairs(ns.LANES) do ns.LANE_INDEX[lane.key] = i end

-- Secret values (Forever carries Midnight's restriction model). Never compare a secret.
function ns.IsSecret(value)
    if type(issecretvalue) ~= "function" then return false end
    local ok, res = pcall(issecretvalue, value)
    return ok and res and true or false
end

function ns.Plain(value)
    if value == nil or ns.IsSecret(value) then return nil end
    return value
end

function ns.Trim(text)
    if type(text) ~= "string" then return "" end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Text that is safe to put in an addon packet or on screen.
function ns.Clean(text, maxLen)
    text = ns.Plain(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("|", "/"):gsub("[%z\1-\31]", " "):gsub("%s+", " ")
    text = ns.Trim(text)
    if maxLen and #text > maxLen then text = ns.Trim(text:sub(1, maxLen)) end
    return text
end

function ns.Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[#parts + 1] = ns.IsSecret(v) and "<secret>" or tostring(v)
    end
    local msg = "|cffe6c35cChecklist|r " .. table.concat(parts, " ")
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(msg)
    else
        print(msg)
    end
end

---------------------------------------------------------------------------
-- Names. Forever: every character is "First Surname", unique per region.
-- UnitName/UnitFullName return (first, surname), NOT (name, realm).
-- GetUnitName("player") returns the whole "First Surname" string.
-- Guild roster and addon senders are "First Surname" with no realm.
---------------------------------------------------------------------------
local function RealmTokens()
    local list = {}
    local function add(v)
        v = ns.Plain(v)
        if type(v) == "string" and v ~= "" then
            list[#list + 1] = v
            list[#list + 1] = (v:gsub("[%s%-]+", ""))
        end
    end
    if type(GetNormalizedRealmName) == "function" then add(GetNormalizedRealmName()) end
    if type(GetRealmName) == "function" then add(GetRealmName()) end
    return list
end

-- Normalise a sender/roster/unit name. Only strips "-Realm" when the suffix is
-- our own realm (so a hyphen inside a surname is never cut).
function ns.PlayerName(raw, realms)
    raw = ns.Plain(raw)
    if type(raw) ~= "string" then return nil end
    raw = ns.Trim(raw:gsub("%s+", " "))
    if raw == "" or raw == "Unknown" then return nil end
    local base, suffix = raw:match("^(.-)%-([^%s%-]+)$")
    if base and base ~= "" then
        for _, realm in ipairs(realms or RealmTokens()) do
            if suffix == realm then raw = ns.Trim(base) break end
        end
    end
    if #raw < 2 or #raw > ns.NAME_MAX or raw:find("[:|\031]") then return nil end
    return raw
end

function ns.IsFullName(name)
    return type(name) == "string" and name:match("^%S+%s+%S.*$") ~= nil
end

function ns.SameName(a, b)
    return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end

local function RosterSelf()
    if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" or type(UnitGUID) ~= "function" then
        return nil
    end
    local guid = ns.Plain(UnitGUID("player"))
    local num = ns.Plain(GetNumGuildMembers())
    if type(guid) ~= "string" or type(num) ~= "number" then return nil end
    for i = 1, math.min(num, 1000) do
        local res = { pcall(GetGuildRosterInfo, i) }
        if res[1] and ns.Plain(res[18]) == guid then return ns.PlayerName(res[2]) end
    end
    return nil
end

-- Our own "First Surname". Returns name, isFull.
function ns.MyName()
    local name
    if type(GetUnitName) == "function" then
        name = ns.PlayerName(GetUnitName("player", true))
    end
    if not ns.IsFullName(name) and type(UnitName) == "function" then
        local first, second = UnitName("player")
        first, second = ns.Plain(first), ns.Plain(second)
        if type(first) == "string" and type(second) == "string" and second ~= "" then
            name = ns.PlayerName(first .. " " .. second)
        elseif type(first) == "string" and not name then
            name = ns.PlayerName(first)
        end
    end
    if not ns.IsFullName(name) then
        local roster = RosterSelf()
        if ns.IsFullName(roster) then name = roster end
    end
    return name, ns.IsFullName(name)
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local function Table(t, k)
    if type(t[k]) ~= "table" then t[k] = {} end
    return t[k]
end

function ns.NewChar()
    return { private = false, spec = nil, manual = {}, pins = {}, hidden = {}, custom = {}, edits = {},
             inbox = {}, cds = {}, weekly = {}, order = {}, honorTarget = 0, seq = 0 }
end

function ns.FixChar(c)
    if type(c) ~= "table" then c = ns.NewChar() end
    c.private = c.private == true
    if type(c.spec) ~= "string" then c.spec = nil end
    for _, k in ipairs({ "manual", "pins", "hidden", "custom", "edits", "inbox", "cds", "weekly", "order" }) do Table(c, k) end
    local drop = {}
    for lane, list in pairs(c.order) do
        if type(lane) ~= "string" or not ns.LANE_INDEX[lane] or type(list) ~= "table" then
            drop[#drop + 1] = lane
        else
            local clean, seen = {}, {}
            for _, id in ipairs(list) do
                if type(id) == "string" and not seen[id] and id:match("^[%w_]+$") then
                    seen[id] = true
                    clean[#clean + 1] = id
                end
            end
            c.order[lane] = clean
        end
    end
    for _, lane in ipairs(drop) do c.order[lane] = nil end
    if type(c.honorTarget) ~= "number" or c.honorTarget < 0 then c.honorTarget = 0 end
    if type(c.seq) ~= "number" then c.seq = 0 end
    return c
end

function ns.InitDB()
    if type(ChecklistDB) ~= "table" then ChecklistDB = {} end
    local db = ChecklistDB
    if type(db.version) ~= "number" then db.version = 1 end
    if type(db.installId) ~= "string" then
        db.installId = tostring(time and time() or 0) .. "-" .. tostring(math.random(1000, 9999))
    end
    db.loadCount = (type(db.loadCount) == "number" and db.loadCount or 0) + 1
    Table(db, "chars"); Table(db, "guild"); Table(db, "options"); Table(db, "seenQuests")
    for k, c in pairs(db.chars) do db.chars[k] = ns.FixChar(c) end
    local o = db.options
    if type(o.minimapAngle) ~= "number" then o.minimapAngle = 200 end
    o.hideMinimap = o.hideMinimap == true
    o.showFuture = o.showFuture == true
    o.debug = o.debug == true          -- sync debug, per account
    if type(o.frame) ~= "table" then o.frame = {} end
    if type(o.frame.w) ~= "number" then o.frame.w = 760 end
    if type(o.frame.h) ~= "number" then o.frame.h = 430 end
    if type(o.frame.scale) ~= "number" then o.frame.scale = 1 end
    ns.db = db
    ns.Prune()
    return db
end

function ns.Prune()
    local db = ns.db
    if not db then return end
    local now = ns.Now()
    local cutoff = now - ns.GUILD_PRUNE_DAYS * 86400
    local list = {}
    for name, b in pairs(db.guild) do
        if type(b) ~= "table" or type(b.ts) ~= "number" or b.ts < cutoff then
            db.guild[name] = nil
        else
            list[#list + 1] = { name, b.ts }
        end
    end
    if #list > ns.GUILD_MAX then
        table.sort(list, function(a, b) return a[2] > b[2] end)
        for i = ns.GUILD_MAX + 1, #list do db.guild[list[i][1]] = nil end
    end
    local n = 0
    for _ in pairs(db.seenQuests) do n = n + 1 end
    if n > 400 then db.seenQuests = {} end
end

function ns.Now()
    if type(GetServerTime) == "function" then
        local t = ns.Plain(GetServerTime())
        if type(t) == "number" then return t end
    end
    return time and time() or 0
end

-- Current character record. Waits for a two-word name before creating one.
function ns.Me()
    if ns.meKey and ns.db and ns.db.chars[ns.meKey] then return ns.db.chars[ns.meKey], ns.meKey end
    local name, full = ns.MyName()
    if not name or not ns.db then return nil end
    if not full then
        -- Single-word name: usable locally, but we keep retrying for the full one.
        ns.db.chars[name] = ns.FixChar(ns.db.chars[name])
        return ns.db.chars[name], name
    end
    ns.meKey = name
    ns.db.chars[name] = ns.FixChar(ns.db.chars[name])
    return ns.db.chars[name], name
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.handlers = {}
function ns.On(event, fn)
    local list = ns.handlers[event]
    if not list then
        list = {}
        ns.handlers[event] = list
        if ns.eventFrame then pcall(ns.eventFrame.RegisterEvent, ns.eventFrame, event) end
    end
    list[#list + 1] = fn
end

function ns.Fire(event, ...)
    local list = ns.handlers[event]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then ns.lastError = tostring(err) end
    end
end

if type(CreateFrame) == "function" then
    ns.eventFrame = CreateFrame("Frame")
    ns.eventFrame:SetScript("OnEvent", function(_, event, ...) ns.Fire(event, ...) end)
    ns.eventFrame:RegisterEvent("ADDON_LOADED")
    ns.eventFrame:RegisterEvent("PLAYER_LOGIN")
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ns.ADDON then return end
    ns.InitDB()
end)

-- Debounced refresh used by every detector event.
function ns.RequestRefresh(delay)
    if ns.refreshPending then return end
    ns.refreshPending = true
    local function run()
        ns.refreshPending = false
        if ns.Refresh then pcall(ns.Refresh) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(delay or 0.5, run) else run() end
end
