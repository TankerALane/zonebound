-- Core/Clicks.lua
-- PURE: no WoW API at load. Mouse button x modifier -> row action, for the tracker and the
-- log separately. A binding table maps each combo ("LeftButton", "shift-LeftButton", ...)
-- to exactly one action, so there can be no conflicts. One rule on top: at least one combo
-- keeps "Context menu", so every action stays reachable.

local _, ns = ...

local C = {}
ns.Clicks = C

C.BUTTONS = { "LeftButton", "RightButton", "MiddleButton" }
C.MODIFIERS = { "", "shift", "ctrl", "alt" }

C.ACTIONS = { "open", "share", "untrack", "track", "abandon", "link", "map", "waypoint", "pin", "custom", "hide", "menu",
    "none" }
C.ACTION_NAMES = {
    open = "Open in log", share = "Share", untrack = "Untrack", track = "Track", abandon = "Abandon",
    link = "Link in chat", map = "Show on map", pin = "Pin/Unpin", custom = "Add to/Remove from Custom",
    hide = "Hide row", menu = "Context menu", waypoint = "Waypoint (objective / turn-in)",
    none = "None (unbound)",
}
C.BUTTON_NAMES = { LeftButton = "Left", RightButton = "Right", MiddleButton = "Middle" }
C.MOD_NAMES = { [""] = "", shift = "Shift-", ctrl = "Ctrl-", alt = "Alt-" }

local VALID_ACTION = {}
for _, a in ipairs(C.ACTIONS) do VALID_ACTION[a] = true end

function C.Combo(button, mod)
    if not mod or mod == "" then return button end
    return mod .. "-" .. button
end

