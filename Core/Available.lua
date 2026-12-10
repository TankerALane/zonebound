-- Core/Available.lua
-- Quests you could pick up nearby: the ones Questie shows as available (its "!" map icons),
-- whose quest giver is within range, in the difficulty colours the player wants. Shown as the
-- tracker's last section, nearest first; the section is left out when nothing is near.
--
--   Available.Nearby(here) -> { { questID, name, level, difficulty, distance, giver, area } }

local _, ns = ...

local Av = {}
ns.Available = Av

Av.MAX_ROWS = 10
Av.COLORS = { "trivial", "standard", "difficult", "verydifficult", "impossible" }
Av.COLOR_NAMES = { trivial = "Grey", standard = "Green", difficult = "Yellow", verydifficult = "Orange",
    impossible = "Red" }
Av.DEFAULT_COLORS = { trivial = false, standard = false, difficult = true, verydifficult = true, impossible = false }

local worldCache = {} -- [questID] = { {c, wx, wy, area}, ... } or false

local function worldPoints(questID, starter)
    local w = worldCache[questID]
    if w ~= nil then return w or nil end
    local out = {}
    for _, p in ipairs(starter.points or {}) do
        local c, wx, wy = ns.Zones.ToWorld(p.area, p.x, p.y)
        if c then out[#out + 1] = { c = c, wx = wx, wy = wy, area = p.area, x = p.x, y = p.y } end
    end
    worldCache[questID] = #out > 0 and out or false
    return #out > 0 and out or nil
end

-- PURE. Nearest point of `points` to `here` on the same continent: distance, point.
function Av.Nearest(points, here)
    local best, bestP
    for _, p in ipairs(points or {}) do
        if p.c == here.continent then
            local dx, dy = p.wx - here.x, p.wy - here.y
            local d = dx * dx + dy * dy
            if not best or d < best then best, bestP = d, p end
        end
    end
    return best and math.sqrt(best) or nil, bestP
end

function Av.Colors(o)
    o.availableColors = type(o.availableColors) == "table" and o.availableColors or {}
    for k, v in pairs(Av.DEFAULT_COLORS) do
        if o.availableColors[k] == nil then o.availableColors[k] = v end
    end
    return o.availableColors
end

-- Available quests within range of the player, nearest first (at most MAX_ROWS).
-- `available` defaults to Questie's set; `here` to the player's world position.
function Av.Nearby(here, available, o)
    o = o or ns.db.tracker
    available = available or ns.QuestieData.QuestieAvailable()
    here = here or ns.Zones.PlayerWorld()
    if not (available and here) then return {} end
    local range = tonumber(o.availableRange) or 1000
    local colors = Av.Colors(o)
    local Q = ns.QuestAPI
    local playerLevel, green = Q.PlayerLevel(), Q.GreenRange()
    local log = ns.Model.log or {}
    local out = {}
    for questID, on in pairs(available) do
        if on and not log[questID] and not Av.IsIgnored(questID) then
            local s = ns.QuestieData.Starter(questID)
            if s then
                local level = (type(s.level) == "number" and s.level > 0) and s.level or playerLevel
                local difficulty = ns.Tracking.Difficulty(level, playerLevel, green)
                if colors[difficulty] then
                    local points = worldPoints(questID, s)
                    local d, p = Av.Nearest(points, here)
                    if d and d <= range then
                        out[#out + 1] = { questID = questID, name = s.name, level = level, difficulty = difficulty,
                            distance = d, giver = s.giver, area = p and p.area, x = p and p.x, y = p and p.y }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.questID < b.questID
    end)
    for i = #out, Av.MAX_ROWS + 1, -1 do out[i] = nil end
    return out
end

function Av.ClearCache() worldCache = {} end

---------------------------------------------------------------------------
-- Ignored quests (per character): never listed again until cleared in settings.
---------------------------------------------------------------------------

local function ignored()
    ns.char.ignoredAvailable = type(ns.char.ignoredAvailable) == "table" and ns.char.ignoredAvailable or {}
    return ns.char.ignoredAvailable
end

function Av.IsIgnored(questID) return ignored()[questID] == true end

function Av.Ignore(questID, name)
    ignored()[questID] = true
    ns.Print(string.format("Ignoring %s in Available nearby. Settings > Tracker brings ignored quests back.",
        name or ("quest " .. questID)))
    if ns.Tracker and ns.Tracker.Refresh then ns.Tracker.Refresh() end
end

function Av.IgnoredCount() return ns.util.Count(ignored()) end

function Av.ClearIgnored()
    ns.char.ignoredAvailable = {}
    if ns.Tracker and ns.Tracker.Refresh then ns.Tracker.Refresh() end
end

