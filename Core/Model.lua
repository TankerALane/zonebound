-- Core/Model.lua
-- The live picture the tracker and the log draw: every quest in the log with the zones it
-- belongs to, the current zone, the tracked set, and zone-memory bookkeeping.
--
-- Work happens on events only (quest log, watch list, zone changes, Questie ready),
-- coalesced with a short timer. Distances are only recomputed when the tracker asks for them
-- (All Quests view visible, or distance sort), at most every 2 s.

local _, ns = ...

local Model = {}
ns.Model = Model

Model.entries = {}       -- list, log order
Model.byID = {}
Model.log = {}           -- set of quest IDs in the log
Model.tracked = {}       -- set Zonebound tracks (mirrors watches in Track mode)
Model.hidden = {}        -- rows hidden with "Hide row" (cleared on zone change)
Model.zone = nil         -- Zones.Current()
Model.count, Model.max = 0, 40
Model.collapsedHeaders = 0

local belongsNow = {}    -- quests belonging to the current zone at the last refresh
local applying = false   -- we are changing watches ourselves
local lastLog            -- log set at the last refresh (for "new quest" detection)
local lastAccept = -100  -- GetTime() of the last QUEST_ACCEPTED (the game auto-watches new quests)

local function now()
    return (GetServerTime and GetServerTime()) or time()
end

local function rules()
    return ns.db.rules
end

local function trackMode()
    return ns.db.general.mode ~= "filter" and ns.db.general.enabled
end

---------------------------------------------------------------------------
-- Entries
---------------------------------------------------------------------------

