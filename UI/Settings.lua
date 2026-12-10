-- UI/Settings.lua
-- Settings in the game's Options > AddOns list (Tradebook's approach: canvas layout
-- categories through the Settings API), one sub-page per group. /zb opens it.

local _, ns = ...

local SettingsUI = {}
ns.Settings = SettingsUI

local W = ns.W
local category

-- Everything that depends on settings, re-applied after a change.
local function changed(what)
    if what == "rules" or what == "general" then
        ns.QuestieData.ClearCache()
        ns.Model.Refresh()
    end
    if what == "general" then ns.Takeover.Apply() end
    W.ApplyFonts()
    ns.Tracker.ApplySettings()
    ns.QuestLog.ApplySettings()
    if ns.Broker then ns.Broker.Apply() end
    if ns.XPBar then ns.XPBar.Update() end
end
SettingsUI.Changed = changed
SettingsUI.controls = {} -- { label, get, set } of every check, slider and dropdown (tests use it)

---------------------------------------------------------------------------
-- Page builder
---------------------------------------------------------------------------

local Page = {}
Page.__index = Page

local function newPage(title)
    local panel = CreateFrame("Frame")
    panel:Hide()
    local sf, child = W.Scroll(panel)
    sf:SetPoint("TOPLEFT", 0, -4)
    sf:SetPoint("BOTTOMRIGHT", -8, 4)
    local page = setmetatable({ panel = panel, child = child, y = 12, refreshers = {}, scroll = sf, title = title }, Page)
    panel:SetScript("OnShow", function()
        child:SetWidth(sf:GetWidth())
        for _, fn in ipairs(page.refreshers) do fn() end
    end)
    local t = child:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -page.y)
    t:SetText(title)
    page.y = page.y + 32
    return page
end

function Page:Finish()
    self.child:SetHeight(self.y + 20)
end

function Page:Header(text)
    self.y = self.y + 8
    local t = self.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("TOPLEFT", 16, -self.y)
    t:SetText(text)
    self.y = self.y + 22
end

function Page:Text(text)
    local t = self.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", 20, -self.y)
    t:SetWidth(560)
    t:SetJustifyH("LEFT")
    t:SetText(text)
    self.y = self.y + math.max(16, t:GetStringHeight() + 6)
    return t
end

-- Controls take either a get and a set function, or one binding from setting() in the get
-- slot (the arguments after it then move up one place). setting() returns a single value
-- so it can sit anywhere in an argument list: a function returning get, set would be cut
-- to its first value unless it came last.
local function isBinding(v) return type(v) == "table" and v.get ~= nil end

function Page:Check(label, get, set, tip, indent)
    if isBinding(get) then get, set, tip, indent = get.get, get.set, set, tip end
    table.insert(SettingsUI.controls, { label, get, set })
    local c = W.Check(self.child, label, function(v)
        set(v)
    end)
    c:SetPoint("TOPLEFT", 16 + (indent or 0), -self.y)
    if tip then W.Tooltip(c, { label, tip }) end
    table.insert(self.refreshers, function() c:SetChecked(get() and true or false) end)
    self.y = self.y + 28
    return c
end

function Page:Slider(label, min, max, step, get, set, fmt)
    if isBinding(get) then get, set, fmt = get.get, get.set, set end
    table.insert(SettingsUI.controls, { label, get, set })
    self.y = self.y + 16
    local s = W.Slider(self.child, label, min, max, step, get, set, fmt)
    s:SetPoint("TOPLEFT", 22, -self.y)
    table.insert(self.refreshers, s.Refresh)
    self.y = self.y + 30
    return s
end

function Page:Dropdown(label, options, get, set, width)
    if isBinding(get) then get, set, width = get.get, get.set, set or width end
    table.insert(SettingsUI.controls, { label, get, set })
    local t = self.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", 20, -self.y - 4)
    t:SetText(label)
    local d = W.Dropdown(self.child, width or 180, options, get, set)
    d:SetPoint("TOPLEFT", 240, -self.y)
    table.insert(self.refreshers, d.Refresh)
    self.y = self.y + 30
    return d
end

