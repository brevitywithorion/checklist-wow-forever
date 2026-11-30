-- Minimap button (left: board, right: menu, drag: move) + addon compartment.
local _, ns = ...

function ns.MainMenuItems()
    local char = ns.Me()
    local inboxN = char and #char.inbox or 0
    local o = ns.db.options
    return {
        { text = "Open board", func = function() ns.viewing = nil ns.ToggleWindow(true) end },
        { text = "Guild boards", func = function() ns.ToggleWindow(true) ns.ToggleGuildList() end },
        { text = "Suggestion inbox" .. (inboxN > 0 and (" (" .. inboxN .. ")") or ""), func = function() ns.ToggleWindow(true) ns.ToggleInbox() end },
        { text = (char and char.private) and "Make this character public" or "Make this character private", disabled = not char,
          func = function() ns.SetPrivate(char, not char.private) ns.Print(char.private and "This character's board is now private." or "This character's board is public.") ns.Hello() ns.Refresh() end },
        { text = "Add custom card", func = function() ns.PromptAddCard() end },
        { text = ns.showHidden and "Collapse unpinned cards" or "Show unpinned cards in lanes", func = function() ns.showHidden = not ns.showHidden ns.Refresh() end },
        { text = "Reset card order", disabled = not char, func = function()
            ns.ResetOrder(char)
            ns.Print("Card order reset. Unpinned cards stay unpinned.")
            ns.Refresh()
        end },
        { text = (o.showFuture and "Hide" or "Show") .. " future raids (MC, BWL)", func = function() o.showFuture = not o.showFuture ns.Refresh() end },
        { text = o.locked and "Unlock frame" or "Lock frame", func = function() o.locked = not o.locked end },
        { text = "Reset position and size", func = function() ns.ResetFrame() end },
        { text = "Sync with guild now", func = function() ns.Hello() end },
    }
end

function ns.ResetFrame()
    local o = ns.db.options.frame
    o.point, o.rel, o.x, o.y, o.w, o.h, o.scale = nil, nil, nil, nil, 760, 430, 1
    if ns.frame then
        ns.frame:ClearAllPoints()
        ns.frame:SetPoint("CENTER")
        ns.frame:SetSize(760, 430)
        ns.frame:SetScale(1)
        ns.Render()
    end
end

local function Tooltip(owner, anchor)
    if type(GameTooltip) ~= "table" then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    GameTooltip:SetText("Checklist", 0.9, 0.75, 0.35)
    local char = ns.Me()
    if char and #char.inbox > 0 then GameTooltip:AddLine(#char.inbox .. " suggestion(s) waiting", 0.5, 1, 0.5) end
    GameTooltip:AddLine("Left-click: open board", 0.9, 0.85, 0.7)
    GameTooltip:AddLine("Right-click: menu", 0.9, 0.85, 0.7)
    GameTooltip:AddLine("Drag: move around the minimap", 0.9, 0.85, 0.7)
    GameTooltip:Show()
end

function Checklist_OnCompartmentClick(_, button)
    if button == "RightButton" then ns.ShowMenu(nil, ns.MainMenuItems()) else ns.ToggleWindow() end
end
function Checklist_OnCompartmentEnter(_, frame) Tooltip(frame or UIParent, "ANCHOR_CURSOR") end
function Checklist_OnCompartmentLeave() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

function ns.PlaceMinimapButton()
    local b = ns.minimapButton
    if not b or type(Minimap) ~= "table" then return end
    local rad = math.rad(ns.db.options.minimapAngle or 200)
    local radius = 80
    local w = Minimap.GetWidth and Minimap:GetWidth()
    if type(w) == "number" and w > 20 then radius = w / 2 + 8 end
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

function ns.CreateMinimapButton()
    if ns.minimapButton or type(Minimap) ~= "table" then return end
    local b = CreateFrame("Button", "ChecklistMinimapButton", Minimap)
    ns.minimapButton = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_06")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    b:SetScript("OnEnter", function(self) Tooltip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then ns.ShowMenu(self, ns.MainMenuItems()) else ns.ToggleWindow() end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            if not mx or not s or s == 0 then return end
            ns.db.options.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            ns.PlaceMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    ns.PlaceMinimapButton()
    if ns.db.options.hideMinimap then b:Hide() end
end

ns.On("PLAYER_LOGIN", function()
    if not ns.db then ns.InitDB() end
    local ok, err = pcall(ns.CreateMinimapButton)
    if not ok then ns.lastError = "minimap: " .. tostring(err) end
end)
