-- Core/QuestieData.lua
-- Reads quest locations from QuestieDB at runtime (optional dependency). QuestieDB is GPLv3,
-- so nothing of it is copied here: it is only read through its public API, global
-- LibQuestieDB (src/api.lua): LibQuestieDB.Quest/Npc/Object/Item.Get(id, field), after a
-- RequireContract check. Spawn lists are { [areaID] = { {x, y, phase?}, ... } } in Forever
-- 0-100 coordinates (Questie draws them unchanged).
--
--   QuestieData.Facts(questID) -> {
--       objectives = { { kind, name, zones = {key=true}, points = { {area, x, y} } } },  -- DB order
--       turnin = { zones = {key=true}, points = {...} },
--       known = true (QuestieDB has the quest) }
--   or nil without QuestieDB.

local _, ns = ...

local QD = {}
ns.QuestieData = QD

local CONTRACT = 1
local MAX_SOURCES = 25      -- drop sources / kill-credit NPCs read per objective
local MAX_POINTS = 60       -- points kept per objective (distance needs only a few)

local lib
local state = "unchecked" -- unchecked | ok | missing | contract

function QD.Available()
    if state == "unchecked" then
        local q = _G.LibQuestieDB
        if type(q) ~= "table" or type(q.RequireContract) ~= "function" then
            state = "missing"
        else
            local ok, fits = pcall(q.RequireContract, CONTRACT)
            if ok and fits and q.Quest and q.Npc and q.Object and q.Item then
                lib = q
                state = "ok"
            else
                state = "contract"
            end
        end
    end
    return state == "ok"
end

function QD.State()
    QD.Available()
    return state, lib and lib.contractVersion
end

local function get(entity, id, key)
    if not entity or not id then return nil end
    local ok, v = pcall(entity.Get, id, key)
    if ok then return v end
    return nil
end

