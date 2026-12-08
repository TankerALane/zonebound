-- Sections, sorting and the All Quests view (spec sections 5 and 5a).
local helper = require("helper")
local set = helper.set

local function ids(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.questID end
    return out
end

describe("Tracking", function()
    local T
    before_each(function() T = helper.load().Tracking end)

    describe("difficulty", function()
        it("colors by level difference", function()
            assert.equal("impossible", T.Difficulty(25, 20, 8))
            assert.equal("verydifficult", T.Difficulty(23, 20, 8))
            assert.equal("difficult", T.Difficulty(18, 20, 8))
            assert.equal("standard", T.Difficulty(13, 20, 8))
            assert.equal("trivial", T.Difficulty(10, 20, 8))
        end)
    end)

    describe("sort", function()
        local list
        before_each(function()
            list = {
                { questID = 1, title = "B", level = 10, xp = 100, complete = 0, objectives = { { have = 1, need = 2 } } },
                { questID = 2, title = "A", level = 12, xp = 300, complete = 1, objectives = {} },
                { questID = 3, title = "C", level = 8, xp = 50, complete = 0, objectives = { { have = 0, need = 2 } },
                    distance = 50 },
            }
        end)
        it("by level with completed on top", function()
            assert.are.same({ 2, 3, 1 }, ids(T.Sort(list, "level", "top")))
        end)
        it("by level reversed with completed at the bottom", function()
            assert.are.same({ 1, 3, 2 }, ids(T.Sort(list, "levelDesc", "bottom")))
        end)
        it("by XP, progress, name and distance", function()
            assert.are.same({ 2, 1, 3 }, ids(T.Sort(list, "xp", "none")))
            assert.are.same({ 2, 1, 3 }, ids(T.Sort(list, "progress", "none")))
            assert.are.same({ 2, 1, 3 }, ids(T.Sort(list, "name", "none")))
            assert.are.same({ 3, 2, 1 }, ids(T.Sort(list, "distance", "none")))
        end)
        it("closest first mixes ready quests in by their turn-in distance, even with 'on top'", function()
            local ready = list[2]
            list[1].distance, ready.distance = 20, 400          -- ready quest 2: turn-in far away
            assert.are.same({ 1, 3, 2 }, ids(T.Sort(list, "distance", "top")))
            ready.distance = 10                                 -- now the nearest
            assert.are.same({ 2, 1, 3 }, ids(T.Sort(list, "distance", "top")))
        end)
    end)

    describe("sections", function()
        local entries = {
            { questID = 1, complete = 0, zones = { [40] = { objective = true } } },
            { questID = 2, complete = 0, zones = { [40] = { header = true } } },
            { questID = 3, complete = 0, zones = { [12] = { objective = true } } },
            { questID = 4, complete = 0, zones = { [10] = { objective = true } } },
            { questID = 5, complete = 0, zones = { [40] = { objective = true } } },
        }
        it("splits Here / This zone / Pinned / Nearby", function()
            local s = T.Sections(entries, { current = 40, shown = set({ 1, 2, 4 }), pinned = set({ 4 }),
                adjacent = set({ 12 }), nearby = true, enabled = {} })
            assert.equal("here", s[1].key); assert.are.same({ 1 }, ids(s[1].items))
            assert.equal("zone", s[2].key); assert.are.same({ 2 }, ids(s[2].items))
            assert.equal("pinned", s[3].key); assert.are.same({ 4 }, ids(s[3].items))
            assert.equal("nearby", s[4].key); assert.are.same({ 3 }, ids(s[4].items))
        end)
        it("leaves out untracked, hidden and disabled", function()
            local s = T.Sections(entries, { current = 40, shown = set({ 1, 2 }), pinned = {}, hidden = set({ 1 }),
                enabled = { zone = false } })
            assert.equal(0, #s)
        end)
        it("uses one Dungeon section inside an instance", function()
            local s = T.Sections(entries, { current = 40, inInstance = true, dungeonMode = true, shown = set({ 1, 2 }),
                pinned = set({ 4 }), enabled = {} })
            assert.equal("dungeon", s[1].key); assert.are.same({ 1, 2 }, ids(s[1].items))
            assert.equal("pinned", s[2].key)
        end)
    end)

    describe("All Quests view", function()
        local entries
        before_each(function()
            entries = {
                { questID = 1, title = "a", level = 20, hasLocation = true, sameContinent = false },
                { questID = 2, title = "b", level = 5, hasLocation = true, sameContinent = true, distance = 900 },
                { questID = 3, title = "c", level = 10, hasLocation = false },
                { questID = 4, title = "d", level = 30, hasLocation = true, sameContinent = true, distance = 100 },
                { questID = 5, title = "e", level = 1, hasLocation = true, sameContinent = false },
            }
        end)
        it("sorts closest first, then other continents, then no data", function()
            local sorted, fallback = T.SortAll(entries, true)
            assert.is_false(fallback)
            assert.are.same({ 4, 2, 5, 1, 3 }, ids(sorted))
            assert.equal(1, sorted[1].bucket)
            assert.equal(2, sorted[3].bucket)
            assert.equal(3, sorted[5].bucket)
        end)
        it("falls back to level order without a position", function()
            local sorted, fallback = T.SortAll(entries, false)
            assert.is_true(fallback)
            assert.are.same({ 5, 2, 3, 1, 4 }, ids(sorted))
        end)
        it("starts collapsed and expands one at a time when asked", function()
            local expanded = {}
            assert.is_nil(expanded[1])
            T.ToggleExpanded(expanded, 1, false)
            T.ToggleExpanded(expanded, 2, false)
            assert.is_nil(expanded[1]); assert.is_true(expanded[2])
            T.ToggleExpanded(expanded, 1, true)
            assert.is_true(expanded[1]); assert.is_true(expanded[2])
            T.ToggleExpanded(expanded, 2, true)
            assert.is_nil(expanded[2])
        end)
        it("forgets expanded quests that left the log, so they come back collapsed", function()
            local expanded = { [1] = true, [2] = true }
            T.PruneExpanded(expanded, set({ 2 }))
            assert.is_nil(expanded[1]); assert.is_true(expanded[2])
        end)
        it("measures the nearest point on the same continent", function()
            local d, same = T.Nearest({ { c = 1, wx = 0, wy = 30 }, { c = 1, wx = 0, wy = 4 }, { c = 0, wx = 0, wy = 0 } },
                { continent = 1, x = 3, y = 0 })
            assert.equal(5, d); assert.is_true(same)
            local d2, same2 = T.Nearest({ { c = 0, wx = 0, wy = 0 } }, { continent = 1, x = 0, y = 0 })
            assert.is_nil(d2); assert.is_false(same2)
        end)
    end)

    describe("log usage", function()
        it("warns near the cap and suggests gray, low-XP quests to drop", function()
            assert.equal("ok", T.LogState(30, 40))
            assert.equal("warn", T.LogState(36, 40))
            assert.equal("full", T.LogState(40, 40))
            local drop = T.DropSuggestions({
                { questID = 1, level = 20, xp = 50, complete = 0 },
                { questID = 2, level = 5, xp = 900, complete = 0 },
                { questID = 3, level = 21, xp = 10, complete = 1 },
            }, 20, 8, 2)
            assert.are.same({ 2, 1 }, ids(drop))
        end)
    end)
    describe("quest log map", function()
        local pts = {
            { area = 40, x = 1, y = 1 }, { area = 40, x = 2, y = 2 },
            { area = 12, x = 3, y = 3 },
            { area = 33, x = 4, y = 4 }, { area = 33, x = 5, y = 5 },
        }
        it("prefers the current zone", function()
            local area, list = T.MapArea(pts, 12)
            assert.equal(12, area); assert.equal(1, #list)
        end)
        it("else the area with the most points, lower ID on a tie", function()
            assert.equal(33, (T.MapArea(pts, 999)))
        end)
        it("matches the current zone through sub-areas", function()
            assert.equal(40, (T.MapArea(pts, 7, function(a) return a == 40 and 7 or a end)))
        end)
        it("handles no points", function()
            assert.is_nil((T.MapArea({}, 12)))
        end)
    end)

    describe("grow direction", function()
        it("anchors by the corner opposite the growth, defaulting to top-right", function()
            assert.equal("TOPRIGHT", T.GrowCorner("downLeft"))
            assert.equal("TOPRIGHT", T.GrowCorner(nil))
            assert.equal("BOTTOMLEFT", T.GrowCorner("upRight"))
        end)

        it("keeps the frame in place when re-anchoring", function()
            -- frame at left 1500, right 1760, top 800, bottom 600 on a 1920x1080 parent
            local c, x, y = T.GrowAnchor("downLeft", 1500, 1760, 800, 600, 1920, 1080)
            assert.equal("TOPRIGHT", c); assert.equal(-160, x); assert.equal(-280, y)
            c, x, y = T.GrowAnchor("upRight", 1500, 1760, 800, 600, 1920, 1080)
            assert.equal("BOTTOMLEFT", c); assert.equal(1500, x); assert.equal(600, y)
        end)
    end)
end)
