-- Core/Init.lua
-- Namespace, event dispatch, timers, saved-variable bootstrap and migrations.
-- Loads first. The defaults and migration helpers are pure; the event frame is only
-- created when the game's CreateFrame exists (so tests can load this file too).

local addonName, ns = ...

ns.name = addonName or "Zonebound"
ns.VERSION = "@project-version@"
ns.ACCENTS = {
    -- Decoupled Lane Studio brand palette (D:\Claude Code\~Images\decoupled_lane_studio_brand)
    teal = { 0.298, 0.827, 0.714 },   -- #4CD3B6
    ember = { 0.878, 0.565, 0.310 },  -- #E0904F
    cream = { 0.957, 0.945, 0.918 },  -- #F4F1EA
    gold = { 1, 0.82, 0 },            -- WoW gold (header default)
}
ns.SUPPORT_EMAIL = "support@decoupledlane.com"
ns.GITHUB = "https://github.com/TankerALane/zonebound"

local util = {}
ns.util = util

-- Copy missing keys from defaults into t (recursively). Existing values win.
function util.Fill(t, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(t[k]) ~= "table" then t[k] = {} end
            util.Fill(t[k], v)
        elseif t[k] == nil then
            t[k] = v
        end
    end
    return t
end

function util.Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = util.Copy(v) end
    return out
end

function util.Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

function util.SetOf(list)
    local s = {}
    for _, v in ipairs(list or {}) do s[v] = true end
    return s
end

function util.Keys(t)
    local out = {}
    for k in pairs(t or {}) do out[#out + 1] = k end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    return out
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------

ns.DB_VERSION = 1

-- Per-character settings profile (lives in ZoneboundDB.profiles[charKey]).
-- Where the tracker starts on a new character, and where "Reset position" puts it.
ns.TRACKER_POINT = { "TOPRIGHT", "UIParent", "TOPRIGHT", -98, -288 }

ns.PROFILE_DEFAULTS = {
    general = {
        partyCount = true,         -- "[N]" before quests group members are also on
        enabled = true,
        mode = "track",            -- "track" (changes watched quests) | "filter" (hides rows only)
        replaceTracker = true,
        replaceLog = true,
    },
    rules = {
        objectives = true,         -- unfinished objective locations count
        turnin = true,             -- turn-in location counts once the quest is complete
        turninInProgress = false,  -- ...and also while the quest is in progress
        header = true,             -- quest-log header zone as a fallback signal
        nearby = false,            -- adjacent zones (hand-made table), off by default
        dungeonMode = true,        -- inside an instance, show only its quests
    },
    tracker = {
        shown = true,
        view = "zone",             -- "zone" | "all"
        defaultView = "zone",
        sections = { here = true, zone = true, nearby = true, pinned = true, dungeon = true },
        sort = "distance",         -- level | levelDesc | xp | distance | progress | name
        completed = "top",         -- top | bottom | none (closest first always mixes them in)
        readyDistance = true,      -- ready quests show how far their turn-in is
        xpBarReady = true,         -- green fill on the experience bar: XP of this zone's ready quests
        availableNearby = true,    -- last section: quests to pick up near you (Questie's "!")
        availableRange = 750,      -- yards to the quest giver (250 to 1500)
        availableColors = { trivial = false, standard = false, difficult = true, verydifficult = true,
            impossible = false },  -- difficulty colours shown (yellow and orange by default)
        locked = false,
        width = 260,
        height = nil,              -- nil: fits its quests (up to the screen edge); number: size set by dragging
        scale = 1,
        fade = false,
        fadeAlpha = 0.35,
        hideInCombat = false,
        background = false,        -- dark background behind the quests
        backgroundAlpha = 0.5,
        backgroundCombat = false,  -- keep it in combat too (off: only out of combat)
        collapseInInstance = false,
        completedObjectives = false,
        itemButtons = true,
        showXP = false,
        allowMultiExpand = true,
        expandOnClick = false,     -- All view: the "Open in log" click expands the row instead
        distanceHint = true,
        bindingTips = true,
        grow = "downLeft",         -- downLeft | downRight | upLeft | upRight (Tracking.GROW)
        point = ns.TRACKER_POINT,
    },
    log = {
        scope = "zone",            -- "zone" | "all"
        bindingTips = true,
        showXP = true,             -- XP at the right of each quest in the list
        abandonAll = true,         -- "Abandon all" on the zone headers of the All quests tab
        showMap = true,            -- map of the quest's spots under its details
        mapReveal = "revealed",    -- "revealed" (whole map) | "explored" (as this character explored it)
        mapLog = true,             -- level, XP and pin mark in the world map's quest log
    },
    clicks = {},                   -- filled by Clicks.Defaults() for "tracker" and "log"
    style = {
        theme = "native",          -- native | plain | parchment
        accent = "teal",
        fontSize = 12,
    },
    minimap = { hide = false, lock = false, minimapPos = 210 },
}

ns.CHAR_DEFAULTS = {
    zones = {},              -- [zoneKey] = { tracked = {qid=true}, seen = {qid=true}, at = time }
    pinned = {},             -- [qid] = true
    custom = {},             -- Custom view: [qid] = true for quests the player picked
    expanded = {},           -- All Quests view: [qid] = true when expanded
    collapsed = {},          -- tracker sections: [sectionKey] = true when collapsed
    ignoredAvailable = {},   -- Available nearby: [qid] = true for quests the player ignored
    known = {},              -- quest IDs seen in this character's log (new quests arrive collapsed)
}

-- PURE. Bring saved tables up to date. Returns db, chardb.
function ns.Migrate(db, chardb)
    db = type(db) == "table" and db or {}
    chardb = type(chardb) == "table" and chardb or {}
    db.profiles = type(db.profiles) == "table" and db.profiles or {}
    db.notices = type(db.notices) == "table" and db.notices or {}
    db.version = ns.DB_VERSION
    util.Fill(chardb, ns.CHAR_DEFAULTS)
    chardb.version = ns.DB_VERSION
    return db, chardb
end

-- PURE. The profile for a character key, created with defaults when missing.
function ns.EnsureProfile(db, key)
    local p = db.profiles[key]
    if type(p) ~= "table" then
        p = {}
        db.profiles[key] = p
    end
    util.Fill(p, ns.PROFILE_DEFAULTS)
    -- v0.2.3: the default sort became closest first. Move profiles still on the old default once.
    if not p.sortRev then
        if p.tracker.sort == "level" then p.tracker.sort = "distance" end
        p.sortRev = 1
    end
    -- v1.4.1: Available nearby's range became 750 yd by default, 250 to 1500. Move profiles still on
    -- the old default once, and bring any other value into the new range.
    if not p.rangeRev then
        if p.tracker.availableRange == 1000 then p.tracker.availableRange = 750 end
        p.rangeRev = 1
    end
    local range = tonumber(p.tracker.availableRange) or 750
    p.tracker.availableRange = math.max(250, math.min(1500, range))
    return p
end

---------------------------------------------------------------------------
-- Printing and debug
---------------------------------------------------------------------------

function ns.Print(msg)
    print("|cff4cd3b6Zonebound|r: " .. tostring(msg))
end

function ns.Debug(...)
    if not ns.debug then return end
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    print("|cff4cd3b6Zonebound debug|r: " .. table.concat(parts, " "))
end

---------------------------------------------------------------------------
-- Events, internal messages, throttling, combat queue (game only)
---------------------------------------------------------------------------

local handlers, listeners = {}, {}
local frame

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        if frame then
            local ok = pcall(frame.RegisterEvent, frame, event)
            if not ok then ns.Debug("cannot register", event) end
        end
    end
    table.insert(handlers[event], fn)
end

function ns.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    for _, fn in ipairs(listeners[message] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then ns.Debug("listener error", message, err) end
    end
end

-- Run fn once, `delay` seconds after the first call with this key (later calls coalesce).
local pending = {}
function ns.Throttle(key, delay, fn)
    if pending[key] then
        pending[key].fn = fn
        return
    end
    pending[key] = { fn = fn }
    C_Timer.After(delay, function()
        local job = pending[key]
        pending[key] = nil
        if job then
            local ok, err = pcall(job.fn)
            if not ok then ns.Debug("throttled job error", key, err) end
        end
    end)
end

-- Run fn now, or when combat ends (keyed: a later request with the same key replaces it).
local combatQueue, combatOrder = {}, {}
function ns.OutOfCombat(key, fn)
    if not InCombatLockdown() then
        local ok, err = pcall(fn)
        if not ok then ns.Debug("job error", key, err) end
        return true
    end
    if not combatQueue[key] then combatOrder[#combatOrder + 1] = key end
    combatQueue[key] = fn
    return false
end

if type(CreateFrame) == "function" then
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event, ...)
        for _, fn in ipairs(handlers[event] or {}) do
            local ok, err = pcall(fn, event, ...)
            if not ok then ns.Debug("handler error", event, err) end
        end
    end)

    ns.On("PLAYER_REGEN_ENABLED", function()
        local order = combatOrder
        combatOrder = {}
        for _, key in ipairs(order) do
            local fn = combatQueue[key]
            combatQueue[key] = nil
            if fn then
                local ok, err = pcall(fn)
                if not ok then ns.Debug("queued job error", key, err) end
            end
        end
    end)

    local function charKey()
        local name, realm = UnitFullName("player")
        realm = realm or GetRealmName() or "?"
        return (name or "?") .. "-" .. realm
    end

    local function start()
        ZoneboundDB, ZoneboundCharDB = ns.Migrate(ZoneboundDB, ZoneboundCharDB)
        ns.global = ZoneboundDB
        ns.char = ZoneboundCharDB
        ns.charKey = charKey()
        ns.db = ns.EnsureProfile(ns.global, ns.charKey)
        if ns.Clicks then ns.Clicks.Ensure(ns.db.clicks) end

        -- Start order matters: data first, then behaviour, then UI.
        for _, name in ipairs({ "QuestAPI", "Zones", "QuestieData", "Clicks", "Model", "Takeover", "W",
            "Tracker", "QuestLog", "MapLog", "XPBar", "Settings", "Broker", "Slash" }) do
            local m = ns[name]
            if m and m.Start then
                local ok, err = pcall(m.Start)
                if not ok then ns.Print("could not start " .. name .. " (" .. tostring(err) .. "). Please report this.") end
            end
        end
        ns.started = true
        ns.Fire("STARTED")
    end

    ns.On("PLAYER_LOGIN", function()
        local ok, err = pcall(start)
        if not ok then ns.Print("could not start (" .. tostring(err) .. "). Please report this.") end
    end)
end

-- Key binding labels (Bindings.xml)
BINDING_HEADER_ZONEBOUND = "Zonebound"
BINDING_NAME_ZONEBOUND_TOGGLE_LOG = "Toggle quest log"
BINDING_NAME_ZONEBOUND_TOGGLE_TRACKER = "Show/hide tracker"
BINDING_NAME_ZONEBOUND_TOGGLE_VIEW = "Tracker: zone / all quests"
