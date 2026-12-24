-- Core/ZoneMemory.lua
-- PURE: no WoW API. Per-zone memory of which quests the player keeps tracked.
--
-- mem = { [zoneKey] = { tracked = {qid=true}, seen = {qid=true}, at = time } }
--
-- Rules (Austin's spec, section 4):
--  1. First visit (no record): track every quest that belongs to the zone.
--  2. Leaving: save what was tracked there, plus a snapshot of every quest in the log.
--  3. Returning: the saved set, plus quests that belong to the zone and didn't last time (new
--     to the log, or their objectives/turn-in moved here since). Quests untracked by hand stay
--     untracked.
--  4. Quests no longer in the log drop out of every record.
--  5. Entering a zone untracks quests that don't belong to it, except pinned ones.
--  6. Manual track/untrack while in a zone updates its record immediately.
--  7. Reset one zone or all zones.

local _, ns = ...

local M = {}
ns.ZoneMemory = M

local function copySet(s)
    local out = {}
    for k, v in pairs(s or {}) do if v then out[k] = true end end
    return out
end

-- The set to track on entering `key`.
-- ctx = { belongs = {qid=true}, log = {qid=true}, pinned = {qid=true} }
function M.Desired(mem, key, ctx)
    local belongs, log, pinned = ctx.belongs or {}, ctx.log or {}, ctx.pinned or {}
    local rec = mem[key]
    local out = {}
    if not rec then
        for q in pairs(belongs) do if log[q] then out[q] = true end end
    else
        -- Saved set, minus quests that no longer belong here (rule 5 applies on every entry).
        for q in pairs(rec.tracked or {}) do
            if log[q] and belongs[q] then out[q] = true end
        end
        -- New here since the last visit (new to the log, or it didn't belong here then: a quest
        -- picked up here that is now ready to hand in here), unless untracked here by hand.
        -- Records saved before `belonged` existed: what was tracked stands in for it.
        local before = rec.belonged or rec.tracked or {}
        for q in pairs(belongs) do
            local new = not (rec.seen and rec.seen[q]) or not before[q]
            if log[q] and new and not (rec.untracked and rec.untracked[q]) then
                out[q] = true
            end
        end
    end
    for q in pairs(pinned) do
        if log[q] then out[q] = true end
    end
    return out
end

-- Save the record for `key` (on leaving, and after every manual change).
-- Pinned quests that don't belong to the zone are not saved: the pin carries them.
function M.Save(mem, key, tracked, log, now, belongs, pinned)
    local saved = {}
    for q in pairs(tracked or {}) do
        if (log or {})[q] and not ((pinned or {})[q] and not (belongs or {})[q]) then saved[q] = true end
    end
    local old = mem[key]
    mem[key] = { tracked = saved, seen = copySet(log), belonged = copySet(belongs), at = now,
        untracked = old and old.untracked or {}, manual = old and old.manual or {} }
    return mem[key]
end

-- Manual track (on = true) or untrack while in `key`. Creates the record when missing.
function M.SetTracked(mem, key, questID, on, log, now)
    local rec = mem[key]
    if not rec then
        rec = { tracked = {}, seen = copySet(log), at = now }
        mem[key] = rec
    end
    rec.tracked = rec.tracked or {}
    rec.seen = rec.seen or {}
    rec.untracked = rec.untracked or {}
    rec.tracked[questID] = on and true or nil
    rec.untracked[questID] = (not on) and true or nil
    rec.manual = rec.manual or {}
    rec.manual[questID] = on and true or nil -- tracked by hand here: kept while you stay
    rec.seen[questID] = true
    rec.at = now or rec.at
    return rec
end

-- Drop quests that left the log (turned in, abandoned) from every record.
function M.Prune(mem, log)
    for _, rec in pairs(mem) do
        for q in pairs(rec.tracked or {}) do
            if not log[q] then rec.tracked[q] = nil end
        end
        for q in pairs(rec.seen or {}) do
            if not log[q] then rec.seen[q] = nil end
        end
        for q in pairs(rec.untracked or {}) do
            if not log[q] then rec.untracked[q] = nil end
        end
        for q in pairs(rec.manual or {}) do
            if not log[q] then rec.manual[q] = nil end
        end
        for q in pairs(rec.belonged or {}) do
            if not log[q] then rec.belonged[q] = nil end
        end
    end
end

-- While staying in a zone: what should be tracked after the log or quest progress changed.
-- Keeps tracked quests that still belong (or are pinned), adds quests that newly belong here
-- (accepted here, or whose objectives/turn-in moved here) unless untracked here by hand.
-- ctx = { belongs, prevBelongs, tracked, log, pinned }
function M.Reconcile(mem, key, ctx)
    local rec = mem[key] or {}
    local belongs, prev, log, pinned = ctx.belongs or {}, ctx.prevBelongs or {}, ctx.log or {}, ctx.pinned or {}
    local out = {}
    for q in pairs(ctx.tracked or {}) do
        if log[q] and (belongs[q] or pinned[q] or (rec.manual and rec.manual[q])) then out[q] = true end
    end
    for q in pairs(belongs) do
        if log[q] and not prev[q] and not (rec.untracked and rec.untracked[q]) then out[q] = true end
    end
    for q in pairs(pinned) do
        if log[q] then out[q] = true end
    end
    return out
end

-- Hand-tracked extras only last while you stay: entering a zone applies rule 5 again.
function M.ClearManual(mem, key)
    if mem[key] then mem[key].manual = {} end
end

function M.Reset(mem, key)
    mem[key] = nil
end

function M.ResetAll(mem)
    for k in pairs(mem) do mem[k] = nil end
end

-- What to change to get from the current watches to the desired set:
-- toWatch, toUnwatch (lists, sorted for stable order).
function M.Diff(current, desired)
    local add, remove = {}, {}
    for q in pairs(desired) do if not current[q] then add[#add + 1] = q end end
    for q in pairs(current) do if not desired[q] then remove[#remove + 1] = q end end
    table.sort(add)
    table.sort(remove)
    return add, remove
end