C.COMBOS = {}
local VALID_COMBO = {}
for _, b in ipairs(C.BUTTONS) do
    for _, m in ipairs(C.MODIFIERS) do
        local combo = C.Combo(b, m)
        C.COMBOS[#C.COMBOS + 1] = combo
        VALID_COMBO[combo] = true
    end
end

local DEFAULTS = {
    LeftButton = "open",
    ["shift-LeftButton"] = "link",
    ["ctrl-LeftButton"] = "map",
    ["alt-LeftButton"] = "pin",
    RightButton = "menu",
    ["shift-RightButton"] = "untrack",
    ["ctrl-RightButton"] = "share",
    ["alt-RightButton"] = "hide",
    MiddleButton = "abandon",      -- asks for confirmation first
    ["shift-MiddleButton"] = "custom",
    ["ctrl-MiddleButton"] = "waypoint",
}

C.REV = 4 -- bump when DEFAULTS gain a binding that saved tables should pick up

function C.Defaults()
    local t = {}
    for _, combo in ipairs(C.COMBOS) do t[combo] = DEFAULTS[combo] or "none" end
    return t
end

-- Make sure clicks.tracker and clicks.log are complete, valid tables.
function C.Ensure(clicks)
    for _, where in ipairs({ "tracker", "log" }) do
        local t = clicks[where]
        if type(t) ~= "table" then
            clicks[where] = C.Defaults()
        else
            for k in pairs(t) do
                if not VALID_COMBO[k] then t[k] = nil end
            end
            for _, combo in ipairs(C.COMBOS) do
                if not VALID_ACTION[t[combo]] then t[combo] = DEFAULTS[combo] or "none" end
            end
            if not C.HasMenu(t) then t.RightButton = "menu" end
            -- rev 2: Middle-click became "abandon". Fill it in where it was still unbound.
            if (clicks.rev or 1) < 2 and t.MiddleButton == "none" then t.MiddleButton = "abandon" end
            -- rev 3: Shift-Middle became "custom".
            if (clicks.rev or 1) < 3 and t["shift-MiddleButton"] == "none" then t["shift-MiddleButton"] = "custom" end
            -- rev 4: Ctrl-Middle became "waypoint".
            if (clicks.rev or 1) < 4 and t["ctrl-MiddleButton"] == "none" then t["ctrl-MiddleButton"] = "waypoint" end
        end
    end
    clicks.rev = C.REV
    return clicks
end

function C.HasMenu(bindings)
    for _, combo in ipairs(C.COMBOS) do
        if bindings[combo] == "menu" then return true end
    end
    return false
end

-- Change one binding. Returns ok, reason ("combo", "action", "menu").
function C.Set(bindings, combo, action)
    if not VALID_COMBO[combo] then return false, "combo" end
    if not VALID_ACTION[action] then return false, "action" end
    local old = bindings[combo]
    bindings[combo] = action
    if not C.HasMenu(bindings) then
        bindings[combo] = old
        return false, "menu"
    end
    return true
end

function C.Reset(bindings)
    for k in pairs(bindings) do bindings[k] = nil end
    for k, v in pairs(C.Defaults()) do bindings[k] = v end
end

-- The modifier held, or nil when more than one is held (no binding uses two).
function C.Modifier(shift, ctrl, alt)
    local n = (shift and 1 or 0) + (ctrl and 1 or 0) + (alt and 1 or 0)
    if n > 1 then return nil end
    if shift then return "shift" end
    if ctrl then return "ctrl" end
    if alt then return "alt" end
    return ""
end

function C.Resolve(bindings, button, shift, ctrl, alt)
    local mod = C.Modifier(shift, ctrl, alt)
    if not mod then return "none" end
    local combo = C.Combo(button, mod)
    return (bindings and bindings[combo]) or DEFAULTS[combo] or "none"
end

function C.ComboName(combo)
    local mod, button = combo:match("^(%a+)%-(%a+)$")
    if not mod then mod, button = "", combo end
    return (C.MOD_NAMES[mod] or "") .. (C.BUTTON_NAMES[button] or button)
end

-- { "Left: Open in log", ... } for bound combos, in COMBOS order.
function C.Describe(bindings)
    local out = {}
    for _, combo in ipairs(C.COMBOS) do
        local a = bindings[combo]
        if a and a ~= "none" then out[#out + 1] = C.ComboName(combo) .. ": " .. (C.ACTION_NAMES[a] or a) end
    end
    return out
end

---------------------------------------------------------------------------
-- Running actions (game only: called from rows, never at load)
---------------------------------------------------------------------------

local function insertLink(link)
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return end
    if ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
end

-- The map to open for a quest: its unfinished-objective / turn-in zone (current zone first).
local function mapFor(e)
    local Zones = ns.Zones
    local cur = ns.Model.zone and ns.Model.zone.key
    if cur and e.zones[cur] and Zones.MapForArea(cur) then return Zones.MapForArea(cur) end
    for key in pairs(e.zones) do
        local m = type(key) == "number" and Zones.MapForArea(key)
        if m then return m end
    end
    local hk = e.headerKey
    return type(hk) == "number" and Zones.MapForArea(hk) or nil
end

function C.ShowOnMap(questID)
    local e = ns.Model.byID[questID]
    if not e then return end
    if InCombatLockdown() then
        ns.Print("The map can't be opened from here during combat.")
        return
    end
    local map = mapFor(e)
    if map and type(OpenWorldMap) == "function" then
        OpenWorldMap(map)
    elseif type(QuestMapFrame_OpenToQuestDetails) == "function" then
        QuestMapFrame_OpenToQuestDetails(questID)
    else
        ns.Print("No map location known for this quest.")
    end
end

-- action: one of C.ACTIONS. where: "tracker" | "log".
function C.Run(action, questID, anchor, where)
    local e = ns.Model.byID[questID]
    if not e or action == "none" then return end
    if action == "open" then
        ns.QuestLog.ShowQuest(questID)
    elseif action == "share" then
        if ns.QuestAPI.CanShare(questID) then
            ns.QuestAPI.Share(questID)
        else
            ns.Print("This quest can't be shared.")
        end
    elseif action == "untrack" then
        ns.Model.SetTracked(questID, false)
    elseif action == "track" then
        ns.Model.SetTracked(questID, true)
    elseif action == "abandon" then
        StaticPopup_Show("ZONEBOUND_ABANDON", e.title, nil, questID)
    elseif action == "link" then
        insertLink(ns.QuestAPI.Link(questID, e.title, e.level))
    elseif action == "map" then
        C.ShowOnMap(questID)
    elseif action == "waypoint" then
        ns.Available.QuestWaypoint(questID)
    elseif action == "pin" then
        ns.Model.TogglePin(questID)
    elseif action == "custom" then
        local added = ns.Model.ToggleCustom(questID)
        ns.Print(string.format("%s %s Custom.", e.title or questID, added and "added to" or "removed from"))
    elseif action == "hide" then
        ns.Model.Hide(questID)
    elseif action == "menu" then
        ns.ContextMenu.ShowQuest(questID, anchor, where)
    end
end

-- A row was clicked: resolve the binding for that surface and run it.
function C.Click(where, questID, button, anchor)
    local bindings = ns.db.clicks[where] or C.Defaults()
    local action = C.Resolve(bindings, button, IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown())
    C.Run(action, questID, anchor, where)
    return action
end

-- Abandon a list of quests one at a time: each gets its own Yes / Skip / Stop popup.
-- Escape (or another popup taking the slot) stops the rest.
local queue, advance

local function nextAbandon()
    while queue and #queue > 0 do
        local questID = table.remove(queue, 1)
        local e = ns.Model.byID[questID]
        if e then
            local more = #queue > 0 and string.format("\n(%d more after this)", #queue) or ""
            StaticPopup_Show("ZONEBOUND_ABANDON_QUEUE", e.title or tostring(questID), more, questID)
            return
        end
    end
    queue = nil
end

function C.AbandonAll(questIDs)
    queue = {}
    for _, id in ipairs(questIDs) do
        if ns.Model.byID[id] then queue[#queue + 1] = id end
    end
    advance = false
    nextAbandon()
end

function C.AbandonQueue() return queue end

function C.Start()
    StaticPopupDialogs["ZONEBOUND_ABANDON"] = {
        text = "Abandon \"%s\"?",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(_, questID) ns.QuestAPI.Abandon(questID) end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
    }
    StaticPopupDialogs["ZONEBOUND_ABANDON_QUEUE"] = {
        text = "Abandon \"%s\"?%s",
        button1 = YES or "Yes", button2 = "Skip", button3 = "Stop",
        OnAccept = function(_, questID) ns.QuestAPI.Abandon(questID); advance = true end,
        OnCancel = function(_, _, reason) if reason == "clicked" then advance = true end end,
        OnAlt = function() queue = nil end,
        OnHide = function()
            if advance and queue then
                advance = false
                C_Timer.After(0, nextAbandon)       -- after this popup has fully closed
            else
                advance, queue = false, nil
            end
        end,
        noCancelOnEscape = true,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
    }
end