function Page:Button(text, fn, tip, width)
    local b = CreateFrame("Button", nil, self.child, "UIPanelButtonTemplate")
    b:SetSize(width or 220, 24)
    b:SetText(text)
    b:SetPoint("TOPLEFT", 20, -self.y)
    b:SetScript("OnClick", fn)
    if tip then W.Tooltip(b, { text, tip }) end
    self.y = self.y + 30
    return b
end

local CLICK_TIPS = { { "shift", "While holding Shift" }, { "always", "Always" }, { "never", "Never" } }

-- Binding for the click-tips dropdown (reads older profiles' bindingTips too).
local function clickTips(group)
    return {
        get = function() return W.ClickTipsMode(ns.db[group]) end,
        set = function(v)
            ns.db[group].clickTips = v
            changed(group)
        end,
    }
end

local function setting(group, key, what)
    return {
        get = function() return ns.db[group][key] end,
        set = function(v)
            ns.db[group][key] = v
            changed(what or group)
        end,
    }
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

local function generalPage()
    local p = newPage("Zonebound")
    p:Text("Zone-aware quest tracker and quest log by Decoupled Lane Studio. Map pins stay with Questie or the "
        .. "built-in map.")
    p:Header("General")
    p:Check("Enable Zonebound", setting("general", "enabled"))
    p:Dropdown("Mode", { { "track", "Track (changes watched quests)" }, { "filter", "Filter only (just hides rows)" } },
        setting("general", "mode"), nil, 240)
    p:Check("Replace tracker", setting("general", "replaceTracker"),
        "Hide Questie's tracker and the default tracker. Turning this off restores both (Questie's own setting is "
        .. "put back to what it was).")
    p:Check("Replace quest log", setting("general", "replaceLog"),
        "The quest log key (L) opens Zonebound's log. Blizzard's log stays one button away.")
    p:Check("Show group members on a quest", setting("general", "partyCount"),
        "\"[2]\" before a quest two group members are also on. Hover a tracker row to see who.")
    p:Header("Zone memory")
    p:Text("Zonebound remembers which quests you keep tracked in each zone.")
    p:Button("Reset this zone's memory", function() ns.Model.ResetZone() end)
    p:Button("Reset all zones", function() ns.Model.ResetAll() end)
    p:Finish()
    return p
end

local function rulesPage()
    local p = newPage("Zone rules")
    p:Text("A quest belongs to a zone when any of these are in it. A quest can belong to several zones.")
    p:Check("Unfinished objective locations", setting("rules", "objectives", "rules"),
        "Creature spawns, item drop sources, objects and event areas (needs Questie or QuestieDB).")
    p:Check("Turn-in NPC or object, once complete", setting("rules", "turnin", "rules"))
    p:Check("...also while the quest is in progress", setting("rules", "turninInProgress", "rules"), nil, 20)
    p:Check("Quest log header zone (fallback)", setting("rules", "header", "rules"),
        "Used when nothing else places the quest. Always used without Questie/QuestieDB.")
    p:Check("Nearby section", setting("rules", "nearby", "rules"),
        "Quests in adjacent zones, from a hand-made table of the classic zones. Forever's new zones aren't in it yet.")
    p:Check("Dungeon mode", setting("rules", "dungeonMode", "rules"),
        "Inside a dungeon or raid, show only that instance's quests (plus pinned).")
    p:Finish()
    return p
end

local SORTS = { { "level", "Level" }, { "levelDesc", "Level (reversed)" }, { "xp", "XP" }, { "distance", "Distance" },
    { "progress", "Progress" }, { "name", "Name" } }

local function trackerPage()
    local p = newPage("Tracker")
    p:Check("Show the tracker", setting("tracker", "shown"))
    p:Dropdown("Default view", { { "zone", "Zone quests" }, { "all", "All quests" }, { "custom", "Custom" } },
        setting("tracker", "defaultView"))
    p:Header("Sections")
    for _, s in ipairs({ { "here", "Here" }, { "zone", "This zone" }, { "nearby", "Nearby" }, { "pinned", "Pinned" },
        { "dungeon", "Dungeon" } }) do
        p:Check(s[2], function() return ns.db.tracker.sections[s[1]] ~= false end, function(v)
            ns.db.tracker.sections[s[1]] = v
            changed("tracker")
        end)
    end
    p:Header("Sorting")
    p:Dropdown("Sort by", SORTS, setting("tracker", "sort"))
    p:Dropdown("Completed quests", { { "top", "On top" }, { "bottom", "At the bottom" }, { "none", "Mixed in" } },
        setting("tracker", "completed"))
    p:Text("Closest first always mixes completed quests in, by how far their turn-in is.")
    p:Header("Rows")
    p:Check("Distance to the turn-in on ready quests", setting("tracker", "readyDistance"),
        "Shows \"120 yd\" on a quest that's ready to turn in, so you can tell how close the turn-in really is.")
    p:Check("Ready quests' XP on the experience bar", setting("tracker", "xpBarReady"),
        "A green fill on your experience bar shows how far it would go if you turned in every ready quest in this "
        .. "zone. A large green + at the end means those turn-ins would level you.")
    p:Check("Objectives of completed quests", setting("tracker", "completedObjectives"))
    p:Check("Quest item buttons", setting("tracker", "itemButtons"))
    p:Check("Show XP", setting("tracker", "showXP"))
    p:Dropdown("Click actions in row tooltips", CLICK_TIPS, clickTips("tracker"), 220)
    p:Header("Available nearby")
    p:Check("Show quests to pick up nearby", setting("tracker", "availableNearby"),
        "A last section with the quests Questie shows as available (\"!\") whose quest giver is in range, nearest "
            .. "first. It only appears when one is near. Needs Questie.")
    p:Slider("Range (yards)", 200, 3000, 100, setting("tracker", "availableRange"))
    for _, key in ipairs(ns.Available.COLORS) do
        p:Check(ns.Available.COLOR_NAMES[key] .. " quests", {
            get = function() return ns.Available.Colors(ns.db.tracker)[key] end,
            set = function(v)
                ns.Available.Colors(ns.db.tracker)[key] = v and true or false
                changed("tracker")
            end,
        }, key == "trivial" and "Grey quests also need Questie to show them (its own low-level quest setting)."
            or nil, 16)
    end
    p:Button("Bring back ignored quests", function()
        local n = ns.Available.IgnoredCount()
        ns.Available.ClearIgnored()
        ns.Print(n == 1 and "1 ignored quest is back in Available nearby."
            or string.format("%d ignored quests are back in Available nearby.", n))
    end, "Alt-click a quest in Available nearby to ignore it. This shows every ignored quest again.", 220)
    p:Header("All Quests view")
    p:Check("Allow several expanded rows", setting("tracker", "allowMultiExpand"))
    p:Check("\"Open in log\" click expands the row instead", setting("tracker", "expandOnClick"))
    p:Check("Distance hint on rows", setting("tracker", "distanceHint"))
    p:Header("Look and size")
    p:Check("Lock position", setting("tracker", "locked"))
    local grows = {}
    for _, g in ipairs(ns.Tracking.GROW) do grows[#grows + 1] = { g, ns.Tracking.GROW_NAMES[g] } end
    p:Dropdown("Grows", grows, setting("tracker", "grow"), 280)
    p:Slider("Width", 180, 500, 10, setting("tracker", "width"))
    p:Text("The tracker fits its quests, up to the screen edge. Drag its corner grip to give it a size of "
        .. "your own; the list then scrolls inside it.")
    p:Button("Automatic height", function() ns.Tracker.AutoHeight() end,
        "Go back to fitting the quests after resizing by hand.")
    p:Slider("Scale", 0.6, 1.6, 0.05, function() return ns.db.tracker.scale end, function(v)
        ns.db.tracker.scale = v
        changed("tracker")
    end, "%.2f")
    p:Check("Fade when the mouse is away", setting("tracker", "fade"))
    p:Slider("Faded opacity", 0, 1, 0.05, setting("tracker", "fadeAlpha"), "%.2f")
    p:Check("Collapse in instances", setting("tracker", "collapseInInstance"))
    p:Header("Background and combat")
    p:Check("Background behind the quests", setting("tracker", "background"),
        "A dark background that makes the quests easier to read. Only out of combat, unless the next option is on.")
    p:Slider("Background opacity", 0.1, 1, 0.05, setting("tracker", "backgroundAlpha"), "%.2f")
    p:Check("Keep the background in combat", setting("tracker", "backgroundCombat"))
    p:Check("Hide the tracker in combat", setting("tracker", "hideInCombat"),
        "Hidden as soon as combat starts and back when it ends.")
    p:Button("Reset position", function()
        ns.db.tracker.point = { "TOPRIGHT", "UIParent", "TOPRIGHT", -90, -240 }
        ReloadUI()
    end, "Moves the tracker back to the right side (reloads the UI).")
    p:Finish()
    return p
end

local function logPage()
    local p = newPage("Quest log")
    p:Dropdown("Opens on", { { "zone", "Current zone" }, { "all", "All quests" }, { "custom", "Custom" } },
        setting("log", "scope"))
    p:Dropdown("Click actions in row tooltips", CLICK_TIPS, clickTips("log"), 220)
    p:Check("Show XP in the quest list", setting("log", "showXP"))
    p:Check("\"Abandon all\" on zone headers", setting("log", "abandonAll"),
        "On the All quests tab. Each quest still asks first: Yes, Skip or Stop.")
    p:Check("Map under the quest details", setting("log", "showMap"),
        "The quest's zone with its unfinished objective spots, or the turn-in once it's complete.")
    p:Dropdown("Map shows", { { "revealed", "The whole map" }, { "explored", "Only areas you've explored" } },
        setting("log", "mapReveal"), 240)
    p:Check("Level and XP in the world map's quest log", setting("log", "mapLog"),
        "Adds them to Blizzard's quest list beside the map. Takes effect the next time the map's list updates.")
    p:Button("Reset window size and position", function() ns.QuestLog.ResetPlacement() end,
        "The quest log window can be resized from its bottom-right corner.")
    p:Text("The quest log key (L) opens Zonebound's log while \"Replace quest log\" is on (General). The \"Blizzard log\" "
        .. "button in the window opens the default one.")
    p:Finish()
    return p
end

local function clicksPage()
    local p = newPage("Click bindings")
    p:Text("What each click does on a quest row, for the tracker and the log separately. Each combination does "
        .. "exactly one thing; one of them always keeps the context menu, so every action stays reachable. "
        .. "Set a click you don't use to \"None (unbound)\": it does nothing and leaves the Shift list of clicks.")
    local C = ns.Clicks
    local options = {}
    for _, a in ipairs(C.ACTIONS) do options[#options + 1] = { a, C.ACTION_NAMES[a] } end
    local head = p.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOPLEFT", 20, -p.y)
    head:SetText("Click                                         Tracker                                 Log")
    p.y = p.y + 22
    local dropdowns = {}
    for _, combo in ipairs(C.COMBOS) do
        local label = p.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 20, -p.y - 4)
        label:SetText(C.ComboName(combo))
        local x = 160
        for _, where in ipairs({ "tracker", "log" }) do
            local d = W.Dropdown(p.child, 170, options, function() return ns.db.clicks[where][combo] end, function(v)
                local ok, why = C.Set(ns.db.clicks[where], combo, v)
                if not ok and why == "menu" then
                    ns.Print("One click has to keep \"Context menu\". Bind it to another click first.")
                end
            end)
            d:SetPoint("TOPLEFT", x, -p.y)
            x = x + 190
            dropdowns[#dropdowns + 1] = d
            table.insert(p.refreshers, d.Refresh)
        end
        p.y = p.y + 26
    end
    p.y = p.y + 6
    local function refreshAll() for _, d in ipairs(dropdowns) do d.Refresh() end end
    p:Button("Reset tracker clicks to defaults", function() C.Reset(ns.db.clicks.tracker); refreshAll() end)
    p:Button("Reset log clicks to defaults", function() C.Reset(ns.db.clicks.log); refreshAll() end)
    p:Finish()
    return p
end

local function stylePage()
    local p = newPage("Style")
    local S = ns.Styles
    local themes, accents = {}, {}
    for _, t in ipairs(S.THEMES) do themes[#themes + 1] = { t, S.THEME_NAMES[t] } end
    for _, a in ipairs(S.ACCENTS) do accents[#accents + 1] = { a, S.ACCENT_NAMES[a] } end
    p:Dropdown("Look", themes, setting("style", "theme"))
    p:Text("Native: WoW fonts and textures, gold zone headers. Plain: flat dark panels (Tanksign's look). "
        .. "Parchment: parchment background with dark ink.")
    p:Dropdown("Accent color", accents, setting("style", "accent"))
    p:Slider("Font size", 9, 18, 1, setting("style", "fontSize"))
    p:Finish()
    return p
end

local function minimapPage()
    local p = newPage("Minimap and Data Broker")
    p:Check("Show the minimap button", function() return not ns.db.minimap.hide end, function(v)
        ns.db.minimap.hide = not v
        changed("minimap")
    end)
    p:Check("Lock the minimap button", function() return ns.db.minimap.lock end, function(v)
        ns.db.minimap.lock = v
        changed("minimap")
    end)
    p:Text("Left-click: quest log. Right-click: settings. Shift-click: show/hide the tracker. "
        .. "Shift-right-click: switch the tracker between zone quests and all quests.")
    p:Finish()
    return p
end

local function profilesPage()
    local p = newPage("Profiles")
    p:Text("Settings are kept per character. Copy another character's settings here, or reset yours. Zone memory "
        .. "and pinned quests always stay with each character.")
    local source
    local function others()
        local out = {}
        for key in pairs(ns.global.profiles) do
            if key ~= ns.charKey then out[#out + 1] = { key, key } end
        end
        table.sort(out, function(a, b) return a[1] < b[1] end)
        if #out == 0 then out[1] = { "", "(no other characters yet)" } end
        return out
    end
    p:Dropdown("Copy from", others, function() return source or "" end, function(v) source = v end, 240)
    p:Button("Copy settings", function()
        local from = source and ns.global.profiles[source]
        if not from then return end
        ns.global.profiles[ns.charKey] = ns.util.Copy(from)
        ns.db = ns.EnsureProfile(ns.global, ns.charKey)
        ns.Clicks.Ensure(ns.db.clicks)
        changed("general")
        ns.Print("Copied settings from " .. source .. ".")
    end)
    p:Button("Reset my settings", function()
        ns.global.profiles[ns.charKey] = nil
        ns.db = ns.EnsureProfile(ns.global, ns.charKey)
        ns.Clicks.Ensure(ns.db.clicks)
        changed("general")
        ns.Print("Settings reset to defaults.")
    end)
    p:Finish()
    return p
end

local function aboutPage()
    local p = newPage("About")
    p:Text("Zonebound " .. tostring(ns.VERSION))
    p:Text("Made by Decoupled Lane Studio.")
    p:Text("Support: " .. ns.SUPPORT_EMAIL)
    p:Text("Source and issues: " .. ns.GITHUB)
    p:Text("MIT license. Built with AI assistance (Claude), reviewed and tested by the author.")
    p:Text("Quest locations come from Questie / QuestieDB when installed (read at runtime, nothing copied).")
    p:Finish()
    return p
end

---------------------------------------------------------------------------

function SettingsUI.Start()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local main = generalPage()
    category = Settings.RegisterCanvasLayoutCategory(main.panel, "Zonebound")
    for _, build in ipairs({ rulesPage, trackerPage, logPage, clicksPage, stylePage, minimapPage, profilesPage, aboutPage }) do
        local page = build()
        local ok, err = pcall(Settings.RegisterCanvasLayoutSubcategory, category, page.panel, page.title)
        if not ok then ns.Debug("subcategory", err) end
    end
    Settings.RegisterAddOnCategory(category)
end

function SettingsUI.Open()
    if InCombatLockdown() then
        ns.Print("Settings open after combat.")
        ns.OutOfCombat("openSettings", SettingsUI.Open)
        return
    end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    end
end
