-- Tests/AppointmentsTests.lua
-- Tests for Appointments.lua: planning a dungeon run or a meetup, signing up
-- for it, and which appointments are coming up.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

-- The game has date() and time(); plain Lua has them as os.date and os.time.
local date = date or os.date
local time = time or os.time

local function DefineTests(Appointments, test, expect)

    local NOW = 1796000000   -- the realm's clock (GetServerTime)
    local HOUR, DAY = 3600, 86400
    local DEADMINES = 799

    local function NewPlayer(fields)
        local player = { slots = {}, needs = {} }
        for key, value in pairs(fields or {}) do
            player[key] = value
        end
        return player
    end

    ---------------------------------------------------------------------------
    -- Titles
    ---------------------------------------------------------------------------

    test("CleanTitle trims a title and takes out what would break a message", function()
        expect(Appointments.CleanTitle("  Guild outing  "), "Guild outing")
        expect(Appointments.CleanTitle("Mara;don|Run"), "MaradonRun")   -- ; splits records, | starts game codes
        expect(Appointments.CleanTitle("two\tlines\nhere"), "two lines here")
        expect(Appointments.CleanTitle("   "), nil)
        expect(Appointments.CleanTitle(nil), nil)
    end)

    test("CleanTitle keeps a title short, and never cuts a letter in half", function()
        expect(#Appointments.CleanTitle(string.rep("x", 60)), Appointments.MAX_TITLE)
        -- "ü" takes two bytes. 1 + 19 * 2 = 39 bytes fit in 40; the 20th "ü" would need 41.
        expect(Appointments.CleanTitle("x" .. string.rep("ü", 30)), "x" .. string.rep("ü", 19))
    end)

    ---------------------------------------------------------------------------
    -- Planning
    ---------------------------------------------------------------------------

    test("Plan adds a dungeon run, or a meetup with a title of your own", function()
        local player = NewPlayer()
        expect(Appointments.Plan(player, NOW + DAY, { dungeon = DEADMINES }, NOW), "added")
        expect(Appointments.Plan(player, NOW + 2 * DAY, { title = " Guild outing " }, NOW), "added")
        expect(player.appointments, {
            [NOW + DAY] = { dungeon = DEADMINES },
            [NOW + 2 * DAY] = { title = "Guild outing" },
        })
    end)

    test("Plan says what's wrong instead of planning", function()
        local player = NewPlayer()
        expect(Appointments.Plan(player, NOW + DAY, { title = "   " }, NOW), "empty")
        expect(Appointments.Plan(player, NOW + DAY, {}, NOW), "empty")
        expect(Appointments.Plan(player, NOW, { dungeon = DEADMINES }, NOW), "past")
        expect(Appointments.Plan(player, NOW + Appointments.AHEAD + 1, { dungeon = DEADMINES }, NOW), "far")
        expect(Appointments.Plan(player, NOW + DAY, { dungeon = DEADMINES }, NOW), "added")
        expect(Appointments.Plan(player, NOW + DAY, { title = "Other" }, NOW), "taken")
        expect(player.appointments, { [NOW + DAY] = { dungeon = DEADMINES } })
    end)

    test("Plan allows only a few at once; ones that are over don't count, and go", function()
        local player = NewPlayer()
        for i = 1, Appointments.MAX_PLANNED do
            expect(Appointments.Plan(player, NOW + i * DAY, { dungeon = DEADMINES }, NOW), "added")
        end
        expect(Appointments.Plan(player, NOW + 9 * DAY, { dungeon = DEADMINES }, NOW), "full")
        -- A week later the first one is over: there's room again.
        local later = NOW + DAY + Appointments.LASTS
        expect(Appointments.Plan(player, later + DAY, { dungeon = DEADMINES }, later), "added")
        expect(player.appointments[NOW + DAY], nil)
    end)

    test("Cancel takes an appointment off your list", function()
        local player = NewPlayer()
        Appointments.Plan(player, NOW + DAY, { dungeon = DEADMINES }, NOW)
        expect(Appointments.Cancel(player, NOW + DAY), true)
        expect(Appointments.Cancel(player, NOW + DAY), false)
        expect(player.appointments, {})
    end)

    test("DropOver drops your appointments that are over: LASTS after they started", function()
        local player = NewPlayer({ appointments = {
            [NOW - Appointments.LASTS] = { dungeon = DEADMINES },   -- just over
            [NOW - HOUR] = { title = "Still on" },
            [NOW + DAY] = { title = "Tomorrow" },
        } })
        expect(Appointments.DropOver(player, NOW), true)
        expect(player.appointments, { [NOW - HOUR] = { title = "Still on" }, [NOW + DAY] = { title = "Tomorrow" } })
        expect(Appointments.DropOver(player, NOW), false)
    end)

    ---------------------------------------------------------------------------
    -- Signing up
    ---------------------------------------------------------------------------

    test("Answer signs you up with a role; the same answer again takes it back", function()
        local player = NewPlayer()
        expect(Appointments.Answer(player, "Anna", NOW + DAY, "H"), "H")
        expect(Appointments.AnswerOf(player, "Anna", NOW + DAY), "H")
        expect(Appointments.Answer(player, "Anna", NOW + DAY, "D"), "D")   -- changed your mind
        expect(Appointments.AnswerOf(player, "Anna", NOW + DAY), "D")
        expect(Appointments.Answer(player, "Anna", NOW + DAY, "D"), false)
        expect(Appointments.AnswerOf(player, "Anna", NOW + DAY), nil)
        expect(player.signups, {})   -- no empty table left in the saved file
    end)

    test("Answer knows tank, healer, damage, maybe and no, nothing else", function()
        local player = NewPlayer()
        for _, answer in ipairs({ "T", "H", "D", "M", "N" }) do
            expect(Appointments.Answer(player, "Anna", NOW + DAY, answer), answer)
        end
        expect(Appointments.Answer(player, "Anna", NOW + 2 * DAY, "X"), nil)
        expect(Appointments.AnswerOf(player, "Anna", NOW + 2 * DAY), nil)
    end)

    test("Answer allows only a few at once; changing one still works when full", function()
        local player = NewPlayer()
        for i = 1, Appointments.MAX_SIGNUPS do
            Appointments.Answer(player, "Anna", NOW + i * HOUR, "D")
        end
        local result, why = Appointments.Answer(player, "Ben", NOW + DAY, "T")
        expect({ result, why }, { nil, "full" })
        expect(Appointments.Answer(player, "Anna", NOW + HOUR, "T"), "T")
    end)

    test("PruneClosed drops your answers to appointments that are cancelled, over, or whose planner left", function()
        local players = {
            Anna = NewPlayer({ appointments = { [NOW + DAY] = { dungeon = DEADMINES },
                                                [NOW - Appointments.LASTS] = { title = "Over" } } }),
            Ben  = NewPlayer({ appointments = { [NOW + DAY] = { title = "Fishing" } }, inGuild = false }),
        }
        local me = NewPlayer({ signups = {
            Anna = { [NOW + DAY] = "H", [NOW + 2 * DAY] = "D", [NOW - Appointments.LASTS] = "T" },
            Ben = { [NOW + DAY] = "D" },
            Nobody = { [NOW + DAY] = "M" },
        } })
        expect(Appointments.PruneClosed(me, players, NOW), true)
        expect(me.signups, { Anna = { [NOW + DAY] = "H" } })
        expect(Appointments.PruneClosed(me, players, NOW), false)
    end)

    ---------------------------------------------------------------------------
    -- What's coming up
    ---------------------------------------------------------------------------

    test("Upcoming lists what's planned, soonest first, with who answered what", function()
        local players = {
            Anna = NewPlayer({ appointments = { [NOW + DAY] = { dungeon = DEADMINES } },
                               signups = { Anna = { [NOW + DAY] = "H" } } }),
            Ben  = NewPlayer({ appointments = { [NOW + HOUR] = { title = "Fishing" } },
                               signups = { Anna = { [NOW + DAY] = "T" } } }),
            carl = NewPlayer({ signups = { Anna = { [NOW + DAY] = "D" }, Ben = { [NOW + HOUR] = "M" } } }),
            Dora = NewPlayer({ signups = { Anna = { [NOW + DAY] = "D" } } }),
            Ed   = NewPlayer({ signups = { Anna = { [NOW + DAY] = "N" } } }),
            Gone = NewPlayer({ signups = { Anna = { [NOW + DAY] = "D" } }, inGuild = false }),
        }
        expect(Appointments.Upcoming(players, NOW), {
            { organizer = "Ben", start = NOW + HOUR, title = "Fishing",
              answers = { T = {}, H = {}, D = {}, M = { "carl" }, N = {} } },
            { organizer = "Anna", start = NOW + DAY, dungeon = DEADMINES,
              answers = { T = { "Ben" }, H = { "Anna" }, D = { "carl", "Dora" }, M = {}, N = { "Ed" } } },
        })
    end)

    test("Upcoming keeps an appointment while it's on, and leaves it out once it's over", function()
        local players = { Anna = NewPlayer({ appointments = {
            [NOW - HOUR] = { title = "Started an hour ago" },
            [NOW - Appointments.LASTS] = { title = "Over" },
        } }) }
        local upcoming = Appointments.Upcoming(players, NOW)
        expect(#upcoming, 1)
        expect(upcoming[1].title, "Started an hour ago")
    end)

    test("Upcoming for one player: what they planned, and what they signed up for", function()
        local players = {
            Anna = NewPlayer({ appointments = { [NOW + DAY] = { dungeon = DEADMINES } } }),
            Ben  = NewPlayer({ appointments = { [NOW + HOUR] = { title = "Fishing" } },
                               signups = { Anna = { [NOW + DAY] = "T" } } }),
            Carl = NewPlayer({ signups = { Anna = { [NOW + DAY] = "N" } } }),
        }
        local function Starts(list)
            local starts = {}
            for _, appointment in ipairs(list) do table.insert(starts, appointment.start) end
            return starts
        end
        expect(Starts(Appointments.Upcoming(players, NOW, "Ben")), { NOW + HOUR, NOW + DAY })
        expect(Starts(Appointments.Upcoming(players, NOW, "Anna")), { NOW + DAY })
        expect(Starts(Appointments.Upcoming(players, NOW, "Carl")), {})   -- "no" isn't going
    end)

    test("Count: how many come in each role, and maybe", function()
        local appointment = { answers = { T = { "Ben" }, H = {}, D = { "Carl", "Dora" }, M = { "Ed" }, N = { "Fay" } } }
        expect({ Appointments.Count(appointment) }, { 1, 0, 2, 1 })
    end)

    test("NewForYou: planned by others, and none of your characters answered yet", function()
        local upcoming = {
            { organizer = "Anna", start = 1, answers = { T = {}, H = {}, D = {}, M = {}, N = {} } },
            { organizer = "Anna", start = 2, answers = { T = {}, H = {}, D = {}, M = {}, N = { "Alt" } } },
            { organizer = "Me", start = 3, answers = { T = {}, H = {}, D = {}, M = {}, N = {} } },
        }
        local found = Appointments.NewForYou(upcoming, { Me = true, Alt = true })
        expect(#found, 1)
        expect(found[1].start, 1)
    end)

    test("Due: starting within the next REMIND, planned by you or with you in", function()
        local function Appointment(organizer, start, answers)
            answers = answers or {}
            return { organizer = organizer, start = start,
                     answers = { T = answers.T or {}, H = {}, D = {}, M = answers.M or {}, N = answers.N or {} } }
        end
        local upcoming = {
            Appointment("Me", NOW - HOUR),                                -- already started
            Appointment("Me", NOW + 10 * 60),                             -- yours, soon
            Appointment("Anna", NOW + 14 * 60, { T = { "Me" } }),         -- you're the tank
            Appointment("Anna", NOW + 5 * 60, { M = { "Me" } }),          -- maybe
            Appointment("Ben", NOW + 5 * 60, { N = { "Me" } }),           -- you said no
            Appointment("Carl", NOW + 5 * 60),                            -- you didn't answer
            Appointment("Anna", NOW + 20 * 60, { T = { "Me" } }),         -- not yet
        }
        local due = Appointments.Due(upcoming, { Me = true }, NOW)
        local starts = {}
        for _, appointment in ipairs(due) do table.insert(starts, appointment.start - NOW) end
        expect(starts, { 10 * 60, 14 * 60, 5 * 60 })
    end)

    ---------------------------------------------------------------------------
    -- Dates
    ---------------------------------------------------------------------------

    test("At: a day and time of day, some days from now, in your computer's time", function()
        local start = Appointments.At(NOW, 2, 19, 30, date, time)
        local today, that = date("*t", NOW), date("*t", start)
        local expected = date("*t", time({ year = today.year, month = today.month, day = today.day + 2, hour = 12 }))
        expect({ that.year, that.month, that.day, that.hour, that.min }, { expected.year, expected.month, expected.day, 19, 30 })
    end)

    test("NextStart: the next Thursday at 18:00, from a weekday in the grid (Monday = 1)", function()
        local start = Appointments.NextStart(NOW, 4, 18, date, time)
        local that = date("*t", start)
        expect({ that.wday, that.hour, that.min }, { 5, 18, 0 })   -- the game counts Sunday = 1, so Thursday = 5
        expect(start > NOW and start <= NOW + 7 * DAY, true)
    end)

    test("Weekday: Monday = 1 to Sunday = 7, like the grid", function()
        local start = Appointments.NextStart(NOW, 7, 12, date, time)
        expect(Appointments.Weekday(start, date), 7)
        expect(Appointments.Weekday(Appointments.NextStart(NOW, 1, 12, date, time), date), 1)
    end)
end

if ns then
    ns.DefineAppointmentsTests = DefineTests
end
return DefineTests