-- Matched objective state -> the points that matter for distance (unfinished objectives,
-- or the turn-in once complete).
local function relevantPoints(e, facts)
    local pts = {}
    if not facts or not facts.known then return pts end
    if e.complete == 1 then
        for _, p in ipairs(facts.turnin.points) do pts[#pts + 1] = p end
    else
        local finished = ns.ZoneResolver.MatchObjectives(facts.objectives, e.objectives, e.complete)
        local scattered = false
        for i, d in ipairs(facts.objectives) do
            if not finished[i] then
                if ns.util.Count(d.zones or {}) >= ns.ZoneResolver.SCATTERED_ZONES then
                    scattered = true -- found all over: says nothing about where to go
                else
                    for _, p in ipairs(d.points) do pts[#pts + 1] = p end
                end
            end
        end
        -- Only scattered objectives left: go by the turn-in, as the zone placement does.
        if scattered and #pts == 0 then
            for _, p in ipairs(facts.turnin.points) do pts[#pts + 1] = p end
        end
    end
    return pts
end

local function worldPoints(points)
    local out = {}
    for _, p in ipairs(points) do
        local c, wx, wy = ns.Zones.ToWorld(p.area, p.x, p.y)
        if c then out[#out + 1] = { c = c, wx = wx, wy = wy, area = p.area, x = p.x, y = p.y } end
    end
    return out
end

local function buildEntries()
    local Q = ns.QuestAPI
    local quests, collapsed = Q.GetQuests()
    Model.collapsedHeaders = collapsed
    local playerLevel, green = Q.PlayerLevel(), Q.GreenRange()
    local entries, byID, log = {}, {}, {}
    for _, q in ipairs(quests) do
        local e = q
        e.objectives = Q.GetObjectives(q.questID)
        e.headerKey = ns.Zones.KeyForHeader(q.header)
        local facts = ns.QuestieData.Facts(q.questID)
        e.known = facts and facts.known or false
        e.zones = ns.ZoneResolver.Resolve(e, facts, rules())
        e.xp = Q.GetXP(q.questID)
        e.difficulty = ns.Tracking.Difficulty(e.level, playerLevel, green)
        e.progress = ns.Tracking.Progress(e)
        e.mapPoints = relevantPoints(e, facts) -- { area, x, y } (0-100): the log's quest map
        e.points = worldPoints(e.mapPoints)
        e.hasLocation = #e.points > 0
        entries[#entries + 1] = e
        byID[q.questID] = e
        log[q.questID] = true
    end
    Model.entries, Model.byID, Model.log = entries, byID, log
    Model.UpdateParty()
    Model.count, Model.max = Q.Counts()
    if Model.count == 0 then Model.count = #entries end
end

local function belongsTo(key)
    local s = {}
    for _, e in ipairs(Model.entries) do
        if e.zones[key] then s[e.questID] = true end
    end
    return s
end
Model.BelongsTo = belongsTo

-- Every zone key the quest belongs to, sorted by name, for display.
function Model.ZoneList(e)
    local out = {}
    for key in pairs(e.zones or {}) do out[#out + 1] = key end
    table.sort(out, function(a, b) return ns.Zones.Name(a) < ns.Zones.Name(b) end)
    return out
end

---------------------------------------------------------------------------
-- Watches
---------------------------------------------------------------------------

local function watchedSet()
    local s = {}
    for _, e in ipairs(Model.entries) do
        if ns.QuestAPI.IsWatched(e.questID) then s[e.questID] = true end
    end
    return s
end

local function applyWatches()
    if not trackMode() then return end
    local add, remove = ns.ZoneMemory.Diff(watchedSet(), Model.tracked)
    if #add == 0 and #remove == 0 then return end
    applying = true
    for _, q in ipairs(remove) do ns.QuestAPI.Unwatch(q) end
    for _, q in ipairs(add) do ns.QuestAPI.Watch(q) end
    C_Timer.After(0.5, function() applying = false end)
end

local function persistTracked()
    ns.char.tracked = {}
    for q in pairs(Model.tracked) do ns.char.tracked[q] = true end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

local function enterZone(key)
    local mem = ns.char.zones
    ns.ZoneMemory.ClearManual(mem, key)
    belongsNow = belongsTo(key)
    Model.tracked = ns.ZoneMemory.Desired(mem, key, { belongs = belongsNow, log = Model.log, pinned = ns.char.pinned })
    ns.ZoneMemory.Save(mem, key, Model.tracked, Model.log, now(), belongsNow, ns.char.pinned)
    Model.hidden = {}
end

local function leaveZone(key)
    if key == nil then return end
    ns.ZoneMemory.Save(ns.char.zones, key, Model.tracked, Model.log, now(), belongsTo(key), ns.char.pinned)
end

local function refresh()
    if not ns.db.general.enabled then
        buildEntries()
        Model.zone = ns.Zones.Current()
        ns.Fire("MODEL_UPDATED")
        return
    end
    buildEntries()
    ns.ZoneMemory.Prune(ns.char.zones, Model.log)
    for q in pairs(ns.char.pinned) do
        if not Model.log[q] then ns.char.pinned[q] = nil end
    end
    ns.Tracking.PruneExpanded(ns.char.expanded, Model.log)
    ns.Tracking.PruneExpanded(ns.char.custom, Model.log)

    local zone = ns.Zones.Current()
    local oldKey = ns.char.currentZone
    Model.zone = zone
    if zone.key ~= oldKey then
        leaveZone(oldKey)
        ns.char.currentZone = zone.key
        enterZone(zone.key)
        ns.Fire("ZONE_SWITCHED", zone)
    else
        local belongs = belongsTo(zone.key)
        local prev = belongsNow
        if lastLog == nil then prev = belongs end -- first refresh after login/reload: nothing is new
        Model.tracked = ns.ZoneMemory.Reconcile(ns.char.zones, zone.key, {
            belongs = belongs, prevBelongs = prev, tracked = Model.tracked, log = Model.log, pinned = ns.char.pinned,
        })
        belongsNow = belongs
        ns.ZoneMemory.Save(ns.char.zones, zone.key, Model.tracked, Model.log, now(), belongs, ns.char.pinned)
    end
    lastLog = Model.log
    persistTracked()
    ns.OutOfCombat("watches", applyWatches)
    ns.Fire("MODEL_UPDATED")
end

function Model.Refresh()
    if not ns.started and not ns.db then return end
    ns.Throttle("model", 0.25, refresh)
end

function Model.RefreshNow()
    local ok, err = pcall(refresh)
    if not ok then ns.Debug("refresh failed", err) end
end

-- Someone else (Blizzard's UI, Questie) changed a watch: treat it as a manual change.
local function onWatchListChanged()
    if applying or not trackMode() or not Model.zone then return end
    if GetTime() - lastAccept < 3 then
        -- The game's own auto-watch of a quest just accepted: let the zone rules decide instead.
        Model.Refresh()
        return
    end
    local watched = watchedSet()
    local key = Model.zone.key
    local changed = false
    for q in pairs(watched) do
        if not Model.tracked[q] then
            Model.tracked[q] = true
            ns.ZoneMemory.SetTracked(ns.char.zones, key, q, true, Model.log, now())
            changed = true
        end
    end
    for q in pairs(Model.tracked) do
        if not watched[q] and Model.log[q] then
            Model.tracked[q] = nil
            ns.ZoneMemory.SetTracked(ns.char.zones, key, q, false, Model.log, now())
            changed = true
        end
    end
    if changed then
        persistTracked()
        ns.Fire("MODEL_UPDATED")
    end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function Model.IsTracked(q)
    return Model.tracked[q] == true
end

function Model.SetTracked(q, on)
    if not Model.log[q] or not Model.zone then return end
    Model.tracked[q] = on and true or nil
    if not on and ns.char.pinned[q] then ns.char.pinned[q] = nil end
    ns.ZoneMemory.SetTracked(ns.char.zones, Model.zone.key, q, on, Model.log, now())
    persistTracked()
    ns.OutOfCombat("watches", applyWatches)
    ns.Fire("MODEL_UPDATED")
end

-- Custom view: quests the player picked. Display only; it doesn't change what's watched.
function Model.IsCustom(q)
    return ns.char.custom[q] == true
end

function Model.ToggleCustom(q)
    if not Model.log[q] then return end
    ns.char.custom[q] = not ns.char.custom[q] or nil
    ns.Fire("MODEL_UPDATED")
    return ns.char.custom[q] == true
end

function Model.CustomList()
    local out = {}
    for _, e in ipairs(Model.entries) do
        if ns.char.custom[e.questID] then out[#out + 1] = e end
    end
    return out
end

function Model.TogglePin(q)
    if not Model.log[q] then return end
    if ns.char.pinned[q] then
        ns.char.pinned[q] = nil
        if not belongsNow[q] then Model.SetTracked(q, false) return end
    else
        ns.char.pinned[q] = true
        Model.tracked[q] = true
        ns.OutOfCombat("watches", applyWatches)
    end
    persistTracked()
    ns.Fire("MODEL_UPDATED")
end

function Model.Hide(q)
    Model.hidden[q] = true
    ns.Fire("MODEL_UPDATED")
end

function Model.ResetZone()
    if not Model.zone then return end
    ns.ZoneMemory.Reset(ns.char.zones, Model.zone.key)
    enterZone(Model.zone.key)
    persistTracked()
    ns.OutOfCombat("watches", applyWatches)
    ns.Fire("MODEL_UPDATED")
end

function Model.ResetAll()
    ns.ZoneMemory.ResetAll(ns.char.zones)
    Model.ResetZone()
end

-- Sections for the zone view (and the log's "Current zone" scope).
function Model.Sections(enabledOverride)
    local zone = Model.zone or {}
    local adjacent = {}
    if ns.db.rules.nearby and type(zone.key) == "number" then adjacent = ns.Zones.Adjacent(zone.key) end
    local shown = Model.tracked
    return ns.Tracking.Sections(Model.entries, {
        current = zone.key, inInstance = zone.instance, dungeonMode = ns.db.rules.dungeonMode,
        adjacent = adjacent, nearby = ns.db.rules.nearby, shown = shown, pinned = ns.char.pinned,
        hidden = Model.hidden, enabled = enabledOverride or ns.db.tracker.sections,
    })
end

-- Recompute distances (yards) for every entry. Returns true when the player position is known.
local lastDistance, havePosition = -10, false
function Model.UpdateDistances(force)
    local t = GetTime()
    if not force and t - lastDistance < 2 then return havePosition end
    lastDistance = t
    local here = ns.Zones.PlayerWorld()
    havePosition = here ~= nil
    for _, e in ipairs(Model.entries) do
        e.distance, e.sameContinent = ns.Tracking.Nearest(e.points, here)
        if not e.sameContinent then e.distance = nil end
    end
    return havePosition
end

function Model.HavePosition()
    return havePosition
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

-- Group members on each quest: e.party = { { name, class } } (empty when alone). Returns
-- whether anything changed.
function Model.UpdateParty()
    local Q = ns.QuestAPI
    local units = Q.GroupUnits()
    local changed = false
    for _, e in ipairs(Model.entries) do
        local list = {}
        for _, u in ipairs(units) do
            if Q.UnitOnQuest(u, e.questID) then
                local name = Q.Call("UnitName", u)
                local _, class = Q.Call("UnitClass", u)
                if name then list[#list + 1] = { name = name, class = class } end
            end
        end
        local old = e.party or {}
        if #old ~= #list then
            changed = true
        else
            for i = 1, #list do
                if old[i].name ~= list[i].name then changed = true break end
            end
        end
        e.party = list
    end
    return changed
end

local function partyChanged()
    if Model.UpdateParty() then ns.Fire("MODEL_UPDATED") end
end

function Model.Start()
    -- Restore the tracked set: the watch list is the truth in Track mode.
    Model.tracked = {}
    buildEntries()
    if trackMode() then
        Model.tracked = watchedSet()
    else
        for q in pairs(ns.char.tracked or {}) do Model.tracked[q] = true end
    end
    for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "UNIT_QUEST_LOG_CHANGED" }) do
        ns.On(ev, function(event, unit)
            if event == "UNIT_QUEST_LOG_CHANGED" and unit ~= "player" then return end
            if event == "QUEST_ACCEPTED" then lastAccept = GetTime() end
            if event == "PLAYER_LEVEL_UP" or event == "QUEST_TURNED_IN" then ns.QuestAPI.ClearCaches() end
            Model.Refresh()
        end)
    end
    ns.On("QUEST_WATCH_LIST_CHANGED", function() ns.Throttle("watchlist", 0.2, onWatchListChanged) end)
    -- Group members joining, leaving, or changing their quest logs.
    ns.On("GROUP_ROSTER_UPDATE", function() ns.Throttle("party", 0.5, partyChanged) end)
    ns.On("UNIT_QUEST_LOG_CHANGED", function(_, unit)
        if unit ~= "player" then ns.Throttle("party", 0.5, partyChanged) end
    end)
    ns.Listen("QUESTIE_READY", Model.Refresh)
    Model.RefreshNow()
end
