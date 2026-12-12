-- Planner.lua
-- The planner's thinking: who is free when, which dungeons people still need,
-- and what fits best. There are no windows and no game functions in here, so
-- Tests/PlannerTests.lua can check all of it, in the game (/ip test) or
-- outside it (Tests/run.lua).
--
-- A player, as saved in IPforEVERDB.players["Name"]:
--   {
--     class = "PRIEST", level = 24,
--     inGuild = true,                     -- false once they are no longer in the roster
--     slots = { ["4:evening"] = true },   -- usually free on Thursday evenings
--     needs = { [799] = true },           -- still needs Deadmines (Group Finder ID 799)
--     slotsTime = 1796000000,             -- when they entered slots themselves, and needs:
--     needsTime = 1796000000,             --   shared then (see Sharing.lua); nil: entered by hand
--   }

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Planner = {}

-- Sorts a list of names A to Z, ignoring upper and lower case.
local function SortNames(names)
    table.sort(names, function(a, b)
        local lowerA, lowerB = a:lower(), b:lower()
        if lowerA ~= lowerB then
            return lowerA < lowerB
        end
        return a < b
    end)
    return names
end

-- Is this player in the guild roster you saw last? Players who left (or who
-- belong to another character's guild) are kept, but hidden and not counted.
function Planner.InGuild(player)
    return player.inGuild ~= false
end

---------------------------------------------------------------------------
-- Old free times and dungeons
-- Someone who stopped playing months ago still has their week saved, and
-- everyone passes it on. So for Everyone, free times and dungeons count only
-- for KEEP after their player last changed them (like wishes, see Wishes.lua).
---------------------------------------------------------------------------

Planner.KEEP = 30 * 24 * 60 * 60   -- 30 days, in seconds

-- True for a record shared (at "time") more than KEEP before "now", the
-- realm's clock. No time (not shared yet) or no clock: not old.
function Planner.IsOld(time, now)
    return time ~= nil and now ~= nil and now - time > Planner.KEEP
end

-- True when a player's free times or dungeons stopped counting because they're
-- old: time to look over them again. Nothing entered means nothing stopped counting.
function Planner.NeedsReview(player, now)
    local oldSlots = next(player.slots or {}) ~= nil and Planner.IsOld(player.slotsTime, now)
    local oldNeeds = next(player.needs or {}) ~= nil and Planner.IsOld(player.needsTime, now)
    return oldSlots or oldNeeds
end

---------------------------------------------------------------------------
-- When players are free
---------------------------------------------------------------------------

-- A time slot's name in the saved data: day 1-7 (Monday = 1) and a time block id.
function Planner.SlotKey(day, blockID)
    return day .. ":" .. blockID
end

function Planner.IsFree(player, day, blockID)
    return player.slots[Planner.SlotKey(day, blockID)] == true
end

-- Free <-> not free. Returns the new state.
function Planner.ToggleSlot(player, day, blockID)
    local key = Planner.SlotKey(day, blockID)
    if player.slots[key] then
        player.slots[key] = nil   -- nil, not false: the entry disappears from the saved file
    else
        player.slots[key] = true
    end
    return player.slots[key] == true
end

-- The names of everyone in the guild who is free at that time, A to Z.
-- With "now" (the realm's clock), old free times don't count (see IsOld).
function Planner.FreePlayers(players, day, blockID, now)
    local names = {}
    for name, player in pairs(players) do
        if Planner.InGuild(player) and Planner.IsFree(player, day, blockID)
            and not Planner.IsOld(player.slotsTime, now) then
            table.insert(names, name)
        end
    end
    return SortNames(names)
end

-- Every time at least one player is free, the busiest times first:
--   { { day = 4, blockID = "evening", names = { "Anna", "Ben" } }, ... }
-- Times with the same number of players stay in week order.
-- With "now", old free times don't count (see FreePlayers).
function Planner.BestSlots(players, numDays, blocks, now)
    local slots = {}
    local weekOrder = {}
    for day = 1, numDays do
        for _, block in ipairs(blocks) do
            local names = Planner.FreePlayers(players, day, block.id, now)
            if #names > 0 then
                local slot = { day = day, blockID = block.id, names = names }
                table.insert(slots, slot)
                weekOrder[slot] = #slots
            end
        end
    end
    table.sort(slots, function(a, b)
        if #a.names ~= #b.names then
            return #a.names > #b.names
        end
        return weekOrder[a] < weekOrder[b]
    end)
    return slots
end

---------------------------------------------------------------------------
-- Dungeons players still need
---------------------------------------------------------------------------

function Planner.Needs(player, dungeonID)
    return player.needs[dungeonID] == true
end

-- Needed <-> not needed. Returns the new state.
function Planner.ToggleNeed(player, dungeonID)
    if player.needs[dungeonID] then
        player.needs[dungeonID] = nil
    else
        player.needs[dungeonID] = true
    end
    return player.needs[dungeonID] == true
end

-- Which dungeons the given players still need, the most-needed first:
--   { { dungeon = <a dungeon>, names = { "Anna", "Ben" } }, ... }
-- Only the players named in "names" count, and only while their level fits
-- the dungeon: someone who ticked Deadmines at 18 and is 40 now won't come.
-- With "now" (the realm's clock), old dungeon lists don't count (see IsOld).
-- Dungeons nobody needs are left out.
function Planner.RankDungeons(players, names, dungeons, now)
    local ranked = {}
    for _, dungeon in ipairs(dungeons) do
        local needers = {}
        for _, name in ipairs(names) do
            local player = players[name]
            if player and Planner.Needs(player, dungeon.id) and Planner.LevelFits(player.level, dungeon)
                and not Planner.IsOld(player.needsTime, now) then
                table.insert(needers, name)
            end
        end
        if #needers > 0 then
            table.insert(ranked, { dungeon = dungeon, names = needers })
        end
    end
    table.sort(ranked, function(a, b)
        if #a.names ~= #b.names then
            return #a.names > #b.names
        end
        if a.dungeon.minLevel ~= b.dungeon.minLevel then
            return a.dungeon.minLevel < b.dungeon.minLevel
        end
        return a.dungeon.name < b.dungeon.name
    end)
    return ranked
end

---------------------------------------------------------------------------
-- Players from the guild roster
---------------------------------------------------------------------------

-- Adds guild members we haven't seen yet, and updates the class and level
-- of the ones we have. What you entered for them is kept. Players missing
-- from the roster are kept too, so nothing you typed in gets lost, but they
-- are marked as gone (inGuild = false) until they show up again.
--   roster: { { name = "Anna-Realm", class = "PRIEST", level = 24 }, ... }
function Planner.MergeRoster(players, roster)
    if #roster == 0 then
        return   -- an empty roster means "not loaded yet", not "everyone left"
    end
    for _, player in pairs(players) do
        player.inGuild = false
    end
    for _, member in ipairs(roster) do
        local player = players[member.name]
        if not player then
            player = { slots = {}, needs = {} }
            players[member.name] = player
        end
        player.class = member.class
        player.level = member.level
        player.inGuild = true
    end
end

-- True if a roster name belongs to someone with this first name:
-- "Halsin Pierog" (WoW Forever's surnames), "Halsin-Realm", or just "Halsin".
local function HasFirstName(rosterName, firstName)
    if rosterName == firstName then
        return true
    end
    local start = rosterName:sub(1, #firstName + 1)
    return start == firstName .. " " or start == firstName .. "-"
end

-- Which name in the roster is you, or nil. The game calls you by your first
-- name only ("Halsin"), but on WoW Forever the roster has your surname too
-- ("Halsin Pierog"), and several characters can share a first name. So:
--   1. by your character's ID (guid), if the roster has IDs;
--   2. if not, an online member with your first name, level and class.
--   roster: { { name = "Halsin Pierog", level = 16, class = "DRUID", online = true, guid = "Player-93-0A" }, ... }
--   me:     { name = "Halsin", level = 16, class = "DRUID", guid = "Player-93-0A" }
function Planner.OwnName(roster, me)
    for _, member in ipairs(roster) do
        if me.guid and member.guid == me.guid then
            return member.name
        end
    end
    if not me.name then
        return nil
    end
    for _, member in ipairs(roster) do
        if not member.guid and member.online and HasFirstName(member.name, me.name)
            and member.level == me.level and member.class == me.class then
            return member.name
        end
    end
    return nil
end

-- The names of everyone in the guild, A to Z.
function Planner.SortedNames(players)
    local names = {}
    for name, player in pairs(players) do
        if Planner.InGuild(player) then
            table.insert(names, name)
        end
    end
    return SortNames(names)
end

---------------------------------------------------------------------------
-- The dungeon list from the Group Finder
---------------------------------------------------------------------------

-- Turns Group Finder activity IDs into our dungeon list, lowest level first:
--   { { id = 799, name = "Deadmines", minLevel = 17, maxLevel = 24 }, ... }
-- getInfo(id) returns the Group Finder's info about one activity, or nil.
function Planner.BuildDungeonList(activityIDs, getInfo)
    local list = {}
    local seen = {}
    for _, id in ipairs(activityIDs or {}) do
        if not seen[id] then
            seen[id] = true
            local info = getInfo(id)
            if info then
                -- The short name when there is one ("Scarlet Library"), else the full one.
                local name = info.shortName
                if not name or name == "" then
                    name = info.fullName
                end
                if name and name ~= "" then
                    table.insert(list, {
                        id = id,
                        name = name,
                        minLevel = info.minLevelSuggestion or 0,
                        maxLevel = info.maxLevelSuggestion or 0,
                    })
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.minLevel ~= b.minLevel then
            return a.minLevel < b.minLevel
        end
        return a.name < b.name
    end)
    return list
end

-- "17-24", "60", "55+" (no upper limit), or "" (no levels known).
function Planner.LevelRangeText(dungeon)
    local minLevel, maxLevel = dungeon.minLevel or 0, dungeon.maxLevel or 0
    if minLevel == 0 and maxLevel == 0 then
        return ""
    end
    if maxLevel == 0 then
        return minLevel .. "+"
    end
    if minLevel == maxLevel then
        return tostring(minLevel)
    end
    return minLevel .. "-" .. maxLevel
end

-- Is this level inside the dungeon's range? 0 means "no limit" on that side.
-- An unknown level counts as fitting.
function Planner.LevelFits(level, dungeon)
    if not level then
        return true
    end
    local minLevel, maxLevel = dungeon.minLevel or 0, dungeon.maxLevel or 0
    if minLevel > 0 and level < minLevel then
        return false
    end
    if maxLevel > 0 and level > maxLevel then
        return false
    end
    return true
end

if ns then
    ns.Planner = Planner
end
return Planner
