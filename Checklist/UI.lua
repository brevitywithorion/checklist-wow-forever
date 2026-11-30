-- Checklist board UI: movable/resizable frame, Next 3 plan, swimlanes of cards
-- with 3 detail levels, guild board viewer, suggestion inbox. Attune-like look:
-- dark parchment panels, gold borders, an icon on every row.
-- v0.1.4: unpin tucks a card into a strip; drag reorders within a lane.
local _, ns = ...

local LANE_W = 176
local HEADER_H, PLAN_H, STATUS_H = 30, 30, 20
local GOLD = { 0.90, 0.75, 0.35, 1 }
local DIM = { 0.45, 0.35, 0.18, 1 }
local STATE_BORDER = {
    [0] = { 0.40, 0.33, 0.22, 1 },
    [1] = { 0.93, 0.78, 0.38, 1 },
    [2] = { 0.35, 0.75, 0.35, 1 },
}
local TEX_DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"
local TEX_TODO = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t"
local TEX_LOCK = "|TInterface\\PetBattles\\PetBattle-LockIcon:12|t"
local TEX_PIN = "|TInterface\\COMMON\\FavoritesIcon:14|t"

ns.detail = {}          -- card id -> 1 low, 2 medium, 3 full (session only)
ns.laneOffset = 0
ns.viewing = nil        -- nil = my board, else a guildie's "First Surname"
ns.showHidden = false

local function Backdrop(f, bg, border, dialog)
    if not f.SetBackdrop then return end
    if dialog then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                        edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    else
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    end
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

-- Layering: keep a child drawn above its parent's backdrop (v0.1.1 fix).
local function Above(child, parent, n)
    if child and parent and child.SetFrameLevel and parent.GetFrameLevel then
        local lvl = parent:GetFrameLevel()
        if type(lvl) == "number" then child:SetFrameLevel(lvl + (n or 1)) end
    end
    return child
end
ns.Above = Above

local function Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Above(b, parent, 2)
    b:SetSize(width or 60, 20)
    Backdrop(b, { 0.14, 0.11, 0.08, 1 }, { 0.55, 0.42, 0.18, 1 })
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(label)
    b.label = fs
    b:SetScript("OnEnter", function(self) if self.SetBackdropColor then self:SetBackdropColor(0.32, 0.22, 0.08, 1) end end)
    b:SetScript("OnLeave", function(self) if self.SetBackdropColor then self:SetBackdropColor(0.14, 0.11, 0.08, 1) end end)
    b:SetScript("OnClick", function(self, mouse) pcall(onClick, self, mouse) end)
    return b
end
ns.UIButton = Button

