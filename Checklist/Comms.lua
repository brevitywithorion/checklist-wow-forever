-- Checklist guild sync. Prefix CHKLST, 255-byte messages, one send per 1.5s,
-- paused while addon chat is restricted (combat, encounters, restricted maps).
-- H hello (GUILD)  R request (WHISPER)  B board chunk (WHISPER)  P private (WHISPER)
-- S suggestion (WHISPER)  A suggestion answer (WHISPER)
local _, ns = ...

ns.PREFIX = "CHKLST"
ns.MAX_MSG = 250
local SEP = "\031"
local CHUNK = 170
local SEND_GAP = 1.5
local PARTIAL_TTL = 120
local queue, armed = {}, false
local partial = {}
local lastAsk = {}

-- Runtime sync state for /checklist status and the Guild panel.
ns.sync = { peers = {}, sent = 0, got = 0 }
ns._partial = partial

-- Enum.SendAddonMessageResult
local RESULT = {
    [0] = "ok", [1] = "prefix rejected", [2] = "message rejected", [3] = "throttled (addon)",
    [4] = "bad chat type", [5] = "not in a group", [6] = "no target", [7] = "bad channel",
    [8] = "throttled (channel)", [9] = "general error", [10] = "not in a guild",
    [11] = "restricted (combat, encounter or map)", [12] = "player offline",
}
local THROTTLED = { [3] = true, [8] = true }
local RESTRICTED = 11
-- Enum.RegisterAddonMessagePrefixResult
local REG = { [0] = "ok", [1] = "ok (already registered)", [2] = "invalid prefix", [3] = "too many prefixes" }

function ns.SyncDebug(text)
    if ns.db and ns.db.options and ns.db.options.debug then ns.Print("[Checklist sync] " .. text) end
end
local Dbg = ns.SyncDebug

-- Short label for a message: "H", "B 2/3", "S".
local function Label(msg)
    local kind = msg:sub(1, 1)
    if kind == "B" then
        local f = {}
        for part in (msg .. SEP):gmatch("(.-)" .. SEP) do f[#f + 1] = part if #f >= 5 then break end end
        return "B " .. tostring(f[4]) .. "/" .. tostring(f[5])
    end
    return kind
end

function ns.RegisterPrefix()
    local res
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, r = pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.PREFIX)
        if not ok then
            ns.prefixOk, res = false, "error: " .. tostring(r)
        elseif type(r) == "number" then
            -- v0.1.3 fix: numeric failures (2, 3) used to count as registered.
            ns.prefixOk, res = (r == 0 or r == 1), REG[r] or ("code " .. r)
        else
            ns.prefixOk, res = r ~= false, (r == false) and "rejected" or "ok"
        end
    else
        ns.prefixOk, res = false, "no RegisterAddonMessagePrefix"
    end
    ns.sync.prefixResult = res
    Dbg("prefix " .. ns.PREFIX .. " registered: " .. res)
    return ns.prefixOk
end

local function Restricted()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then return true end
    if C_ChatInfo then
        for _, fn in ipairs({ C_ChatInfo.InChatMessagingLockdown, C_ChatInfo.AreOutgoingAddonChatMessagesRestricted }) do
            if type(fn) == "function" then
                local ok, res = pcall(fn)
                if ok and res == true then return true end
            end
        end
    end
    return false
end

local function InGuildNow()
    return type(IsInGuild) == "function" and ns.Plain(IsInGuild()) == true
end

local function Where(channel, target)
    return channel == "WHISPER" and tostring(target) or channel
end

local function RawSend(msg, channel, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false, "no SendAddonMessage" end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, ns.PREFIX, msg, channel, target)
    if not ok then return false, tostring(res) end
    if type(res) == "number" then return res == 0, res end
    return res ~= false, res
end

local function Pump()
    armed = false
    if #queue == 0 then return end
    if Restricted() then
        if not ns.sync.waitingRestricted then Dbg("waiting: addon chat restricted (combat, encounter or map)") end
        ns.sync.waitingRestricted = true
        armed = true
        C_Timer.After(5, Pump)
        return
    end
    ns.sync.waitingRestricted = nil
    local item = table.remove(queue, 1)
    local wait = SEND_GAP
    if item[2] == "GUILD" and not InGuildNow() then
        Dbg("dropped " .. Label(item[1]) .. ": not in a guild")
    else
        local ok, code = RawSend(item[1], item[2], item[3])
        if ok then
            ns.sync.sent = ns.sync.sent + 1
            ns.syncStatus = nil
            Dbg("sent " .. Label(item[1]) .. " to " .. Where(item[2], item[3]))
        else
            local reason = RESULT[code] or tostring(code)
            ns.syncStatus = "Sync: " .. reason
            ns.sync.lastFail = { at = ns.Now(), reason = reason, label = Label(item[1]) }
            -- v0.1.3 fix: retry channel throttle (8) and lockdown (11) too, not only code 3.
            local retry = (THROTTLED[code] or code == RESTRICTED) and (item.tries or 0) < 3
            Dbg("send failed " .. Label(item[1]) .. " to " .. Where(item[2], item[3]) .. ": " .. reason ..
                (retry and " (will retry)" or ""))
            if retry then
                item.tries = (item.tries or 0) + 1
                table.insert(queue, 1, item)
                wait = SEND_GAP + (code == RESTRICTED and 5 or 3)
            end
        end
    end
    if #queue > 0 then
        armed = true
        C_Timer.After(wait, Pump)
    end
