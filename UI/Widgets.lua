-- UI/Widgets.lua
-- Small builders shared by the tracker, the log window and the settings pages, and the
-- font objects that follow the Style settings.

local _, ns = ...

local W = {}
ns.W = W

local S = ns.Styles

function W.Style()
    return ns.db and ns.db.style or {}
end

function W.Color(role)
    return S.Color(W.Style(), role)
end

---------------------------------------------------------------------------
-- Fonts (one set, resized when the font size setting changes)
---------------------------------------------------------------------------

local fonts = {}
local FONT_SPECS = {
    -- name, base object, size offset
    { "ZoneboundFontTitle", "GameFontNormal", 0 },
    { "ZoneboundFontBody", "GameFontHighlight", -1 },
    { "ZoneboundFontSmall", "GameFontHighlightSmall", -2 },
    { "ZoneboundFontHeader", "GameFontNormal", 1 },
    { "ZoneboundFontLarge", "GameFontNormalLarge", 3 },
}

function W.Font(kind)
    return fonts[kind] or GameFontHighlight
end

function W.ApplyFonts()
    local size = (W.Style().fontSize or 12)
    for _, spec in ipairs(FONT_SPECS) do
        local name, baseName, offset = spec[1], spec[2], spec[3]
        local f = fonts[name] or CreateFont(name)
        fonts[name] = f
        local base = _G[baseName]
        local file, flags
        if base then file, _, flags = base:GetFont() end
        f:SetFont(file or "Fonts\\FRIZQT__.TTF", math.max(8, size + offset), flags or "")
        local shadow = S.Palette(W.Style()).shadow ~= false
        f:SetShadowColor(0, 0, 0, shadow and 1 or 0)
        f:SetShadowOffset(1, -1)
    end
    fonts.title, fonts.body, fonts.small = fonts.ZoneboundFontTitle, fonts.ZoneboundFontBody, fonts.ZoneboundFontSmall
    fonts.header, fonts.large = fonts.ZoneboundFontHeader, fonts.ZoneboundFontLarge
end

---------------------------------------------------------------------------
-- Basic pieces
---------------------------------------------------------------------------

