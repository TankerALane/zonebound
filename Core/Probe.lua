-- Core/Probe.lua
-- /zb probe: reports what Zonebound detected on this client. The report is printed to chat,
-- shown in a window with the text selected for Ctrl+C, and saved in ZoneboundDB.lastProbe
-- (written to SavedVariables\Zonebound.lua on /reload or logout).

local _, ns = ...

local Probe = {}
ns.Probe = Probe

local window

local function report()
    local out = {}
    local function line(label, value) out[#out + 1] = { label, tostring(value) } end

    local Q = ns.QuestAPI
    local _, build, _, toc = Q.Call("GetBuildInfo")
    line("Zonebound:", tostring(ns.VERSION))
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
    local door = ns.Zones.lastOutside
    local heldInst = ns.char and ns.char.instance
    line("dungeon:", string.format("found by %s; last spot outside %s; held %s", tostring(zone.by),
        door and string.format("area %s (%.1f, %.1f) %.0fs ago", tostring(door.area), door.x, door.y,
            (GetTime() or 0) - (door.at or 0)) or "none",
        heldInst and string.format("instance %s -> %s", tostring(heldInst.id), tostring(heldInst.key)) or "none"))
    local here = ns.Zones.PlayerWorld()
    line("world position:", here and string.format("continent %s (%.0f, %.0f)", tostring(here.continent), here.x, here.y)
        or "unavailable")
    line("frames:", table.concat(ns.Takeover.FrameNames(), ", "))
    local ms = ns.MapLog and ns.MapLog.stats or {}
    line("map quest log:", string.format("hooked %s, rows %s, decorated %s", tostring(ms.hooked), tostring(ms.rows),
        tostring(ms.decorated)))
    line("map overlay data:", string.format("build %s, %d maps", tostring(ns.MAP_OVERLAYS_BUILD),
        ns.util.Count(ns.MAP_OVERLAYS or {})))
    for q, text in pairs(ns.MapLog and ns.MapLog.samples or {}) do line("map row " .. q .. ":", text) end
    line("quest log key:", table.concat({ GetBindingKey("TOGGLEQUESTLOG") }, ", "))
    local known, located, inZone = 0, 0, 0
    for _, e in ipairs(ns.Model.entries) do
        if e.known then known = known + 1 end
        if e.hasLocation then located = located + 1 end
        if e.zones[zone.key] then inZone = inZone + 1 end
    end
    line("quests:", string.format("%d known to QuestieDB, %d with locations, %d belong here, %d tracked",
        known, located, inZone, ns.util.Count(ns.Model.tracked)))
    local avail = ns.QuestieData.QuestieAvailable()
    local near = ns.Available.Nearby()
    line("available nearby:", avail and string.format("Questie lists %d, %d within %d yd (shown: %s)",
        ns.util.Count(avail), #near, tonumber(ns.db.tracker.availableRange) or 1000,
        near[1] and (near[1].name .. " " .. ns.Tracking.DistanceText(near[1].distance)) or "none")
        or "Questie's available list not found")
    local ex = ns.Available.Explain()
    local colors = {}
    for _, k in ipairs(ns.Available.COLORS) do
        colors[#colors + 1] = ns.Available.COLOR_NAMES[k] .. " " .. (ex.byColor[k] or 0)
            .. (ns.Available.Colors(ns.db.tracker)[k] and "" or " (off)")
    end
    line("available detail:", string.format("level %s; %d listed: %d in log, %d no QuestieDB entry, %d no giver "
        .. "position, %d other continent, %d on this continent (%s)", tostring(Q.PlayerLevel()), ex.listed, ex.inLog,
        ex.noData, ex.noPoints, ex.otherContinent, ex.located, table.concat(colors, ", ")))
    local closest = {}
    for _, q in ipairs(ex.nearest) do
        closest[#closest + 1] = string.format("[%d] %s %s %s", q.level, q.name or "?", ns.Available.COLOR_NAMES[q.difficulty]
            or "?", ns.Tracking.DistanceText(q.distance))
    end
    line("available nearest (any colour):", #closest > 0 and table.concat(closest, "; ") or "none")
    if ns.XPBar then line("xp bar:", ns.XPBar.Explain()) end
    return out
end

local function buildWindow()
    local f = CreateFrame("Frame", "ZoneboundProbeWindow", UIParent)
    f:SetSize(620, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    ns.W.Backdrop(f, "window")
    tinsert(UISpecialFrames, "ZoneboundProbeWindow")

    local title = ns.W.Text(f, "header")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Zonebound probe: press Ctrl+C to copy, then paste it back")

    local close = ns.W.Button(f, "Close", 60, 20, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -6)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -32)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)

    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(570)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Read-only: typing puts the report back and selects it again.
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput and f.text then
            self:SetText(f.text)
            self:HighlightText()
        end
    end)
    box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    scroll:SetScrollChild(box)
    f.box = box
    return f
end

function Probe.Show(text)
    window = window or buildWindow()
    window.text = text
    window:Show()
    window.box:SetText(text)
    window.box:SetFocus()
    window.box:HighlightText()
end

function Probe.Run()
    local lines = report()
    local plain = {}
    for _, l in ipairs(lines) do
        print("|cff4cd3b6" .. l[1] .. "|r " .. l[2])
        plain[#plain + 1] = l[1] .. " " .. l[2]
    end
    local text = table.concat(plain, "\n")
    ns.global.lastProbe = { at = date("%Y-%m-%d %H:%M:%S"), lines = plain }
    ns.Print("Probe report: copy it from the window. It's also saved to SavedVariables\\Zonebound.lua on /reload.")
    local ok, err = pcall(Probe.Show, text)
    if not ok then ns.Debug("probe window", err) end
end