local function addSpawns(target, spawns)
    if type(spawns) ~= "table" then return end
    for area, list in pairs(spawns) do
        if type(area) == "number" and type(list) == "table" then
            local key = ns.Zones.Normalize(area)
            local any = false
            for _, p in ipairs(list) do
                if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" then
                    any = true
                    if p[1] >= 0 and p[2] >= 0 and #target.points < MAX_POINTS then
                        target.points[#target.points + 1] = { area = area, x = p[1], y = p[2] }
                    end
                end
            end
            if any then target.zones[key] = true end
        end
    end
end

local function addNpc(target, id)
    local spawns = get(lib.Npc, id, "spawns")
    if type(spawns) == "table" and next(spawns) then
        addSpawns(target, spawns)
    else
        -- Some escorts/patrols only have waypoints.
        local wp = get(lib.Npc, id, "waypoints")
        if type(wp) == "table" then
            for area, paths in pairs(wp) do
                local flat = {}
                for _, path in ipairs(type(paths) == "table" and paths or {}) do
                    for _, p in ipairs(type(path) == "table" and path or {}) do flat[#flat + 1] = p end
                end
                addSpawns(target, { [area] = flat })
            end
        end
    end
end

local function addObject(target, id)
    addSpawns(target, get(lib.Object, id, "spawns"))
end

local function newTarget(kind, name)
    return { kind = kind, name = name, zones = {}, points = {} }
end

local cache = {}

local function build(questID)
    if not get(lib.Quest, questID, "name") then return { known = false, objectives = {}, turnin = newTarget("turnin") } end
    local facts = { known = true, objectives = {}, turnin = newTarget("turnin") }
    local objs = get(lib.Quest, questID, "objectives")
    if type(objs) == "table" then
        for _, o in ipairs(type(objs[1]) == "table" and objs[1] or {}) do -- creatures {npcId, text?, count?}
            local t = newTarget("monster", o[2] or get(lib.Npc, o[1], "name"))
            addNpc(t, o[1])
            facts.objectives[#facts.objectives + 1] = t
        end
        for _, o in ipairs(type(objs[2]) == "table" and objs[2] or {}) do -- objects
            local t = newTarget("object", o[2] or get(lib.Object, o[1], "name"))
            addObject(t, o[1])
            facts.objectives[#facts.objectives + 1] = t
        end
        for _, o in ipairs(type(objs[3]) == "table" and objs[3] or {}) do -- items {itemId, text?}
            local t = newTarget("item", o[2] or get(lib.Item, o[1], "name"))
            local npcs = get(lib.Item, o[1], "npcDrops")
            for i, npc in ipairs(type(npcs) == "table" and npcs or {}) do
                if i > MAX_SOURCES then break end
                addNpc(t, npc)
            end
            local objects = get(lib.Item, o[1], "objectDrops")
            for i, obj in ipairs(type(objects) == "table" and objects or {}) do
                if i > MAX_SOURCES then break end
                addObject(t, obj)
            end
            facts.objectives[#facts.objectives + 1] = t
        end
        for _, o in ipairs(type(objs[5]) == "table" and objs[5] or {}) do -- kill credit {npcIds, creditNpc, text?}
            local t = newTarget("monster", o[3] or get(lib.Npc, o[2], "name"))
            for i, npc in ipairs(type(o[1]) == "table" and o[1] or {}) do
                if i > MAX_SOURCES then break end
                addNpc(t, npc)
            end
            facts.objectives[#facts.objectives + 1] = t
        end
    end
    local trigger = get(lib.Quest, questID, "triggerEnd") -- {text, spawnlist}: explore/event areas
    if type(trigger) == "table" then
        local t = newTarget("event", trigger[1])
        addSpawns(t, trigger[2])
        facts.objectives[#facts.objectives + 1] = t
    end
    local extra = get(lib.Quest, questID, "extraObjectives")
    for _, e in ipairs(type(extra) == "table" and extra or {}) do
        if type(e) == "table" and type(e[1]) == "table" then
            local t = newTarget("event", e[3])
            t.extra = true
            addSpawns(t, e[1])
            facts.objectives[#facts.objectives + 1] = t
        end
    end
    local finished = get(lib.Quest, questID, "finishedBy") -- {npcs, objects}
    if type(finished) == "table" then
        for _, npc in ipairs(type(finished[1]) == "table" and finished[1] or {}) do addNpc(facts.turnin, npc) end
        for _, obj in ipairs(type(finished[2]) == "table" and finished[2] or {}) do addObject(facts.turnin, obj) end
    end
    facts.zoneOrSort = get(lib.Quest, questID, "zoneOrSort")
    return facts
end

function QD.Facts(questID)
    if not QD.Available() or not questID then return nil end
    local hit = cache[questID]
    if hit then return hit end
    local ok, facts = pcall(build, questID)
    if not ok then
        ns.Debug("QuestieData build failed", questID, facts)
        facts = { known = false, objectives = {}, turnin = newTarget("turnin") }
    end
    cache[questID] = facts
    return facts
end

function QD.ClearCache()
    cache = {}
end

-- Questie's XP estimate (its QuestXP module, when Questie itself is loaded).
function QD.QuestXP(questID)
    local loader = _G.QuestieLoader
    if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
    local ok, xpModule = pcall(loader.ImportModule, loader, "QuestXP")
    if not ok or type(xpModule) ~= "table" or type(xpModule.GetQuestLogRewardXP) ~= "function" then return nil end
    local ok2, xp = pcall(xpModule.GetQuestLogRewardXP, xpModule, questID)
    return ok2 and type(xp) == "number" and xp > 0 and xp or nil
end

-- Questie's quest tag (1 = Elite, 81 = Dungeon, 62 = Raid, ...), which applies its own
-- corrections for quests the game tags wrongly or not at all. nil without Questie, before
-- it has loaded its corrections, or when the quest has no tag.
function QD.QuestieTag(questID)
    local loader = _G.QuestieLoader
    if not questID or type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
    local ok, db = pcall(loader.ImportModule, loader, "QuestieDB")
    if not ok or type(db) ~= "table" or type(db.GetQuestTagInfo) ~= "function" then return nil end
    local ok2, tagID = pcall(db.GetQuestTagInfo, questID)
    return ok2 and type(tagID) == "number" and tagID or nil
end

-- The quests Questie shows as available ("!" on its map): its AvailableQuests module's set
-- { [questID] = true }, when Questie itself is loaded. nil otherwise.
function QD.QuestieAvailable()
    local loader = _G.QuestieLoader
    if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
    local ok, m = pcall(loader.ImportModule, loader, "AvailableQuests")
    if not ok or type(m) ~= "table" or type(m.__availableQuests) ~= "table" then return nil end
    return m.__availableQuests
end

-- Who starts a quest and where: { name, level, giver, points = { {area, x, y} } }, cached.
-- Only NPC and object starters (an item that starts a quest drops anywhere).
local starters = {}
function QD.Starter(questID)
    if not QD.Available() or not questID then return nil end
    local hit = starters[questID]
    if hit ~= nil then return hit or nil end
    local name = get(lib.Quest, questID, "name")
    if not name then starters[questID] = false; return nil end
    local s = { name = name, level = get(lib.Quest, questID, "questLevel"),
        requiredLevel = get(lib.Quest, questID, "requiredLevel") }
    local target = newTarget("start")
    local by = get(lib.Quest, questID, "startedBy")
    if type(by) == "table" then
        for i, id in ipairs(type(by[1]) == "table" and by[1] or {}) do
            if i > MAX_SOURCES then break end
            addNpc(target, id)
            s.giver = s.giver or get(lib.Npc, id, "name")
        end
        for i, id in ipairs(type(by[2]) == "table" and by[2] or {}) do
            if i > MAX_SOURCES then break end
            addObject(target, id)
            s.giver = s.giver or get(lib.Object, id, "name")
        end
    end
    s.points = target.points
    starters[questID] = s
    return s
end

function QD.Start()
    QD.Available()
    ns.On("ADDON_LOADED", function(_, name)
        if name == "QuestieDB" and state ~= "ok" then
            state = "unchecked"
            QD.ClearCache()
            ns.Fire("QUESTIE_READY")
        end
    end)
end
