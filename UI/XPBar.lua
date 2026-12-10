-- UI/XPBar.lua
-- On Blizzard's experience bar: a green fill, drawn like the rested fill, from where the bar
-- ends to where it would end after turning in every ready quest in the current zone. When
-- those turn-ins would level the character, a large "+" in the same green sits at the end of
-- the bar. Only reads the bar (its size and fill texture); nothing on it is changed.

local _, ns = ...

local XPBar = {}
ns.XPBar = XPBar

XPBar.COLOR = { 0.25, 1, 0.35 }   -- green, like the tracker's "ready"
XPBar.ALPHA = 0.55                -- about as see-through as the rested fill

local overlay, fill, plus, holder, statusBar

-- Ready quests in the current zone: total XP, how many, and whether it levels the character.
function XPBar.Pending()
    local key = ns.Model.zone and ns.Model.zone.key
    local total, count = 0, 0
    if key ~= nil then
        for _, e in ipairs(ns.Model.entries) do
            if e.complete == 1 and e.zones and e.zones[key] and (e.xp or 0) > 0 then
                total, count = total + e.xp, count + 1
            end
        end
    end
    local cur, max = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
    return { xp = total, count = count, cur = cur, max = max, levels = max > 0 and cur + total >= max }
end

-- Blizzard's experience bar: the status tracking bar whose kind is Experience (modern bar
-- manager), else the old MainMenuExpBar. Returns the bar and its StatusBar.
local function findBar()
    local manager = _G.StatusTrackingBarManager
    local enum = _G.StatusTrackingBarInfo and _G.StatusTrackingBarInfo.BarsEnum
    if type(manager) == "table" and type(manager.barContainers) == "table" then
        for _, container in ipairs(manager.barContainers) do
            for _, bar in pairs(type(container.bars) == "table" and container.bars or {}) do
                if type(bar) == "table" and ((enum and enum.Experience and bar.barIndex == enum.Experience)
                    or bar.ExhaustionLevelFillBar or bar.ExhaustionTick) then
                    return bar, bar.StatusBar or bar
                end
            end
        end
    end
    local old = _G.MainMenuExpBar
    if old then return old, old end
    return nil
end
XPBar.FindBar = findBar

local function build()
    if overlay then return true end
    local bar, sb = findBar()
    if not (bar and sb and sb.GetStatusBarTexture) then return false end
    holder, statusBar = bar, sb
    overlay = CreateFrame("Frame", nil, sb)
    overlay:SetAllPoints(sb)
    overlay:SetFrameLevel((sb:GetFrameLevel() or 1) + 3)
    fill = overlay:CreateTexture(nil, "ARTWORK")
    local tex = sb:GetStatusBarTexture()
    local file = tex and tex.GetTexture and tex:GetTexture()
    fill:SetTexture(file or "Interface\\Buttons\\WHITE8x8")
    plus = overlay:CreateFontString(nil, "OVERLAY")
    plus:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 26, "THICKOUTLINE")
    plus:SetText("+")
    plus:SetPoint("LEFT", sb, "RIGHT", -10, 1)
    sb:HookScript("OnSizeChanged", function() XPBar.Update() end)
    if holder ~= sb and holder.HookScript then holder:HookScript("OnShow", function() XPBar.Update() end) end
    return true
end

function XPBar.Update()
    if not ns.db or ns.db.tracker.xpBarReady == false then
        if overlay then overlay:Hide() end
        return
    end
    if not build() then return end
    local p = XPBar.Pending()
    local width = statusBar:GetWidth() or 0
    if p.xp <= 0 or p.max <= 0 or width <= 0 then
        overlay:Hide()
        return
    end
    local c = XPBar.COLOR
    local share = math.min(p.xp, math.max(p.max - p.cur, 0)) / p.max
    local start = width * math.min(p.cur / p.max, 1)
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", statusBar, "TOPLEFT", start, 0)
    fill:SetPoint("BOTTOMLEFT", statusBar, "BOTTOMLEFT", start, 0)
    fill:SetWidth(math.max(width * share, 1))
    fill:SetVertexColor(c[1], c[2], c[3], XPBar.ALPHA)
    plus:SetTextColor(c[1], c[2], c[3])
    plus:SetShown(p.levels)
    overlay:Show()
end

function XPBar.Start()
    local function update() ns.Throttle("xpbar", 0.2, XPBar.Update) end
    ns.On("MODEL_UPDATED", update)
    ns.On("PLAYER_XP_UPDATE", update)
    ns.On("PLAYER_LEVEL_UP", update)
    ns.On("UPDATE_EXHAUSTION", update)
    ns.On("PLAYER_ENTERING_WORLD", update)
    update()
end
