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
-- People: alts belong to their player
-- Each character can name its main: player.main = "Halsin Pierog" (shared as
-- "M", see Sharing.lua). The main and its alts are one person. Evenings
-- belong to the person and are kept on the main; level, class, dungeons,
-- appointments and answers stay with each character. Everyone counts once.
-- Which characters belong together is by account (your own computer knows
-- yours, see Group), never by name: two players can share a surname.
---------------------------------------------------------------------------

-- The name of the person a character belongs to: its main, or the character
-- itself. Only a main in the guild that is its own main counts: no chains, so a
-- made-up or broken record can't send a whole account somewhere else.
function Planner.MainOf(players, name)
    local player = players[name]
    local main = player and player.main
    if not main or main == name then
        return name
    end
    local mainPlayer = players[main]
    if mainPlayer and Planner.InGuild(mainPlayer) and (mainPlayer.main == nil or mainPlayer.main == main) then
        return main
    end
    return name
end

-- True for a character that stands for its person: a main, or a character without one.
function Planner.IsMain(players, name)
    return Planner.MainOf(players, name) == name
end

-- The alts of a person in the guild, A to Z (not the main itself).
function Planner.AltsOf(players, main)
    local alts = {}
    for name, player in pairs(players) do
        if name ~= main and Planner.InGuild(player) and Planner.MainOf(players, name) == main then
            table.insert(alts, name)
        end
    end
    return SortNames(alts)
end

-- The player list: one row per person, A to Z, each followed by their alts:
--   { { name = "Anna" }, { name = "Halsin" }, { name = "Sacredo", alt = true }, ... }
function Planner.PeopleRows(players)
    local rows = {}
    for _, name in ipairs(Planner.SortedNames(players)) do
        if Planner.IsMain(players, name) then
            table.insert(rows, { name = name })
            for _, alt in ipairs(Planner.AltsOf(players, name)) do
                table.insert(rows, { name = alt, alt = true })
            end
        end
    end
    return rows
end

-- The people (mains) who come, from a set of characters who come: { Sacredo = true } -> { Halsin = true }.
local function PeopleIn(players, characters)
    local people = {}
    for name in pairs(characters or {}) do
        people[Planner.MainOf(players, name)] = true
    end
    return people
end

-- True when two lists of keys and values hold the same (nil counts as empty).
local function Same(a, b)
    a, b = a or {}, b or {}
    for key, value in pairs(a) do
        if b[key] ~= value then return false end
    end
    for key, value in pairs(b) do
        if a[key] ~= value then return false end
    end
    return true
end

local function Copy(list)
    if not list then return nil end
    local copy = {}
    for key, value in pairs(list) do copy[key] = value end
    return copy
end

-- Makes "main" the main of your characters ("yours": { [name] = true }, see
-- ns.YourCharacters) and moves their evenings to it: the usual week and the
-- dates join up (free on a date wins over "not this time"), and the alts keep
-- none. Characters not in the guild (or not in "players") are left alone. A
-- player with only one character needs no main: nothing changes then.
-- Returns what changed, to be shared, by name then kind (M main, T usual week, D dates):
--   { { name = "Halsin", kind = "M" }, { name = "Halsin", kind = "T" }, ... }
function Planner.Group(players, yours, main)
    local mainPlayer = players[main]
    if not (mainPlayer and Planner.InGuild(mainPlayer)) then
        return {}
    end
    local names = {}
    for name in pairs(yours) do
        if players[name] and Planner.InGuild(players[name]) then
            table.insert(names, name)
        end
    end
    SortNames(names)
    if #names == 1 and names[1] == main and players[main].main == nil then
        return {}   -- one character, never grouped: it is its own person, nothing to say
    end

    local before = {}
    for _, name in ipairs(names) do
        local player = players[name]
        before[name] = { main = player.main, slots = Copy(player.slots), days = Copy(player.days) }
    end
    mainPlayer.slots = mainPlayer.slots or {}
    for _, name in ipairs(names) do
        local player = players[name]
        player.main = main
        if name ~= main then
            for key, free in pairs(player.slots or {}) do
                if free then mainPlayer.slots[key] = true end
            end
            for key, free in pairs(player.days or {}) do
                mainPlayer.days = mainPlayer.days or {}
                if free or mainPlayer.days[key] == nil then
                    mainPlayer.days[key] = free
                end
            end
            player.slots = {}
            if player.days then player.days = {} end
        end
    end

    local changed = {}
    for _, name in ipairs(names) do
        local player, old = players[name], before[name]
        if player.main ~= old.main then table.insert(changed, { name = name, kind = "M" }) end
        if not Same(player.slots, old.slots) then table.insert(changed, { name = name, kind = "T" }) end
        if not Same(player.days, old.days) then table.insert(changed, { name = name, kind = "D" }) end
    end
    return changed
end

---------------------------------------------------------------------------
-- Old free times and dungeons
-- Someone who stopped playing months ago still has their week saved, and
-- everyone passes it on. So for Everyone, free times and dungeons count only
-- for KEEP after their player last changed them.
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

