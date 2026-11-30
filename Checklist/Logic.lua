-- Checklist logic: board building, goal evaluation, Next 3 plan, privacy,
-- suggestions and the compact board encoding. No UI or WoW calls here except
-- through ns.Probe (set by Detect.lua, replaced by mocks in tests).
local _, ns = ...

ns.TODO, ns.DOING, ns.DONE = 0, 1, 2
local STANDING = { [1] = "Hated", [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral",
                   [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
ns.STANDING = STANDING

local function P() return ns.Probe or {} end
local function call(name, ...)
    local fn = P()[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c
end

function ns.FormatTime(sec)
    if type(sec) ~= "number" or sec <= 0 then return "ready" end
    local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
    if d > 0 then return d .. "d " .. h .. "h" end
    if h > 0 then return h .. "h " .. m .. "m" end
    return math.max(m, 1) .. "m"
end

function ns.ResetStarts(now)
    now = now or ns.Now()
    local wk = call("SecondsUntilWeekly")
    local dy = call("SecondsUntilDaily")
    local weekly = type(wk) == "number" and (now - (7 * 86400 - wk)) or (now - 7 * 86400)
    local daily = type(dy) == "number" and (now - (86400 - dy)) or (now - 86400)
    return weekly, daily
end

---------------------------------------------------------------------------
-- Board building
---------------------------------------------------------------------------
function ns.DefaultSpec(class)
    local list = ns.GEAR_SPECS and ns.GEAR_SPECS[class]
    return list and list[1] or nil
end

function ns.GearGoal(class, spec)
    if not class or not ns.GEAR then return nil end
    spec = spec or ns.DefaultSpec(class)
    local key = class:lower() .. "-" .. tostring(spec)
    local list = ns.GEAR[key]
    if not list then return nil end
    local steps = {}
    for _, row in ipairs(list.items) do
        steps[#steps + 1] = { t = row[1] .. ": " .. row[3] .. " (" .. row[4] .. ")", i = row[2] }
    end
    local label = spec:gsub("^%l", string.upper):gsub("%-(%l)", function(c) return " " .. c:upper() end)
    return { id = "gear_bis", lane = "GEAR", prio = 45, effort = 3, unverified = true, spec = spec,
             icon = "Interface\\Icons\\INV_Chest_Plate06",
             title = "Pre-raid BiS: " .. label,
             med = "Rank 1 pre-raid item per slot for " .. label .. " (wowforever.be Forever list). Owned or equipped pieces tick on their own.",
             steps = steps }
end

local function ProfGoals(skills)
    local out = {}
    if type(skills) ~= "table" then return out end
    local names = {}
    for name in pairs(skills) do if ns.PROFESSIONS[name] then names[#names + 1] = name end end
    table.sort(names)
    for _, name in ipairs(names) do
        local crafting = ns.PROFESSIONS[name] == 1
        out[#out + 1] = { id = "prof_" .. name:lower(), lane = "PROF", prio = crafting and 40 or 20, effort = 3,
            icon = "Interface\\Icons\\" .. (ns.PROF_ICON[name] or "INV_Misc_QuestionMark"),
            title = name .. " to 300",
            med = crafting and "Every crafting profession gives a Legacy Point at 150, 225 and 300. Best recipes sit at the top." or
                "Gathering sells from day one (no Legacy Points).",
            check = { k = "skill", name = name, value = 300 } }
    end
    for _, cd in ipairs(ns.COOLDOWNS or {}) do
        if skills[cd.prof] then
            local known = cd.spell and call("KnowsSpell", cd.spell) or (cd.item and (call("ItemCount", cd.item) or 0) > 0)
            if known then
                out[#out + 1] = { id = cd.id, lane = "PROF", prio = 42, effort = 1, unverified = true,
                    icon = "Interface\\Icons\\INV_Misc_PocketWatch_02", title = cd.title,
                    med = "Profession cooldown. Shows ready or the time left.", check = cd.check }
            end
        end
    end
    if #names == 0 then
        out[#out + 1] = { id = "prof_pick", lane = "PROF", prio = 30, effort = 1, title = "Pick two professions",
            med = "Crafting professions pay Legacy Points at 150/225/300.", check = { k = "manual" } }
    end
    return out
end

-- ctx: { faction, class, race, char, future }
function ns.BuildGoals(ctx)
    local goals = {}
    for _, g in ipairs(ns.GOALS or {}) do
        if (not g.faction or g.faction == ctx.faction) and (not g.future or ctx.future) then
            goals[#goals + 1] = g
        end
    end
    local gear = ns.GearGoal(ctx.class, ctx.char and ctx.char.spec)
    if gear then goals[#goals + 1] = gear end
    for _, g in ipairs(ProfGoals(call("Skills"))) do goals[#goals + 1] = g end
    for _, c in ipairs(ctx.char and ctx.char.custom or {}) do
        goals[#goals + 1] = { id = c.id, lane = ns.LANE_INDEX[c.lane or ""] and c.lane or "CUSTOM", prio = 50, effort = 1,
            custom = true, title = c.title, med = c.note ~= "" and c.note or nil, from = c.from, check = { k = "manual" } }
    end
    -- Per-character edits to built-in cards: a copy with title/note/lane swapped.
    -- The check and steps stay the same table, so auto-detection keeps working.
    local edits = ctx.char and ctx.char.edits
    if edits and next(edits) then
        for i, g in ipairs(goals) do
            local e = not g.custom and edits[g.id]
            if type(e) == "table" then
                local copy = {}
                for k, v in pairs(g) do copy[k] = v end
                copy.default = g
                copy.edited = true
                if e.title then copy.title = e.title end
                if e.note then copy.med = e.note ~= "" and e.note or nil end
                if e.lane and ns.LANE_INDEX[e.lane] then copy.lane = e.lane end
                goals[i] = copy
            end
        end
    end
    return goals
end

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------
local function RepFactionId(check, ctx)
    if check.home then return ns.HOME_FACTION[ctx.race or ""] end
    if check.ids then return check.ids[ctx.faction or ""] end
    return check.id
end

local function EvalCheck(check, ctx, goal)
    local k = check.k
    local char = ctx.char or {}
    if k == "quest" then
        return call("QuestDone", check.id) and ns.DONE or ns.TODO, nil, nil
    elseif k == "item" then
        local n = call("ItemCount", check.id or check.name) or 0
        local need = check.n or 1
        if n >= need then return ns.DONE, 1, need > 1 and (need .. "/" .. need) or "have it" end
        return n > 0 and ns.DOING or ns.TODO, n / need, need > 1 and (n .. "/" .. need) or nil
    elseif k == "rep" then
        local repName = check.names and check.names[ctx.faction or ""] or check.name
        local standing, cur, max, name = call("Rep", RepFactionId(check, ctx), repName)
        if type(standing) ~= "number" then return ns.TODO, nil, "not found" end
        local text = (STANDING[standing] or "?") .. (type(cur) == "number" and type(max) == "number" and max > 0 and (" " .. cur .. "/" .. max) or "")
        if standing >= check.standing then return ns.DONE, 1, text end
        local frac = (type(cur) == "number" and type(max) == "number" and max > 0) and cur / max or 0
        local base = math.max(standing - 4, 0) + frac
        local span = math.max(check.standing - 4, 1)
        local pct = math.min(math.max(base / span, 0), 0.99)
        return pct > 0 and ns.DOING or ns.TODO, pct, text
    elseif k == "guild" then
        return call("InGuild") and ns.DONE or ns.TODO, nil, nil
    elseif k == "skill" then
        local skills = call("Skills") or {}
        local rank = skills[check.name] or 0
        if rank >= check.value then return ns.DONE, 1, rank .. "/" .. check.value end
        return rank > 0 and ns.DOING or ns.TODO, rank / check.value, rank .. "/" .. check.value
    elseif k == "lockout" then
        local saved, left = call("Saved", check.name)
        if saved then return ns.DONE, 1, "saved, resets in " .. ns.FormatTime(left) end
        return ns.TODO, nil, "not saved"
    elseif k == "mount" then
        local skills = call("Skills") or {}
        if (skills["Riding"] or 0) >= 150 then return ns.DONE, 1, "trained" end
        local money = call("Money") or 0
        local gold = math.floor(money / 10000)
        return money > 0 and ns.DOING or ns.TODO, math.min(money / check.copper, 0.99), gold .. "g / " .. math.floor(check.copper / 10000) .. "g"
    elseif k == "honor" then
        local honor = call("Honor")
        local target = char.honorTarget or 0
        if type(honor) ~= "number" then return ns.TODO, nil, "honor unreadable" end
        if target <= 0 then return honor > 0 and ns.DOING or ns.TODO, nil, honor .. " (set a target)" end
        if honor >= target then return ns.DONE, 1, honor .. "/" .. target end
        return honor > 0 and ns.DOING or ns.TODO, honor / target, honor .. "/" .. target
    elseif k == "weeklyquest" then
        local weekly = ns.ResetStarts(ctx.now)
        local ts = char.weekly and char.weekly[check.name]
        if type(ts) == "number" and ts >= weekly then return ns.DONE, 1, "done this week" end
        return ns.TODO, nil, nil
    elseif k == "spellcd" or k == "itemcd" then
        local left = call(k == "spellcd" and "SpellCD" or "ItemCD", check.spell or check.id)
        if type(left) == "number" and left > 0 then return ns.DONE, 1, "ready in " .. ns.FormatTime(left) end
        return ns.TODO, nil, "ready"
    end
    return nil
end

-- Manual tick (also overrides auto goals). Honors daily/weekly resets.
function ns.ManualDone(char, goal, now)
    local ts = char and char.manual and char.manual[goal.id]
    if type(ts) ~= "number" then return false end
    local reset = goal.check and goal.check.reset
    if reset then
        local weekly, daily = ns.ResetStarts(now)
        return ts >= (reset == "daily" and daily or weekly)
    end
    return true
end

function ns.Evaluate(goal, ctx)
    local char = ctx.char or {}
    local done, total = 0, 0
    for _, step in ipairs(goal.steps or {}) do
        if step.q or step.i then
            total = total + 1
            local ok = (step.q and call("QuestDone", step.q)) or (step.i and call("HasItem", step.i))
            step._done = ok and true or false
            if ok then done = done + 1 end
        end
    end
    local state, pct, text
    if goal.check and goal.check.k ~= "manual" then
        state, pct, text = EvalCheck(goal.check, ctx, goal)
    end
    if state ~= ns.DONE and total > 0 then
        if not goal.check or goal.check.k == "manual" then
            state = (done == total) and ns.DONE or (done > 0 and ns.DOING or ns.TODO)
        elseif done > 0 and state == ns.TODO then
            state = ns.DOING
        end
        pct = done / total
        text = done .. "/" .. total .. (text and (" - " .. text) or "")
    end
    if ns.ManualDone(char, goal, ctx.now) then state, pct = ns.DONE, 1 end
    return state or ns.TODO, pct, text
end

local function Resolve(id, ctx)
    if id == "@ony" then return ctx.faction == "Horde" and "ony_h" or "ony_a" end
    return id
end

-- Returns the full evaluated board: list of cards and a lookup by id.
function ns.BuildBoard(ctx)
    ctx.now = ctx.now or ns.Now()
    local cards, byId = {}, {}
    for _, g in ipairs(ns.BuildGoals(ctx)) do
        local state, pct, text = ns.Evaluate(g, ctx)
        local card = { id = g.id, goal = g, lane = g.lane, state = state, pct = pct, text = text,
                       hidden = ctx.char and ctx.char.hidden[g.id] and true or false,
                       pinned = ctx.char and ctx.char.pins[g.id] or nil }
        cards[#cards + 1] = card
        byId[g.id] = card
    end
    for _, card in ipairs(cards) do
        for _, pre in ipairs(card.goal.prereq or {}) do
            local other = byId[Resolve(pre, ctx)]
            if other and other.state ~= ns.DONE then card.blocked = other.goal.title end
        end
    end
    return cards, byId
end

-- Next 3: pinned first, then unblocked by priority, in-progress, quickest.
function ns.NextThree(cards)
    local list = {}
    for _, c in ipairs(cards) do
        if c.state ~= ns.DONE and not c.hidden and (not c.blocked or c.pinned) then list[#list + 1] = c end
    end
    table.sort(list, function(a, b)
        local pa, pb = a.pinned or math.huge, b.pinned or math.huge
        if pa ~= pb then return pa < pb end
        local ga, gb = a.goal.prio or 0, b.goal.prio or 0
        if ga ~= gb then return ga > gb end
        if a.state ~= b.state then return a.state > b.state end
        local ea, eb = a.goal.effort or 2, b.goal.effort or 2
        if ea ~= eb then return ea < eb end
        local la, lb = ns.LANE_INDEX[a.lane] or 99, ns.LANE_INDEX[b.lane] or 99
        if la ~= lb then return la < lb end
        return a.id < b.id
    end)
    local out = {}
    for i = 1, math.min(3, #list) do out[i] = list[i] end
    return out
end

---------------------------------------------------------------------------
-- Character actions
---------------------------------------------------------------------------
function ns.SetPrivate(char, on)
    char.private = on and true or false
    return char.private
end

function ns.CanShare(char)
    return type(char) == "table" and char.private ~= true
end

function ns.TogglePin(char, id, now)
    if char.pins[id] then char.pins[id] = nil return false end
    char.pins[id] = now or ns.Now()
    return true
end

function ns.ToggleManual(char, id, now)
    if char.manual[id] then char.manual[id] = nil return false end
    char.manual[id] = now or ns.Now()
    return true
end

local function NextId(char, prefix)
    char.seq = (char.seq or 0) + 1
    return prefix .. char.seq
end

function ns.AddCustom(char, title, note, from, lane)
    title = ns.Clean(title, ns.TITLE_MAX)
    if title == "" then return nil, "empty title" end
    if #char.custom >= ns.CUSTOM_MAX then return nil, "custom card limit (" .. ns.CUSTOM_MAX .. ")" end
    local card = { id = NextId(char, "c"), title = title, note = ns.Clean(note, ns.NOTE_MAX),
                   from = from and ns.Clean(from, ns.NAME_MAX) or nil,
                   lane = (lane and ns.LANE_INDEX[lane]) and lane or "CUSTOM", ts = ns.Now() }
    char.custom[#char.custom + 1] = card
    return card
end

-- Edit any card. Custom cards change in place; built-ins save a per-character
-- override (title, note, lane) and the "done" box is the normal manual tick.
-- fields: { title =, note =, lane =, done = true/false/nil }
function ns.EditCard(char, goal, fields, now)
    if not char or type(goal) ~= "table" or type(fields) ~= "table" then return nil, "nothing to edit" end
    local id = goal.id
    local lane = fields.lane and ns.LANE_INDEX[fields.lane] and fields.lane or nil
    local title = fields.title and ns.Clean(fields.title, ns.TITLE_MAX)
    if title == "" then return nil, "empty title" end
    -- notes stay on this PC (boards share titles only), so edits allow a longer note
    local note = fields.note and ns.Clean(fields.note, ns.EDIT_NOTE_MAX)
    if goal.custom then
        for _, c in ipairs(char.custom) do
            if c.id == id then
                if title then c.title = title end
                if note then c.note = note end
                if lane then c.lane = lane end
                c.edited = now or ns.Now()
                if fields.done ~= nil then ns.SetManual(char, id, fields.done, now) end
                return c
            end
        end
        return nil, "card not found"
    end
    local base = goal.default or goal
    local e = char.edits[id] or {}
    -- only store what differs from the default, so a later data update still shows through
    if title then e.title = (title ~= base.title) and title or nil end
    if note then e.note = (note ~= ns.Clean(base.med or "", ns.EDIT_NOTE_MAX)) and note or nil end
    if lane then e.lane = (lane ~= base.lane) and lane or nil end
    e.ts = now or ns.Now()
    if e.title or e.note or e.lane then char.edits[id] = e else char.edits[id] = nil end
    if fields.done ~= nil then ns.SetManual(char, id, fields.done, now) end
    return char.edits[id] or base
end

function ns.SetManual(char, id, done, now)
    char.manual[id] = done and (now or ns.Now()) or nil
end

-- Reset a built-in card: drop the override and the manual tick.
function ns.ResetCard(char, id)
    local had = char.edits[id] ~= nil or char.manual[id] ~= nil
    char.edits[id] = nil
    char.manual[id] = nil
    return had
end

function ns.RemoveCustom(char, id)
    for i, c in ipairs(char.custom) do
        if c.id == id then table.remove(char.custom, i) char.manual[id] = nil return true end
    end
    return false
end

-- Suggestions from guildies land in the inbox; never auto-added to the board.
function ns.AddSuggestion(char, from, title, note, lane, now)
    from = ns.PlayerName(from)
    if not from then return nil, "bad sender" end
    title = ns.Clean(title, ns.TITLE_MAX)
    if title == "" then return nil, "empty title" end
    for _, s in ipairs(char.inbox) do
        if ns.SameName(s.from, from) and s.title:lower() == title:lower() then return nil, "duplicate" end
    end
    if #char.inbox >= ns.INBOX_MAX then return nil, "inbox full" end
    local s = { id = NextId(char, "s"), from = from, title = title, note = ns.Clean(note, ns.NOTE_MAX),
                lane = (lane and ns.LANE_INDEX[lane]) and lane or "CUSTOM", ts = now or ns.Now() }
    char.inbox[#char.inbox + 1] = s
    return s
end

local function TakeSuggestion(char, sid)
    for i, s in ipairs(char.inbox) do
        if s.id == sid then table.remove(char.inbox, i) return s end
    end
    return nil
end

function ns.AcceptSuggestion(char, sid)
    local s = TakeSuggestion(char, sid)
    if not s then return nil, "no such suggestion" end
    local card, err = ns.AddCustom(char, s.title, s.note, s.from, s.lane)
    if not card then table.insert(char.inbox, s) return nil, err end
    return card, s
end

function ns.DeclineSuggestion(char, sid)
    local s = TakeSuggestion(char, sid)
    if not s then return nil, "no such suggestion" end
    return s
end

---------------------------------------------------------------------------
-- Board encoding for guild sync: "v1;CLASS;spec;level^id:s[:pct],...^~title:s,..."
---------------------------------------------------------------------------
local function Safe(text) return (ns.Clean(text, ns.TITLE_MAX):gsub("[:,;~|%^]", " ")) end

function ns.EncodeBoard(cards, meta)
    meta = meta or {}
    local head = table.concat({ "v1", Safe(meta.class or ""), Safe(meta.spec or ""), tostring(tonumber(meta.level) or 0) }, ";")
    local std, custom = {}, {}
    for _, c in ipairs(cards) do
        if c.goal.custom then
            custom[#custom + 1] = "~" .. Safe(c.goal.title) .. ":" .. c.state
        elseif c.state == ns.DOING and c.pct then
            std[#std + 1] = c.id .. ":1:" .. math.floor(c.pct * 100 + 0.5)
        else
            std[#std + 1] = c.id .. ":" .. c.state
        end
    end
    return head .. "^" .. table.concat(std, ",") .. "^" .. table.concat(custom, ",")
end

local function Num(token, max)
    if type(token) ~= "string" or not token:match("^%d+$") then return nil end
    local n = tonumber(token)
    if n > max then return nil end
    return n
end

function ns.DecodeBoard(str)
    if type(str) ~= "string" or #str > 4000 then return nil end
    local head, std, custom = str:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
    if not head then return nil end
    local v, class, spec, level = head:match("^(v%d+);([^;]*);([^;]*);(%d*)$")
    if v ~= "v1" then return nil end
    local board = { class = class, spec = spec, level = tonumber(level) or 0, states = {}, custom = {} }
    for item in std:gmatch("[^,]+") do
        local id, s, p = item:match("^([%w_]+):(%d)(:?%d*)$")
        local state = Num(s, 2)
        if id and state then
            board.states[id] = { s = state, p = p ~= "" and Num(p:sub(2), 100) or nil }
        end
    end
    local n = 0
    for item in (custom or ""):gmatch("[^,]+") do
        local title, s = item:match("^~([^:]+):(%d)$")
        local state = Num(s, 2)
        if title and state and n < ns.CUSTOM_MAX then
            n = n + 1
            board.custom[n] = { title = ns.Clean(title, ns.TITLE_MAX), s = state }
        end
    end
    return board
end

function ns.Hash(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + str:byte(i)) % 2147483647 end
    return string.format("%x", h)
end

-- Split a string into chunks of at most size bytes.
function ns.Chunk(str, size)
    local out = {}
    for i = 1, #str, size do out[#out + 1] = str:sub(i, i + size - 1) end
    if #out == 0 then out[1] = "" end
    return out
end
