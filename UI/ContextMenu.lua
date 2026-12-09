-- UI/ContextMenu.lua
-- A small menu of our own (used for row context menus and settings dropdowns), so nothing
-- of Blizzard's dropdown system is touched. Closes on Escape, on a click elsewhere, or after
-- the mouse has been away from it for a few seconds.

local _, ns = ...

local Menu = {}
ns.ContextMenu = Menu

local frame, buttons = nil, {}
local ROW_H = 18

local function build()
    frame = CreateFrame("Frame", "ZoneboundContextMenu", UIParent)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    tinsert(UISpecialFrames, "ZoneboundContextMenu")
    local away = 0
    frame:SetScript("OnShow", function() away = 0 end)
    frame:SetScript("OnUpdate", function(self, elapsed)
        -- Only runs while the menu is open.
        if self:IsMouseOver() then away = 0 else away = away + elapsed end
        if away > 4 then self:Hide() end
    end)
    local ok = pcall(frame.RegisterEvent, frame, "GLOBAL_MOUSE_DOWN")
    if ok then
        frame:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then
                self:Hide()
            end
        end)
    end
end

local function button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame)
    b:SetHeight(ROW_H)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.check = b:CreateTexture(nil, "ARTWORK")
    b.check:SetSize(14, 14)
    b.check:SetPoint("LEFT", 4, 0)
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetPoint("LEFT", 22, 0)
    b.text:SetJustifyH("LEFT")
    buttons[i] = b
    return b
end

-- items: { { text, func, checked, disabled, isTitle } }; anchor: the frame clicked.
function Menu.Open(anchor, items)
    if not frame then build() end
    ns.W.Backdrop(frame, "window")
    frame.owner = anchor
    local width = 120
    for i, item in ipairs(items) do
        local b = button(i)
        b.text:SetFontObject(item.isTitle and ns.W.Font("title") or ns.W.Font("body"))
        b.text:SetText(item.text or "")
        local a = ns.Styles.Accent(ns.W.Style())
        b.hl:SetColorTexture(a[1], a[2], a[3], item.isTitle and 0 or 0.25)
        if item.isTitle then
            ns.W.SetRole(b.text, "heading")
        else
            ns.W.SetRole(b.text, item.disabled and "muted" or "text")
        end
        b.check:SetShown(item.checked and true or false)
        b:SetEnabled(not item.disabled and not item.isTitle)
        b:SetScript("OnClick", function()
            frame:Hide()
            if item.func then item.func() end
        end)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        b:SetPoint("RIGHT", -4, 0)
        b:Show()
        width = math.max(width, b.text:GetStringWidth() + 36)
    end
    for i = #items + 1, #buttons do buttons[i]:Hide() end
    frame:SetSize(width, #items * ROW_H + 8)
    frame:ClearAllPoints()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 2, y / scale - 2)
    frame:Show()
end

function Menu.Close()
    if frame then frame:Hide() end
end

-- The quest row menu: every action, with Track/Untrack and Pin/Unpin as fits.
function Menu.ShowQuest(questID, anchor, where)
    local e = ns.Model.byID[questID]
    if not e then return end
    local A = ns.Clicks.ACTION_NAMES
    local tracked, pinned = ns.Model.IsTracked(questID), ns.char.pinned[questID]
    local items = {
        { text = ns.W.TitleText(e), isTitle = true },
        { text = A.open, func = function() ns.Clicks.Run("open", questID, anchor, where) end },
        { text = tracked and A.untrack or A.track, func = function()
            ns.Clicks.Run(tracked and "untrack" or "track", questID, anchor, where)
        end },
        { text = pinned and "Unpin" or "Pin", func = function() ns.Clicks.Run("pin", questID, anchor, where) end },
        { text = ns.Model.IsCustom(questID) and "Remove from Custom" or "Add to Custom",
            func = function() ns.Clicks.Run("custom", questID, anchor, where) end },
        { text = A.map, func = function() ns.Clicks.Run("map", questID, anchor, where) end },
        { text = e.complete == 1 and "Waypoint to the turn-in" or "Waypoint to the objective",
            func = function() ns.Clicks.Run("waypoint", questID, anchor, where) end },
        { text = A.link, func = function() ns.Clicks.Run("link", questID, anchor, where) end },
        { text = A.share, disabled = not ns.QuestAPI.CanShare(questID),
            func = function() ns.Clicks.Run("share", questID, anchor, where) end },
    }
    if where == "tracker" then
        items[#items + 1] = { text = A.hide, func = function() ns.Clicks.Run("hide", questID, anchor, where) end }
    end
    items[#items + 1] = { text = A.abandon .. "...", func = function() ns.Clicks.Run("abandon", questID, anchor, where) end }
    Menu.Open(anchor, items)
end