---------------------------------------------------------------------------
-- Small popup menu (used by cards and the minimap button)
---------------------------------------------------------------------------
local menu, catcher
function ns.ShowMenu(anchor, items)
    if not menu then
        catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:RegisterForClicks("AnyUp")
        catcher:SetScript("OnClick", function() menu:Hide() catcher:Hide() end)
        menu = CreateFrame("Frame", "ChecklistMenu", UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
        Backdrop(menu, { 0.06, 0.045, 0.03, 0.97 }, GOLD)
        menu.buttons = {}
    end
    for _, b in ipairs(menu.buttons) do b:Hide() end
    local width = 168
    for _, item in ipairs(items) do width = math.max(width, 24 + #item.text * 6) end
    width = math.min(width, 280)
    for i, item in ipairs(items) do
        local b = menu.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            Above(b, menu, 1)
            b:SetHeight(18)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 8, 0)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            menu.buttons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
        b:SetPoint("RIGHT", -4, 0)
        b.text:SetText(item.disabled and ("|cff777777" .. item.text .. "|r") or item.text)
        b:SetScript("OnClick", function()
            menu:Hide() catcher:Hide()
            if not item.disabled and item.func then
                local ok, err = pcall(item.func)
                if not ok then ns.Print("menu error: " .. tostring(err)) end
            end
        end)
        b:Show()
    end
    menu:SetSize(width, #items * 18 + 8)
    menu:ClearAllPoints()
    if anchor then menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2) else
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
    end
    catcher:Show()
    menu:Show()
    if menu.Raise then menu:Raise() end
end

---------------------------------------------------------------------------
-- Text input popups
---------------------------------------------------------------------------
local function EditText(dialog)
    local box = dialog.editBox or dialog.EditBox
    return box and box:GetText() or ""
end

local function SplitNote(text)
    local title, note = text:match("^(.-)%s*//%s*(.*)$")
    if title then return title, note end
    return text, ""
end

function ns.PromptAddCard()
    StaticPopupDialogs["CHECKLIST_ADD"] = StaticPopupDialogs["CHECKLIST_ADD"] or {
        text = "New custom card (title // optional note):", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 120, timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(self)
            local char = ns.Me()
            if not char then return end
            local title, note = SplitNote(EditText(self))
            local card, err = ns.AddCustom(char, title, note)
            if not card then ns.Print("Card not added: " .. tostring(err)) end
            ns.RequestRefresh(0.1)
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            if parent and parent.button1 then parent.button1:Click() end
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
    StaticPopup_Show("CHECKLIST_ADD")
end

function ns.PromptSuggest(target)
    if not target then return end
    StaticPopupDialogs["CHECKLIST_SUGGEST"] = StaticPopupDialogs["CHECKLIST_SUGGEST"] or {
        text = "Suggest a card to %s (title // optional note):", button1 = "Send", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 120, timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(self, data)
            local title, note = SplitNote(EditText(self))
            local ok, err = ns.SendSuggestion(data, title, note, "CUSTOM")
            ns.Print(ok and ("Suggestion sent to " .. data .. ".") or ("Not sent: " .. tostring(err)))
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            if parent and parent.button1 then parent.button1:Click() end
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
    StaticPopup_Show("CHECKLIST_SUGGEST", target, nil, target)
end

---------------------------------------------------------------------------
-- Guild board -> display cards
---------------------------------------------------------------------------
local defCache
local function DefById(id, board)
    if not defCache then
        defCache = {}
        for _, g in ipairs(ns.GOALS) do defCache[g.id] = g end
        for _, cd in ipairs(ns.COOLDOWNS) do
            defCache[cd.id] = { id = cd.id, lane = "PROF", title = cd.title, med = "Profession cooldown.", prio = 42 }
        end
    end
    if defCache[id] then return defCache[id] end
    local prof = id:match("^prof_(%a+)$")
    if prof then
        local name = prof:gsub("^%l", string.upper)
        return { id = id, lane = "PROF", title = name .. " to 300", prio = 40 }
    end
    if id == "gear_bis" then return ns.GearGoal(board.class, board.spec ~= "" and board.spec or nil) end
    return nil
end

function ns.GuildCards(name)
    local rec = ns.db and ns.db.guild[name]
    local board = rec and rec.board
    if not board then return {} end
    local cards = {}
    for id, st in pairs(board.states) do
        local g = DefById(id, board)
        if g then
            cards[#cards + 1] = { id = id, goal = g, lane = g.lane, state = st.s, pct = st.p and st.p / 100 or (st.s == 2 and 1 or nil),
                                  text = st.p and (st.p .. "%") or nil }
        end
    end
    for i, c in ipairs(board.custom) do
        cards[#cards + 1] = { id = "gc" .. i, goal = { id = "gc" .. i, lane = "CUSTOM", title = c.title, custom = true, prio = 50 },
                              lane = "CUSTOM", state = c.s }
    end
    return cards
end

-- "Who's here": guildies' states for one goal.
local function WhoLine(id)
    local parts = {}
    for name, rec in pairs(ns.db and ns.db.guild or {}) do
        local st = rec.board and rec.board.states[id]
        if st and #parts < 6 then
            parts[#parts + 1] = name .. (st.s == 2 and " (done)" or st.p and (" (" .. st.p .. "%)") or "")
        end
    end
    table.sort(parts)
    return #parts > 0 and ("Guild: " .. table.concat(parts, ", ")) or nil
end

---------------------------------------------------------------------------
-- Card frames
---------------------------------------------------------------------------
local function CardMenu(card)
    local char = ns.Me()
    if ns.viewing then
        ns.ShowMenu(nil, { { text = "Suggest a card to " .. ns.viewing, func = function() ns.PromptSuggest(ns.viewing) end } })
        return
    end
    if not char then return end
    local tucked = card.hidden and not ns.showHidden
    local items = {
        { text = card.pinned and "Unpin from Next 3" or "Pin to Next 3", func = function() ns.TogglePin(char, card.id) ns.Refresh() end },
        { text = char.manual[card.id] and "Undo manual tick" or "Mark done", func = function() ns.ToggleManual(char, card.id) ns.Refresh() end },
        { text = card.hidden and "Pin" or "Unpin", func = function()
            ns.SetUnpinned(char, card.id, not card.hidden)
            ns.Refresh()
        end },
        { text = "Move up", disabled = tucked, func = function() ns.NudgeCard(card, -1) end },
        { text = "Move down", disabled = tucked, func = function() ns.NudgeCard(card, 1) end },
    }
    table.insert(items, 1, { text = "Edit card", func = function() ns.OpenEditor(card) end })
    if card.goal.custom then
        items[#items + 1] = { text = "Delete custom card", func = function() ns.RemoveCustom(char, card.id) ns.Refresh() end }
    elseif card.goal.edited or char.manual[card.id] then
        items[#items + 1] = { text = "Reset to default", func = function() ns.ResetCard(char, card.id) ns.Refresh() end }
    end
    items[#items + 1] = { text = "Show ID (debug)", func = function()
        local c = card.goal.check
        ns.Print(card.id .. (c and (" check=" .. tostring(c.k) .. " id=" .. tostring(c.id or c.name or c.spell)) or ""))
    end }
    ns.ShowMenu(nil, items)
end

local function NewCard(parent)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Above(f, parent, 1)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Backdrop(f, { 0.10, 0.08, 0.055, 0.96 }, STATE_BORDER[0])
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(20, 20)
    f.icon:SetPoint("TOPLEFT", 5, -5)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 5, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(true)
    f.right = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.right:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -1)
    f.right:SetJustifyH("LEFT")
    f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")
    f.body:SetSpacing(2)
    f.barBg = f:CreateTexture(nil, "BORDER")
    f.barBg:SetColorTexture(0.2, 0.16, 0.1, 1)
    f.barBg:SetHeight(3)
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetColorTexture(0.93, 0.78, 0.38, 1)
    f.bar:SetHeight(3)
    f.pin = CreateFrame("Button", nil, f, "BackdropTemplate")
    Above(f.pin, f, 2)
    f.pin:SetSize(16, 16)
    f.pin:SetPoint("TOPRIGHT", -4, -4)
    Backdrop(f.pin, { 0.16, 0.12, 0.06, 1 }, GOLD)
    f.pin.icon = f.pin:CreateTexture(nil, "ARTWORK")
    f.pin.icon:SetSize(12, 12)
    f.pin.icon:SetPoint("CENTER")
    f.pin.icon:SetTexture("Interface\\COMMON\\FavoritesIcon")
    f.pin:SetScript("OnClick", function(self)
        local card = self:GetParent().card
        if not card or ns.viewing then return end
        local char = ns.Me()
        if not char then return end
        ns.SetUnpinned(char, card.id, not card.hidden)
        ns.Refresh()
    end)
    f.pin:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then self:SetBackdropColor(0.32, 0.22, 0.08, 1) end
        local card = self:GetParent().card
        local title = (card and card.hidden) and "Pin" or "Unpin"
        local line = (card and card.hidden) and "Put this card back in its lane."
            or "Tuck this card into the Unpinned strip. Progress stays on this character."
        if type(GameTooltip) == "table" and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title, GOLD[1], GOLD[2], GOLD[3], 1, true)
            GameTooltip:AddLine(line, 0.8, 0.75, 0.6, true)
            GameTooltip:Show()
        end
    end)
    f.pin:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then self:SetBackdropColor(0.16, 0.12, 0.06, 1) end
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    end)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if ns.viewing or not self.card then return end
        if ns.BeginCardDrag(self) then self.suppressClick = true end
    end)
    f:SetScript("OnDragStop", function(self)
        if ns.drag then ns.EndCardDrag(true) end
        if C_Timer and C_Timer.After then
            local frame = self
            C_Timer.After(0.15, function() frame.suppressClick = nil end)
        end
    end)
    f:SetScript("OnClick", function(self, mouse)
        local card = self.card
        if not card then return end
        if self.suppressClick then self.suppressClick = nil return end
        if mouse == "RightButton" then CardMenu(card) return end
        local d = ns.detail[card.id] or 1
        if IsShiftKeyDown and IsShiftKeyDown() then d = 3 else d = d % 3 + 1 end
        ns.detail[card.id] = d
        ns.Render()
    end)
    f:SetScript("OnEnter", function(self)
        if not self.card or type(GameTooltip) ~= "table" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.card.goal.title, GOLD[1], GOLD[2], GOLD[3], 1, true)
        if self.card.goal.unverified then GameTooltip:AddLine("IDs not yet confirmed on Forever.", 1, 0.5, 0.3, true) end
        if self.card.goal.from then GameTooltip:AddLine("Suggested by " .. self.card.goal.from, 0.6, 0.8, 1, true) end
        if self.card.hidden then GameTooltip:AddLine("Unpinned on this character. Pin puts it back.", 0.75, 0.65, 0.4, true) end
        GameTooltip:AddLine("Click: more detail. Shift-click: full. Drag to reorder. Right-click: options.", 0.8, 0.75, 0.6, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
    return f
end

local STATE_TEXT = { [0] = "to do", [1] = "in progress", [2] = "done" }

local function FillCard(f, card, width)
    f.card = card
    local g = card.goal
    local d = ns.detail[card.id] or 1
    f:SetWidth(width)
    if f.SetAlpha then f:SetAlpha(ns.drag and ns.drag.id == card.id and 0.4 or 1) end
    f.icon:SetTexture(g.icon or (ns.LANES[ns.LANE_INDEX[card.lane] or 7] or {}).icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if f.icon.SetDesaturated then f.icon:SetDesaturated(card.state == 2) end
    local prefix = (card.pinned and TEX_PIN or "") .. (card.blocked and TEX_LOCK or "")
    local title = g.title or card.id
    if g.custom and g.from then title = title .. " |cff99ccff*|r" end
    local titleW = width - (ns.viewing and 34 or 54)
    f.title:SetWidth(titleW)
    f.title:SetText(prefix .. (card.state == 2 and ("|cff88aa88" .. title .. "|r") or title))
    f.right:SetWidth(titleW)
    if f.pin then
        f.pin:SetShown(not ns.viewing)
        if f.pin.icon and f.pin.icon.SetDesaturated then f.pin.icon:SetDesaturated(card.hidden and true or false) end
        if f.pin.SetBackdropBorderColor then
            local tint = card.hidden and { 0.45, 0.55, 0.35, 1 } or GOLD
            f.pin:SetBackdropBorderColor(tint[1], tint[2], tint[3], 1)
        end
    end
    f.right:SetText("|cffbfae8a" .. (card.text or STATE_TEXT[card.state] or "") .. "|r")
    local border = card.blocked and { 0.6, 0.25, 0.2, 1 } or STATE_BORDER[card.state] or STATE_BORDER[0]
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(border[1], border[2], border[3], 1) end
    local lines = {}
    if d >= 2 then
        if g.med then lines[#lines + 1] = g.med end
        if card.blocked then lines[#lines + 1] = "|cffff8866Needs first: " .. card.blocked .. "|r" end
    end
    if d >= 3 then
        for i, step in ipairs(g.steps or {}) do
            local mark = ""
            if step.q or step.i then
                local done = ns.viewing and card.state == 2 or (not ns.viewing and step._done)
                mark = (done and TEX_DONE or TEX_TODO) .. " "
            end
            lines[#lines + 1] = mark .. i .. ". " .. step.t
        end
        if not ns.viewing then
            local who = WhoLine(card.id)
            if who then lines[#lines + 1] = "|cff99ccff" .. who .. "|r" end
        end
        if g.unverified then lines[#lines + 1] = "|cffff9955Unverified on Forever. /checklist dump to check IDs.|r" end
    end
    local top = 40
    if f.title.GetStringHeight then
        top = math.max(40, 12 + (f.title:GetStringHeight() or 12) + (f.right:GetStringHeight() or 10))
    end
    local bodyH = 0
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", 6, -top)
    f.body:SetWidth(width - 12)
    if #lines > 0 then
        f.body:SetText(table.concat(lines, "\n"))
        f.body:Show()
        bodyH = (f.body.GetStringHeight and f.body:GetStringHeight() or 12 * #lines) + 6
    else
        f.body:SetText("")
        f.body:Hide()
    end
    local h = top + bodyH + 4
    f:SetHeight(h)
    f.barBg:ClearAllPoints()
    f.barBg:SetPoint("BOTTOMLEFT", 2, 2)
    f.barBg:SetPoint("BOTTOMRIGHT", -2, 2)
    local pct = card.pct or (card.state == 2 and 1 or 0)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("BOTTOMLEFT", 2, 2)
    f.bar:SetWidth(math.max((width - 4) * math.min(pct, 1), 0.01))
    if card.state == 2 then f.bar:SetColorTexture(0.35, 0.75, 0.35, 1) else f.bar:SetColorTexture(0.93, 0.78, 0.38, 1) end
    f:Show()
    return h
end

---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------
local function SaveGeometry(frame)
    local o = ns.db.options.frame
    local point, _, rel, x, y = frame:GetPoint(1)
    o.point, o.rel, o.x, o.y = point, rel, x, y
    o.w, o.h = math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5)
end

local function LaneColumn(parent, index)
    local col = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Above(col, parent, 2)
    Backdrop(col, { 0.05, 0.04, 0.03, 0.85 }, DIM)
    col.head = col:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    col.head:SetPoint("TOPLEFT", 26, -6)
    col.headIcon = col:CreateTexture(nil, "ARTWORK")
    col.headIcon:SetSize(16, 16)
    col.headIcon:SetPoint("TOPLEFT", 6, -4)
    col.count = col:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    col.count:SetPoint("TOPRIGHT", -8, -7)
    col.scroll = CreateFrame("ScrollFrame", "ChecklistLaneScroll" .. index, col, "UIPanelScrollFrameTemplate")
    col.scroll:SetPoint("TOPLEFT", 4, -24)
    col.scroll:SetPoint("BOTTOMRIGHT", -24, 4)
    Above(col.scroll, col, 1)
    col.content = CreateFrame("Frame", nil, col.scroll)
    Above(col.content, col.scroll, 1)
    col.content:SetSize(LANE_W - 30, 10)
    col.scroll:SetScrollChild(col.content)
    col.cards = {}
    col.headerBtn = CreateFrame("Button", nil, col)
    Above(col.headerBtn, col, 3)
    col.headerBtn:SetPoint("TOPLEFT", 0, 0)
    col.headerBtn:SetPoint("TOPRIGHT", 0, 0)
    col.headerBtn:SetHeight(22)
    col.headerBtn:RegisterForClicks("RightButtonUp")
    col.headerBtn:SetScript("OnClick", function()
        if ns.viewing or not col.laneKey then return end
        local laneKey = col.laneKey
        ns.ShowMenu(nil, {
            { text = "Reset order in this lane", func = function()
                local char = ns.Me()
                if not char then return end
                ns.ResetOrder(char, laneKey)
                ns.Print("Lane order reset. Unpinned cards stay unpinned.")
                ns.Refresh()
            end },
            { text = "Reset all card order", func = function()
                local char = ns.Me()
                if not char then return end
                ns.ResetOrder(char)
                ns.Print("Card order reset. Unpinned cards stay unpinned.")
                ns.Refresh()
            end },
        })
    end)
    col.headerBtn:SetScript("OnEnter", function()
        if ns.viewing or type(GameTooltip) ~= "table" or not GameTooltip.SetOwner then return end
        GameTooltip:SetOwner(col.headerBtn, "ANCHOR_RIGHT")
        GameTooltip:SetText("Right-click to reset card order", GOLD[1], GOLD[2], GOLD[3], 1, true)
        GameTooltip:Show()
    end)
    col.headerBtn:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    end)
    return col
end

function ns.CreateFrame()
    if ns.frame then return ns.frame end
    local o = ns.db.options.frame
    local f = CreateFrame("Frame", "ChecklistFrame", UIParent, "BackdropTemplate")
    ns.frame = f
    f:SetSize(o.w, o.h)
    f:SetScale(o.scale or 1)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetFrameLevel(10)
    if o.point then f:SetPoint(o.point, UIParent, o.rel or o.point, o.x or 0, o.y or 0) else f:SetPoint("CENTER") end
    Backdrop(f, { 0.06, 0.045, 0.03, 0.95 }, GOLD, true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if f.SetResizable then f:SetResizable(true) end
    if f.SetResizeBounds then f:SetResizeBounds(380, 260, 1800, 1100) end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not ns.db.options.locked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SaveGeometry(self) end)
    f:SetScript("OnShow", function(self) if self.Raise then self:Raise() end ns.Render() end)
    f:SetScript("OnMouseDown", function(self) if self.Raise then self:Raise() end end)
    f:Hide()
    local found = false
    for _, n in ipairs(UISpecialFrames or {}) do if n == "ChecklistFrame" then found = true end end
    if not found and UISpecialFrames then table.insert(UISpecialFrames, "ChecklistFrame") end

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText("Checklist")
    f.owner = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.owner:SetPoint("LEFT", f.title, "RIGHT", 10, -1)

    local close = Button(f, "x", 20, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -10)
    f.inboxBtn = Button(f, "Inbox", 64, function() ns.ToggleInbox() end)
    f.inboxBtn:SetPoint("RIGHT", close, "LEFT", -4, 0)
    f.guildBtn = Button(f, "Guild", 52, function() ns.ToggleGuildList() end)
    f.guildBtn:SetPoint("RIGHT", f.inboxBtn, "LEFT", -4, 0)
    f.meBtn = Button(f, "My board", 64, function() ns.viewing = nil ns.Render() end)
    f.meBtn:SetPoint("RIGHT", f.guildBtn, "LEFT", -4, 0)
    f.addBtn = Button(f, "+ Card", 52, function()
        if ns.viewing then ns.PromptSuggest(ns.viewing) else ns.PromptAddCard() end
    end)
    f.addBtn:SetPoint("RIGHT", f.meBtn, "LEFT", -4, 0)

    -- Next 3 plan bar
    local plan = CreateFrame("Frame", nil, f, "BackdropTemplate")
    Above(plan, f, 2)
    Backdrop(plan, { 0.12, 0.09, 0.05, 0.95 }, DIM)
    plan:SetPoint("TOPLEFT", 10, -(HEADER_H + 6))
    plan:SetPoint("TOPRIGHT", -10, -(HEADER_H + 6))
    plan:SetHeight(PLAN_H - 4)
    plan.label = plan:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    plan.label:SetPoint("LEFT", 8, 0)
    plan.label:SetText("NEXT UP:")
    plan.items = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, plan)
        Above(b, plan, 1)
        b:SetHeight(PLAN_H - 6)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH("LEFT")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetScript("OnClick", function(self)
            if self.card then
                ns.detail[self.card.id] = 3
                local idx = ns.LANE_INDEX[self.card.lane] or 1
                local visible = ns.VisibleLaneCount()
                if idx <= ns.laneOffset or idx > ns.laneOffset + visible then
                    ns.laneOffset = math.max(0, math.min(idx - 1, #ns.LANES - visible))
                end
                ns.Render()
            end
        end)
        plan.items[i] = b
    end
    f.plan = plan

    -- Lane pager
    f.prev = Button(f, "<", 20, function() ns.laneOffset = math.max(0, ns.laneOffset - 1) ns.Render() end)
    f.next = Button(f, ">", 20, function()
        ns.laneOffset = math.min(#ns.LANES - ns.VisibleLaneCount(), ns.laneOffset + 1) ns.Render()
    end)

    f.lanes = {}
    for i = 1, #ns.LANES do f.lanes[i] = LaneColumn(f, i) end
    Above(f.prev, f, 8)
    Above(f.next, f, 8)

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.status:SetPoint("BOTTOMLEFT", 14, 9)
    f.status:SetJustifyH("LEFT")

    local grip = CreateFrame("Button", nil, f)
    Above(grip, f, 8)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -6, 6)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() SaveGeometry(f) ns.Render() end)
    f:SetScript("OnSizeChanged", function() if f:IsShown() and not ns.rendering then ns.RequestRefresh(0.05) end end)

    f.strip = CreateFrame("Frame", nil, f, "BackdropTemplate")
    Above(f.strip, f, 3)
    Backdrop(f.strip, { 0.08, 0.06, 0.04, 0.95 }, DIM)
    f.strip.label = f.strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.strip.label:SetPoint("LEFT", 8, 0)
    f.strip.label:SetJustifyH("LEFT")
    f.strip.scroll = CreateFrame("ScrollFrame", nil, f.strip)
    Above(f.strip.scroll, f.strip, 1)
    f.strip.scroll:SetPoint("TOPLEFT", 96, -5)
    f.strip.scroll:SetPoint("BOTTOMRIGHT", -6, 5)
    f.strip.child = CreateFrame("Frame", nil, f.strip.scroll)
    f.strip.child:SetSize(10, 24)
    f.strip.scroll:SetScrollChild(f.strip.child)
    f.strip.chips = {}
    f.strip:EnableMouseWheel(true)
    f.strip.scroll:EnableMouseWheel(true)
    f.strip:SetScript("OnMouseWheel", function(_, delta) ns.ScrollStrip(delta) end)
    f.strip.scroll:SetScript("OnMouseWheel", function(_, delta) ns.ScrollStrip(delta) end)
    f.strip:Hide()
    return f
end

function ns.VisibleLaneCount()
    local f = ns.frame
    local w = f and f:GetWidth() or 760
    return math.max(1, math.min(#ns.LANES, math.floor((w - 50) / (LANE_W + 4))))
end

function ns.CardsInLane(lane)
    local list = {}
    local cards = ns.BuildBoard(ns.MyContext())
    for _, c in ipairs(cards) do
        if c.lane == lane then list[#list + 1] = c end
    end
    return list
end

function ns.NudgeCard(card, delta)
    local char = ns.Me()
    if not char or not card then return end
    if card.hidden and not ns.showHidden then
        return ns.Print("Pin the card back before moving it.")
    end
    local ok, err = ns.MoveCard(char, card.lane, ns.CardsInLane(card.lane), card.id, delta, ns.showHidden)
    if not ok and err == "edge" then
        ns.Print(delta < 0 and "Already at the top of the lane." or "Already at the bottom of the lane.")
    elseif ok then
        ns.Refresh()
    end
end

function ns.ScrollStrip(delta)
    local strip = ns.frame and ns.frame.strip
    local scroll = strip and strip.scroll
    if not scroll or not scroll.GetHorizontalScroll or not scroll.SetHorizontalScroll then return end
    local cur = scroll:GetHorizontalScroll() or 0
    local childW = strip.child and strip.child.GetWidth and strip.child:GetWidth() or 0
    local viewW = scroll.GetWidth and scroll:GetWidth() or 0
    local maxScroll = math.max((childW or 0) - (viewW or 0), 0)
    local step = (delta or 0) > 0 and -48 or 48
    scroll:SetHorizontalScroll(math.max(0, math.min(maxScroll, cur + step)))
end

local function LaneBorder(col, color)
    if col and col.SetBackdropBorderColor then
        col:SetBackdropBorderColor(color[1], color[2], color[3], color[4] or 1)
    end
end

local function EnsureDragVisuals()
    if ns.dragGhost then return end
    local ghost = CreateFrame("Frame", "ChecklistDragGhost", UIParent, "BackdropTemplate")
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetFrameLevel(200)
    Backdrop(ghost, { 0.12, 0.09, 0.05, 0.94 }, GOLD)
    ghost:SetSize(180, 32)
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetSize(18, 18)
    ghost.icon:SetPoint("LEFT", 6, 0)
    ghost.title = ghost:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ghost.title:SetPoint("LEFT", ghost.icon, "RIGHT", 6, 0)
    ghost.title:SetPoint("RIGHT", -8, 0)
    ghost.title:SetJustifyH("LEFT")
    ghost.title:SetWordWrap(false)
    ghost:SetScript("OnUpdate", function() ns.UpdateCardDrag() end)
    ghost:Hide()
    ns.dragGhost = ghost

    local line = CreateFrame("Frame", "ChecklistDropLine", UIParent, "BackdropTemplate")
    line:SetFrameStrata("TOOLTIP")
    line:SetFrameLevel(180)
    line:SetHeight(4)
    Backdrop(line, { 0.98, 0.86, 0.35, 1 }, { 1, 0.95, 0.6, 1 })
    line.bar = line:CreateTexture(nil, "ARTWORK")
    line.bar:SetColorTexture(0.98, 0.86, 0.35, 1)
    line.bar:SetPoint("TOPLEFT", 0, 0)
    line.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    line:Hide()
    ns.dropLine = line
end

local function CursorIn(frame)
    if not frame or not frame.GetLeft or not GetCursorPosition then return false end
    local left, right = frame:GetLeft(), frame:GetRight()
    local top, bottom = frame:GetTop(), frame:GetBottom()
    if type(left) ~= "number" or type(right) ~= "number" or type(top) ~= "number" or type(bottom) ~= "number" then
        return false
    end
    local scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
    if type(scale) ~= "number" or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    x, y = x / scale, y / scale
    return x >= left and x <= right and y >= bottom and y <= top, y
end

function ns.BeginCardDrag(cardFrame)
    if ns.viewing or not cardFrame or not cardFrame.card or ns.drag then return end
    EnsureDragVisuals()
    local card = cardFrame.card
    local col = cardFrame.laneCol
    if not col then return end
    ns.drag = { id = card.id, lane = card.lane, col = col, frame = cardFrame, sourceIndex = nil, dest = nil, inside = false }
    cardFrame.suppressClick = true
    if cardFrame.SetAlpha then cardFrame:SetAlpha(0.4) end
    local ghost = ns.dragGhost
    ghost.icon:SetTexture(card.goal.icon or (ns.LANES[ns.LANE_INDEX[card.lane] or 7] or {}).icon
        or "Interface\\Icons\\INV_Misc_QuestionMark")
    ghost.title:SetText(card.goal.title or card.id)
    local w = cardFrame.GetWidth and cardFrame:GetWidth() or 180
    if type(w) == "number" then ghost:SetWidth(math.max(120, w)) end
    ghost:Show()
    LaneBorder(col, GOLD)
    -- The button is still down here; the mouse-up check is for later frames.
    ns.drag.hold = true
    ns.UpdateCardDrag()
    if ns.drag then ns.drag.hold = nil end
    return true
end

function ns.UpdateCardDrag()
    local drag = ns.drag
    local ghost = ns.dragGhost
    if not drag or not ghost or not ghost:IsShown() then return end
    if not drag.hold and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        ns.EndCardDrag(true)
        return
    end
    local scale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    if type(scale) ~= "number" or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    if type(x) == "number" and type(y) == "number" then
        ghost:ClearAllPoints()
        ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale + 14)
    end
    local col = drag.col
    local inside, cy = CursorIn(col)
    drag.inside = inside and true or false
    if ghost.SetBackdropBorderColor then
        if drag.inside then ghost:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
        else ghost:SetBackdropBorderColor(0.65, 0.22, 0.16, 1) end
    end
    local line = ns.dropLine
    if not drag.inside or type(cy) ~= "number" then
        drag.dest = nil
        if line then line:Hide() end
        return
    end
    local frames = {}
    for _, cf in ipairs(col.cards or {}) do
        if cf:IsShown() and cf.card then frames[#frames + 1] = cf end
    end
    local sourceIndex
    for i, cf in ipairs(frames) do
        if cf.card.id == drag.id then sourceIndex = i break end
    end
    local dropIndex = #frames + 1
    for i, cf in ipairs(frames) do
        local top, bottom = cf:GetTop(), cf:GetBottom()
        if type(top) == "number" and type(bottom) == "number" and cy >= (top + bottom) / 2 then
            dropIndex = i
            break
        end
    end
    local dest = dropIndex
    if sourceIndex and dropIndex > sourceIndex then dest = dropIndex - 1 end
    drag.sourceIndex = sourceIndex
    drag.dest = dest
    if line and #frames > 0 then
        line:SetParent(col.content)
        line:ClearAllPoints()
        local anchor = frames[dropIndex]
        if anchor then
            line:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 0)
            line:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 0)
        else
            local last = frames[#frames]
            line:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
            line:SetPoint("TOPRIGHT", last, "BOTTOMRIGHT", 0, -2)
        end
        line:SetHeight(4)
        Above(line, col.content, 6)
        line:Show()
    elseif line then
        line:Hide()
    end
    local scroll = col.scroll
    if scroll and scroll.GetVerticalScroll and scroll.SetVerticalScroll then
        local sTop, sBot = scroll:GetTop(), scroll:GetBottom()
        if type(sTop) == "number" and type(sBot) == "number" then
            local cur = scroll:GetVerticalScroll() or 0
            local range = (scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()) or 0
            if type(range) ~= "number" then range = 0 end
            if cy > sTop - 18 then scroll:SetVerticalScroll(math.max(0, cur - 14))
            elseif cy < sBot + 18 then scroll:SetVerticalScroll(math.min(range, cur + 14)) end
        end
    end
end

function ns.EndCardDrag(commit)
    local drag = ns.drag
    if not drag then return end
    ns.drag = nil
    if ns.dragGhost then ns.dragGhost:Hide() end
    if ns.dropLine then ns.dropLine:Hide() end
    if drag.frame and drag.frame.SetAlpha then drag.frame:SetAlpha(1) end
    LaneBorder(drag.col, DIM)
    local moved = commit and drag.inside and drag.dest and drag.sourceIndex and drag.dest ~= drag.sourceIndex
    if moved then
        local char = ns.Me()
        if char then
            ns.PlaceCard(char, drag.lane, ns.CardsInLane(drag.lane), drag.id, drag.dest, ns.showHidden)
        end
    end
    ns.Refresh()
end

local function CollectUnpinned(char, cards)
    local byLane = {}
    for _, c in ipairs(cards) do
        if c.hidden then
            byLane[c.lane] = byLane[c.lane] or {}
            table.insert(byLane[c.lane], c)
        end
    end
    local out = {}
    for _, lane in ipairs(ns.LANES) do
        local list = byLane[lane.key]
        if list then
            ns.SortCards(char, lane.key, list)
            for _, c in ipairs(list) do out[#out + 1] = c end
        end
    end
    return out
end

local function NewChip(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Above(b, parent, 2)
    b:SetHeight(24)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Backdrop(b, { 0.12, 0.09, 0.05, 1 }, { 0.55, 0.42, 0.18, 1 })
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 4, 0)
    b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.title:SetPoint("LEFT", 24, 0)
    b.title:SetPoint("RIGHT", -6, 0)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)
    b:SetScript("OnClick", function(self, mouse)
        local card = self.card
        if not card then return end
        if mouse == "RightButton" then CardMenu(card) return end
        local char = ns.Me()
        if not char then return end
        ns.SetUnpinned(char, card.id, false)
        ns.Refresh()
    end)
    b:SetScript("OnEnter", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1) end
        if not self.card or type(GameTooltip) ~= "table" or not GameTooltip.SetOwner then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.card.goal.title or self.card.id, GOLD[1], GOLD[2], GOLD[3], 1, true)
        GameTooltip:AddLine("Unpinned on this character. Click to pin it back. Progress is unchanged.", 0.8, 0.75, 0.6, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.55, 0.42, 0.18, 1) end
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    end)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, delta) ns.ScrollStrip(delta) end)
    return b
end

local function FillChip(b, card)
    b.card = card
    local g = card.goal
    local title = g.title or card.id
    if #title > 28 then title = title:sub(1, 27) .. "..." end
    b.icon:SetTexture(g.icon or (ns.LANES[ns.LANE_INDEX[card.lane] or 7] or {}).icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if b.icon.SetDesaturated then b.icon:SetDesaturated(card.state == 2) end
    b.title:SetText(card.state == 2 and ("|cff88aa88" .. title .. "|r") or title)
    local border = STATE_BORDER[card.state] or STATE_BORDER[0]
    if b.SetBackdropBorderColor then b:SetBackdropBorderColor(border[1], border[2], border[3], 1) end
    local w = math.max(96, math.min(190, 36 + #title * 5))
    b:SetWidth(w)
    b:Show()
    return w
end

local function RenderStrip(f, char, cards)
    local strip = f.strip
    if not strip then return 0 end
    local list = (not ns.viewing) and CollectUnpinned(char, cards) or {}
    local show = #list > 0 and not ns.showHidden
    if not show then
        strip:Hide()
        return 0
    end
    strip.label:SetText("|cffe6c35cUnpinned|r  " .. #list)
    local x = 0
    for i, c in ipairs(list) do
        local chip = strip.chips[i]
        if not chip then chip = NewChip(strip.child) strip.chips[i] = chip end
        local w = FillChip(chip, c)
        chip:ClearAllPoints()
        chip:SetPoint("LEFT", strip.child, "LEFT", x, 0)
        x = x + w + 4
    end
    for i = #list + 1, #strip.chips do strip.chips[i]:Hide() end
    strip.child:SetSize(math.max(x, 1), 24)
    if strip._count ~= #list and strip.scroll.SetHorizontalScroll then
        strip.scroll:SetHorizontalScroll(0)
    end
    strip._count = #list
    strip:ClearAllPoints()
    strip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, STATUS_H + 2)
    strip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, STATUS_H + 2)
    strip:SetHeight(28)
    strip:Show()
    return 32
end

function ns.Render()
    local f = ns.frame
    if not f or not f:IsShown() then return end
    ns.rendering = true
    local cards, ownerText
    local char, key = ns.Me()
    if ns.viewing then
        cards = ns.GuildCards(ns.viewing)
        local rec = ns.db.guild[ns.viewing]
        ownerText = "|cff99ccff" .. ns.viewing .. "|r" .. (rec and rec.private and " - private board" or " - read only")
        f.addBtn.label:SetText("Suggest")
    else
        local ctx = ns.MyContext()
        cards = ns.BuildBoard(ctx)
        ownerText = (key or "?") .. " - " .. ((char and char.private) and "|cffff8866private|r" or "|cff88ff88public|r")
        f.addBtn.label:SetText("+ Card")
    end
    f.owner:SetText(ownerText)
    local inboxN = char and #char.inbox or 0
    f.inboxBtn.label:SetText(inboxN > 0 and ("|cff88ff88Inbox (" .. inboxN .. ")|r") or "Inbox")

    -- plan
    local plan = ns.NextThree(cards)
    local pw = math.max((f:GetWidth() - 100) / 3, 60)
    for i = 1, 3 do
        local b = f.plan.items[i]
        b:ClearAllPoints()
        b:SetPoint("LEFT", f.plan, "LEFT", 76 + (i - 1) * pw, 0)
        b:SetWidth(pw - 6)
        local c = plan[i]
        b.card = c
        b.text:SetText(c and (i .. ") " .. c.goal.title) or (i == 1 and "|cff88aa88Nothing left. Nice.|r" or ""))
        b:SetShown(c ~= nil or i == 1)
    end

    -- lanes. Unpinned cards leave the lane (unless "show unpinned in lanes" is on)
    -- and sit in the strip so the rest of the board has the room.
    local stripH = RenderStrip(f, char, cards)
    local byLane = {}
    for _, c in ipairs(cards) do
        if ns.showHidden or not c.hidden then
            byLane[c.lane] = byLane[c.lane] or {}
            table.insert(byLane[c.lane], c)
        end
    end
    local visible = ns.VisibleLaneCount()
    ns.laneOffset = math.max(0, math.min(ns.laneOffset, #ns.LANES - visible))
    local top = HEADER_H + PLAN_H + 8
    local laneH = f:GetHeight() - top - STATUS_H - 10 - stripH
    local laneW = math.floor((f:GetWidth() - 50 - (visible - 1) * 4) / visible)
    f.prev:ClearAllPoints()
    f.prev:SetPoint("TOPLEFT", 4, -(top + laneH / 2 - 10))
    f.next:ClearAllPoints()
    f.next:SetPoint("TOPRIGHT", -4, -(top + laneH / 2 - 10))
    f.prev:SetShown(ns.laneOffset > 0)
    f.next:SetShown(ns.laneOffset + visible < #ns.LANES)
    for i, lane in ipairs(ns.LANES) do
        local col = f.lanes[i]
        local slot = i - ns.laneOffset
        if slot >= 1 and slot <= visible then
            col:ClearAllPoints()
            col:SetPoint("TOPLEFT", f, "TOPLEFT", 25 + (slot - 1) * (laneW + 4), -top)
            col:SetSize(laneW, laneH)
            col:Show()
            col.headIcon:SetTexture(lane.icon)
            col.head:SetText(lane.label)
            col.laneKey = lane.key
            local list = byLane[lane.key] or {}
            ns.SortCards(ns.viewing and nil or char, lane.key, list)
            local done = 0
            for _, c in ipairs(list) do if c.state == 2 then done = done + 1 end end
            col.count:SetText(done .. "/" .. #list)
            local y, cw = 0, laneW - 30
            col.content:SetWidth(cw)
            for j, c in ipairs(list) do
                local cf = col.cards[j]
                if not cf then cf = NewCard(col.content) col.cards[j] = cf end
                cf.laneCol = col
                cf:ClearAllPoints()
                cf:SetPoint("TOPLEFT", col.content, "TOPLEFT", 0, -y)
                y = y + FillCard(cf, c, cw) + 4
            end
            for j = #list + 1, #col.cards do col.cards[j]:Hide() end
            col.content:SetHeight(math.max(y, 10))
        else
            col:Hide()
        end
    end

    local guildN = 0
    for _ in pairs(ns.db.guild) do guildN = guildN + 1 end
    f.status:SetText(("Guild boards: %d   %s   v%s"):format(guildN, ns.syncStatus or "", ns.VERSION))
    ns.rendering = false
end

function ns.Refresh()
    if ns.frame and ns.frame:IsShown() then ns.Render() end
    if ns.guildList and ns.guildList:IsShown() then ns.RenderGuildList() end
    if ns.inbox and ns.inbox:IsShown() then ns.RenderInbox() end
    if ns.MaybeAnnounce then ns.MaybeAnnounce() end
end

function ns.ToggleWindow(force)
    local f = ns.CreateFrame()
    if force == true or (force == nil and not f:IsShown()) then f:Show() else f:Hide() end
end

---------------------------------------------------------------------------
-- Side panels: guild list and suggestion inbox
---------------------------------------------------------------------------
local function SidePanel(name, titleText)
    local p = CreateFrame("Frame", name, ns.CreateFrame(), "BackdropTemplate")
    p:SetFrameStrata("HIGH")
    if p.SetToplevel then p:SetToplevel(true) end
    Above(p, ns.frame, 20)
    p:EnableMouse(true)
    p:SetScript("OnShow", function(self) if self.Raise then self:Raise() end end)
    p:SetScript("OnMouseDown", function(self) if self.Raise then self:Raise() end end)
    p:SetSize(260, 300)
    p:SetPoint("TOPLEFT", ns.frame, "TOPRIGHT", -4, 0)
    Backdrop(p, { 0.06, 0.045, 0.03, 0.97 }, GOLD, true)
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("TOPLEFT", 14, -12)
    p.title:SetText(titleText)
    local close = Button(p, "x", 20, function() p:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -9)
    p.rows = {}
    p:Hide()
    return p
end

local function Row(p, i)
    local r = p.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, p)
    Above(r, p, 2)
    r:SetHeight(32)
    r:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 34)
    r:SetPoint("RIGHT", -12, 0)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("TOPLEFT", 2, -2)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -2)
    r.sub:SetPoint("RIGHT", -4, 0)
    r.sub:SetJustifyH("LEFT")
    p.rows[i] = r
    return r
end

function ns.RenderGuildList()
    local p = ns.guildList
    local list = {}
    for name, rec in pairs(ns.db.guild) do list[#list + 1] = { name = name, rec = rec } end
    table.sort(list, function(a, b) return a.name < b.name end)
    for i = 1, math.max(#list, #p.rows) do
        local e = list[i]
        if e and i <= 7 then
            local r = Row(p, i)
            local done, total = 0, 0
            for _, st in pairs(e.rec.board and e.rec.board.states or {}) do
                total = total + 1
                if st.s == 2 then done = done + 1 end
            end
            local cls = e.rec.board and e.rec.board.class or ""
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
            local nameText = color and ("|c" .. (color.colorStr or "ffffffff") .. e.name .. "|r") or e.name
            r.text:SetText(nameText .. (e.rec.board and e.rec.board.level and e.rec.board.level > 0 and ("  " .. e.rec.board.level) or ""))
            r.sub:SetText(e.rec.private and "private board" or (done .. "/" .. total .. " done, seen " .. ns.FormatTime(ns.Now() - (e.rec.ts or 0)) .. " ago"))
            r:SetScript("OnClick", function(_, mouse)
                if mouse == "RightButton" then ns.PromptSuggest(e.name) return end
                if e.rec.private then ns.Print(e.name .. "'s board is private.") return end
                ns.viewing = e.name
                ns.ToggleWindow(true)
                ns.Render()
            end)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:Show()
        elseif p.rows[i] then
            p.rows[i]:Hide()
        end
    end
    p.empty:SetShown(#list == 0)
    if p.statusText then
        local lines = ns.SyncStatusLines and ns.SyncStatusLines() or {}
        local keep = {}
        for i = 1, math.min(#lines, 9) do keep[i] = lines[i] end
        p.statusText:SetText(table.concat(keep, "\n"))
    end
end

function ns.ToggleGuildList()
    if not ns.guildList then
        ns.guildList = SidePanel("ChecklistGuildList", "Guild boards")
        local p = ns.guildList
        p.empty = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        p.empty:SetPoint("TOPLEFT", 14, -40)
        p.empty:SetWidth(230)
        p.empty:SetJustifyH("LEFT")
        p.empty:SetText("No guild boards yet. Guildies need Checklist installed. Boards arrive a few seconds after they log in.")
        local sync = Button(p, "Sync now", 70, function() ns.Hello() ns.Print("Asked the guild for boards.") end)
        sync:SetPoint("BOTTOMLEFT", 12, 10)
        local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("LEFT", sync, "RIGHT", 6, 0)
        hint:SetText("Click: view. Right-click: suggest.")
        p:SetHeight(430)
        p.statusText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        p.statusText:SetPoint("BOTTOMLEFT", 14, 38)
        p.statusText:SetWidth(232)
        p.statusText:SetJustifyH("LEFT")
        local refresh = Button(p, "Status", 50, function() ns.RenderGuildList() end)
        refresh:SetPoint("BOTTOMRIGHT", -12, 10)
    end
    if ns.inbox then ns.inbox:Hide() end
    if ns.editor then ns.editor:Hide() end
    if ns.guildList:IsShown() then ns.guildList:Hide() else ns.guildList:Show() ns.RenderGuildList() end
end

function ns.RenderInbox()
    local p = ns.inbox
    local char = ns.Me()
    local list = char and char.inbox or {}
    for _, r in ipairs(p.rows) do r:Hide() end
    for i, s in ipairs(list) do
        if i > 8 then break end
        local r = Row(p, i)
        r:SetHeight(32)
        r.text:SetText(s.title)
        r.sub:SetText("from " .. s.from .. (s.note ~= "" and (": " .. s.note) or ""))
        if type(r.yes) ~= "table" then
            r.yes = Button(r, "Accept", 48, function() end)
            r.yes:SetPoint("TOPRIGHT", -54, -2)
            r.no = Button(r, "Decline", 50, function() end)
            r.no:SetPoint("TOPRIGHT", 0, -2)
            r.text:SetPoint("RIGHT", r.yes, "LEFT", -4, 0)
        end
        r.yes:SetScript("OnClick", function()
            local card, sug = ns.AcceptSuggestion(char, s.id)
            if card then ns.AnswerSuggestion(sug, true) ns.Print("Added: " .. card.title) end
            ns.Refresh()
        end)
        r.no:SetScript("OnClick", function()
            local sug = ns.DeclineSuggestion(char, s.id)
            if sug then ns.AnswerSuggestion(sug, false) end
            ns.Refresh()
        end)
        r:Show()
    end
    p.empty:SetShown(#list == 0)
end

function ns.ToggleInbox()
    if not ns.inbox then
        ns.inbox = SidePanel("ChecklistInbox", "Suggestions")
        local p = ns.inbox
        p.empty = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        p.empty:SetPoint("TOPLEFT", 14, -40)
        p.empty:SetWidth(230)
        p.empty:SetJustifyH("LEFT")
        p.empty:SetText("No suggestions. Guildies can suggest cards from your board; nothing is added until you accept.")
    end
    if ns.guildList then ns.guildList:Hide() end
    if ns.editor then ns.editor:Hide() end
    if ns.inbox:IsShown() then ns.inbox:Hide() else ns.inbox:Show() ns.RenderInbox() end
end

---------------------------------------------------------------------------
-- Card editor (v0.1.3): any card, prefilled. Built-ins save a per-character override.
---------------------------------------------------------------------------
local function Field(p, label, y, maxLetters)
    local fs = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", 14, y)
    fs:SetText(label)
    local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    Above(box, p, 3)
    box:SetSize(226, 20)
    box:SetPoint("TOPLEFT", 20, y - 14)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local function LaneLabel(key)
    local i = ns.LANE_INDEX[key or ""]
    return i and ns.LANES[i].label or tostring(key)
end

function ns.OpenEditor(card)
    local char = ns.Me()
    if not char or not card or not card.goal then return end
    if not ns.editor then
        ns.editor = SidePanel("ChecklistEditor", "Edit card")
        local p = ns.editor
        p:SetHeight(318)
        p.titleBox = Field(p, "Title", -38, ns.TITLE_MAX)
        p.noteBox = Field(p, "Note", -84, ns.EDIT_NOTE_MAX)
        local laneText = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        laneText:SetPoint("TOPLEFT", 14, -132)
        laneText:SetText("Lane")
        p.laneBtn = Button(p, "", 140, function()
            local i = (ns.LANE_INDEX[p.lane or ""] or 0) % #ns.LANES + 1
            p.lane = ns.LANES[i].key
            p.laneBtn.label:SetText(LaneLabel(p.lane))
        end)
        p.laneBtn:SetPoint("TOPLEFT", 60, -128)
        p.doneBtn = Button(p, "", 140, function()
            p.done = not p.done
            p.doneBtn.label:SetText(p.done and "[x] Ticked done" or "[  ] Tick done")
        end)
        p.doneBtn:SetPoint("TOPLEFT", 60, -156)
        local pinText = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pinText:SetPoint("TOPLEFT", 14, -184)
        pinText:SetText("Board")
        p.pinBtn = Button(p, "Unpin", 88, function()
            local c = ns.Me()
            if not c or not p.goal then return end
            local unpinned = ns.ToggleUnpinned(c, p.goal.id)
            p.pinBtn.label:SetText(unpinned and "Pin" or "Unpin")
            ns.Refresh()
        end)
        p.pinBtn:SetPoint("TOPLEFT", 60, -180)
        p.pinBtn:SetScript("OnEnter", function(self)
            if self.SetBackdropColor then self:SetBackdropColor(0.32, 0.22, 0.08, 1) end
            if type(GameTooltip) ~= "table" or not GameTooltip.SetOwner then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(p.pinBtn.label:GetText() or "Unpin", GOLD[1], GOLD[2], GOLD[3], 1, true)
            GameTooltip:AddLine("Unpin tucks the card into the strip on this character. It is not deleted and not sent to the guild.", 0.8, 0.75, 0.6, true)
            GameTooltip:Show()
        end)
        p.pinBtn:SetScript("OnLeave", function(self)
            if self.SetBackdropColor then self:SetBackdropColor(0.14, 0.11, 0.08, 1) end
            if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
        end)
        p.info = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        p.info:SetPoint("TOPLEFT", 14, -210)
        p.info:SetWidth(232)
        p.info:SetJustifyH("LEFT")
        p.save = Button(p, "Save", 60, function()
            local c = ns.Me()
            local ok, err = ns.EditCard(c, p.goal, { title = p.titleBox:GetText(), note = p.noteBox:GetText(),
                                                     lane = p.lane, done = p.done })
            if not ok then ns.Print("Not saved: " .. tostring(err)) return end
            p:Hide()
            ns.Refresh()
        end)
        p.save:SetPoint("BOTTOMLEFT", 12, 10)
        p.reset = Button(p, "Reset to default", 110, function()
            ns.ResetCard(ns.Me(), p.goal.id)
            p:Hide()
            ns.Refresh()
        end)
        p.reset:SetPoint("LEFT", p.save, "RIGHT", 6, 0)
        local cancel = Button(p, "Cancel", 56, function() p:Hide() end)
        cancel:SetPoint("BOTTOMRIGHT", -12, 10)
    end
    local p = ns.editor
    local g = card.goal
    p.goal = g
    p.titleBox:SetText(g.title or "")
    p.noteBox:SetText(g.med or "")
    p.lane = g.lane
    p.laneBtn.label:SetText(LaneLabel(g.lane))
    p.done = char.manual[g.id] ~= nil
    p.doneBtn.label:SetText(p.done and "[x] Ticked done" or "[  ] Tick done")
    p.pinBtn.label:SetText(card.hidden and "Pin" or "Unpin")
    p.reset:SetShown(not g.custom)
    p.info:SetText(g.custom and "Your own card." or
        ("Built-in card. Your changes are saved for this character only; " ..
         (g.check and g.check.k ~= "manual" and "it still ticks itself when the game says it's done." or "Reset brings back the original.")))
    if ns.guildList then ns.guildList:Hide() end
    if ns.inbox then ns.inbox:Hide() end
    p:Show()
    return p
end
