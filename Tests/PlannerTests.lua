-- Tests/PlannerTests.lua
-- Tests for Planner.lua. Each test builds its own small example data,
-- calls a Planner function and checks the answer with expect(actual, expected).
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

-- The game has date() and time(); plain Lua has them as os.date and os.time.
local date = date or os.date
local time = time or os.time

local function DefineTests(Planner, test, expect)

    -- A player as the addon saves them. Tests only fill in what they need.
    local function NewPlayer(fields)
        fields = fields or {}
        return {
            class = fields.class or "WARRIOR",
            level = fields.level or 60,
            slots = fields.slots or {},
            needs = fields.needs or {},
            days = fields.days,
            main = fields.main,
            inGuild = fields.inGuild,
        }
    end

    local BLOCKS = { { id = "afternoon", hour = 14 }, { id = "evening", hour = 18 }, { id = "late", hour = 21 } }

    local DEADMINES = { id = 799, name = "Deadmines", minLevel = 17, maxLevel = 24 }
    local WAILING   = { id = 796, name = "Wailing Caverns", minLevel = 17, maxLevel = 24 }
    local STRAT     = { id = 816, name = "Stratholme", minLevel = 58, maxLevel = 60 }

    ---------------------------------------------------------------------------
    -- When players are free
    ---------------------------------------------------------------------------

    test("SlotKey joins day and time block", function()
        expect(Planner.SlotKey(4, "evening"), "4:evening")
    end)

    test("ToggleSlot marks a free time, and a second click clears it", function()
        local player = NewPlayer()
        expect(Planner.ToggleSlot(player, 4, "evening"), true)
        expect(Planner.IsFree(player, 4, "evening"), true)

        expect(Planner.ToggleSlot(player, 4, "evening"), false)
        expect(Planner.IsFree(player, 4, "evening"), false)
    end)

    test("A cleared time is removed, so the saved file stays small", function()
        local player = NewPlayer()
        Planner.ToggleSlot(player, 4, "evening")
        Planner.ToggleSlot(player, 4, "evening")
        expect(player.slots, {})
    end)

    test("FreePlayers lists who is free at a time, sorted by name", function()
        local players = {
            Zed  = NewPlayer({ slots = { ["4:evening"] = true } }),
            anna = NewPlayer({ slots = { ["4:evening"] = true, ["5:late"] = true } }),
            Ben  = NewPlayer({ slots = { ["5:late"] = true } }),
        }
        expect(Planner.FreePlayers(players, 4, "evening"), { "anna", "Zed" })
        expect(Planner.FreePlayers(players, 1, "afternoon"), {})
    end)

    test("BestSlots puts the times with the most free players first", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true, ["6:afternoon"] = true } }),
            Ben  = NewPlayer({ slots = { ["4:evening"] = true } }),
            Carl = NewPlayer({ slots = { ["4:evening"] = true, ["6:afternoon"] = true } }),
        }
        expect(Planner.BestSlots(players, 7, BLOCKS), {
            { day = 4, blockID = "evening",   names = { "Anna", "Ben", "Carl" } },
            { day = 6, blockID = "afternoon", names = { "Anna", "Carl" } },
        })
    end)

    test("BestSlots breaks ties by day, then by time of day", function()
        local players = {
            Anna = NewPlayer({ slots = { ["5:late"] = true, ["2:late"] = true, ["2:afternoon"] = true } }),
        }
        local best = Planner.BestSlots(players, 7, BLOCKS)
        expect(#best, 3)
        expect({ best[1].day, best[1].blockID }, { 2, "afternoon" })
        expect({ best[2].day, best[2].blockID }, { 2, "late" })
        expect({ best[3].day, best[3].blockID }, { 5, "late" })
    end)

    test("BestSlots is empty when nobody has entered a time", function()
        expect(Planner.BestSlots({ Anna = NewPlayer() }, 7, BLOCKS), {})
    end)

    ---------------------------------------------------------------------------
    -- Old free times and dungeons
    ---------------------------------------------------------------------------

    local NOW = 1796000000
    local DAY = 24 * 60 * 60

    test("IsOld: shared more than 30 days ago", function()
        expect(Planner.KEEP, 30 * DAY)
        expect(Planner.IsOld(NOW - 31 * DAY, NOW), true)
        expect(Planner.IsOld(NOW - 30 * DAY, NOW), false)
        expect(Planner.IsOld(NOW, NOW), false)
        expect(Planner.IsOld(nil, NOW), false)              -- not shared yet: nothing to age
        expect(Planner.IsOld(NOW - 31 * DAY, nil), false)   -- no clock given: everything counts
    end)

    test("FreePlayers leaves out free times nobody updated for 30 days", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true } }),
            Ben  = NewPlayer({ slots = { ["4:evening"] = true } }),
            Carl = NewPlayer({ slots = { ["4:evening"] = true } }),
        }
        players.Anna.slotsTime = NOW - 2 * DAY
        players.Ben.slotsTime = NOW - 45 * DAY   -- stopped playing in the summer
        expect(Planner.FreePlayers(players, 4, "evening", NOW), { "Anna", "Carl" })
        expect(Planner.FreePlayers(players, 4, "evening"), { "Anna", "Ben", "Carl" })
    end)

    test("BestSlots counts only free times that aren't old", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true } }),
            Ben  = NewPlayer({ slots = { ["4:evening"] = true, ["6:late"] = true } }),
        }
        players.Ben.slotsTime = NOW - 45 * DAY
        expect(Planner.BestSlots(players, 7, BLOCKS, NOW), {
            { day = 4, blockID = "evening", names = { "Anna" } },
        })
    end)

    test("RankDungeons leaves out dungeons ticked by players who didn't update them for 30 days", function()
        local players = {
            Anna = NewPlayer({ level = 20, needs = { [799] = true } }),
            Ben  = NewPlayer({ level = 20, needs = { [799] = true } }),
        }
        players.Ben.needsTime = NOW - 45 * DAY
        expect(Planner.RankDungeons(players, { "Anna", "Ben" }, { DEADMINES }, NOW), {
            { dungeon = DEADMINES, names = { "Anna" } },
        })
    end)

    test("NeedsReview: old free times or dungeons that would count if they were fresh", function()
        local player = NewPlayer({ slots = { ["4:evening"] = true }, needs = { [799] = true } })
        player.slotsTime, player.needsTime = NOW - DAY, NOW - DAY
        expect(Planner.NeedsReview(player, NOW), false)
        player.needsTime = NOW - 45 * DAY
        expect(Planner.NeedsReview(player, NOW), true)
        player.needs = {}   -- nothing ticked: nothing that stopped counting
        expect(Planner.NeedsReview(player, NOW), false)
        player.slotsTime = NOW - 45 * DAY
        expect(Planner.NeedsReview(player, NOW), true)
    end)

    ---------------------------------------------------------------------------
    -- The next 7 days: free (or not) on a date
    ---------------------------------------------------------------------------

    -- Thursday 4 December and Friday 5 December, as NextDays gives them.
    local THU = { key = "1204", weekday = 4, day = 4, month = 12, offset = 0 }
    local FRI = { key = "1205", weekday = 5, day = 5, month = 12, offset = 1 }

    test("NextDays: today and the days after it, with their date and weekday", function()
        local days = Planner.NextDays(NOW, 7, date, time)
        expect(#days, 7)
        local today = date("*t", NOW)
        expect({ days[1].day, days[1].month, days[1].offset }, { today.day, today.month, 0 })
        expect(days[1].key, string.format("%02d%02d", today.month, today.day))
        expect(days[1].weekday, (today.wday + 5) % 7 + 1)   -- Monday = 1, like the grid
        local inAWeek = date("*t", time({ year = today.year, month = today.month, day = today.day + 6, hour = 12 }))
        expect({ days[7].day, days[7].month, days[7].offset }, { inAWeek.day, inAWeek.month, 6 })
    end)

    test("LevelSoon: the dungeon fits now, or within 2 levels", function()
        expect({ Planner.LevelSoon(16, DEADMINES), Planner.LevelSoon(15, DEADMINES), Planner.LevelSoon(24, DEADMINES),
                 Planner.LevelSoon(25, DEADMINES), Planner.LevelSoon(nil, DEADMINES) }, { true, true, true, false, true })
        expect(Planner.LevelSoon(14, DEADMINES), false)
    end)

    test("DropOtherBlocks: away with free times in blocks that aren't there any more", function()
        local player = NewPlayer({ slots = { ["4:evening"] = true, ["4:late"] = true, ["6:afternoon"] = true },
                                   days = { ["1205:late"] = true, ["1205:evening"] = false } })
        local evening = { { id = "evening", hour = 20 } }
        expect({ Planner.DropOtherBlocks(player, evening) }, { true, true })
        expect({ player.slots, player.days }, { { ["4:evening"] = true }, { ["1205:evening"] = false } })
        expect({ Planner.DropOtherBlocks(player, evening) }, { false, false })
    end)

    test("DayAt: the date of a time, like NextDays has it, also further ahead", function()
        local days = Planner.NextDays(NOW, 7, date, time)
        local today = date("*t", NOW)
        local function At(ahead, hour)
            return time({ year = today.year, month = today.month, day = today.day + ahead, hour = hour, min = 30 })
        end
        expect(Planner.DayAt(At(3, 19), NOW, date, time), days[4])
        expect(Planner.DayAt(At(0, 23), NOW, date, time), days[1])
        expect(Planner.DayAt(At(10, 9), NOW, date, time).offset, 10)
    end)

    test("BlockAt: the time block a time of day falls in, or nil before the first", function()
        expect(Planner.BlockAt(14, 0, BLOCKS), "afternoon")
        expect(Planner.BlockAt(19, 30, BLOCKS), "evening")
        expect(Planner.BlockAt(23, 30, BLOCKS), "late")
        expect(Planner.BlockAt(9, 0, BLOCKS), nil)
    end)

    test("IsFreeOn: the usual week, unless that date says otherwise", function()
        local player = NewPlayer({ slots = { ["4:evening"] = true } })
        expect(Planner.IsFreeOn(player, THU, "evening"), true)    -- usually free on Thursdays
        expect(Planner.IsFreeOn(player, FRI, "evening"), false)
        player.days = { ["1204:evening"] = false, ["1205:evening"] = true }
        expect(Planner.IsFreeOn(player, THU, "evening"), false)   -- not this Thursday
        expect(Planner.IsFreeOn(player, FRI, "evening"), true)    -- but this Friday
    end)

    test("ToggleDay flips a date; back to the usual week, the exception goes", function()
        local player = NewPlayer({ slots = { ["4:evening"] = true } })
        expect(Planner.ToggleDay(player, THU, "evening"), false)
        expect(player.days, { ["1204:evening"] = false })
        expect(Planner.ToggleDay(player, THU, "evening"), true)
        expect(player.days, {})                                    -- like the usual week again
        expect(Planner.ToggleDay(player, FRI, "late"), true)
        expect(player.days, { ["1205:late"] = true })
    end)

    test("A date's exception counts for 8 days after it was shared, then the usual week does", function()
        local player = NewPlayer({ days = { ["1205:evening"] = true } })
        player.daysTime = NOW - 2 * DAY
        expect(Planner.IsFreeOn(player, FRI, "evening", NOW), true)
        player.daysTime = NOW - 9 * DAY   -- a year from now, 5 December mustn't still say free
        expect(Planner.IsFreeOn(player, FRI, "evening", NOW), false)
    end)

    test("IsFreeOn with a clock: old usual weeks don't count, fresh exceptions do", function()
        local player = NewPlayer({ slots = { ["4:evening"] = true, ["5:evening"] = true }, days = { ["1205:evening"] = true } })
        player.slotsTime, player.daysTime = NOW - 45 * DAY, NOW - DAY
        expect(Planner.IsFreeOn(player, THU, "evening", NOW), false)
        expect(Planner.IsFreeOn(player, FRI, "evening", NOW), true)
    end)

    test("FreeOn lists who is free on that date, A to Z, guild members only", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true } }),
            Ben  = NewPlayer({ slots = { ["4:evening"] = true }, days = { ["1204:evening"] = false } }),
            carl = NewPlayer({ days = { ["1204:evening"] = true } }),
            Gone = NewPlayer({ slots = { ["4:evening"] = true } }),
        }
        players.Gone.inGuild = false
        expect(Planner.FreeOn(players, THU, "evening"), { "Anna", "carl" })
    end)

    test("BestDays: the dates and times with the most free players first", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true }, days = { ["1205:late"] = true } }),
            Ben  = NewPlayer({ days = { ["1205:late"] = true } }),
        }
        expect(Planner.BestDays(players, { THU, FRI }, BLOCKS), {
            { day = FRI, blockID = "late", names = { "Anna", "Ben" } },
            { day = THU, blockID = "evening", names = { "Anna" } },
        })
    end)

    -- Appointments as Appointments.Upcoming lists them, for PlannedOn.
    local function Planned(organizer, hour, answers, month, day)
        local all = { T = {}, H = {}, D = {}, M = {}, N = {} }
        for answer, names in pairs(answers or {}) do all[answer] = names end
        return { organizer = organizer, dungeon = 799, answers = all,
                 start = time({ year = 2026, month = month or 12, day = day or 4, hour = hour, min = 30 }) }
    end

    test("PlannedOn: the appointments by date and time block, and who comes", function()
        local run = Planned("Anna", 19, { T = { "Ben" }, H = { "Carl" }, D = { "Dora" }, M = { "Ed" }, N = { "Fay" } })
        local outing = Planned("Gil", 15, {}, 12, 5)
        local planned = Planner.PlannedOn({ run, outing }, BLOCKS, date)
        expect(planned["1204:evening"], { appointments = { run },
            coming = { Anna = true, Ben = true, Carl = true, Dora = true } })   -- not maybe, not no
        expect(planned["1205:afternoon"].appointments, { outing })
    end)

    test("PlannedOn: before the first block counts for the first; a planner who says no doesn't come", function()
        local early = Planned("Anna", 9, { N = { "Anna" } })
        local planned = Planner.PlannedOn({ early }, BLOCKS, date)
        expect(planned["1204:afternoon"], { appointments = { early }, coming = {} })
    end)

    test("FreeOn and BestDays: whoever comes to an appointment then is free", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true } }),
            Ben  = NewPlayer({ days = { ["1204:evening"] = false } }),   -- said no, then signed up
            Carl = NewPlayer({}),
        }
        local planned = Planner.PlannedOn({ Planned("Anna", 20, { T = { "Ben" } }) }, BLOCKS, date)
        expect(Planner.FreeOn(players, THU, "evening", nil, planned), { "Anna", "Ben" })
        expect(Planner.FreeOn(players, FRI, "evening", nil, planned), {})
        expect(Planner.BestDays(players, { THU }, BLOCKS, nil, planned)[1].names, { "Anna", "Ben" })
    end)

    test("KeepDays drops exceptions for dates that aren't coming up any more", function()
        local player = NewPlayer({ days = { ["1203:evening"] = true, ["1204:late"] = false } })
        expect(Planner.KeepDays(player, { THU, FRI }), true)
        expect(player.days, { ["1204:late"] = false })
        expect(Planner.KeepDays(player, { THU, FRI }), false)
    end)

    test("KeepDays drops every exception when they're too old to count anyway", function()
        local player = NewPlayer({ days = { ["1204:late"] = false } })
        player.daysTime = NOW - 9 * DAY   -- from last year's 4 December, say
        expect(Planner.KeepDays(player, { THU, FRI }, NOW), true)
        expect(player.days, {})
    end)

    test("DayException: true, false, or nil for none (or too old)", function()
        local player = NewPlayer({ days = { ["1204:late"] = false, ["1205:late"] = true } })
        player.daysTime = NOW
        expect({ Planner.DayException(player, THU, "late", NOW), Planner.DayException(player, FRI, "late", NOW),
                 Planner.DayException(player, FRI, "evening", NOW) }, { false, true, nil })
        expect(Planner.DayException(player, FRI, "late", NOW + 9 * DAY), nil)
    end)

    ---------------------------------------------------------------------------
    -- Dungeons players still need
    ---------------------------------------------------------------------------

    test("ToggleNeed marks a dungeon as needed, and a second click clears it", function()
        local player = NewPlayer()
        expect(Planner.ToggleNeed(player, 799), true)
        expect(Planner.Needs(player, 799), true)

        expect(Planner.ToggleNeed(player, 799), false)
        expect(Planner.Needs(player, 799), false)
        expect(player.needs, {})
    end)

    test("RankDungeons counts only the players it is given", function()
        local players = {
            Anna = NewPlayer({ level = 20, needs = { [799] = true, [796] = true } }),
            Ben  = NewPlayer({ level = 22, needs = { [799] = true } }),
            Carl = NewPlayer({ level = 20, needs = { [796] = true } }),
        }
        local ranked = Planner.RankDungeons(players, { "Anna", "Ben" }, { DEADMINES, WAILING, STRAT })
        expect(ranked, {
            { dungeon = DEADMINES, names = { "Anna", "Ben" } },
            { dungeon = WAILING,   names = { "Anna" } },
        })
    end)

    test("RankDungeons counts a player only while their level fits the dungeon", function()
        local players = {
            Anna = NewPlayer({ level = 20, needs = { [799] = true } }),
            Ben  = NewPlayer({ level = 40, needs = { [799] = true } }),   -- ticked it long ago, too high now
            Carl = NewPlayer({ level = 12, needs = { [799] = true } }),   -- not high enough yet
        }
        expect(Planner.RankDungeons(players, { "Anna", "Ben", "Carl" }, { DEADMINES }), {
            { dungeon = DEADMINES, names = { "Anna" } },
        })
        -- Nobody fits: the dungeon is left out.
        expect(Planner.RankDungeons(players, { "Ben", "Carl" }, { DEADMINES }), {})
    end)

    test("RankDungeons counts a player whose level isn't known", function()
        local players = { Anna = NewPlayer({ needs = { [799] = true } }) }
        players.Anna.level = nil
        expect(Planner.RankDungeons(players, { "Anna" }, { DEADMINES }), {
            { dungeon = DEADMINES, names = { "Anna" } },
        })
    end)

    test("RankDungeons breaks ties by level, then by name", function()
        local players = {
            Anna = NewPlayer({ needs = { [816] = true, [799] = true, [796] = true } }),
        }
        players.Anna.level = nil   -- unknown level: every dungeon counts
        local ranked = Planner.RankDungeons(players, { "Anna" }, { STRAT, WAILING, DEADMINES })
        expect(#ranked, 3)
        expect(ranked[1].dungeon.name, "Deadmines")
        expect(ranked[2].dungeon.name, "Wailing Caverns")
        expect(ranked[3].dungeon.name, "Stratholme")
    end)

    test("RankDungeons leaves out dungeons nobody needs, and unknown names", function()
        local players = { Anna = NewPlayer() }
        expect(Planner.RankDungeons(players, { "Anna", "Nobody" }, { DEADMINES }), {})
    end)

    ---------------------------------------------------------------------------
    -- Players from the guild roster
    ---------------------------------------------------------------------------

    test("MergeRoster adds new guild members with empty plans", function()
        local players = {}
        Planner.MergeRoster(players, { { name = "Anna-Realm", class = "PRIEST", level = 24 } })
        expect(players, {
            ["Anna-Realm"] = { class = "PRIEST", level = 24, slots = {}, needs = {}, inGuild = true },
        })
    end)

    test("MergeRoster updates level and class but keeps what you entered", function()
        local players = {
            Anna = NewPlayer({ class = "PRIEST", level = 20,
                               slots = { ["4:evening"] = true }, needs = { [799] = true } }),
        }
        Planner.MergeRoster(players, { { name = "Anna", class = "PRIEST", level = 25 } })
        expect(players.Anna.level, 25)
        expect(players.Anna.slots, { ["4:evening"] = true })
        expect(players.Anna.needs, { [799] = true })
    end)

    test("MergeRoster keeps players who left, with their plans, but marks them as gone", function()
        local players = { Ben = NewPlayer({ slots = { ["4:evening"] = true } }) }
        Planner.MergeRoster(players, { { name = "Anna", class = "MAGE", level = 30 } })
        expect(players.Ben.inGuild, false)
        expect(players.Ben.slots, { ["4:evening"] = true })
        expect(players.Anna.inGuild, true)
    end)

    test("MergeRoster marks players as back when they are in the roster again", function()
        local players = { Ben = NewPlayer() }
        players.Ben.inGuild = false
        Planner.MergeRoster(players, { { name = "Ben", class = "MAGE", level = 30 } })
        expect(players.Ben.inGuild, true)
    end)

    test("MergeRoster with an empty roster changes nothing", function()
        -- An empty roster means "not loaded yet", not "everyone left".
        local players = { Ben = NewPlayer() }
        Planner.MergeRoster(players, {})
        expect(players.Ben.inGuild, nil)
    end)

    test("Players who left are not listed and don't count as free", function()
        local players = {
            Anna = NewPlayer({ slots = { ["4:evening"] = true } }),
            Ben  = NewPlayer({ slots = { ["4:evening"] = true } }),
        }
        players.Ben.inGuild = false
        expect(Planner.SortedNames(players), { "Anna" })
        expect(Planner.FreePlayers(players, 4, "evening"), { "Anna" })
        expect(Planner.InGuild(players.Anna), true)
        expect(Planner.InGuild(players.Ben), false)
    end)

    test("SortedNames sorts players by name, ignoring upper and lower case", function()
        local players = { Zed = NewPlayer(), anna = NewPlayer(), Ben = NewPlayer() }
        expect(Planner.SortedNames(players), { "anna", "Ben", "Zed" })
    end)

    ---------------------------------------------------------------------------
    -- People: alts belong to their player
    -- A character can name its main (player.main, shared as "M"). Evenings
    -- belong to the main; everyone counts once.
    ---------------------------------------------------------------------------

    local EVENING = { key = "1204", weekday = 4 }   -- a date from NextDays: Thursday 4 December

    test("MainOf: a character's main, or the character itself", function()
        local players = {
            Halsin  = NewPlayer({ main = "Halsin" }),
            Sacredo = NewPlayer({ main = "Halsin" }),
            Martuk  = NewPlayer(),                            -- no main: a person of their own
            Lost    = NewPlayer({ main = "Nobody" }),         -- a main we don't know
            Gone    = NewPlayer({ main = "Left" }),
            Left    = NewPlayer({ inGuild = false }),         -- the main left the guild
            Chain   = NewPlayer({ main = "Sacredo" }),        -- Sacredo is an alt himself: no chains
        }
        expect(Planner.MainOf(players, "Halsin"), "Halsin")
        expect(Planner.MainOf(players, "Sacredo"), "Halsin")
        expect(Planner.MainOf(players, "Martuk"), "Martuk")
        expect(Planner.MainOf(players, "Lost"), "Lost")
        expect(Planner.MainOf(players, "Gone"), "Gone")
        expect(Planner.MainOf(players, "Chain"), "Chain")
        expect(Planner.IsMain(players, "Halsin"), true)
        expect(Planner.IsMain(players, "Sacredo"), false)
    end)

    test("PeopleRows: one row per person A to Z, their alts right under them", function()
        local players = {
            Halsin   = NewPlayer({ main = "Halsin" }),
            Sacredo  = NewPlayer({ main = "Halsin" }),
            Demonade = NewPlayer({ main = "Halsin" }),
            anna     = NewPlayer(),
            Zed      = NewPlayer(),
            Old      = NewPlayer({ main = "Halsin", inGuild = false }),   -- left the guild: not shown
        }
        expect(Planner.PeopleRows(players), {
            { name = "anna" },
            { name = "Halsin" }, { name = "Demonade", alt = true }, { name = "Sacredo", alt = true },
            { name = "Zed" },
        })
        expect(Planner.AltsOf(players, "Halsin"), { "Demonade", "Sacredo" })
    end)

    test("FreeOn and FreePlayers count each person once, by their main's evenings", function()
        local players = {
            Halsin  = NewPlayer({ main = "Halsin", slots = { ["4:evening"] = true } }),
            Sacredo = NewPlayer({ main = "Halsin", slots = { ["4:evening"] = true, ["5:evening"] = true } }),
            Anna    = NewPlayer({ slots = { ["4:evening"] = true } }),
        }
        expect(Planner.FreeOn(players, EVENING, "evening"), { "Anna", "Halsin" })
        expect(Planner.FreePlayers(players, 4, "evening"), { "Anna", "Halsin" })
        expect(Planner.FreePlayers(players, 5, "evening"), {})   -- an alt's own old evenings don't count
    end)

    test("FreeOn: an alt coming to an appointment makes their person free", function()
        local players = {
            Halsin  = NewPlayer({ main = "Halsin" }),
            Sacredo = NewPlayer({ main = "Halsin" }),
        }
        local planned = { ["1204:evening"] = { appointments = {}, coming = { Sacredo = true, Halsin = true } } }
        expect(Planner.FreeOn(players, EVENING, "evening", nil, planned), { "Halsin" })
    end)

    test("RankDungeons: a person counts once, with whichever character fits", function()
        local players = {
            Halsin  = NewPlayer({ main = "Halsin", level = 40, needs = { [799] = true } }),          -- too high
            Sacredo = NewPlayer({ main = "Halsin", level = 20, needs = { [799] = true, [796] = true } }),
            Demo    = NewPlayer({ main = "Halsin", level = 18, needs = { [796] = true } }),
            Anna    = NewPlayer({ level = 20, needs = { [796] = true } }),
        }
        local ranked = Planner.RankDungeons(players, { "Anna", "Halsin" }, { DEADMINES, WAILING })
        expect(#ranked, 2)
        expect(ranked[1].dungeon.id, 796)
        expect(ranked[1].names, { "Anna", "Halsin" })   -- Halsin once, for Sacredo and Demo
        expect(ranked[2].names, { "Halsin" })           -- with Sacredo: Halsin himself is too high
    end)

    test("Group: your characters get your main, and their evenings move to it", function()
        local players = {
            Halsin  = NewPlayer({ slots = { ["4:evening"] = true }, days = { ["1204:evening"] = false } }),
            Sacredo = NewPlayer({ slots = { ["5:evening"] = true }, days = { ["1204:evening"] = true, ["1205:evening"] = false } }),
            Demo    = NewPlayer({ main = "Halsin" }),        -- grouped before: nothing changes
            Away    = NewPlayer({ inGuild = false, slots = { ["1:evening"] = true } }),   -- in another guild
        }
        local changed = Planner.Group(players, { Halsin = true, Sacredo = true, Demo = true, Away = true, Ghost = true }, "Halsin")
        expect(changed, {
            { name = "Halsin", kind = "M" }, { name = "Halsin", kind = "T" }, { name = "Halsin", kind = "D" },
            { name = "Sacredo", kind = "M" }, { name = "Sacredo", kind = "T" }, { name = "Sacredo", kind = "D" },
        })
        expect(players.Halsin.main, "Halsin")
        expect(players.Sacredo.main, "Halsin")
        expect(players.Halsin.slots, { ["4:evening"] = true, ["5:evening"] = true })
        expect(players.Halsin.days, { ["1204:evening"] = true, ["1205:evening"] = false })   -- free wins
        expect(players.Sacredo.slots, {})
        expect(players.Sacredo.days, {})
        expect(players.Away.main, nil)                       -- left alone
        expect(players.Away.slots, { ["1:evening"] = true })
        expect(Planner.Group(players, { Halsin = true, Sacredo = true }, "Halsin"), {})   -- nothing left to do
    end)

    test("Group: a player with only one character needs no main (nothing to share)", function()
        local players = { Solo = NewPlayer({ slots = { ["4:evening"] = true } }), Away = NewPlayer({ inGuild = false }) }
        expect(Planner.Group(players, { Solo = true, Away = true }, "Solo"), {})
        expect(players.Solo.main, nil)
        expect(Planner.MainOf(players, "Solo"), "Solo")
    end)

    test("Group: a new main takes over the evenings of the old one", function()
        local players = {
            Halsin  = NewPlayer({ main = "Halsin", slots = { ["4:evening"] = true } }),
            Sacredo = NewPlayer({ main = "Halsin" }),
        }
        local changed = Planner.Group(players, { Halsin = true, Sacredo = true }, "Sacredo")
        expect(changed, {
            { name = "Halsin", kind = "M" }, { name = "Halsin", kind = "T" },
            { name = "Sacredo", kind = "M" }, { name = "Sacredo", kind = "T" },
        })
        expect(players.Sacredo.slots, { ["4:evening"] = true })
        expect(players.Halsin.slots, {})
        expect(Planner.MainOf(players, "Halsin"), "Sacredo")
    end)

    ---------------------------------------------------------------------------
    -- Finding yourself in the roster
    -- On WoW Forever, characters have a first name and a surname. The roster
    -- lists "Halsin Pierog", but the game calls you just "Halsin".
    ---------------------------------------------------------------------------

    local ME = { guid = "Player-93-0A", name = "Halsin", level = 16, class = "DRUID" }

    test("OwnName finds you in the roster by your character's ID", function()
        local roster = {
            { name = "Halsin Other", level = 16, class = "DRUID", online = true, guid = "Player-93-0B" },
            { name = "Halsin Pierog", level = 16, class = "DRUID", online = true, guid = "Player-93-0A" },
        }
        expect(Planner.OwnName(roster, ME), "Halsin Pierog")
    end)

    test("OwnName without IDs: your first name, level and class, online", function()
        local roster = {
            { name = "Halsin Bank", level = 5, class = "DRUID", online = true },      -- wrong level
            { name = "Halsin Alt", level = 16, class = "MAGE", online = true },       -- wrong class
            { name = "Halsin Gone", level = 16, class = "DRUID", online = false },    -- not online
            { name = "Halsinator", level = 16, class = "DRUID", online = true },      -- another first name
            { name = "Halsin Pierog", level = 16, class = "DRUID", online = true },
        }
        expect(Planner.OwnName(roster, ME), "Halsin Pierog")
    end)

    test("OwnName trusts the IDs when there are some", function()
        local roster = { { name = "Halsin Other", level = 16, class = "DRUID", online = true, guid = "Player-93-0B" } }
        expect(Planner.OwnName(roster, ME), nil)
    end)

    test("OwnName also finds names without a surname, or with a realm", function()
        local me = { name = "Anna", level = 20, class = "PRIEST" }
        expect(Planner.OwnName({ { name = "Anna", level = 20, class = "PRIEST", online = true } }, me), "Anna")
        expect(Planner.OwnName({ { name = "Anna-Realm", level = 20, class = "PRIEST", online = true } }, me), "Anna-Realm")
        expect(Planner.OwnName({}, me), nil)
    end)

    ---------------------------------------------------------------------------
    -- The dungeon list from the Group Finder
    ---------------------------------------------------------------------------

    test("BuildDungeonList reads names and level ranges, sorted by level", function()
        local infos = {
            [816] = { fullName = "Stratholme - Main Gate", shortName = "Stratholme (Main Gate)",
                      minLevelSuggestion = 58, maxLevelSuggestion = 60 },
            [799] = { fullName = "Deadmines", shortName = "",
                      minLevelSuggestion = 17, maxLevelSuggestion = 24 },
        }
        local list = Planner.BuildDungeonList({ 816, 799 }, function(id) return infos[id] end)
        expect(list, {
            { id = 799, name = "Deadmines", minLevel = 17, maxLevel = 24 },
            { id = 816, name = "Stratholme (Main Gate)", minLevel = 58, maxLevel = 60 },
        })
    end)

    test("BuildDungeonList skips unknown and repeated dungeons", function()
        local infos = { [799] = { fullName = "Deadmines", minLevelSuggestion = 17, maxLevelSuggestion = 24 } }
        local list = Planner.BuildDungeonList({ 799, 12345, 799 }, function(id) return infos[id] end)
        expect(#list, 1)
        expect(list[1].name, "Deadmines")
    end)

    test("BuildDungeonList copes with no dungeons at all", function()
        expect(Planner.BuildDungeonList(nil, function() end), {})
    end)

    test("LevelRangeText shows a dungeon's levels", function()
        expect(Planner.LevelRangeText({ minLevel = 17, maxLevel = 24 }), "17-24")
        expect(Planner.LevelRangeText({ minLevel = 60, maxLevel = 60 }), "60")
        expect(Planner.LevelRangeText({ minLevel = 55, maxLevel = 0 }), "55+")
        expect(Planner.LevelRangeText({ minLevel = 0, maxLevel = 0 }), "")
    end)

    test("LevelFits checks a level against a dungeon's range", function()
        expect(Planner.LevelFits(20, DEADMINES), true)
        expect(Planner.LevelFits(17, DEADMINES), true)
        expect(Planner.LevelFits(24, DEADMINES), true)
        expect(Planner.LevelFits(16, DEADMINES), false)
        expect(Planner.LevelFits(25, DEADMINES), false)
        expect(Planner.LevelFits(1, { minLevel = 0, maxLevel = 0 }), true)
        expect(Planner.LevelFits(nil, DEADMINES), true)   -- level unknown: don't grey it out
    end)
end

if ns then
    ns.DefinePlannerTests = DefineTests
end
return DefineTests
