-- Core/Zones.lua
-- Where the player is, and zone (area) <-> map conversions.
--
-- Zone keys: a QuestieDB area ID (number) for zones, dungeons and raids. When the area
-- can't be worked out, "map:<uiMapID>" or "name:<zone text>" is used instead so the rest
-- still works (zone memory, header matching), just without Questie matching.
--
-- Tables come from QuestieDB's support data (LibQuestieDB.Support.Get("ZoneDB")), decoded
-- once. Without QuestieDB a small built-in area -> map table (the 60 Forever zones that
-- Tradebook ships, from Forever's UiMapAssignment) keeps world positions working.

local _, ns = ...

local Zones = {}
ns.Zones = Zones

-- Built-in fallback [areaID] = uiMapID (Forever outdoor zones and cities).
local BUILTIN = {
    [1] = 1426, [3] = 1418, [4] = 1419, [8] = 1435, [10] = 1431, [11] = 1437, [12] = 1429, [14] = 1411,
    [15] = 1445, [16] = 1447, [17] = 1413, [28] = 1422, [33] = 1434, [36] = 1416, [38] = 1432, [40] = 1436,
    [41] = 1430, [44] = 1433, [45] = 1417, [46] = 1428, [47] = 1425, [51] = 1427, [85] = 1420, [130] = 1421,
    [139] = 1423, [141] = 1438, [148] = 1439, [215] = 1412, [267] = 1424, [331] = 1440, [357] = 1444,
    [361] = 1448, [400] = 1441, [405] = 1443, [406] = 1442, [440] = 1446, [490] = 1449, [493] = 1450,
    [616] = 2482, [618] = 1452, [1377] = 1451, [1497] = 1458, [1519] = 1453, [1537] = 1455, [1637] = 1454,
    [1638] = 1456, [1657] = 1457, [2597] = 1459, [3277] = 1460, [3358] = 1461, [16591] = 2548,
    [16593] = 2521, [16606] = 2524, [16651] = 2652,
}

-- Hand-made adjacency for the classic continents (beta "Nearby"). Forever's new zones are
-- not in it yet. Listed one way; made symmetric at load.
local ADJACENT = {
    [12] = { 40, 10, 44, 1519 }, [40] = { 10 }, [10] = { 44, 41, 33 }, [44] = { 46, 8 }, [41] = { 8 },
    [8] = { 4 }, [46] = { 51 }, [51] = { 3 }, [3] = { 38 }, [38] = { 1, 11 }, [1] = { 1537 },
    [11] = { 45 }, [45] = { 267, 47 }, [267] = { 36, 130, 47 }, [36] = { 130, 28 }, [130] = { 85 },
    [85] = { 28, 1497 }, [28] = { 139 },
    [14] = { 1637, 17 }, [1637] = { 17 }, [17] = { 215, 331, 406, 400, 15 }, [215] = { 1638 },
    [331] = { 148, 406, 16, 361 }, [406] = { 405 }, [405] = { 357 }, [357] = { 400 }, [400] = { 440 },
    [440] = { 490 }, [490] = { 1377 }, [361] = { 618, 493 }, [148] = { 141 }, [141] = { 1657 },
}
local adjacency = {}
for a, list in pairs(ADJACENT) do
    for _, b in ipairs(list) do
        adjacency[a] = adjacency[a] or {}
        adjacency[b] = adjacency[b] or {}
        adjacency[a][b] = true
        adjacency[b][a] = true
    end
end

local areaToMap, mapToArea, subToParent = {}, {}, {}
local dungeonAlt, dungeons, instanceToArea = {}, {}, {}
Zones.source = "builtin"

local function decode(s)
    if type(s) == "table" then return s end
    if type(s) ~= "string" or type(loadstring) ~= "function" then return nil end
    local fn = loadstring(s)
    if not fn then return nil end
    local ok, t = pcall(fn)
    return ok and type(t) == "table" and t or nil
end

local function merge(into, from)
    for k, v in pairs(from or {}) do into[k] = v end
end

local function loadTables()
    for a, m in pairs(BUILTIN) do
        areaToMap[a] = m
        mapToArea[m] = mapToArea[m] or a
    end
    local lib = _G.LibQuestieDB
    local support = type(lib) == "table" and type(lib.Support) == "table" and lib.Support.Get
    local ok, zoneDB = false, nil
    if support then ok, zoneDB = pcall(lib.Support.Get, "ZoneDB") end
    if not (ok and type(zoneDB) == "table" and type(zoneDB.private) == "table") then return end
    local p = zoneDB.private
    local a2m = decode(p.areaIdToUiMapId)
    if a2m then
        merge(areaToMap, a2m)
        merge(areaToMap, decode(p.areaIdToUiMapIdOverride))
        Zones.source = "QuestieDB"
    end
    local m2a = decode(p.uiMapIdToAreaId)
    if m2a then
        merge(mapToArea, m2a)
        merge(mapToArea, decode(p.uiMapIdToAreaIdOverride))
    end
    local s2p = decode(p.subZoneToParentZone)
    if s2p then
        merge(subToParent, s2p)
        merge(subToParent, decode(p.subZoneToParentZoneOverride))
    end
    if type(p.dungeons) == "table" then
        dungeons = p.dungeons
        for areaID, entry in pairs(dungeons) do
            for _, alt in ipairs(type(entry) == "table" and type(entry[2]) == "table" and entry[2] or {}) do
                dungeonAlt[alt] = areaID
            end
        end
    end
    if type(zoneDB.instanceIdToAreaId) == "table" then instanceToArea = zoneDB.instanceIdToAreaId end
end

-- An area as the zone that owns it: dungeon sub-areas -> the dungeon, sub-zones -> their zone.
function Zones.Normalize(areaID)
    if type(areaID) ~= "number" then return areaID end
    if dungeonAlt[areaID] then return dungeonAlt[areaID] end
    if dungeons[areaID] then return areaID end
    local seen = 0
    while subToParent[areaID] and subToParent[areaID] ~= areaID and seen < 6 do
        areaID = subToParent[areaID]
        seen = seen + 1
        if dungeonAlt[areaID] then return dungeonAlt[areaID] end
        if dungeons[areaID] then return areaID end
    end
    return areaID
end

function Zones.IsDungeon(areaID)
    return type(areaID) == "number" and (dungeons[areaID] ~= nil or dungeonAlt[areaID] ~= nil)
end

-- Only maps the client actually has. QuestieDB's Forever data points some dungeons at maps
-- that don't exist here (Gnomeregan 721 -> 226), and opening one errors inside Blizzard's map
-- code and in map addons (RareScanner).
local mapExists = {}
function Zones.MapExists(m)
    if mapExists[m] == nil then
        mapExists[m] = ns.QuestAPI.Call("C_Map.GetMapInfo", m) ~= nil
    end
    return mapExists[m]
end

-- A dungeon without a usable map falls back to the zone its entrance is in (QuestieDB
-- dungeons: { name, alternateIDs, parentZoneID, entrances }), unless `exact` is set: area
-- coordinates only make sense on the area's own map.
local function mapFor(areaID, exact, depth)
    local m = areaToMap[areaID]
    if m and m ~= 0 and Zones.MapExists(m) then return m end
    if exact then return nil end
    local d = dungeons[areaID]
    local parent = d and d[3]
    if type(parent) == "number" and parent ~= areaID and depth < 2 then
        return mapFor(parent, false, depth + 1)
    end
    return nil
end

function Zones.MapForArea(areaID, exact)
    return mapFor(areaID, exact, 0)
end

local names = {}
function Zones.Name(key)
    if names[key] then return names[key] end
    local name
    if type(key) == "number" then
        name = ns.QuestAPI.Call("C_Map.GetAreaInfo", key)
        if not name and dungeons[key] then name = dungeons[key][1] end
        if not name then
            local m = Zones.MapForArea(key)
            local info = m and ns.QuestAPI.Call("C_Map.GetMapInfo", m)
            name = info and info.name
        end
    elseif type(key) == "string" then
        local id = key:match("^map:(%d+)$")
        if id then
            local info = ns.QuestAPI.Call("C_Map.GetMapInfo", tonumber(id))
            name = info and info.name
        else
            name = key:match("^name:(.+)$")
        end
    end
    name = name or tostring(key)
    names[key] = name
    return name
end

-- Area ID for a zone name (quest-log headers), built on first use.
local byName
function Zones.AreaByName(name)
    if not name then return nil end
    if not byName then
        byName = {}
        for areaID in pairs(areaToMap) do
            local n = ns.QuestAPI.Call("C_Map.GetAreaInfo", areaID)
            if n and ((not byName[n]) or areaID < byName[n]) then byName[n] = areaID end
        end
        for areaID, entry in pairs(dungeons) do
            local n = ns.QuestAPI.Call("C_Map.GetAreaInfo", areaID) or (type(entry) == "table" and entry[1])
            if n and not byName[n] then byName[n] = areaID end
        end
    end
    return byName[name]
end

-- Header text -> zone key (area ID when known, else "name:<text>").
function Zones.KeyForHeader(header)
    if not header or header == "" then return nil end
    local area = Zones.AreaByName(header)
    if area then return Zones.Normalize(area) end
    return "name:" .. header
end

---------------------------------------------------------------------------
-- Where the player is
---------------------------------------------------------------------------

local ZONE_TYPE = 3 -- Enum.UIMapType.Zone

local function zoneMapFor(mapID)
    local Q = ns.QuestAPI
    local guard = 0
    while mapID and guard < 8 do
        local info = Q.Call("C_Map.GetMapInfo", mapID)
        if not info then return mapID end
        local zoneType = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or ZONE_TYPE
        if info.mapType == zoneType or not info.parentMapID or info.parentMapID == 0 then return mapID end
        if info.mapType and info.mapType < zoneType then return mapID end -- continent/world: stop
        mapID = info.parentMapID
        guard = guard + 1
    end
    return mapID
end

---------------------------------------------------------------------------
-- Dungeon entrances (like Fellowship Ledger's doors): while outside, remember where the
-- player stands; on zoning into an instance, the dungeon whose entrance is nearest that
-- spot is the one entered. Shared entrances (Blackrock Mountain, Dire Maul's doors) are
-- settled by the instance ID. The answer is kept per instance (ns.char.instance), so a
-- /reload inside still knows it.
---------------------------------------------------------------------------

Zones.DOOR_RANGE = 6        -- zone map units (0-100) from a listed entrance
Zones.DOOR_FRESH = 300      -- seconds: an older spot outside isn't the door just used
Zones.lastOutside = nil     -- { area, x, y, at }

local function clock() return (GetTime and GetTime()) or 0 end

-- Where the player stands outside: the zone's area and 0-100 coordinates.
function Zones.SampleOutside()
    local Q = ns.QuestAPI
    local inInstance = Q.Call("IsInInstance")
    if inInstance and not Q.IsSecret(inInstance) then return end
    local map = Q.Call("C_Map.GetBestMapForUnit", "player")
    if not map or Q.IsSecret(map) then return end
    map = zoneMapFor(map)
    local area = map and mapToArea[map]
    if not area or area == 0 then return end
    local pos = Q.Call("C_Map.GetPlayerMapPosition", map, "player")
    if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return end
    local ok, x, y = pcall(pos.GetXY, pos)
    if not ok or Q.IsSecret(x) or type(x) ~= "number" or type(y) ~= "number" or (x <= 0 and y <= 0) then return end
    Zones.lastOutside = { area = Zones.Normalize(area), x = x * 100, y = y * 100, at = clock() }
end

-- A dungeon wing's made-up area (Dire Maul North/West/East) as the dungeon quests use.
local function wingToDungeon(areaID)
    local parent = subToParent[areaID]
    if parent and parent ~= areaID and dungeons[parent] then return parent end
    return areaID
end

-- PURE. The dungeon entered from `door` ({ area, x, y }): every dungeon with an entrance in
-- that zone within DOOR_RANGE; the instance's own area when it is one of them, else the
-- nearest. nil when no entrance is near.
function Zones.DungeonAtDoor(door, instanceArea, list)
    list = list or dungeons
    if not door then return nil end
    local best, bestD, near = nil, nil, {}
    for areaID, entry in pairs(list) do
        for _, ent in ipairs(type(entry) == "table" and type(entry[4]) == "table" and entry[4] or {}) do
            if type(ent) == "table" and ent[1] and Zones.Normalize(ent[1]) == door.area
                and type(ent[2]) == "number" and type(ent[3]) == "number" then
                local d = math.sqrt((ent[2] - door.x) ^ 2 + (ent[3] - door.y) ^ 2)
                local id = wingToDungeon(areaID)
                if d <= Zones.DOOR_RANGE then
                    near[id] = true
                    if not bestD or d < bestD or (d == bestD and id < best) then best, bestD = id, d end
                end
            end
        end
    end
    if instanceArea and near[instanceArea] then return instanceArea end
    return best
end

local function resolveInstance(name, instanceID)
    local Q = ns.QuestAPI
    local held = ns.char and ns.char.instance
    if held and instanceID and held.id == instanceID and held.key then return held.key, held.by end
    local instanceArea = instanceID and instanceToArea[instanceID]
    instanceArea = instanceArea and Zones.Normalize(instanceArea)
    local door = Zones.lastOutside
    if door and clock() - (door.at or 0) > Zones.DOOR_FRESH then door = nil end
    -- The entrance names the dungeon when the instance ID isn't one Questie knows (Forever's
    -- newer dungeons), and picks between dungeons that share one. A known instance ID wins
    -- over an entrance that isn't its own: a summon or teleport didn't use the door.
    local key, by = Zones.DungeonAtDoor(door, instanceArea), "entrance"
    if instanceArea and key ~= instanceArea then key, by = instanceArea, "instance" end
    if not key and name then
        local area = Zones.AreaByName(name)
        if area then key, by = Zones.Normalize(area), "name" end
    end
    if not key then
        key, by = "name:" .. tostring(name or Q.Call("GetRealZoneText") or "?"), "name"
    end
    if ns.char and instanceID then ns.char.instance = { id = instanceID, key = key, by = by } end
    return key, by
end

-- The last place worked out, held while the game can't say (loading screens, no map yet).
local held

local function unknown(key)
    return key == nil or key == "name:?" or key == "name:" or key == "name:nil"
end

-- { key, name, mapID, instance = bool, instanceType, subzone, by }
function Zones.Current()
    local Q = ns.QuestAPI
    local inInstance, instanceType = Q.Call("IsInInstance")
    local cur = { instance = inInstance and instanceType ~= "none" and instanceType ~= nil, instanceType = instanceType,
        subzone = Q.Call("GetSubZoneText") }
    if cur.instance then
        local name, _, _, _, _, _, _, instanceID = Q.Call("GetInstanceInfo")
        if Q.IsSecret(name) then name = nil end
        if Q.IsSecret(instanceID) then instanceID = nil end
        cur.key, cur.by = resolveInstance(name, instanceID)
        if unknown(cur.key) and held then return held end
        cur.name = type(cur.key) == "number" and Zones.Name(cur.key) or name or Zones.Name(cur.key)
        held = cur
        return cur
    end
    if ns.char then ns.char.instance = nil end
    cur = Zones.Outside(cur)
    if unknown(cur.key) and held then return held end
    held = cur
    return cur
end

function Zones.Outside(cur)
    local Q = ns.QuestAPI
    local mapID = Q.Call("C_Map.GetBestMapForUnit", "player")
    if mapID and Q.IsSecret(mapID) then mapID = nil end
    local zoneMap = mapID and zoneMapFor(mapID)
    cur.mapID = zoneMap
    local area = zoneMap and mapToArea[zoneMap]
    if area and area ~= 0 then
        cur.key = Zones.Normalize(area)
    elseif zoneMap then
        cur.key = "map:" .. zoneMap
    else
        cur.key = "name:" .. tostring(Q.Call("GetRealZoneText") or "?")
    end
    cur.name = Q.Call("GetRealZoneText") or Zones.Name(cur.key)
    if type(cur.key) == "number" then cur.name = Zones.Name(cur.key) end
    return cur
end

function Zones.Adjacent(key)
    return adjacency[key] or {}
end

---------------------------------------------------------------------------
-- World positions (distance sorting)
---------------------------------------------------------------------------

local worldCache = {}
-- Area + 0-100 coordinates -> continentID, worldX, worldY (nil when the area has no map).
function Zones.ToWorld(areaID, x, y)
    local map = Zones.MapForArea(areaID, true)
    if not map or type(CreateVector2D) ~= "function" then return nil end
    local key = map .. ":" .. x .. ":" .. y
    local c = worldCache[key]
    if c == nil then
        local continent, pos = ns.QuestAPI.Call("C_Map.GetWorldPosFromMapPos", map, CreateVector2D(x / 100, y / 100))
        if continent and pos and pos.GetXY then
            c = { continent, pos:GetXY() }
        else
            c = false
        end
        worldCache[key] = c
    end
    if not c then return nil end
    return c[1], c[2], c[3]
end

-- Player world position { continent, x, y } or nil (instances, secret values, no map).
function Zones.PlayerWorld()
    local Q = ns.QuestAPI
    local map = Q.Call("C_Map.GetBestMapForUnit", "player")
    if not map or Q.IsSecret(map) then return nil end
    local pos = Q.Call("C_Map.GetPlayerMapPosition", map, "player")
    if not pos then return nil end
    local continent, world = Q.Call("C_Map.GetWorldPosFromMapPos", map, pos)
    if not continent or not world or not world.GetXY then return nil end
    local x, y = world:GetXY()
    if Q.IsSecret(x) then return nil end
    return { continent = continent, x = x, y = y }
end

function Zones.Start()
    loadTables()
    ns.Debug("zone tables from", Zones.source)
    -- Where the player stands outside, for the dungeon entrance: every second, and once more
    -- as the loading screen starts.
    Zones.SampleOutside()
    if C_Timer and C_Timer.NewTicker then Zones.sampler = C_Timer.NewTicker(1, Zones.SampleOutside) end
    ns.On("PLAYER_LEAVING_WORLD", Zones.SampleOutside)
end

-- For the probe.
function Zones.TableSizes()
    return ns.util.Count(areaToMap), ns.util.Count(mapToArea), ns.util.Count(subToParent), ns.util.Count(dungeons),
        ns.util.Count(instanceToArea)
end
