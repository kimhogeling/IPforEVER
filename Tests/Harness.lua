-- Tests/Harness.lua
-- A tiny test runner. It works in the game (/gdp test) and outside it
-- (lua Tests/run.lua), because it only uses plain Lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

-- True if two values are the same, looking inside tables too.
local function DeepEqual(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for key, value in pairs(a) do
        if not DeepEqual(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

-- Turns a value into readable text for failure messages, e.g. {[1]="Anna"}.
local function Show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    if type(value) ~= "table" then
        return tostring(value)
    end
    local keys = {}
    for key in pairs(value) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, key in ipairs(keys) do
        table.insert(parts, "[" .. Show(key) .. "]=" .. Show(value[key]))
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

-- Runs the tests of every suite, and reports with print.
-- A suite is the thing to test and the function that sets up its tests:
--   RunTests({ { Planner, DefinePlannerTests }, { Professions, DefineProfessionsTests } }, print)
-- Returns how many passed and how many failed.
local function RunTests(suites, print)
    local tests = {}

    local function test(name, fn)
        table.insert(tests, { name = name, fn = fn })
    end

    local function expect(actual, expected)
        if not DeepEqual(actual, expected) then
            -- Level 2: the error points at the test's line, not at this one.
            error("expected " .. Show(expected) .. ", got " .. Show(actual), 2)
        end
    end

    for _, suite in ipairs(suites) do
        local subject, DefineTests = suite[1], suite[2]
        DefineTests(subject, test, expect)
    end

    local passed, failed = 0, 0
    for _, t in ipairs(tests) do
        local ok, err = pcall(t.fn)
        if ok then
            passed = passed + 1
        else
            failed = failed + 1
            print("FAIL " .. t.name .. ": " .. tostring(err))
        end
    end
    print(passed .. " tests passed, " .. failed .. " failed.")
    return passed, failed
end

if ns then
    ns.RunTests = RunTests
end
return RunTests
