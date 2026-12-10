-- UI/XPBar.lua
-- On Blizzard's experience bar: a green fill, drawn like the rested fill, from where the bar
-- ends to where it would end after turning in every ready quest in the current zone. When
-- those turn-ins would level the character, a large "+" in the same green sits at the end of
-- the bar. Only reads the bar (its size and fill texture); nothing on it is changed.

local _, ns = ...

local XPBar = {}
ns.XPBar = XPBar

XPBar.COLOR = { 0.25, 1, 0.35 }   -- green, like the tracker's "ready"
XPBar.ALPHA = 0.6                 -- on the rested fill's own art (greyed, then tinted green)
XPBar.FLAT_ALPHA = 0.35           -- on a plain texture when the bar has no rested fill to copy
XPBar.FLAG_SIZE = 10              -- the "?" above the end marker

local overlay, fill, marker, flag, plus, holder, statusBar
local ownTip = false -- the tooltip on the bar is ours (Blizzard showed none)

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

-- Gives dst the look of src: its atlas, or its file and texture coordinates.
local function copyLook(dst, src)
    if type(src) ~= "table" or not src.GetTexture then return false end
    local atlas = src.GetAtlas and src:GetAtlas()
    if atlas then
        dst:SetAtlas(atlas)
        return true
    end
    local file = src:GetTexture()
    if not file then return false end
    dst:SetTexture(file)
    if src.GetTexCoord then dst:SetTexCoord(src:GetTexCoord()) end
    return true
end

local function find(field)
    for _, f in ipairs({ holder, statusBar }) do
        local v = type(f) == "table" and rawget(f, field) or nil
        if type(v) == "table" then return v end
    end
    return nil
end

