-- tests/busted_shim.lua
-- A tiny busted-compatible runner for machines without busted (Windows without a C
-- compiler). Supports what Zonebound's specs use: describe, it, before_each, and
-- assert.are.same / equal, assert.is_true / is_false / is_nil / truthy / falsy.
-- CI runs the same specs with real busted.
--   luajit tests/busted_shim.lua            (from the repo root)

package.path = "./?.lua;./tests/?.lua;" .. package.path

local function deepEqual(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not deepEqual(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function show(v, depth)
    depth = depth or 0
    if type(v) ~= "table" or depth > 3 then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k], depth + 1) end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function fail(msg) error(msg, 3) end

local A = {}
A.same = function(expected, actual)
    if not deepEqual(expected, actual) then fail("expected " .. show(expected) .. "\n     got " .. show(actual)) end
end
A.equal = function(expected, actual)
    if expected ~= actual then fail("expected " .. show(expected) .. ", got " .. show(actual)) end
end
A.equals = A.equal
A.is_true = function(v) if v ~= true then fail("expected true, got " .. show(v)) end end
A.is_false = function(v) if v ~= false then fail("expected false, got " .. show(v)) end end
A.is_nil = function(v) if v ~= nil then fail("expected nil, got " .. show(v)) end end
A.truthy = function(v) if not v then fail("expected truthy, got " .. show(v)) end end
A.falsy = function(v) if v then fail("expected falsy, got " .. show(v)) end end
A.are = A
A.is = A
setmetatable(A, { __call = function(_, v, msg) if not v then fail(msg or "assertion failed") end return v end })
rawset(_G, "assert", A)

local stack, befores, results = {}, {}, { pass = 0, fail = 0, errors = {} }

rawset(_G, "describe", function(name, fn)
    stack[#stack + 1] = name
    befores[#stack] = befores[#stack] or {}
    fn()
    befores[#stack] = nil
    stack[#stack] = nil
end)

rawset(_G, "before_each", function(fn)
    table.insert(befores[#stack], fn)
end)

rawset(_G, "it", function(name, fn)
    local ok, err = pcall(function()
        for i = 1, #stack do for _, b in ipairs(befores[i] or {}) do b() end end
        fn()
    end)
    local full = table.concat(stack, " > ") .. " > " .. name
    if ok then
        results.pass = results.pass + 1
    else
        results.fail = results.fail + 1
        results.errors[#results.errors + 1] = full .. "\n   " .. tostring(err)
    end
end)

local specs = {}
local p = io.popen(package.config:sub(1, 1) == "\\" and 'dir /b tests\\*_spec.lua' or 'ls tests/*_spec.lua')
for line in p:lines() do
    line = line:gsub("\r", "")
    if not line:find("/") and not line:find("\\") then line = "tests/" .. line end
    specs[#specs + 1] = line
end
p:close()
table.sort(specs)
for _, spec in ipairs(specs) do
    local chunk, err = loadfile(spec)
    if not chunk then
        results.fail = results.fail + 1
        results.errors[#results.errors + 1] = spec .. ": " .. tostring(err)
    else
        stack = { spec:match("([^/\\]+)$") }
        befores = { {} }
        chunk()
    end
end

for _, e in ipairs(results.errors) do print("FAIL " .. e) end
print(string.format("%d passed, %d failed (%d spec files)", results.pass, results.fail, #specs))
os.exit(results.fail == 0 and 0 or 1)
