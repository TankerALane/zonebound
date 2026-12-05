-- Core/Broker.lua
-- LibDataBroker data source "Zonebound" and the LibDBIcon minimap button.
-- Text: "Zone · N quests" (" · M ready" when some are ready to turn in).
-- Left-click: quest log. Right-click: settings. Shift-click: tracker on/off.
-- Shift-right-click: switch the tracker between zone quests and all quests.

local _, ns = ...

local Broker = {}
ns.Broker = Broker

Broker.ICON = "Interface\\AddOns\\Zonebound\\Media\\icon.tga"

local SECTION_TITLES = { here = "Here", zone = "This zone", nearby = "Nearby", pinned = "Pinned", dungeon = "Dungeon" }

local function counts()
    local zoneKey = ns.Model.zone and ns.Model.zone.key
    local inZone, ready = 0, 0
    for _, e in ipairs(ns.Model.entries) do
        if zoneKey and e.zones[zoneKey] then
            inZone = inZone + 1
            if e.complete == 1 then ready = ready + 1 end
        end
    end
    return inZone, ready
end

local function update()
    local obj = Broker.object
    if not obj then return end
    local inZone, ready = counts()
    local name = ns.Model.zone and ns.Model.zone.name or "Zonebound"
    local text = string.format("%s \194\183 %d quest%s", name, inZone, inZone == 1 and "" or "s")
    if ready > 0 then text = text .. string.format(" \194\183 %d ready", ready) end
    obj.text = text
end

local function onClick(_, button)
    if button == "RightButton" then
        if IsShiftKeyDown() then ns.Tracker.ToggleView() else ns.Settings.Open() end
    elseif IsShiftKeyDown() then
        ns.Tracker.Toggle()
    else
        ns.QuestLog.Toggle()
    end
end

local function onTooltip(tt)
    tt:AddLine("Zonebound", 0.3, 0.83, 0.71)
    local zone = ns.Model.zone
    tt:AddLine(zone and zone.name or "?", 1, 0.82, 0)
    for _, sec in ipairs(ns.Model.Sections({})) do
        tt:AddDoubleLine(SECTION_TITLES[sec.key] or sec.key, #sec.items, 1, 1, 1, 1, 1, 1)
    end
    local state = ns.Tracking.LogState(ns.Model.count, ns.Model.max)
    local c = ns.Styles.USAGE_COLORS[state]
    tt:AddDoubleLine("Quest log", ns.Model.count .. "/" .. ns.Model.max, 1, 1, 1, c[1], c[2], c[3])
    tt:AddLine(" ")
    tt:AddLine("Left-click: quest log", 0.6, 0.8, 1)
    tt:AddLine("Right-click: settings", 0.6, 0.8, 1)
    tt:AddLine("Shift-click: show/hide tracker", 0.6, 0.8, 1)
    tt:AddLine("Shift-right-click: zone / all quests", 0.6, 0.8, 1)
end

function Broker.Apply()
    if not Broker.icon then return end
    if ns.db.minimap.hide then Broker.icon:Hide("Zonebound") else Broker.icon:Show("Zonebound") end
    if ns.db.minimap.lock then Broker.icon:Lock("Zonebound") else Broker.icon:Unlock("Zonebound") end
end

function Broker.Start()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    if not LDB then return end
    Broker.object = LDB:NewDataObject("Zonebound", {
        type = "data source",
        label = "Zonebound",
        text = "Zonebound",
        icon = Broker.ICON,
        OnClick = onClick,
        OnTooltipShow = onTooltip,
    })
    local icon = LibStub("LibDBIcon-1.0", true)
    if icon and Broker.object then
        icon:Register("Zonebound", Broker.object, ns.db.minimap)
        Broker.icon = icon
        Broker.Apply()
    end
    ns.Listen("MODEL_UPDATED", update)
    update()
end
