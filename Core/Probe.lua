-- Core/Probe.lua
-- /zb probe: prints what Zonebound detected on this client, for Austin to paste back.

local _, ns = ...

local Probe = {}
ns.Probe = Probe

local function line(label, value)
    print("|cff4cd3b6" .. label .. "|r " .. tostring(value))
end

function Probe.Run()
    local Q = ns.QuestAPI
    ns.Print("probe " .. tostring(ns.VERSION))
    local _, build, _, toc = Q.Call("GetBuildInfo")
    line("client:", string.format("build %s, interface %s, WOW_PROJECT_ID %s", tostring(build), tostring(toc),
        tostring(_G.WOW_PROJECT_ID)))
    line("quest API family:", Q.Family())
    local count, max = Q.Counts()
    line("quests in log:", string.format("%d / %d (collapsed headers: %d)", count, max, ns.Model.collapsedHeaders or 0))
    local missing, present = {}, 0
    for _, name in ipairs(Q.PROBE_FUNCTIONS) do
        if Q.Resolve(name) then present = present + 1 else missing[#missing + 1] = name end
    end
    line("API functions present:", present .. "/" .. #Q.PROBE_FUNCTIONS)
    if #missing > 0 then line("missing:", table.concat(missing, ", ")) end
    local qstate, contract = ns.QuestieData.State()
    line("Questie loaded:", _G.Questie ~= nil and "yes" or "no")
    line("QuestieDB:", string.format("%s (contract %s, read mode %s)", qstate, tostring(contract),
        tostring(_G.LibQuestieDB and _G.LibQuestieDB.readMode)))
    line("Questie tracker enabled:", tostring(ns.Takeover.QuestieTrackerEnabled()) ..
        " (original before Zonebound: " .. tostring(ns.global.questieOriginal) .. ")")
    local a2m, m2a, sub, dungeons, inst = ns.Zones.TableSizes()
    line("zone tables:", string.format("%s: area->map %d, map->area %d, subzones %d, dungeons %d, instances %d",
        ns.Zones.source, a2m, m2a, sub, dungeons, inst))
    local mapID = Q.Call("C_Map.GetBestMapForUnit", "player")
    local zone = ns.Model.zone or ns.Zones.Current()
    line("map ID:", tostring(mapID) .. (Q.IsSecret(mapID) and " (secret)" or ""))
    line("zone:", string.format("key %s, name %s, zone map %s, instance %s (%s), subzone %s", tostring(zone.key),
        tostring(zone.name), tostring(zone.mapID), tostring(zone.instance), tostring(zone.instanceType),
        tostring(zone.subzone)))
    local here = ns.Zones.PlayerWorld()
    line("world position:", here and string.format("continent %s (%.0f, %.0f)", tostring(here.continent), here.x, here.y)
        or "unavailable")
    line("frames:", table.concat(ns.Takeover.FrameNames(), ", "))
    line("quest log key:", table.concat({ GetBindingKey("TOGGLEQUESTLOG") }, ", "))
    local known, located, inZone = 0, 0, 0
    for _, e in ipairs(ns.Model.entries) do
        if e.known then known = known + 1 end
        if e.hasLocation then located = located + 1 end
        if e.zones[zone.key] then inZone = inZone + 1 end
    end
    line("quests:", string.format("%d known to QuestieDB, %d with locations, %d belong here, %d tracked",
        known, located, inZone, ns.util.Count(ns.Model.tracked)))
end
