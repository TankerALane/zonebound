-- Zone resolution rules (spec section 3).
local helper = require("helper")

describe("ZoneResolver", function()
    local R
    before_each(function() R = helper.load().ZoneResolver end)

    local facts = {
        known = true,
        objectives = {
            { kind = "monster", name = "Kobold Vermin", zones = { [12] = true } },
            { kind = "item", name = "Linen Cloth", zones = { [40] = true } },
        },
        turnin = { zones = { [1519] = true } },
    }
    local rules = { objectives = true, turnin = true, turninInProgress = false, header = true }

    it("places a quest by its unfinished objectives", function()
        local quest = { complete = 0, objectives = {
            { text = "Kobold Vermin slain: 10/10", type = "monster", finished = true },
            { text = "Linen Cloth: 1/6", type = "item", finished = false },
        } }
        local zones = R.Resolve(quest, facts, rules)
        assert.is_nil(zones[12])
        assert.is_true(zones[40].objective)
        assert.is_nil(zones[1519])
    end)

    it("counts the turn-in once complete", function()
        local zones = R.Resolve({ complete = 1, objectives = {} }, facts, rules)
        assert.is_true(zones[1519].turnin)
        assert.is_nil(zones[40])
        assert.equal("here", R.Classify(zones, 1519, 1))
    end)

    it("counts the turn-in while in progress when asked", function()
        local quest = { complete = 0, objectives = { { text = "Kobold Vermin slain: 1/10", type = "monster" } } }
        local zones = R.Resolve(quest, facts, { objectives = true, turnin = true, turninInProgress = true })
        assert.is_true(zones[1519].turnin)
        assert.equal("zone", R.Classify(zones, 1519, 0))
        assert.equal("here", R.Classify(zones, 12, 0))
    end)

    it("falls back to the header zone without QuestieDB", function()
        local zones = R.Resolve({ complete = 0, headerKey = 10, objectives = {} }, nil, rules)
        assert.is_true(zones[10].header)
        local zones2 = R.Resolve({ complete = 0, headerKey = 10, objectives = {} }, nil, { header = false })
        assert.is_true(zones2[10].header) -- header is the only signal left
    end)

    it("matches objectives by type order when names differ", function()
        local finished = R.MatchObjectives(
            { { kind = "monster", name = "Gnoll" }, { kind = "monster", name = "Murloc" } },
            { { text = "Slay a: 1/1", type = "monster", finished = true },
              { text = "Slay b: 0/1", type = "monster", finished = false } },
            0)
        assert.are.same({ true, false }, finished)
    end)

    it("puts dungeon targets in the dungeon, not the entrance zone", function()
        local f = { known = true, objectives = { { kind = "monster", name = "Boss", zones = { [1581] = true } } },
            turnin = { zones = { [40] = true } } }
        local zones = R.Resolve({ complete = 0, objectives = { { text = "Boss slain: 0/1", type = "monster" } } }, f, rules)
        assert.truthy(zones[1581])
        assert.is_nil(zones[40])
    end)
end)