end

function ns.Send(fields, channel, target)
    local msg = table.concat(fields, SEP)
    if #msg > ns.MAX_MSG then
        Dbg("not sent " .. Label(msg) .. ": " .. #msg .. " bytes is over the " .. ns.MAX_MSG .. " limit")
        return false, "too long"
    end
    if msg:find("%z") then return false, "bad byte" end
    if channel == "GUILD" and not InGuildNow() then
        Dbg("not sent " .. Label(msg) .. ": not in a guild")
        return false, "not in a guild"
    end
    if #queue > 60 then Dbg("not sent " .. Label(msg) .. ": send queue full") return false, "queue full" end
    queue[#queue + 1] = { msg, channel, target }
    if not armed and C_Timer and C_Timer.After then
        armed = true
        C_Timer.After(0.2, Pump)
    end
    return true
end
ns._queue = queue

---------------------------------------------------------------------------
-- Our side
---------------------------------------------------------------------------
function ns.MyShare()
    local ctx = ns.MyContext()
    if not ctx.char or not ctx.key then return nil end
    local cards = ns.BuildBoard(ctx)
    local str = ns.EncodeBoard(cards, { class = ctx.class, spec = ctx.char.spec or ns.DefaultSpec(ctx.class), level = ctx.level })
    return str, ns.Hash(str), ctx
end

function ns.Hello()
    if not InGuildNow() then Dbg("no hello: not in a guild") return end
    local char, key = ns.Me()
    if not char or not ns.IsFullName(key) then Dbg("no hello: full name not ready yet") return end
    local priv = not ns.CanShare(char)
    local hash = "-"
    if not priv then
        local _, h = ns.MyShare()
        hash = h or "-"
    end
    ns.lastHelloHash = hash
    if ns.Send({ "H", ns.VERSION, key, hash, priv and "1" or "0" }, "GUILD") then ns.sync.lastHelloAt = ns.Now() end
end

-- Chunks on UTF-8 boundaries so a custom title with accents is never split mid-character.
local function ChunkUtf8(str, size)
    local out, i = {}, 1
    while i <= #str do
        local j = math.min(i + size - 1, #str)
        while j < #str and j > i do
            local b = str:byte(j + 1)
            if b < 0x80 or b >= 0xC0 then break end   -- next byte starts a character
            j = j - 1
        end
        out[#out + 1] = str:sub(i, j)
        i = j + 1
    end
    if #out == 0 then out[1] = "" end
    return out
end
ns.ChunkUtf8 = ChunkUtf8

local function SendBoard(to)
    local char, key = ns.Me()
    if not char or not key then return end
    if not ns.CanShare(char) then
        ns.Send({ "P", key }, "WHISPER", to)
        return
    end
    local str, hash = ns.MyShare()
    if not str then return end
    local chunks = ChunkUtf8(str, CHUNK)
    if #chunks > 20 then Dbg("board too big to send (" .. #chunks .. " chunks)") return end
    for i, part in ipairs(chunks) do
        ns.Send({ "B", key, hash, tostring(i), tostring(#chunks), part }, "WHISPER", to)
    end
end

function ns.RequestBoard(name, target)
    local now = ns.Now()
    if lastAsk[name] and now - lastAsk[name] < 30 then return false end
    lastAsk[name] = now
    return ns.Send({ "R", name }, "WHISPER", target or name)
end

function ns.SendSuggestion(target, title, note, lane)
    title = ns.Clean(title, ns.TITLE_MAX)
    if not ns.IsFullName(target) and not ns.PlayerName(target) then return false, "bad name" end
    if title == "" then return false, "empty title" end
    local rec = ns.db and ns.db.guild[ns.PlayerName(target) or ""]
    return ns.Send({ "S", target, title, ns.Clean(note, ns.NOTE_MAX), lane or "CUSTOM" }, "WHISPER", rec and rec.reply or target)
end

function ns.AnswerSuggestion(s, accepted)
    if s and s.from then ns.Send({ "A", s.title, accepted and "1" or "0" }, "WHISPER", s.reply or s.from) end
end

---------------------------------------------------------------------------
-- Incoming
---------------------------------------------------------------------------
-- True when sender is the claimed name, or the claimed name plus "-Realm".
-- (v0.1.3 fix: a guildie on another realm arrives as "First Surname-Realm" and was dropped.)
function ns.SenderIs(sender, claimed)
    if type(sender) ~= "string" or type(claimed) ~= "string" or claimed == "" then return false end
    if ns.SameName(sender, claimed) then return true end
    local s, c = sender:lower(), claimed:lower()
    return s:sub(1, #c + 1) == c .. "-" and not s:sub(#c + 2):find("[%s%-]")
end

local rosterCache, rosterAt = {}, -math.huge
function ns.InGuild(name)
    local now = ns.Now()
    if now - rosterAt > 60 and type(GetNumGuildMembers) == "function" then
        rosterCache, rosterAt = {}, now
        local n = ns.Plain(GetNumGuildMembers()) or 0
        for i = 1, math.min(n, 1000) do
            local ok, rowName = pcall(GetGuildRosterInfo, i)
            local clean = ok and ns.PlayerName(rowName)
            if clean then rosterCache[clean:lower()] = true end
        end
    end
    name = (name or ""):lower()
    if rosterCache[name] then return true end
    for k in pairs(rosterCache) do
        if ns.SenderIs(k, name) or ns.SenderIs(name, k) then return true end
    end
    return false
end

local function Expire(now)
    for key, p in pairs(partial) do
        if now - (p.at or now) > PARTIAL_TTL then
            Dbg("dropped partial board from " .. tostring(p.from) .. " (" .. p.got .. "/" .. p.n .. ", timed out)")
            partial[key] = nil
        end
    end
end

function ns.HandleMessage(prefix, text, channel, sender)
    if prefix ~= ns.PREFIX or type(text) ~= "string" or #text > 255 then return end
    local reply = ns.Plain(sender)
    local from = ns.PlayerName(sender)
    if not from or not ns.db then return end
    local char, me = ns.Me()
    if ns.SenderIs(from, me) then return end
    local f = {}
    for part in (text .. SEP):gmatch("(.-)" .. SEP) do f[#f + 1] = part end
    local kind = f[1]
    local now = ns.Now()
    ns.sync.got = ns.sync.got + 1
    ns.sync.lastRecv = { at = now, from = from, label = Label(text), channel = channel }
    Dbg("got " .. Label(text) .. " from " .. from .. " (" .. tostring(channel) .. ")")
    Expire(now)
    local guild = ns.db.guild
    if kind == "H" then
        local name, hash, priv = ns.PlayerName(f[3]), f[4], f[5] == "1"
        if not name or not ns.SenderIs(from, name) then return end
        local version = ns.Clean(f[2], 12)
        ns.sync.peers[name] = { version = version, private = priv, at = now }
        local rec = guild[name]
        if priv then
            guild[name] = { ts = now, private = true, version = version, reply = reply }
        elseif not rec or rec.hash ~= hash or rec.private then
            if rec then rec.ts = now rec.version = version rec.reply = reply end
            local delay = 1 + math.random() * 5
            C_Timer.After(delay, function() ns.RequestBoard(name, reply) end)
        else
            rec.ts, rec.version, rec.reply = now, version, reply
        end
        ns.RequestRefresh(1)
    elseif kind == "R" then
        if ns.SameName(f[2], me) and channel == "WHISPER" then SendBoard(reply) end
    elseif kind == "P" then
        local name = ns.PlayerName(f[2]) or from
        if not ns.SenderIs(from, name) then name = from end
        local peer = ns.sync.peers[name]
        guild[name] = { ts = now, private = true, version = peer and peer.version, reply = reply }
        ns.RequestRefresh(1)
    elseif kind == "B" then
        local name, hash, i, n, data = ns.PlayerName(f[2]), f[3], tonumber(f[4]), tonumber(f[5]), f[6] or ""
        if not name or not ns.SenderIs(from, name) or not i or not n or n > 20 or i < 1 or i > n then return end
        local key = name .. "\0" .. tostring(hash)
        local p = partial[key]
        if not p then
            -- a new board from this sender replaces any older half-received one
            for k2, old in pairs(partial) do if old.from == name then partial[k2] = nil end end
            p = { n = n, parts = {}, got = 0, from = name }
            partial[key] = p
        end
        p.at = now
        if not p.parts[i] then p.parts[i] = data p.got = p.got + 1 end
        if p.got == p.n then
            partial[key] = nil
            local board = ns.DecodeBoard(table.concat(p.parts))
            if board then
                local peer = ns.sync.peers[name]
                guild[name] = { ts = now, hash = hash, board = board, private = false,
                                version = peer and peer.version, reply = reply }
                Dbg("board from " .. name .. " complete (" .. n .. " parts)")
                ns.Prune()
                ns.RequestRefresh(0.5)
            else
                Dbg("board from " .. name .. " could not be read")
            end
        end
    elseif kind == "S" then
        if not char or not ns.SameName(f[2], me) then return end
        if not ns.InGuild(from) then Dbg("ignored suggestion from " .. from .. ": not in your guild roster") return end
        local s = ns.AddSuggestion(char, from, f[3], f[4], f[5])
        if s then
            s.reply = reply ~= from and reply or nil
            ns.Print(from .. " suggested a card: " .. s.title .. ". Open the inbox to accept or decline.")
            ns.RequestRefresh(0.3)
        end
    elseif kind == "A" then
        local title = ns.Clean(f[2], ns.TITLE_MAX)
        ns.Print(from .. (f[3] == "1" and " accepted" or " declined") .. " your suggestion: " .. title)
    end
end

---------------------------------------------------------------------------
-- Status
---------------------------------------------------------------------------
local function Ago(ts)
    if type(ts) ~= "number" then return "never" end
    local d = math.max(0, ns.Now() - ts)
    if d < 60 then return d .. "s ago" end
    return ns.FormatTime(d) .. " ago"
end

function ns.SyncStatusLines()
    local s, out = ns.sync, {}
    out[#out + 1] = "Prefix " .. ns.PREFIX .. ": " .. (ns.prefixOk and "registered" or "NOT registered") ..
        (s.prefixResult and (" (" .. s.prefixResult .. ")") or "") .. "   debug " .. ((ns.db and ns.db.options.debug) and "on" or "off")
    out[#out + 1] = "In a guild: " .. (InGuildNow() and "yes" or "no") .. "   last hello sent: " .. Ago(s.lastHelloAt) ..
        "   sent " .. s.sent .. ", got " .. s.got .. ", queued " .. #queue
    if s.lastRecv then
        out[#out + 1] = "Last received: " .. s.lastRecv.label .. " from " .. s.lastRecv.from .. ", " .. Ago(s.lastRecv.at)
    else
        out[#out + 1] = "Last received: nothing yet"
    end
    if s.lastFail then out[#out + 1] = "Last send failure: " .. s.lastFail.label .. ", " .. s.lastFail.reason .. ", " .. Ago(s.lastFail.at) end
    local names = {}
    for name in pairs(ns.db and ns.db.guild or {}) do names[name] = true end
    for name in pairs(s.peers) do names[name] = true end
    local list = {}
    for name in pairs(names) do list[#list + 1] = name end
    table.sort(list)
    out[#out + 1] = "Guildies seen: " .. #list
    for _, name in ipairs(list) do
        local rec, peer = ns.db.guild[name], s.peers[name]
        local version = (peer and peer.version) or (rec and rec.version) or "?"
        local priv = (peer and peer.private) or (rec and rec.private)
        local age = rec and rec.board and Ago(rec.ts) or (priv and "private" or "no board yet")
        out[#out + 1] = "  " .. name .. "  v" .. version .. "  " .. (priv and "private" or "public") .. "  board: " .. age
    end
    local pend = 0
    for _, p in pairs(partial) do
        pend = pend + 1
        out[#out + 1] = "  partial board from " .. tostring(p.from) .. ": " .. p.got .. "/" .. p.n .. ", last part " .. Ago(p.at)
    end
    if pend == 0 then out[#out + 1] = "Partial boards: none" end
    return out
end

ns.On("CHAT_MSG_ADDON", function(...) ns.HandleMessage(...) end)

ns.On("PLAYER_LOGIN", function()
    ns.RegisterPrefix()
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(3, ns.Hello)
    C_Timer.After(20, ns.Hello)
    C_Timer.After(60, ns.Hello)
    if C_Timer.NewTicker then C_Timer.NewTicker(900, ns.Hello) end
end)

-- Joining a guild mid-session: announce once the roster says so.
ns.On("PLAYER_GUILD_UPDATE", function()
    if InGuildNow() and not ns.sync.lastHelloAt and C_Timer and C_Timer.After then C_Timer.After(5, ns.Hello) end
end)

-- Re-announce (debounced) when our board changes.
function ns.MaybeAnnounce()
    if ns.announcePending then return end
    ns.announcePending = true
    C_Timer.After(10, function()
        ns.announcePending = false
        local char = ns.Me()
        if not char then return end
        local hash = "-"
        if ns.CanShare(char) then
            local _, h = ns.MyShare()
            hash = h or "-"
        end
        if hash ~= ns.lastHelloHash then ns.Hello() end
    end)
end
