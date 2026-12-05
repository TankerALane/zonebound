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
    end)
end)
