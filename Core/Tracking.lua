-- Core/Tracking.lua
-- PURE: no WoW API. Sections, sorting, difficulty, the All Quests order, drop suggestions.
--
-- entry = { questID, title, level, complete (1/0/-1), objectives = { {finished, have, need} },
--           zones = ZoneResolver result, xp, distance (yards or nil), sameContinent (bool),
--           hasLocation (bool) }

local _, ns = ...

local T = {}
ns.Tracking = T

---------------------------------------------------------------------------
-- Difficulty
---------------------------------------------------------------------------

T.DIFFICULTY_COLORS = {
    impossible = { 1, 0.1, 0.1 },       -- red
    verydifficult = { 1, 0.5, 0.25 },   -- orange
    difficult = { 1, 1, 0 },            -- yellow
    standard = { 0.25, 0.75, 0.25 },    -- green
    trivial = { 0.5, 0.5, 0.5 },        -- gray
}

function T.Difficulty(questLevel, playerLevel, greenRange)
    questLevel, playerLevel = questLevel or playerLevel or 1, playerLevel or 1
    local diff = questLevel - playerLevel
    if diff >= 5 then return "impossible" end
    if diff >= 3 then return "verydifficult" end
    if diff >= -2 then return "difficult" end
    if -diff <= (greenRange or 8) then return "standard" end
    return "trivial"
end

---------------------------------------------------------------------------
-- Progress
---------------------------------------------------------------------------

function T.Progress(entry)
    if entry.complete == 1 then return 1 end
    local objs = entry.objectives or {}
    if #objs == 0 then return 0 end
    local sum = 0
    for _, o in ipairs(objs) do
        if o.finished then
            sum = sum + 1
        elseif o.need and o.need > 0 and o.have then
            sum = sum + math.min(o.have / o.need, 1)
        end
    end
    return sum / #objs
end

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------

local function tie(a, b)
    local ta, tb = tostring(a.title or ""), tostring(b.title or "")
    if ta ~= tb then return ta < tb end
    return (a.questID or 0) < (b.questID or 0)
end

local COMPARE = {
    level = function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return tie(a, b)
    end,
    levelDesc = function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
        return tie(a, b)
    end,
    xp = function(a, b)
        if (a.xp or 0) ~= (b.xp or 0) then return (a.xp or 0) > (b.xp or 0) end
        return tie(a, b)
    end,
    distance = function(a, b)
        local da, db = a.distance, b.distance
        if (da ~= nil) ~= (db ~= nil) then return da ~= nil end
        if da and db and da ~= db then return da < db end
        return tie(a, b)
    end,
    progress = function(a, b)
        local pa, pb = T.Progress(a), T.Progress(b)
        if pa ~= pb then return pa > pb end
        return tie(a, b)
    end,
    name = tie,
}
T.SORTS = { "level", "levelDesc", "xp", "distance", "progress", "name" }

-- Sort in place. completed: "top" | "bottom" | anything else (mixed in).
-- Closest first ignores `completed`: a ready quest goes where its turn-in is, so a row's place
-- always says how near it is.
function T.Sort(list, by, completed)
    local cmp = COMPARE[by] or COMPARE.level
    if by == "distance" then completed = "none" end
    table.sort(list, function(a, b)
        local ca, cb = a.complete == 1, b.complete == 1
        if ca ~= cb and (completed == "top" or completed == "bottom") then
            if completed == "top" then return ca end
            return cb
        end
        return cmp(a, b)
    end)
    return list
end

---------------------------------------------------------------------------
-- Sections (zone view)
---------------------------------------------------------------------------

T.SECTION_ORDER = { "dungeon", "here", "zone", "pinned", "nearby" }