function W.Text(parent, kind, role, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFontObject(W.Font(kind or "body"))
    fs:SetJustifyH("LEFT")
    if role then
        local c = W.Color(role)
        fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
    return fs
end

function W.SetRole(fs, role)
    local c = W.Color(role)
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

function W.Fill(region, c)
    region:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return region
end

-- Window/tracker background for the active style. kind: "window" | "tracker"
function W.Backdrop(frame, kind)
    frame.zbBg = frame.zbBg or frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    frame.zbBg:SetAllPoints()
    frame.zbBorder = frame.zbBorder or {}
    local p = S.Palette(W.Style())
    local tex = kind == "window" and p.windowTexture or p.texture
    if tex then
        frame.zbBg:SetTexture(tex)
        frame.zbBg:SetVertexColor(1, 1, 1, kind == "window" and 1 or (p.bg[4] or 1))
        frame.zbBg:SetTexCoord(0, 1, 0, 1)
        if kind == "window" and S.Theme(W.Style()) == "native" then
            frame.zbBg:SetVertexColor(0.35, 0.35, 0.38, 1)
        end
    else
        frame.zbBg:SetTexture(nil)
        W.Fill(frame.zbBg, kind == "window" and p.windowBg or p.bg)
    end
    local showBorder = kind == "window" or S.Theme(W.Style()) ~= "native"
    if #frame.zbBorder == 0 then
        local function edge(p1, p2, w, h)
            local t = frame:CreateTexture(nil, "BORDER")
            t:SetPoint(p1)
            t:SetPoint(p2)
            if w then t:SetWidth(w) end
            if h then t:SetHeight(h) end
            frame.zbBorder[#frame.zbBorder + 1] = t
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1)
        edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
        edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    end
    for _, t in ipairs(frame.zbBorder) do
        W.Fill(t, p.border)
        t:SetShown(showBorder and (kind == "window" or p.bg[4] > 0))
    end
end

-- A flat text button in the style's colors.
function W.Button(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 80, height or 20)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.text = W.Text(b, "small")
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    function b:SetLabel(t) self.text:SetText(t) end
    function b:Restyle()
        W.Fill(self.bg, W.Color("buttonBg"))
        local a = S.Accent(W.Style())
        self.hl:SetColorTexture(a[1], a[2], a[3], 0.25)
        W.SetRole(self.text, self:IsEnabled() and "heading" or "muted")
    end
    b:HookScript("OnEnable", function(self) self:Restyle() end)
    b:HookScript("OnDisable", function(self) self:Restyle() end)
    b:SetLabel(text or "")
    b:Restyle()
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

function W.Tooltip(frame, lines)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local list = type(lines) == "function" and lines() or lines
        for i, l in ipairs(list or {}) do
            if i == 1 then GameTooltip:SetText(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Checkbox with a label (settings pages).
function W.Check(parent, label, onChange)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c.label = W.Text(parent, "body")
    c.label:SetFontObject(GameFontHighlight)
    c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
    c.label:SetText(label)
    c:SetScript("OnClick", function(self) onChange(self:GetChecked() and true or false) end)
    return c
end

function W.Slider(parent, label, min, max, step, get, set, fmt)
    local s = CreateFrame("Slider", nil, parent, "MinimalSliderTemplate")
    s:SetSize(200, 16)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    s.label:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 3)
    s.value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.value:SetPoint("LEFT", s, "RIGHT", 10, 0)
    local function show(v)
        s.label:SetText(label)
        s.value:SetText(string.format(fmt or "%s", v))
    end
    s:SetScript("OnValueChanged", function(_, v, userInput)
        v = math.floor(v / step + 0.5) * step
        show(v)
        if userInput ~= false then set(v) end
    end)
    function s.Refresh()
        s:SetValue(get())
        show(get())
    end
    return s
end

-- Dropdown: a button that opens the context menu with options { {value, text} }.
-- The client's own dropdown (WowStyle1DropdownTemplate + its menu system), as Austin's
-- BeastXP and Leatrix use on Forever: made with the settings pages at login, never while the
-- settings window is open. Clients without it get the small menu below.
local function blizzardDropdown(parent, width, options, get, set)
    if not (MenuUtil or Menu) then return nil end
    local ok, d = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if not ok or not d or type(d.SetupMenu) ~= "function" then return nil end
    d:SetWidth(width or 160)
    d:SetupMenu(function(_, root)
        for _, o in ipairs(type(options) == "function" and options() or options) do
            root:CreateRadio(o[2], function() return get() == o[1] end, function()
                set(o[1])
            end)
        end
    end)
    function d.Refresh()
        if d.GenerateMenu then pcall(d.GenerateMenu, d) end -- updates the shown selection
    end
    d.zbBlizzard = true
    return d
end

function W.Dropdown(parent, width, options, get, set)
    local blizzard = blizzardDropdown(parent, width, options, get, set)
    if blizzard then return blizzard end
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 160, 22)
    local function textFor(v)
        for _, o in ipairs(type(options) == "function" and options() or options) do
            if o[1] == v then return o[2] end
        end
        return tostring(v)
    end
    function b.Refresh()
        b:SetText(textFor(get()) .. "  v")
    end
    b:SetScript("OnClick", function(self)
        local items = {}
        for _, o in ipairs(type(options) == "function" and options() or options) do
            items[#items + 1] = { text = o[2], checked = get() == o[1], func = function()
                set(o[1])
                b.Refresh()
            end }
        end
        ns.ContextMenu.Open(self, items)
    end)
    b.Refresh()
    return b
end

-- Simple vertical scroll area: returns scrollFrame, child (set child height yourself).
function W.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(1, 1)
    sf:SetScrollChild(child)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        local v = math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(v)
    end)
    sf:SetScript("OnSizeChanged", function(self, w) child:SetWidth(w) end)
    return sf, child
