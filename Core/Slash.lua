-- Core/Slash.lua
-- /zonebound and /zb.

local _, ns = ...

local Slash = {}
ns.Slash = Slash

local HELP = {
    "/zb - settings",
    "/zb log - quest log window",
    "/zb tracker - show/hide the tracker",
    "/zb all - switch the tracker between zone quests and all quests",
    "/zb custom - show your Custom quests in the tracker",
    "/zb reset - reset this zone's memory",
    "/zb resetall - reset every zone's memory",
}

local function run(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)") or ""
    if cmd == "" or cmd == "config" or cmd == "settings" then
        ns.Settings.Open()
    elseif cmd == "probe" then
        ns.Probe.Run()
    elseif cmd == "log" then
        ns.QuestLog.Toggle()
    elseif cmd == "tracker" then
        ns.Tracker.Toggle()
    elseif cmd == "all" then
        ns.Tracker.SetView(ns.db.tracker.view == "all" and "zone" or "all")
    elseif cmd == "custom" then
        ns.Tracker.SetView("custom")
    elseif cmd == "zone" then
        ns.Tracker.SetView("zone")
    elseif cmd == "reset" then
        ns.Model.ResetZone()
        ns.Print("This zone's memory was reset.")
    elseif cmd == "resetall" then
        ns.Model.ResetAll()
        ns.Print("Every zone's memory was reset.")
    elseif cmd == "debug" then
        ns.debug = not ns.debug
        ns.Print("debug " .. (ns.debug and "on" or "off"))
    elseif cmd == "refresh" then
        ns.QuestieData.ClearCache()
        ns.Model.RefreshNow()
    else
        for _, l in ipairs(HELP) do ns.Print(l) end
    end
end

function Slash.Start()
    SLASH_ZONEBOUND1 = "/zonebound"
    SLASH_ZONEBOUND2 = "/zb"
    SlashCmdList.ZONEBOUND = run
end