-- Everyone in the guild who is free at that time, A to Z: each person once, by
-- their main's name (see MainOf). With "now" (the realm's clock), old free
-- times don't count (see IsOld).
function Planner.FreePlayers(players, day, blockID, now)
    local names = {}
    for name, player in pairs(players) do
        if Planner.InGuild(player) and Planner.IsMain(players, name) and Planner.IsFree(player, day, blockID)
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
-- The next 7 days: free (or not) on a date
-- The usual week says when someone can mostly play. On top of it, a player
-- can say for one date: "free tonight", or "not this Thursday". Saved as
--   days = { ["1205:evening"] = true, ["1204:evening"] = false },  daysTime = 1796000000
-- by month and day ("1205" is 5 December) and time block. Without the year:
-- only the next 7 days count, and a record older than DAYS_VALID counts for
-- nothing, so 5 December of next year never mixes up with this one.
-- Dates are in your computer's time: date and time are the game's date()
-- and time(), passed in so this file stays free of game functions.
---------------------------------------------------------------------------

Planner.DAYS_VALID = 8 * 24 * 60 * 60   -- a day's exception is for the next 7 days at most

-- Today and the "count - 1" days after it:
--   { { key = "1204", weekday = 4, day = 4, month = 12, offset = 0 }, ... }
-- weekday: Monday = 1, like the grid; offset: days from today.
function Planner.NextDays(now, count, date, time)
    local today = date("*t", now)
    local days = {}
    for offset = 0, count - 1 do
        -- Noon: always on that date, whatever the clocks do. time() turns
        -- day 33 into the right day of the next month by itself.
        local noon = time({ year = today.year, month = today.month, day = today.day + offset, hour = 12 })
        local that = date("*t", noon)
        table.insert(days, { key = string.format("%02d%02d", that.month, that.day), weekday = (that.wday + 5) % 7 + 1,
                             day = that.day, month = that.month, offset = offset })
    end
    return days
end

-- The date of the time "when", like NextDays gives it (offset: days from "now").
-- Also for dates further ahead, like an appointment in 10 days.
function Planner.DayAt(when, now, date, time)
    local that, today = date("*t", when), date("*t", now)
    -- Days between the two dates: compare their noons, rounded (a summer time
    -- change makes one day 23 or 25 hours long).
    local noonThen = time({ year = that.year, month = that.month, day = that.day, hour = 12 })
    local noonToday = time({ year = today.year, month = today.month, day = today.day, hour = 12 })
    return { key = string.format("%02d%02d", that.month, that.day), weekday = (that.wday + 5) % 7 + 1,
             day = that.day, month = that.month, offset = math.floor((noonThen - noonToday) / 86400 + 0.5) }
end

-- The id of the time block a time of day falls in: the last block that has
-- begun by then ("blocks" in order, each with the hour it starts). nil before
-- the first one, like in the morning.
function Planner.BlockAt(hour, minute, blocks)
    local found = nil
    for _, block in ipairs(blocks) do
        if hour * 60 + minute >= block.hour * 60 then
            found = block.id
        end
    end
    return found
end

-- The appointments by the date and time block they fall in, and who comes:
--   { ["1215:evening"] = { appointments = { ... }, coming = { ["Halsin Pierog"] = true } } }
-- "upcoming": as Appointments.Upcoming lists them (guild members only). One
-- before the first block of its day counts for the first: a run at 19:00 is
-- that evening's. Who comes: whoever answered tank, healer or damage, and the
-- planner, unless they answered maybe or no themselves.
function Planner.PlannedOn(upcoming, blocks, date)
    local planned = {}
    for _, appointment in ipairs(upcoming) do
        local clock = date("*t", appointment.start)
        local blockID = Planner.BlockAt(clock.hour, clock.min, blocks) or blocks[1].id
        local key = string.format("%02d%02d", clock.month, clock.day) .. ":" .. blockID
        planned[key] = planned[key] or { appointments = {}, coming = {} }
        local entry = planned[key]
        table.insert(entry.appointments, appointment)
        local answers = appointment.answers
        entry.coming[appointment.organizer] = true
        for _, answer in ipairs({ "M", "N" }) do
            for _, name in ipairs(answers[answer]) do
                if name == appointment.organizer then
                    entry.coming[name] = nil
                end
            end
        end
        for _, answer in ipairs({ "T", "H", "D" }) do
            for _, name in ipairs(answers[answer]) do
                entry.coming[name] = true
            end
        end
    end
    return planned
end

-- The player's exception for that date and time block: true (free), false
-- (not this time), or nil (none: the usual week counts). With "now", a
-- record older than DAYS_VALID has none.
function Planner.DayException(player, day, blockID, now)
    if not player.days or (now and player.daysTime and now - player.daysTime > Planner.DAYS_VALID) then
        return nil
    end
    return player.days[day.key .. ":" .. blockID]
end

-- Is the player free on that date (from NextDays) at that time? Their
-- exception for the date if there is one, else their usual week. With
-- "now", an old usual week doesn't count (see IsOld).
function Planner.IsFreeOn(player, day, blockID, now)
    local exception = Planner.DayException(player, day, blockID, now)
    if exception ~= nil then
        return exception
    end
    return Planner.IsFree(player, day.weekday, blockID) and not Planner.IsOld(player.slotsTime, now)