end

function W.ClampScroll(sf, child)
    local max = math.max(0, child:GetHeight() - sf:GetHeight())
    if sf:GetVerticalScroll() > max then sf:SetVerticalScroll(max) end
end

-- Difficulty color for a quest entry.
function W.DifficultyColor(e)
    return ns.Tracking.DIFFICULTY_COLORS[e.difficulty or "difficult"]
end

function W.TitleText(e, withLevel)
    local title = e.title or ("Quest " .. e.questID)
    if withLevel ~= false then
        local tag = e.suggestedGroup and e.suggestedGroup > 1 and "+" or ""
        title = string.format("[%d%s] %s", e.level or 0, tag, title)
    end
    -- Group members also on the quest, as Blizzard's log shows it: "[2] [30] Title".
    if e.party and #e.party > 0 and ns.db.general.partyCount ~= false then
        title = string.format("|cff66bbff[%d]|r %s", #e.party, title)
    end
    return title
end

-- Click actions in row tooltips: "always", "shift" (only while Shift is held; a hint line
-- otherwise) or "never". Older profiles only have bindingTips (false = never).
function W.ClickTipsMode(o)
    if o.clickTips == "always" or o.clickTips == "shift" or o.clickTips == "never" then return o.clickTips end
    return o.bindingTips == false and "never" or "shift"
end

function W.AddClickTips(tooltip, o, bindings)
    local mode = W.ClickTipsMode(o)
    if mode == "never" then return end
    tooltip:AddLine(" ")
    if mode == "shift" and not IsShiftKeyDown() then
        tooltip:AddLine("Hold Shift for click actions", 0.5, 0.5, 0.5)
        return
    end
    for _, l in ipairs(ns.Clicks.Describe(bindings)) do tooltip:AddLine(l, 0.6, 0.8, 1) end
end

-- Pressing or releasing Shift while a row's tooltip is up redraws it. Rows opt in with
-- frame.zbTip = true.
local tipWatcher = CreateFrame("Frame")
tipWatcher:RegisterEvent("MODIFIER_STATE_CHANGED")
tipWatcher:SetScript("OnEvent", function(_, _, key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    if not GameTooltip:IsShown() then return end
    local owner = GameTooltip:GetOwner()
    local onEnter = owner and owner.zbTip and owner:GetScript("OnEnter")
    if onEnter then onEnter(owner) end
end)

-- Tooltip lines: who in the group is also on the quest, in class colours.
-- With Blizzard's party progress available, each member's objectives follow their name
-- ("3/10 Bloodscalp Ear", grey when done) or "Ready to turn in"; otherwise just the names.
function W.AddPartyLines(tooltip, e)
    if not (e.party and #e.party > 0) then return end
    local progress = ns.QuestAPI.PartyProgress(e.questID)
    local members = (progress and #progress > 0) and progress or e.party
    tooltip:AddLine(" ")
    tooltip:AddLine(string.format("Also on this quest (%d):", #members), 0.4, 0.73, 1)
    for _, m in ipairs(members) do
        local c = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
        local r, g, b = 1, 1, 1
        if c then r, g, b = c.r, c.g, c.b end
        if m.complete then
            tooltip:AddDoubleLine("  " .. m.name, "Ready to turn in", r, g, b, 0.3, 1, 0.3)
        else
            tooltip:AddLine("  " .. m.name, r, g, b)
        end
        for _, o in ipairs(m.objectives or {}) do
            local text = o.text
            if o.required and not text:find("%d+%s*/%s*%d+") then
                text = string.format("%d/%d %s", o.fulfilled or 0, o.required, text)
            end
            if o.done then
                tooltip:AddLine("      " .. text, 0.55, 0.55, 0.55)
            else
                tooltip:AddLine("      " .. text, 0.9, 0.9, 0.9)
            end
        end
    end
end

function W.Start()
    W.ApplyFonts()
end
