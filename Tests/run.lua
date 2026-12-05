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

local Planner = dofile(folder .. "Planner.lua")
local Professions = dofile(folder .. "Professions.lua")
local Sharing = dofile(folder .. "Sharing.lua")
local RunTests = dofile(folder .. "Tests/Harness.lua")

local _, failed = RunTests({
    { Planner, dofile(folder .. "Tests/PlannerTests.lua") },
    { Professions, dofile(folder .. "Tests/ProfessionsTests.lua") },
    { Sharing, dofile(folder .. "Tests/SharingTests.lua") },
}, print)
os.exit(failed == 0 and 0 or 1)