end

-- Free <-> not free, on that date only. When that's what the usual week says
-- anyway, the exception goes. Returns the new state.
function Planner.ToggleDay(player, day, blockID)
    player.days = player.days or {}
    local free = not Planner.IsFreeOn(player, day, blockID)
    if free == Planner.IsFree(player, day.weekday, blockID) then
        player.days[day.key .. ":" .. blockID] = nil
    else
        player.days[day.key .. ":" .. blockID] = free
    end
    return free
end

-- Drops the player's free times (usual week and dates) in time blocks that
-- aren't in "blocks" any more: when the grid changes, old entries would count
-- nowhere and only make messages longer. Returns two booleans: whether any
-- usual-week times, and any dates, were dropped.
function Planner.DropOtherBlocks(player, blocks)
    local known = {}
    for _, block in ipairs(blocks) do
        known[block.id] = true
    end
    local function Drop(list)
        local dropped = false
        for key in pairs(list or {}) do
            if not known[key:match(":(.+)$")] then
                list[key] = nil   -- clearing fields while walking them is fine in Lua
                dropped = true
            end
        end
        return dropped
    end
    return Drop(player.slots), Drop(player.days)
end

-- Drops the player's exceptions for dates that aren't among "days" (the
-- next 7 days) any more; with "now", all of them when they're too old to
-- count (see DayException). Returns true if any were dropped.
function Planner.KeepDays(player, days, now)
    if now and player.daysTime and now - player.daysTime > Planner.DAYS_VALID and next(player.days or {}) then
        player.days = {}
        return true
    end
    local coming = {}
    for _, day in ipairs(days) do
        coming[day.key] = true
    end
    local dropped = false
    for key in pairs(player.days or {}) do
        if not coming[key:match("^(%d+):")] then
            player.days[key] = nil   -- clearing fields while walking them is fine in Lua
            dropped = true
        end
    end
    return dropped
end

-- Everyone in the guild who is free on that date at that time, A to Z: each
-- person once, by their main's name. Who comes to the appointments then counts
-- as free, too, with any of their characters: "planned" from PlannedOn (optional).
function Planner.FreeOn(players, day, blockID, now, planned)
    local then_ = planned and planned[day.key .. ":" .. blockID]
    local coming = PeopleIn(players, then_ and then_.coming)
    local names = {}
    for name, player in pairs(players) do
        if Planner.InGuild(player) and Planner.IsMain(players, name)
            and (coming[name] or Planner.IsFreeOn(player, day, blockID, now)) then
            table.insert(names, name)
        end
    end
    return SortNames(names)
end

-- Like BestSlots, for dates: { { day = <from NextDays>, blockID = "late", names = { ... } }, ... },
-- the most free players first, then by date and time of day.
function Planner.BestDays(players, days, blocks, now, planned)
    local slots, order = {}, {}
    for _, day in ipairs(days) do
        for _, block in ipairs(blocks) do
            local names = Planner.FreeOn(players, day, block.id, now, planned)
            if #names > 0 then
                local slot = { day = day, blockID = block.id, names = names }
                table.insert(slots, slot)
                order[slot] = #slots
            end
        end
    end
    table.sort(slots, function(a, b)
        if #a.names ~= #b.names then
            return #a.names > #b.names
        end
        return order[a] < order[b]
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

-- Which dungeons the given people want to do, the most-wanted first:
--   { { dungeon = <a dungeon>, names = { "Anna", "Ben" } }, ... }
-- Only the people named in "names" (mains, see MainOf) count, each once: with
-- any of their characters that ticked the dungeon and whose level fits it.
-- Someone who ticked Deadmines at 18 and is 40 now won't come with that one.
-- With "now" (the realm's clock), old dungeon lists don't count (see IsOld).
-- Dungeons nobody wants are left out.
function Planner.RankDungeons(players, names, dungeons, now)
    local function Wants(player, dungeon)
        return Planner.Needs(player, dungeon.id) and Planner.LevelFits(player.level, dungeon)
            and not Planner.IsOld(player.needsTime, now)
    end
    local ranked = {}
    for _, dungeon in ipairs(dungeons) do
        local needers = {}
        for _, name in ipairs(names) do
            local player = players[name]
            local wants = player and Wants(player, dungeon)
            for _, alt in ipairs(player and Planner.AltsOf(players, name) or {}) do
                wants = wants or Wants(players[alt], dungeon)
            end
            if wants then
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

-- Does the dungeon fit that level now, or within 2 levels? Your own list of
-- what you want to do offers these: you can tick one you'll get to soon.
-- (Counting for Everyone still waits until it fits: LevelFits.)
function Planner.LevelSoon(level, dungeon)
    return Planner.LevelFits(level, dungeon) or (level ~= nil and Planner.LevelFits(level + 2, dungeon)
        and (dungeon.minLevel or 0) > level)
end

if ns then
    ns.Planner = Planner
end
return Planner
