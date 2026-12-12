-- Tests/run.lua
-- Runs all the addon's tests outside the game. Needs Lua installed on your Mac.
--
--     lua "/Applications/World of Warcraft/_forever_/Interface/AddOns/IPforEVER/Tests/run.lua"
--
-- This file is not in the .toc, so the game never loads it.

-- The addon folder, worked out from where this file is.
local script = (arg and arg[0]) or ""
local folder = script:match("^(.*)Tests[/\\]run%.lua$")
if not folder then
    folder = (script == "run.lua") and "../" or ""   -- started from inside Tests/
end

local Locale = dofile(folder .. "Locale.lua")
local Planner = dofile(folder .. "Planner.lua")
local Professions = dofile(folder .. "Professions.lua")
local Sharing = dofile(folder .. "Sharing.lua")
local Wishes = dofile(folder .. "Wishes.lua")
local Appointments = dofile(folder .. "Appointments.lua")
local RunTests = dofile(folder .. "Tests/Harness.lua")

-- Every text the addon shows: each L["..."] in the files the .toc loads
-- (not the libraries or the tests). Tests/LocaleTests.lua checks that each
-- one has a German translation. The game can't read files, so /ip test skips that.
local function TextsInCode()
    local keys, seen = {}, {}
    for line in io.lines(folder .. "IPforEVER.toc") do
        if line:match("%.lua$") and not line:match("^Libs/") and not line:match("^Tests/") then
            local file = assert(io.open(folder .. line))
            local code = file:read("*a")
            file:close()
            for key in code:gmatch('L%["(.-)"%]') do
                if not seen[key] then
                    seen[key] = true
                    table.insert(keys, key)
                end
            end
        end
    end
    return keys
end

local _, failed = RunTests({
    { { Locale = Locale, codeKeys = TextsInCode() }, dofile(folder .. "Tests/LocaleTests.lua") },
    { Planner, dofile(folder .. "Tests/PlannerTests.lua") },
    { Professions, dofile(folder .. "Tests/ProfessionsTests.lua") },
    { Sharing, dofile(folder .. "Tests/SharingTests.lua") },
    { Wishes, dofile(folder .. "Tests/WishesTests.lua") },
    { Appointments, dofile(folder .. "Tests/AppointmentsTests.lua") },
}, print)
os.exit(failed == 0 and 0 or 1)
