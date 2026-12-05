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