local function build()
    if overlay then return true end
    local bar, sb = findBar()
    if not (bar and sb and sb.GetStatusBarTexture) then return false end
    holder, statusBar = bar, sb
    overlay = CreateFrame("Frame", nil, sb)
    overlay:SetAllPoints(sb)
    overlay:SetFrameLevel((sb:GetFrameLevel() or 1) + 3)

    -- The fill: the rested fill's art, greyed and tinted green; else a see-through flat fill.
    fill = overlay:CreateTexture(nil, "ARTWORK")
    fill.copied = copyLook(fill, find("ExhaustionLevelFillBar"))
    if fill.copied then
        fill:SetDesaturated(true)
    else
        fill:SetTexture("Interface\\Buttons\\WHITE8x8")
    end

    -- The end marker: the rested tick's art, greyed and tinted green; else a spark.
    marker = overlay:CreateTexture(nil, "OVERLAY")
    local tick = find("ExhaustionTick")
    local tickTex = tick and ((tick.GetNormalTexture and tick:GetNormalTexture()) or rawget(tick, "Normal")
        or rawget(tick, "Texture"))
    if copyLook(marker, tickTex) then
        marker:SetDesaturated(true)
        local w, h = tick:GetSize()
        marker:SetSize((w and w > 0) and w or 16, (h and h > 0) and h or 32)
    else
        marker:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        marker:SetBlendMode("ADD")
        marker:SetSize(16, math.max((sb:GetHeight() or 10) * 2.5, 24))
    end

    -- A small turn-in "?" above the end marker, so the spot stands out.
    flag = overlay:CreateTexture(nil, "OVERLAY")
    flag:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
    flag:SetDesaturated(true)
    flag:SetSize(XPBar.FLAG_SIZE, XPBar.FLAG_SIZE)

    plus = overlay:CreateFontString(nil, "OVERLAY")
    plus:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 26, "THICKOUTLINE")
    plus:SetText("+")

    XPBar.HookTooltip()
    sb:HookScript("OnSizeChanged", function() XPBar.Update() end)
    if holder.HookScript then holder:HookScript("OnShow", function() XPBar.Update() end) end
    -- Mouse-over: only on a frame that already has an OnEnter (Blizzard's tooltip lives there).
    -- Hooking OnEnter turns mouse input on, so hooking the inner StatusBar would catch the
    -- mouse first and Blizzard's tooltip would never show.
    local hover
    for _, f in ipairs({ holder, sb }) do
        if not hover and f.HookScript and f.GetScript and f:GetScript("OnEnter") then hover = f end
    end
    if hover then
        hover:HookScript("OnEnter", function(self) XPBar.AddTooltip(self) end)
        hover:HookScript("OnLeave", function()
            if ownTip and GameTooltip:IsShown() then GameTooltip:Hide() end
            ownTip = false
        end)
    end
    XPBar.hover = hover
    return true
end

local function num(n)
    n = math.floor(n + 0.5)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- The bar's tooltip: Blizzard's own (bottom right of the screen) gets the ready-quest lines at
-- its end, each time it is filled while the mouse is over the bar. If Blizzard shows none, one
-- is shown in the same place, in the same style, with just the experience heading and the lines.
local added, adding = false, false
local shrunk = {} -- tooltip lines set to the small font: { [fontString] = font it had }

local function restoreFonts()
    for fs, font in pairs(shrunk) do fs:SetFontObject(font) end
    shrunk = {}
end

local function overBar()
    return (statusBar and statusBar.IsMouseOver and statusBar:IsMouseOver())
        or (holder and holder.IsMouseOver and holder:IsMouseOver()) or false
end

local function appendLines(tip)
    if adding or added or not overBar() then return end
    if not ns.db or ns.db.tracker.xpBarReady == false then return end
    local p = XPBar.Pending()
    if p.xp <= 0 or p.max <= 0 then return end
    adding = true
    -- Styled like Blizzard's rest section: a yellow heading ("Normal"), then the details, here
    -- in green and in the tooltip's smaller font.
    local heading, details = XPBar.TooltipLines(p)
    tip:AddLine(heading, 1, 0.82, 0)
    local c = XPBar.COLOR
    for _, line in ipairs(details) do
        tip:AddLine(line, c[1], c[2], c[3])
        local fs = tip.GetName and tip:GetName() and _G[tip:GetName() .. "TextLeft" .. tip:NumLines()]
        if fs and fs.SetFontObject and GameTooltipTextSmall then
            if not shrunk[fs] then shrunk[fs] = fs:GetFontObject() or GameTooltipText end
            fs:SetFontObject(GameTooltipTextSmall)
            fs:SetTextColor(c[1], c[2], c[3]) -- a font object brings its own colour
        end
    end
    added = true
    tip:Show() -- resize to the new lines
    adding = false
end
XPBar.AppendLines = appendLines

function XPBar.AddTooltip(owner)
    if not ns.db or ns.db.tracker.xpBarReady == false then return end
    -- Blizzard fills its tooltip in its own OnEnter; check on the next frame whether it did.
    C_Timer.After(0, function()
        if not overBar() then return end
        local tip = GameTooltip
        if tip:IsShown() then
            appendLines(tip)
            return
        end
        if XPBar.Pending().xp <= 0 then return end
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(tip, UIParent)
        else
            tip:SetOwner(owner, "ANCHOR_TOP")
        end
        ownTip = true
        tip:SetText(XPBar.CurrentLine(XPBar.Pending()), 1, 1, 1) -- Blizzard's first line
        tip:Show()
        appendLines(tip)
    end)
end

function XPBar.HookTooltip()
    local tip = GameTooltip
    if not tip or not hooksecurefunc then return end
    hooksecurefunc(tip, "Show", function(self) appendLines(self) end)
    for _, m in ipairs({ "ClearLines", "SetText" }) do
        if tip[m] then
            hooksecurefunc(tip, m, function()
                if not adding then
                    added = false
                    restoreFonts()
                end
            end)
        end
    end
    tip:HookScript("OnHide", function()
        added = false
        restoreFonts()
    end)
end

function XPBar.ExperienceLabel()
    return _G.XP or "Experience"
end

local function percent(n, max)
    return string.format("( %d%%)", math.floor(n / max * 100 + 0.5)) -- as Blizzard writes it
end

-- Blizzard's first line: "14,829 / 71,600 ( 21%)".
function XPBar.CurrentLine(p)
    return string.format("%s / %s %s", num(p.cur), num(p.max), percent(p.cur, p.max))
end

-- The heading and the detail lines added to the tooltip.
function XPBar.TooltipLines(p)
    local after = p.cur + p.xp
    local details = { string.format("+%s XP: %s / %s %s", num(p.xp), num(after), num(p.max), percent(after, p.max)) }
    if p.levels then details[2] = string.format("Enough to level up, with %s XP to spare", num(after - p.max)) end
    return string.format("Ready to turn in here (%d)", p.count), details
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
    local stop = start + math.max(width * share, 1)
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", statusBar, "TOPLEFT", start, 0)
    fill:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMLEFT", stop, 0)
    fill:SetVertexColor(c[1], c[2], c[3], fill.copied and XPBar.ALPHA or XPBar.FLAT_ALPHA)
    marker:ClearAllPoints()
    marker:SetPoint("CENTER", statusBar, "LEFT", stop, 0)
    marker:SetVertexColor(c[1], c[2], c[3], 1)
    marker:SetShown(not p.levels)          -- at the end of the bar the + marks it instead
    flag:ClearAllPoints()
    flag:SetPoint("BOTTOM", statusBar, "TOPLEFT", stop, 1)
    flag:SetVertexColor(c[1], c[2], c[3], 1)
    flag:SetShown(not p.levels)
    plus:SetTextColor(c[1], c[2], c[3])
    if p.levels then
        -- Just outside the bar: past the outermost of its frames that ends near the fill's end
        -- (Blizzard's border sits a few pixels beyond the StatusBar).
        local edge, right = statusBar, statusBar:GetRight()
        local parent = holder and holder.GetParent and holder:GetParent()
        for _, f in ipairs({ holder, parent }) do
            local r = f and f.GetRight and f:GetRight()
            if r and right and r > right and r - right <= 24 then edge, right = f, r end
        end
        plus:ClearAllPoints()
        plus:SetPoint("LEFT", edge, "RIGHT", 2, 1)
    end
    plus:SetShown(p.levels)
    overlay:Show()
end

-- For the probe: which bar was found and what art it copied.
function XPBar.Explain()
    local bar, sb = findBar()
    if not bar then return "no experience bar found" end
    local p = XPBar.Pending()
    local where = rawget(bar, "barIndex") and "status tracking bar" or "MainMenuExpBar"
    return string.format("%s (StatusBar %s); fill %s; end marker %s; %d ready here, +%d XP (%d / %d)%s", where,
        sb ~= bar and "child" or "itself", fill and (fill.copied and "rested art" or "flat") or "not built",
        marker and (marker:GetTexture() and "shown art" or "?") or "not built", p.count, p.xp, p.cur, p.max,
        p.levels and ", levels you" or "") .. "; hover hook on "
        .. (XPBar.hover == nil and "nothing" or XPBar.hover == bar and "the bar" or "its StatusBar")
end

function XPBar.Start()
    local function update() ns.Throttle("xpbar", 0.2, XPBar.Update) end
    ns.Listen("MODEL_UPDATED", update)   -- Zonebound message, not a game event
    ns.On("PLAYER_XP_UPDATE", update)
    ns.On("PLAYER_LEVEL_UP", update)
    ns.On("UPDATE_EXHAUSTION", update)
    ns.On("PLAYER_ENTERING_WORLD", update)
    update()
end