---------------------------------------------------------------------------
-- Waypoints: Blizzard's map pin (super-tracked) where the client allows it, and a TomTom
-- arrow when TomTom is installed (one Zonebound arrow at a time). Used by Available nearby
-- (the quest giver) and the "waypoint" click action (objective or turn-in).
---------------------------------------------------------------------------

local tomtomUid

-- area + 0-100 coordinates. Returns pinned, arrow.
function Av.SetWaypoint(area, x100, y100, title)
    local mapID = area and ns.Zones.MapForArea(area, true)
    if not (mapID and x100 and y100) then
        ns.Print("No spot known for " .. (title or "that") .. ".")
        return false, false
    end
    local q = { area = area, x = x100, y = y100 }
    local x, y = x100 / 100, y100 / 100
    -- With TomTom: only its arrow. Without it (or if it refuses): Blizzard's map pin.
    local arrow = false
    local tomtom = rawget(_G, "TomTom")
    if type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function" then
        if tomtomUid and type(tomtom.RemoveWaypoint) == "function" then pcall(tomtom.RemoveWaypoint, tomtom, tomtomUid) end
        local ok, uid = pcall(tomtom.AddWaypoint, tomtom, mapID, x, y,
            { title = title, from = "Zonebound", persistent = false, crazy = true, silent = true })
        if ok then tomtomUid, arrow = uid, true end
    end
    local pinned = false
    if not arrow and C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.SetUserWaypoint and UiMapPoint
        and UiMapPoint.CreateFromCoordinates then
        local okCan, can = pcall(C_Map.CanSetUserWaypointOnMap, mapID)
        if okCan and can then
            pinned = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
            if pinned and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
        end
    end
    local how = {}
    if pinned then how[#how + 1] = "map pin" end
    if arrow then how[#how + 1] = "TomTom arrow" end
    ns.Print(string.format("%s: %s %.1f, %.1f%s", title, ns.Zones.Name(ns.Zones.Normalize(q.area)), q.x, q.y,
        #how > 0 and (" - " .. table.concat(how, " + ") .. " set") or " - couldn't place a waypoint here"))
    return pinned, arrow
end

-- To an available quest's giver (Ctrl-click in Available nearby).
function Av.Waypoint(q)
    if not q then return false, false end
    return Av.SetWaypoint(q.area, q.x, q.y, string.format("%s (%s)", q.giver or "Quest giver", q.name or "quest"))
end

-- To a quest in the log: the nearest unfinished objective spot, or the turn-in once it's
-- complete (the points the log's map shows).
function Av.QuestWaypoint(questID)
    local e = ns.Model.byID[questID]
    if not e then return false, false end
    local here = ns.Zones.PlayerWorld()
    local p
    if here then
        local _, nearest = Av.Nearest(e.points, here)
        p = nearest
    end
    p = p or (e.mapPoints and e.mapPoints[1])
    local what = e.complete == 1 and "turn-in" or "objective"
    local title = string.format("%s (%s)", e.title or ("Quest " .. questID), what)
    if not p then
        ns.Print("No " .. what .. " location known for " .. (e.title or "this quest") .. ".")
        return false, false
    end
    return Av.SetWaypoint(p.area, p.x, p.y, title)
end

-- For the probe: where Questie's list drops out, and the nearest quests whatever their colour.
function Av.Explain()
    local available = ns.QuestieData.QuestieAvailable()
    local here = ns.Zones.PlayerWorld()
    local r = { listed = 0, inLog = 0, noData = 0, noPoints = 0, otherContinent = 0, located = 0,
        byColor = {}, nearest = {} }
    if not (available and here) then return r, here end
    local Q = ns.QuestAPI
    local playerLevel, green = Q.PlayerLevel(), Q.GreenRange()
    local all = {}
    for questID, on in pairs(available) do
        if on then
            r.listed = r.listed + 1
            local s = ns.QuestieData.Starter(questID)
            if (ns.Model.log or {})[questID] then
                r.inLog = r.inLog + 1
            elseif not s then
                r.noData = r.noData + 1
            else
                local points = worldPoints(questID, s)
                local d = points and Av.Nearest(points, here)
                if not points then
                    r.noPoints = r.noPoints + 1
                elseif not d then
                    r.otherContinent = r.otherContinent + 1
                else
                    r.located = r.located + 1
                    local level = (type(s.level) == "number" and s.level > 0) and s.level or playerLevel
                    local diff = ns.Tracking.Difficulty(level, playerLevel, green)
                    r.byColor[diff] = (r.byColor[diff] or 0) + 1
                    all[#all + 1] = { name = s.name, level = level, distance = d, difficulty = diff }
                end
            end
        end
    end
    table.sort(all, function(a, b) return a.distance < b.distance end)
    for i = 1, math.min(3, #all) do r.nearest[i] = all[i] end
    return r, here
end
