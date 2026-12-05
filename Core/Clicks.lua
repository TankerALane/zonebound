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

C.ACTIONS = { "open", "share", "untrack", "track", "abandon", "link", "map", "pin", "hide", "menu", "none" }
C.ACTION_NAMES = {
    open = "Open in log", share = "Share", untrack = "Untrack", track = "Track", abandon = "Abandon",
    link = "Link in chat", map = "Show on map", pin = "Pin/Unpin", hide = "Hide row", menu = "Context menu",
    none = "None",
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
}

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
        end
    end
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