-- ctx = { current = zoneKey, inInstance, dungeonMode, adjacent = {key=true}, nearby (bool),
--         shown = {qid=true} (tracked set / filter set), pinned = {qid=true}, hidden = {qid=true},
--         enabled = { here, zone, nearby, pinned, dungeon } }
-- Returns { { key, items = {entry...} } } in SECTION_ORDER, empty sections left out.
function T.Sections(entries, ctx)
    local enabled = ctx.enabled or {}
    local buckets = {}
    local dungeon = ctx.inInstance and ctx.dungeonMode
    for _, e in ipairs(entries) do
        local q = e.questID
        if not (ctx.hidden and ctx.hidden[q]) then
            local cls = ns.ZoneResolver.Classify(e.zones, ctx.current, e.complete)
            local pinned = ctx.pinned and ctx.pinned[q]
            local shown = ctx.shown and ctx.shown[q]
            local where
            if cls and (shown or pinned) then
                where = dungeon and "dungeon" or cls
            elseif pinned then
                where = "pinned"
            elseif ctx.nearby and not dungeon and not cls and ctx.adjacent then
                for key in pairs(e.zones or {}) do
                    if ctx.adjacent[key] then where = "nearby" break end
                end
            end
            if where and enabled[where] ~= false then
                buckets[where] = buckets[where] or {}
                table.insert(buckets[where], e)
            end
        end
    end
    local out = {}
    for _, key in ipairs(T.SECTION_ORDER) do
        if buckets[key] then out[#out + 1] = { key = key, items = buckets[key] } end
    end
    return out
end

---------------------------------------------------------------------------
-- All Quests view order
---------------------------------------------------------------------------

-- Buckets: 1 = on your continent with a distance (closest first), 2 = another continent,
-- 3 = no location data. 2 and 3 sort by level. Without a player position (distance
-- unavailable) everything sorts by level and `fallback` is true.
-- Each entry gets entry.bucket. Returns the sorted list (new table), fallback.
function T.SortAll(entries, havePosition)
    local list = {}
    for i, e in ipairs(entries) do list[i] = e end
    if not havePosition then
        for _, e in ipairs(list) do e.bucket = nil end
        table.sort(list, COMPARE.level)
        return list, true
    end
    for _, e in ipairs(list) do
        if e.distance and e.sameContinent then
            e.bucket = 1
        elseif e.hasLocation then
            e.bucket = 2
        else
            e.bucket = 3
        end
    end
    table.sort(list, function(a, b)
        if a.bucket ~= b.bucket then return a.bucket < b.bucket end
        if a.bucket == 1 and a.distance ~= b.distance then return a.distance < b.distance end
        return COMPARE.level(a, b)
    end)
    return list, false
end

-- Short distance text for the hint ("120 yd", "1.2k yd").
function T.DistanceText(yards)
    if not yards then return nil end
    if yards < 1000 then return string.format("%d yd", math.floor(yards + 0.5)) end
    return string.format("%.1fk yd", yards / 1000)
end

-- Nearest point of a list on the player's continent: distance (yards) or nil, and whether any
-- point was on that continent. points: { { c, wx, wy } }, here: { continent, x, y }.
function T.Nearest(points, here)
    if not here then return nil, false end
    local best
    local same = false
    for _, p in ipairs(points or {}) do
        if p.c == here.continent and p.wx then
            same = true
            local dx, dy = p.wx - here.x, p.wy - here.y
            local d = dx * dx + dy * dy
            if not best or d < best then best = d end
        end
    end
    return best and math.sqrt(best) or nil, same
end

---------------------------------------------------------------------------
-- Log usage
---------------------------------------------------------------------------

function T.LogState(count, max)
    max = max or 40
    if count >= max then return "full" end
    if count >= max - 5 then return "warn" end
    return "ok"
end

-- Quests worth dropping: gray ones first, then lowest XP; never ones ready to turn in.
function T.DropSuggestions(entries, playerLevel, greenRange, limit)
    local list = {}
    for _, e in ipairs(entries) do
        if e.complete ~= 1 then list[#list + 1] = e end
    end
    table.sort(list, function(a, b)
        local ga = T.Difficulty(a.level, playerLevel, greenRange) == "trivial"
        local gb = T.Difficulty(b.level, playerLevel, greenRange) == "trivial"
        if ga ~= gb then return ga end
        if (a.xp or 0) ~= (b.xp or 0) then return (a.xp or 0) < (b.xp or 0) end
        return COMPARE.level(a, b)
    end)
    local out = {}
    for i = 1, math.min(limit or 5, #list) do out[i] = list[i] end
    return out
end

-- Expanded state for the All Quests view: new quests arrive collapsed; with
-- allowMultiple false, expanding one collapses the others.
function T.ToggleExpanded(expanded, questID, allowMultiple)
    local open = not expanded[questID]
    if open and not allowMultiple then
        for q in pairs(expanded) do expanded[q] = nil end
    end
    expanded[questID] = open or nil
    return open
end

-- Forget expanded state of quests no longer in the log (so a re-accepted quest starts collapsed).
function T.PruneExpanded(expanded, log)
    for q in pairs(expanded) do
        if not log[q] then expanded[q] = nil end
    end
end

-- Which way the tracker grows as quests are added. The frame is anchored by the opposite
-- corner, so that corner stays put: "downLeft" pins the top-right corner.
T.GROW = { "downLeft", "downRight", "upLeft", "upRight" }
T.GROW_NAMES = {
    downLeft = "Down and left (top-right corner fixed)",
    downRight = "Down and right (top-left corner fixed)",
    upLeft = "Up and left (bottom-right corner fixed)",
    upRight = "Up and right (bottom-left corner fixed)",
}
local GROW_CORNER = { downLeft = "TOPRIGHT", downRight = "TOPLEFT", upLeft = "BOTTOMRIGHT", upRight = "BOTTOMLEFT" }

function T.GrowCorner(grow)
    return GROW_CORNER[grow] or GROW_CORNER.downLeft
end

-- Offsets that keep a frame where it is when it is anchored by its grow corner to the same
-- corner of its parent. Edges and parent size are in the frame's own (scaled) units.
function T.GrowAnchor(grow, left, right, top, bottom, parentWidth, parentHeight)
    local corner = T.GrowCorner(grow)
    local x = corner:find("RIGHT") and (right - parentWidth) or left
    local y = corner:find("TOP") and (top - parentHeight) or bottom
    return corner, x, y
end

-- The quest log's map: which area to draw for a quest's points ({ area, x, y }). Prefers the
-- current zone (normalize maps a point's area to a zone key), else the area with the most
-- points; ties go to the lower area ID so the choice is stable. Returns area, its points.
function T.MapArea(points, current, normalize)
    local groups, order = {}, {}
    for _, p in ipairs(points or {}) do
        if not groups[p.area] then
            groups[p.area] = {}
            order[#order + 1] = p.area
        end
        table.insert(groups[p.area], p)
    end
    local best
    for _, area in ipairs(order) do
        local here = current ~= nil and (area == current or (normalize and normalize(area) == current))
        local bestHere = best ~= nil and current ~= nil
            and (best == current or (normalize and normalize(best) == current))
        if not best then
            best = area
        elseif here ~= bestHere then
            if here then best = area end
        elseif #groups[area] > #groups[best] or (#groups[area] == #groups[best] and area < best) then
            best = area
        end
    end
    return best, best and groups[best] or {}
end
