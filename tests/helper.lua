-- tests/helper.lua
-- Loads Zonebound's pure modules into a fresh namespace, the way the game would
-- (each file gets (addonName, ns) as its varargs). No WoW API exists here.
local helper = {}

local PURE = {
    "Core/Init.lua", "Core/ZoneResolver.lua", "Core/ZoneMemory.lua", "Core/Tracking.lua",
    "Core/Clicks.lua", "UI/Styles.lua",
}

function helper.load()
    local ns = {}
    for _, path in ipairs(PURE) do
        local chunk = assert(loadfile(path))
        chunk("Zonebound", ns)
    end
    return ns
end

function helper.set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

function helper.keys(s)
    local out = {}
    for k, v in pairs(s) do if v then out[#out + 1] = k end end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    return out
end

return helper
