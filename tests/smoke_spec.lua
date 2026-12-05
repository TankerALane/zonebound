-- Smoke test: loads every addon file in TOC order against a small mock of the WoW API,
-- logs in, and drives the main flows. It catches nil calls and typos, not game behaviour:
-- the in-game checklist in NOTES.md is still needed.
local helper = require("helper")
local wow = require("wowmock")

local function loadAddon()
    local env = wow.new()
    local ns = {}
    for _, path in ipairs(wow.tocFiles("Zonebound_Camelot.toc")) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env.G)
        chunk("Zonebound", ns)
    end
    ns.debug = true -- Zonebound reports the errors it catches through ns.Debug
    return env, ns
end

describe("smoke", function()
    local env, ns
    before_each(function()
        env, ns = loadAddon()
        env.fire("PLAYER_LOGIN")
        env.runTimers()
    end)

    it("starts without errors and places quests by zone", function()
        for _, e in ipairs(env.errors) do print(e) end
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
        ns.Probe.Run()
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
        local ns2 = {}
        for _, path in ipairs(wow.tocFiles("Zonebound_Camelot.toc")) do
            local chunk = assert(loadfile(path))
            setfenv(chunk, env2.G)
            chunk("Zonebound", ns2)
        end
        ns2.debug = true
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
