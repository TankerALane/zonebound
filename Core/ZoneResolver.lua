-- Core/ZoneResolver.lua
-- PURE: no WoW API. Decides which zones a quest belongs to, and why.
--
-- quest = { questID, complete = 1 (ready) | 0 | -1 (failed), headerKey = zone key or nil,
--           objectives = { { text, type, finished } } }          (live, from QuestAPI)
-- facts = { known, objectives = { { kind, name, zones = {key=true} } }, turnin = { zones } }
--         (from QuestieData) or nil without QuestieDB
-- rules = { objectives = bool, turnin = bool, turninInProgress = bool, header = bool }
--
-- Resolve returns { [zoneKey] = { objective = true?, turnin = true?, header = true? } }.

local _, ns = ...

local R = {}
ns.ZoneResolver = R

local function lower(s)
    return type(s) == "string" and s:lower() or nil
end

-- Which QuestieDB objectives are still unfinished, matched to the live objectives:
-- 1. quest ready to turn in -> all finished;
-- 2. live objective text containing the DB objective's name ("Kobold Vermin slain: 3/10");
-- 3. the n-th DB objective of a kind <-> the n-th live objective of the same type;
-- 4. otherwise unfinished while any live objective is unfinished.
-- Returns a list of booleans (true = finished), in facts.objectives order.
function R.MatchObjectives(dbObjectives, live, complete)
    local out = {}
    live = live or {}
    if complete == 1 then
        for i = 1, #dbObjectives do out[i] = true end
        return out
    end
    local anyOpen = false
    for _, o in ipairs(live) do
        if not o.finished then anyOpen = true end
    end
    if #live == 0 then anyOpen = true end
    local byType = {}
    for i, o in ipairs(live) do
        local t = o.type or "?"
        byType[t] = byType[t] or {}
        table.insert(byType[t], i)
    end
    local kindCount = {}
    for i, d in ipairs(dbObjectives) do
        local result
        local name = lower(d.name)
        if name and name ~= "" and not d.extra then
            for _, o in ipairs(live) do
                local text = lower(o.text)
                if text and text:find(name, 1, true) then
                    result = o.finished
                    break
                end
            end
        end
        if result == nil and not d.extra then
            kindCount[d.kind] = (kindCount[d.kind] or 0) + 1
            local list = byType[d.kind]
            local j = list and list[kindCount[d.kind]]
            if j then result = live[j].finished end
        end
        if result == nil then result = not anyOpen end
        out[i] = result and true or false
    end
    return out
end

-- An objective found in this many zones or more (world drops, vendor items: "Nogg's Ring
-- Redo") says nothing about where to go, so it doesn't place the quest. When every unfinished
-- objective is like that, the quest goes to its turn-in zone (where its NPC is) instead.
R.SCATTERED_ZONES = 5

local function zoneCount(set)
    local n = 0
    for _ in pairs(set or {}) do n = n + 1 end
    return n
end

local function add(zones, key, reason)
    if key == nil then return end
    zones[key] = zones[key] or {}
    zones[key][reason] = true
end

function R.Resolve(quest, facts, rules)
    rules = rules or {}
    local zones = {}
    local useQuestie = facts and facts.known
    if useQuestie then
        local scattered = false
        if rules.objectives ~= false and quest.complete ~= 1 then
            local finished = R.MatchObjectives(facts.objectives or {}, quest.objectives, quest.complete)
            for i, d in ipairs(facts.objectives or {}) do
                if not finished[i] then
                    if zoneCount(d.zones) >= R.SCATTERED_ZONES then
                        scattered = true
                    else
                        for key in pairs(d.zones or {}) do add(zones, key, "objective") end
                    end
                end
            end
        end
        local turninZones = facts.turnin and facts.turnin.zones or {}
        if rules.turnin ~= false and (quest.complete == 1 or rules.turninInProgress) then
            for key in pairs(turninZones) do add(zones, key, "turnin") end
        end
        -- Only scattered objectives left: place it where it's handed in.
        if scattered and next(zones) == nil then
            for key in pairs(turninZones) do
                add(zones, key, "turnin")
                add(zones, key, "scattered")
            end
        end
    end
    -- The quest-log header is a fallback: used when nothing else placed the quest (always the
    -- case without QuestieDB), unless the player switched it off while QuestieDB is present.
    if quest.headerKey and next(zones) == nil and (rules.header ~= false or not useQuestie) then
        add(zones, quest.headerKey, "header")
    end
    return zones
end

-- "here": you can progress it or hand it in right now in this zone; "zone": it belongs to
-- this zone only by turn-in-in-progress or header; nil: not this zone.
function R.Classify(zones, key, complete)
    local r = zones and zones[key]
    if not r then return nil end
    if r.objective or (r.turnin and complete == 1) then return "here" end
    return "zone"
end

-- Human-readable reasons for the log's details pane.
function R.Reasons(zones, key)
    local r = zones and zones[key]
    if not r then return {} end
    local out = {}
    if r.objective then out[#out + 1] = "objectives here" end
    if r.turnin then out[#out + 1] = "turn-in here" end
    if r.scattered then out[#out + 1] = "objectives are found all over" end
    if r.header then out[#out + 1] = "quest log zone" end
    return out
end

-- Set of quest IDs belonging to a zone key, from { [questID] = zones }.
function R.QuestsIn(resolved, key)
    local s = {}
    for questID, zones in pairs(resolved) do
        if zones[key] then s[questID] = true end
    end
    return s
end
