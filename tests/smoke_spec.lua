-- Smoke test: loads every addon file in TOC order against a small mock of the WoW API,
-- logs in, and drives the main flows. It catches nil calls and typos, not game behaviour:
-- the in-game checklist in NOTES.md is still needed.
local helper = require("helper")
local wow = require("wowmock")

local function loadAddon()
    local env = wow.new()
    return env, wow.loadAddon(env)
end

describe("smoke", function()
    local env, ns
    before_each(function()
        env, ns = loadAddon()
        env.fire("PLAYER_LOGIN")
        env.runTimers()
    end)

    it("starts without errors and places quests by zone", function()
        assert.is_true(ns.started)
        assert.equal(0, #env.errors)
        assert.equal(12, ns.Model.zone.key)                -- Elwynn Forest
        assert.equal(3, #ns.Model.entries)
        assert.truthy(ns.Model.byID[101].zones[12])        -- objective in Elwynn
        assert.truthy(ns.Model.byID[102].zones[40])        -- objective in Westfall
        assert.truthy(ns.Model.byID[103].zones[1519])      -- complete, turn-in in Stormwind
        -- first visit: tracks the Elwynn quest only, and watches follow
        assert.are.same({ 101 }, helper.keys(ns.Model.tracked))
        assert.are.same({ 101 }, helper.keys(env.watched))
    end)

    it("never opens a map the client doesn't have", function()
        assert.equal(1429, ns.Zones.MapForArea(721))       -- map 226 missing: entrance zone instead
        assert.is_nil(ns.Zones.MapForArea(721, true))      -- but not for coordinates
        assert.is_nil(ns.Zones.ToWorld(721, 50, 50))
    end)

    it("knows the dungeon by the entrance walked through, and holds it", function()
        env.setZone(1436); env.pos = { 0.426, 0.716 }               -- Westfall, at the Deadmines door
        env.fire("ZONE_CHANGED_NEW_AREA"); env.runTimers()
        ns.Zones.SampleOutside()
        env.instance = { "Some New Name", "party", 9999 }            -- an instance ID nobody maps
        env.fire("PLAYER_ENTERING_WORLD"); env.runTimers()
        assert.equal(1581, ns.Model.zone.key)
        assert.equal("entrance", ns.Model.zone.by)
        ns.Zones.lastOutside = nil                                   -- /reload inside: the door is gone
        assert.equal(1581, ns.Zones.Current().key)                   -- held for this instance
        env.instance = nil; env.map = nil; env.G.GetRealZoneText = function() return "" end
        assert.equal(1581, ns.Zones.Current().key)                   -- loading out: nothing known yet, held
        env.setZone(1436); env.G.GetRealZoneText = function() return "Westfall" end
        assert.equal(40, ns.Zones.Current().key)                     -- back outside
        assert.is_nil(ns.char.instance)
        -- a shared entrance: the instance ID picks between them
        env.pos = { 0.2, 0.2 }; ns.Zones.SampleOutside()
        env.instance = { "Blackrock Depths", "party", 230 }
        assert.equal(1584, ns.Zones.Current().key)
        env.instance = nil; ns.Zones.Current()
        env.instance = { "Blackrock Spire", "party", 229 }
        assert.equal(1583, ns.Zones.Current().key)
        -- summoned into a known instance from near another dungeon's door: the instance wins
        env.instance = nil; ns.Zones.Current()
        env.pos = { 0.426, 0.716 }; ns.Zones.SampleOutside()        -- by the Deadmines
        env.instance = { "Blackrock Depths", "party", 230 }
        assert.equal(1584, ns.Zones.Current().key)
        assert.equal("instance", ns.Zones.Current().by)
        assert.equal(0, #env.errors)
    end)

    it("lists quests to pick up nearby, nearest first, in the chosen colours", function()
        local function names(list)
            local out = {}
            for i, q in ipairs(list) do out[i] = q.name end
            return out
        end
        -- default: yellow and orange; 101 is in the log, 205 starts from an item
        assert.are.same({ "Near Yellow", "Near Orange", "Far Yellow" }, names(ns.Available.Nearby()))
        assert.equal("verydifficult", ns.Available.Nearby()[2].difficulty)
        assert.equal("Wanted Poster", ns.Available.Nearby()[2].giver)
        ns.db.tracker.availableColors.trivial = true
        assert.are.same({ "Near Yellow", "Near Grey", "Near Orange", "Far Yellow" }, names(ns.Available.Nearby()))
        ns.db.tracker.availableColors.trivial = false
        ns.db.tracker.availableRange = 200
        assert.are.same({ "Near Yellow", "Near Orange" }, names(ns.Available.Nearby()))
        ns.Tracker.Refresh()                                   -- drawn as the tracker's last section
        -- Ctrl-click: waypoint. Without TomTom: Blizzard's map pin.
        local q = ns.Available.Nearby()[1]
        local pins = 0
        env.G.C_Map.CanSetUserWaypointOnMap = function() return true end
        env.G.C_Map.SetUserWaypoint = function() pins = pins + 1 end
        env.G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
        local pinned0, arrow0 = ns.Available.Waypoint(q)
        assert.is_true(pinned0); assert.is_false(arrow0); assert.equal(1, pins)
        -- With TomTom: only its arrow, no Blizzard pin.
        local set
        env.G.TomTom = { AddWaypoint = function(_, map, x, y, o) set = { map, x, y, o.title } return 1 end,
            RemoveWaypoint = function() end }
        local pinned, arrow = ns.Available.Waypoint(q)
        assert.is_false(pinned); assert.is_true(arrow); assert.equal(1, pins)
        assert.equal(1429, set[1]); assert.equal(0.52, set[2]); assert.equal(0.5, set[3])
        assert.equal("Marshal (Near Yellow)", set[4])
        -- the "waypoint" click action: nearest unfinished objective, or the turn-in when complete
        set = nil
        ns.Clicks.Run("waypoint", 101, nil, "tracker")
        assert.equal("Kobold Camp Cleanup (objective)", set[4])
        assert.equal(1429, set[1]); assert.equal(0.4, set[2]); assert.equal(0.6, set[3])   -- kobolds at 40, 60
        ns.Clicks.Run("waypoint", 103, nil, "tracker")
        assert.equal("Report to Gryan (turn-in)", set[4])
        assert.equal(1453, set[1])                                                          -- Gryan in Stormwind
        -- Alt-click: ignored until brought back
        ns.Available.Ignore(201, "Near Yellow")
        assert.are.same({ "Near Orange" }, names(ns.Available.Nearby()))
        assert.equal(1, ns.Available.IgnoredCount())
        ns.Available.ClearIgnored()
        assert.are.same({ "Near Yellow", "Near Orange" }, names(ns.Available.Nearby()))
        ns.db.tracker.availableRange = 10
        assert.are.same({}, names(ns.Available.Nearby()))      -- nothing near: no section
        ns.Tracker.Refresh()
        assert.equal(0, #env.errors)
    end)

    it("marks elite quests [level+] dungeon [levelD] and raid [levelR]", function()
        assert.equal("[10+]", ns.QuestAPI.LevelTag(10, 102))                -- Questie's tag
        assert.equal("[10]", ns.QuestAPI.LevelTag(10, 101))
        assert.equal("[10+]", ns.QuestAPI.LevelTag(10, 101, 3))             -- suggested group
        assert.equal("[40D]", ns.QuestAPI.LevelTag(40, 103, 5))             -- dungeon, even with a group size
        assert.equal("[60R]", ns.QuestAPI.LevelTag(60, 104, 10))            -- raid
        assert.truthy(ns.W.TitleText(ns.Model.byID[102]):find("%[%d+%+%]"))
        assert.falsy(ns.W.TitleText(ns.Model.byID[101]):find("%+%]"))
    end)

    it("shows ready quests' XP on the experience bar, with + when it levels you", function()
        local sb = env.G.CreateFrame("StatusBar")
        env.G.StatusTrackingBarInfo = { BarsEnum = { Experience = 4 } }
        env.G.StatusTrackingBarManager = { barContainers = { { bars = { { barIndex = 4, StatusBar = sb } } } } }
        env.G.UnitXP = function() return 1000 end
        env.G.UnitXPMax = function() return 2000 end
        env.setZone(1453) -- Stormwind: quest 103 is ready to turn in here
        env.fire("ZONE_CHANGED_NEW_AREA")
        env.runTimers()
        local p = ns.XPBar.Pending()
        assert.equal(1, p.count)
        assert.equal(450, p.xp)
        assert.is_false(p.levels)
        ns.XPBar.Update()
        env.G.UnitXP = function() return 1800 end
        assert.is_true(ns.XPBar.Pending().levels)
        ns.XPBar.Update()
        assert.equal("1800 / 2000 ( 90%)", ns.XPBar.CurrentLine(ns.XPBar.Pending()))
        local heading, details = ns.XPBar.TooltipLines(ns.XPBar.Pending())
        assert.equal("Ready to turn in here (1)", heading)
        assert.equal("+450 XP: 2250 / 2000 ( 113%)", details[1])
        assert.equal("Enough to level up, with 250 XP to spare", details[2])
        ns.XPBar.AddTooltip(sb)
        ns.db.tracker.xpBarReady = false
        ns.Settings.Changed("tracker")
        -- a quest list change alone (no XP change) redraws the bar
        local real, calls = ns.XPBar.Update, 0
        ns.XPBar.Update = function() calls = calls + 1 end
        ns.Fire("MODEL_UPDATED")
        env.runTimers()
        ns.XPBar.Update = real
        assert.equal(1, calls)
        assert.equal(0, #env.errors)
    end)

    it("wraps objectives under their text, not under the count", function()
        assert.are.same({ "- 0/1", "Ancient Gurubashi Idol" }, { ns.Tracker.SplitBullet("- 0/1 Ancient Gurubashi Idol") })
        assert.are.same({ "- 3 / 10", "Kobolds slain" }, { ns.Tracker.SplitBullet("- 3 / 10 Kobolds slain") })
        assert.are.same({ "-", "Find the camp" }, { ns.Tracker.SplitBullet("- Find the camp") })
        assert.are.same({ nil, "Ready to turn in" }, { ns.Tracker.SplitBullet("Ready to turn in") })
    end)

    it("reads a quest item's cooldown", function()
        env.G.C_Container = { GetItemCooldown = function(id) if id == 5 then return 100, 30, 1 end return 0, 0, 1 end }
        assert.are.same({ 100, 30 }, { ns.QuestAPI.ItemCooldown(5) })
        assert.are.same({ 0, 0 }, { ns.QuestAPI.ItemCooldown(6) })
        env.G.C_Container = nil
        env.G.GetItemCooldown = function() return 50, 10, 0 end                 -- not usable yet: no sweep
        assert.are.same({ 0, 0 }, { ns.QuestAPI.ItemCooldown(5) })
        ns.Tracker.UpdateCooldowns()
        assert.equal(0, #env.errors)
    end)

    it("counts group members on a quest", function()
        local e = ns.Model.byID[101]
        assert.equal(1, #e.party)
        assert.equal("Syl", e.party[1].name)
        assert.equal(0, #ns.Model.byID[102].party)
        assert.truthy(ns.W.TitleText(e):find("[1]", 1, true))
        assert.is_nil(ns.W.TitleText(ns.Model.byID[102]):find("|cff66bbff", 1, true))
        local progress = ns.QuestAPI.PartyProgress(101)        -- Blizzard's data, without the player
        assert.equal(1, #progress)
        assert.equal("Syl", progress[1].name)
        assert.equal("DRUID", progress[1].class)
        assert.equal(3, progress[1].objectives[1].fulfilled)
        ns.W.AddPartyLines(env.G.GameTooltip, e)
        assert.equal("shift", ns.W.ClickTipsMode({}))                       -- default: hold Shift
        assert.equal("never", ns.W.ClickTipsMode({ bindingTips = false }))   -- older profiles that turned it off
        assert.equal("always", ns.W.ClickTipsMode({ clickTips = "always" }))
        ns.W.AddClickTips(env.G.GameTooltip, ns.db.tracker, ns.db.clicks.tracker)
        env.fire("GROUP_ROSTER_UPDATE")
        env.runTimers()
        assert.equal(0, #env.errors)
    end)

    it("keeps a Custom list the player picks, shown in the tracker and the log", function()
        assert.is_true(ns.Model.ToggleCustom(102))
        ns.Clicks.Run("custom", 103, nil, "tracker")
        local ids = {}
        for _, e in ipairs(ns.Model.CustomList()) do ids[#ids + 1] = e.questID end
        table.sort(ids)
        assert.are.same({ 102, 103 }, ids)
        ns.Tracker.SetView("zone")
        ns.Tracker.ToggleView(); assert.equal("all", ns.db.tracker.view)
        ns.Tracker.ToggleView(); assert.equal("custom", ns.db.tracker.view)
        ns.Tracker.Refresh()
        ns.Tracker.ToggleView(); assert.equal("zone", ns.db.tracker.view)
        ns.db.tracker.height = 300                          -- size set by dragging: list scrolls inside
        assert.equal(ns.Tracker.ListHeight(10), ns.Tracker.ListHeight(1000)) -- same however long the list
        assert.is_true(ns.Tracker.ListHeight(1000) < 300)
        ns.Tracker.AutoHeight()                             -- back to fitting the quests
        assert.is_nil(ns.db.tracker.height)
        assert.equal(120, ns.Tracker.ListHeight(120))
        ns.db.tracker.sort = "level"
        ns.Tracker.ToggleSort(); assert.equal("distance", ns.db.tracker.sort)
        ns.Tracker.ToggleSort(); assert.equal("level", ns.db.tracker.sort)
        ns.Tracker.SetView("all")                           -- All view sorts by level or closest first too
        ns.Tracker.ToggleSort(); assert.equal("distance", ns.db.tracker.sort)
        ns.Tracker.ToggleSort(); assert.equal("level", ns.db.tracker.sort)
        ns.Tracker.SetView("zone")
        ns.db.log.scope = "custom"
        ns.QuestLog.ShowQuest(102)
        assert.equal("custom", ns.db.log.scope)
        ns.QuestLog.ShowQuest(101)                          -- not in Custom: log switches to All
        assert.equal("all", ns.db.log.scope)
        assert.is_false(ns.Model.ToggleCustom(102))
        assert.are.same({ 101 }, helper.keys(ns.Model.tracked))   -- Custom never changes tracking
        assert.equal(0, #env.errors)
    end)

    it("tells other addons the quest shown in the log (ZoneboundAPI)", function()
        local api = env.G.ZoneboundAPI
        assert.equal(1, api.version)
        assert.equal(env.G.ZoneboundQuestLog, api.GetLogFrame())
        assert.is_nil(api.GetSelectedQuest())               -- closed
        ns.QuestLog.ShowQuest(101)
        assert.equal(101, api.GetSelectedQuest())
        ns.QuestLog.Select(102)
        assert.equal(102, api.GetSelectedQuest())
        api.GetLogFrame():Hide()
        assert.is_nil(api.GetSelectedQuest())               -- closed again
        assert.equal(0, #env.errors)
    end)

    it("abandons a zone's quests one at a time, each confirmed", function()
        local d = env.G.StaticPopupDialogs.ZONEBOUND_ABANDON_QUEUE
        ns.Clicks.AbandonAll({ 101, 999, 102, 103 })          -- 999: no longer in the log, skipped
        assert.equal(101, env.G.lastPopup.data)
        assert.truthy(env.G.lastPopup.t2:find("2 more", 1, true))
        d.OnAccept(nil, 101); d.OnHide(); env.runTimers()      -- Yes
        assert.equal(102, env.G.lastPopup.data)
        d.OnCancel(nil, 102, "clicked"); d.OnHide(); env.runTimers()  -- Skip
        assert.equal(103, env.G.lastPopup.data)
        assert.equal("", env.G.lastPopup.t2)
        d.OnHide()                                             -- Escape: stops
        assert.is_nil(ns.Clicks.AbandonQueue())
        ns.Clicks.AbandonAll({ 101, 102 })
        d.OnAlt(); d.OnHide(); env.runTimers()                 -- Stop
        assert.is_nil(ns.Clicks.AbandonQueue())
        assert.equal(101, env.G.lastPopup.data)
        ns.db.log.scope = "all"
        ns.QuestLog.ShowQuest(101)
        ns.QuestLog.Refresh()
        assert.equal(0, #env.errors)
    end)

    it("uses Blizzard's dropdown in settings", function()
        local value = "a"
        local d = ns.W.Dropdown(env.G.UIParent, 160, { { "a", "Apple" }, { "b", "Banana" } },
            function() return value end, function(v) value = v end)
        assert.is_true(d.zbBlizzard)
        local items = d.menu.items
        assert.equal(2, #items)
        assert.equal("Banana", items[2].text)
        assert.is_true(items[1].isSelected()); assert.is_false(items[2].isSelected())
        items[2].setSelected()
        assert.equal("b", value)
        d.Refresh()
        assert.is_true(d.menu.items[2].isSelected())
    end)

    it("every settings control can be read and set", function()
        local controls = ns.Settings.controls
        assert.is_true(#controls > 30)
        for _, c in ipairs(controls) do
            assert.equal("function", type(c[2]), c[1] .. ": get")
            assert.equal("function", type(c[3]), c[1] .. ": set")
            c[3](c[2]())
        end
        assert.equal(0, #env.errors)
    end)

    it("switches zones, remembers, and keeps pinned quests", function()
        ns.Model.TogglePin(103)
        env.setZone(1436) -- Westfall
        env.fire("ZONE_CHANGED_NEW_AREA")
        env.runTimers()
        assert.equal(40, ns.Model.zone.key)
        assert.are.same({ 102, 103 }, helper.keys(ns.Model.tracked))
        ns.Model.SetTracked(102, false)
        env.setZone(1429)
        env.fire("ZONE_CHANGED_NEW_AREA")
        env.runTimers()
        env.setZone(1436)
        env.fire("ZONE_CHANGED_NEW_AREA")
        env.runTimers()
        assert.are.same({ 103 }, helper.keys(ns.Model.tracked)) -- 102 stays untracked
        assert.equal(0, #env.errors)
    end)

    it("runs every click action, both views, the log, the probe and slash commands", function()
        for _, action in ipairs(ns.Clicks.ACTIONS) do ns.Clicks.Run(action, 101, nil, "tracker") end
        ns.Clicks.Click("tracker", 102, "LeftButton")
        ns.Tracker.ToggleView()
        env.runTimers()
        ns.Tracker.Refresh()
        ns.Tracker.ToggleView()
        ns.QuestLog.ShowQuest(101)                          -- Elwynn objective: map with a red spot
        assert.equal(12, (ns.Tracking.MapArea(ns.Model.byID[101].mapPoints, 12)))
        assert.is_true((ns.QuestLog.overlaysDrawn or 0) >= 12)  -- Elwynn drawn fully revealed
        ns.QuestLog.ShowQuest(103)
        ns.QuestLog.Refresh()
        assert.equal(290, ns.QuestLog.ListWidth(780))      -- default window keeps the old list width
        assert.equal(223, ns.QuestLog.ListWidth(600))
        assert.equal(420, ns.QuestLog.ListWidth(1600))
        ns.QuestLog.ResetPlacement()
        assert.is_nil(ns.db.log.size)
        ns.Probe.Run()
        assert.is_true(#ns.global.lastProbe.lines > 10)
        ns.Probe.Show("copy test") -- unprotected: window errors fail the test
        for _, cmd in ipairs({ "", "log", "tracker", "all", "zone", "reset", "resetall", "help", "refresh" }) do
            env.G.SlashCmdList.ZONEBOUND(cmd)
        end
        ns.Settings.Changed("general")
        ns.Settings.Changed("rules")
        env.runTimers()
        assert.equal(0, #env.errors)
    end)

    it("restores Questie's tracker setting when replacing is turned off", function()
        assert.is_false(env.G.Questie.db.profile.trackerEnabled)
        assert.is_true(ns.global.questieOriginal)
        ns.db.general.replaceTracker = false
        ns.Takeover.Apply()
        assert.is_true(env.G.Questie.db.profile.trackerEnabled)
        assert.is_nil(ns.global.questieOriginal)
    end)

    it("works without QuestieDB (header fallback)", function()
        local env2 = wow.new({ noQuestie = true })
        local ns2 = wow.loadAddon(env2)
        env2.fire("PLAYER_LOGIN")
        env2.runTimers()
        assert.equal(0, #env2.errors)
        assert.truthy(ns2.Model.byID[101].zones[12]) -- from the "Elwynn Forest" header
        assert.is_true(ns2.Model.byID[101].zones[12].header)
    end)

    it("shows the background only out of combat unless asked", function()
        assert.is_false(ns.Tracker.UpdateBackground(false))      -- off by default
        ns.db.tracker.background = true
        assert.is_true(ns.Tracker.UpdateBackground(false))
        env.combat = true
        env.fire("PLAYER_REGEN_DISABLED")
        assert.is_false(ns.Tracker.UpdateBackground())           -- hidden in combat
        ns.db.tracker.backgroundCombat = true
        assert.is_true(ns.Tracker.UpdateBackground())
        env.combat = false
        env.fire("PLAYER_REGEN_ENABLED")
        env.runTimers()
        assert.equal(0, #env.errors)
    end)

    it("defers layout with item buttons during combat", function()
        env.combat = true
        env.fire("PLAYER_REGEN_DISABLED")
        ns.Tracker.Refresh()
        env.combat = false
        env.fire("PLAYER_REGEN_ENABLED")
        env.runTimers()
        assert.equal(0, #env.errors)
    end)
end)
