-- Saved-variable bootstrap.
local helper = require("helper")

describe("Init", function()
    local ns
    before_each(function() ns = helper.load() end)

    it("migrates empty saved variables", function()
        local db, char = ns.Migrate(nil, nil)
        assert.equal(1, db.version)
        assert.are.same({}, db.profiles)
        assert.are.same({}, char.zones)
        assert.are.same({}, char.pinned)
    end)

    it("creates per-character profiles with defaults, keeping saved values", function()
        local db = ns.Migrate({ profiles = { ["A-R"] = { general = { mode = "filter" } } } })
        local p = ns.EnsureProfile(db, "A-R")
        assert.equal("filter", p.general.mode)
        assert.is_true(p.general.replaceTracker)
        assert.equal("native", p.style.theme)
        local q = ns.EnsureProfile(db, "B-R")
        assert.equal("track", q.general.mode)
        assert.equal("distance", q.tracker.sort)            -- closest first by default
    end)

    it("moves the old level-sort default to closest first, once", function()
        local db = ns.Migrate({ profiles = { A = { tracker = { sort = "level" } }, B = { tracker = { sort = "xp" } } } })
        assert.equal("distance", ns.EnsureProfile(db, "A").tracker.sort)
        assert.equal("xp", ns.EnsureProfile(db, "B").tracker.sort)  -- a real choice is kept
        db.profiles.A.tracker.sort = "level"                         -- picked again afterwards: stays
        assert.equal("level", ns.EnsureProfile(db, "A").tracker.sort)
    end)

    it("moves Available nearby's old 1000 yd default to 750 once, and keeps the range 250 to 1500", function()
        local db = ns.Migrate({ profiles = { A = { tracker = { availableRange = 1000 } },
            B = { tracker = { availableRange = 3000 } }, C = { tracker = { availableRange = 400 } } } })
        assert.equal(750, ns.EnsureProfile(db, "A").tracker.availableRange)
        assert.equal(1500, ns.EnsureProfile(db, "B").tracker.availableRange)
        assert.equal(400, ns.EnsureProfile(db, "C").tracker.availableRange)
        assert.equal(750, ns.EnsureProfile(db, "D").tracker.availableRange)   -- new profile
        db.profiles.A.tracker.availableRange = 1000                           -- picked afterwards: stays
        assert.equal(1000, ns.EnsureProfile(db, "A").tracker.availableRange)
    end)
end)
