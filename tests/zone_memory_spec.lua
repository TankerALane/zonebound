-- Zone memory rules (spec section 4).
local helper = require("helper")
local set, keys = helper.set, helper.keys

describe("ZoneMemory", function()
    local M, mem
    before_each(function()
        M = helper.load().ZoneMemory
        mem = {}
    end)

    it("tracks every quest that belongs to the zone on the first visit", function()
        local desired = M.Desired(mem, 40, { belongs = set({ 1, 2, 3 }), log = set({ 1, 2, 3, 9 }), pinned = {} })
        assert.are.same({ 1, 2, 3 }, keys(desired))
    end)

    it("returns with the saved set plus quests new since the last visit", function()
        local log = set({ 1, 2, 3 })
        M.Save(mem, 40, set({ 1, 3 }), log, 100, set({ 1, 2, 3 }), {}) -- 2 was untracked here
        local newLog = set({ 1, 2, 3, 4 })                                 -- 4 accepted elsewhere
        local desired = M.Desired(mem, 40, { belongs = set({ 1, 2, 3, 4 }), log = newLog, pinned = {} })
        assert.are.same({ 1, 3, 4 }, keys(desired))
    end)

    it("tracks a quest picked up here that now belongs here (ready to hand in here)", function()
        local log = set({ 1, 5 })
        M.Save(mem, 1637, set({ 1 }), log, 1, set({ 1 }), {})   -- 5 accepted here, objectives elsewhere
        local back = M.Desired(mem, 1637, { belongs = set({ 1, 5 }), log = log, pinned = {} })
        assert.are.same({ 1, 5 }, keys(back))                    -- done: its turn-in is here
        M.SetTracked(mem, 1637, 5, false, log, 2)                -- untracked by hand: stays off
        M.Save(mem, 1637, set({ 1 }), log, 3, set({ 1 }), {})
        assert.are.same({ 1 }, keys(M.Desired(mem, 1637, { belongs = set({ 1, 5 }), log = log, pinned = {} })))
        mem[1637].belonged = nil                                 -- record saved by an older version
        mem[1637].untracked = {}
        assert.are.same({ 1, 5 }, keys(M.Desired(mem, 1637, { belongs = set({ 1, 5 }), log = log, pinned = {} })))
    end)

    it("keeps a quest untracked last time untracked", function()
        local log = set({ 1, 2 })
        M.Save(mem, 12, set({ 1, 2 }), log, 1, set({ 1, 2 }), {})
        M.SetTracked(mem, 12, 2, false, log, 2)
        M.Save(mem, 12, set({ 1 }), log, 3, set({ 1, 2 }), {})
        local desired = M.Desired(mem, 12, { belongs = set({ 1, 2 }), log = log, pinned = {} })
        assert.are.same({ 1 }, keys(desired))
    end)

    it("keeps pinned quests tracked everywhere", function()
        local desired = M.Desired(mem, 40, { belongs = set({ 1 }), log = set({ 1, 7 }), pinned = set({ 7 }) })
        assert.are.same({ 1, 7 }, keys(desired))
        M.Save(mem, 40, desired, set({ 1, 7 }), 1, set({ 1 }), set({ 7 }))
        assert.is_nil(mem[40].tracked[7]) -- the pin carries it, not the zone
        local back = M.Desired(mem, 40, { belongs = set({ 1 }), log = set({ 1, 7 }), pinned = set({ 7 }) })
        assert.are.same({ 1, 7 }, keys(back))
    end)

    it("drops completed, turned-in or abandoned quests from saved sets", function()
        M.Save(mem, 40, set({ 1, 2 }), set({ 1, 2 }), 1, set({ 1, 2 }), {})
        M.SetTracked(mem, 40, 2, false, set({ 1, 2 }), 2)
        M.Prune(mem, set({ 1 }))
        assert.are.same({ 1 }, keys(mem[40].tracked))
        assert.are.same({ 1 }, keys(mem[40].seen))
        assert.are.same({}, keys(mem[40].untracked))
    end)

    it("untracks quests that no longer belong when entering (except pinned)", function()
        M.Save(mem, 40, set({ 1, 5 }), set({ 1, 5 }), 1, set({ 1, 5 }), {})
        -- quest 5 is now complete and its turn-in is in another zone
        local desired = M.Desired(mem, 40, { belongs = set({ 1 }), log = set({ 1, 5 }), pinned = {} })
        assert.are.same({ 1 }, keys(desired))
    end)

    it("updates memory immediately on manual track/untrack", function()
        M.SetTracked(mem, 40, 8, true, set({ 8 }), 5)
        assert.is_true(mem[40].tracked[8])
        M.SetTracked(mem, 40, 8, false, set({ 8 }), 6)
        assert.is_nil(mem[40].tracked[8])
        assert.is_true(mem[40].untracked[8])
    end)

    it("keeps a hand-tracked outside quest while staying, but not on re-entry", function()
        local log = set({ 1, 9 })
        M.Save(mem, 40, set({ 1 }), log, 1, set({ 1 }), {})
        M.SetTracked(mem, 40, 9, true, log, 2)
        local stay = M.Reconcile(mem, 40, { belongs = set({ 1 }), prevBelongs = set({ 1 }), tracked = set({ 1, 9 }),
            log = log, pinned = {} })
        assert.are.same({ 1, 9 }, keys(stay))
        M.ClearManual(mem, 40)
        local again = M.Desired(mem, 40, { belongs = set({ 1 }), log = log, pinned = {} })
        assert.are.same({ 1 }, keys(again))
    end)

    it("tracks a quest accepted while in the zone", function()
        local out = M.Reconcile(mem, 40, { belongs = set({ 1, 2 }), prevBelongs = set({ 1 }), tracked = set({ 1 }),
            log = set({ 1, 2 }), pinned = {} })
        assert.are.same({ 1, 2 }, keys(out))
    end)

    it("resets one zone or all zones", function()
        M.Save(mem, 40, set({ 1 }), set({ 1, 2 }), 1, set({ 1, 2 }), {})
        M.Save(mem, 12, set({ 3 }), set({ 3 }), 1, set({ 3 }), {})
        M.Reset(mem, 40)
        assert.is_nil(mem[40])
        assert.truthy(mem[12])
        -- after a reset the zone counts as a first visit again
        local desired = M.Desired(mem, 40, { belongs = set({ 1, 2 }), log = set({ 1, 2 }), pinned = {} })
        assert.are.same({ 1, 2 }, keys(desired))
        M.ResetAll(mem)
        assert.is_nil(next(mem))
    end)

    it("diffs watches", function()
        local add, remove = M.Diff(set({ 1, 2 }), set({ 2, 3 }))
        assert.are.same({ 3 }, add)
        assert.are.same({ 1 }, remove)
    end)
end)
