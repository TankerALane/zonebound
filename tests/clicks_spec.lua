-- Click bindings (spec section 8).
local helper = require("helper")

describe("Clicks", function()
    local C
    before_each(function() C = helper.load().Clicks end)

    it("has the documented defaults", function()
        local d = C.Defaults()
        assert.equal("open", C.Resolve(d, "LeftButton"))
        assert.equal("link", C.Resolve(d, "LeftButton", true))
        assert.equal("map", C.Resolve(d, "LeftButton", false, true))
        assert.equal("pin", C.Resolve(d, "LeftButton", false, false, true))
        assert.equal("menu", C.Resolve(d, "RightButton"))
        assert.equal("untrack", C.Resolve(d, "RightButton", true))
        assert.equal("share", C.Resolve(d, "RightButton", false, true))
        assert.equal("hide", C.Resolve(d, "RightButton", false, false, true))
        assert.equal("abandon", C.Resolve(d, "MiddleButton"))
        assert.equal("custom", C.Resolve(d, "MiddleButton", true))
    end)

    it("ignores clicks with two modifiers", function()
        assert.equal("none", C.Resolve(C.Defaults(), "LeftButton", true, true))
    end)

    it("maps each combo to exactly one action and keeps the context menu reachable", function()
        local b = C.Defaults()
        assert.is_true(C.Set(b, "MiddleButton", "track"))
        assert.equal("track", C.Resolve(b, "MiddleButton"))
        local ok, why = C.Set(b, "RightButton", "share")
        assert.is_false(ok); assert.equal("menu", why)
        assert.is_true(C.Set(b, "alt-MiddleButton", "menu"))
        assert.is_true(C.Set(b, "RightButton", "share"))
        assert.is_false((C.Set(b, "Button9", "open")))
        assert.is_false((C.Set(b, "LeftButton", "explode")))
    end)

    it("repairs saved tables and resets to defaults", function()
        local clicks = { tracker = { LeftButton = "bogus", ["shift-Button7"] = "open", RightButton = "none" } }
        C.Ensure(clicks)
        assert.equal("open", clicks.tracker.LeftButton)
        assert.is_nil(clicks.tracker["shift-Button7"])
        assert.is_true(C.HasMenu(clicks.tracker))
        assert.are.same(C.Defaults(), clicks.log)
        C.Reset(clicks.tracker)
        assert.are.same(C.Defaults(), clicks.tracker)
    end)

    it("gives older saved tables the Middle-click abandon, but only once", function()
        local old = C.Defaults()
        old.MiddleButton = "none"
        local clicks = { tracker = old, log = { MiddleButton = "pin", RightButton = "menu" } }
        C.Ensure(clicks)
        assert.equal("abandon", clicks.tracker.MiddleButton)
        assert.equal("pin", clicks.log.MiddleButton)
        assert.equal("custom", clicks.tracker["shift-MiddleButton"])
        assert.equal(C.REV, clicks.rev)
        clicks.tracker.MiddleButton = "none"
        C.Ensure(clicks)
        assert.equal("none", clicks.tracker.MiddleButton)
    end)

    it("describes bindings for tooltips", function()
        local lines = C.Describe(C.Defaults())
        assert.equal("Left: Open in log", lines[1])
        assert.equal(10, #lines)
    end)
end)
