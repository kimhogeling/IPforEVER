-- Tests/SharingTests.lua
-- Tests for Sharing.lua: the messages guild members' addons send each other,
-- which data wins, and the line of messages waiting to be sent.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local function DefineTests(Sharing, test, expect)

    local LEATHERWORKING, FIRST_AID = 165, 129
    local DEADMINES, RUINS_OF_LORDAERON = 799, 1982   -- Group Finder IDs
    local NOW = 1000   -- the realm's clock (GetServerTime) when a message arrives

    -- A player as the addon saves them. professionsTime is when their own game
    -- read their professions; nil means you entered them by hand.
    local function NewPlayer(professions, time, inGuild)
        return { class = "DRUID", level = 16, slots = {}, needs = {},
                 professions = professions, professionsTime = time, inGuild = inGuild }
    end

    -- A player with free times (slots) and dungeons still needed (needs).
    -- slotsTime and needsTime: when they entered them themselves; nil means by hand.
    local function Planner(slots, slotsTime, needs, needsTime)
        return { class = "DRUID", level = 16, slots = slots or {}, slotsTime = slotsTime,
                 needs = needs or {}, needsTime = needsTime }
    end

    -- A message as Decode returns it.
    local function Record(owner, time, professions)
        return { kind = "P", owner = owner, time = time, data = professions }
    end
    local function Times(owner, time, slots)
        return { kind = "T", owner = owner, time = time, data = slots }
    end
    local function Needs(owner, time, needs)
        return { kind = "N", owner = owner, time = time, data = needs }
    end

    ---------------------------------------------------------------------------
    -- The messages: professions
    ---------------------------------------------------------------------------

    test("Encode P writes a player's professions as one short line", function()
        local player = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 89 },
                                   [FIRST_AID] = { max = 75, skill = 50 } }, 1796000000)
        expect(Sharing.Encode("P", "Halsin Pierog", player),
            "P\tHalsin Pierog\t1796000000\t129:50:75,165:89:150")
    end)

    test("Encode shares nothing that was entered by hand", function()
        expect(Sharing.Encode("P", "Anna", NewPlayer({ [LEATHERWORKING] = { max = 150 } }, nil)), nil)
    end)

    test("Encode passes on nothing dated in the future (made up or broken)", function()
        local some = { [LEATHERWORKING] = { max = 150, skill = 89 } }
        expect(Sharing.Encode("P", "Anna", NewPlayer(some, NOW + 3600), NOW), nil)
        expect(Sharing.Encode("P", "Anna", NewPlayer(some, NOW - 600), NOW), "P\tAnna\t400\t165:89:150")
    end)

    test("A shared line reads back as the same professions", function()
        local player = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 89 },
                                   [FIRST_AID] = { max = 75, skill = 50 } }, 1796000000)
        local message = Sharing.Decode(Sharing.Encode("P", "Halsin Pierog", player))
        expect(message, Record("Halsin Pierog", 1796000000, player.professions))
    end)

    test("Even all twelve professions and a long name fit in one message", function()
        local professions = {}
        for _, id in ipairs({ 171, 164, 333, 202, 165, 197, 182, 186, 393, 185, 129, 356 }) do
            professions[id] = { max = 300, skill = 300 }
        end
        local text = Sharing.Encode("P", "Isabella Vonkastilien-Some Realm", NewPlayer(professions, 1796000000))
        expect(#text <= 255, true)   -- the most one addon message can carry
    end)

    ---------------------------------------------------------------------------
    -- The messages: free times (T) and dungeons still needed (N)
    ---------------------------------------------------------------------------

    test("Encode T writes free times by time block: the days in each, Monday = 1", function()
        local player = Planner({ ["2:evening"] = true, ["4:evening"] = true, ["5:late"] = true }, 1796000000)
        expect(Sharing.Encode("T", "Halsin Pierog", player), "T\tHalsin Pierog\t1796000000\tevening=24;late=5")
    end)

    test("Encode N writes the dungeons still needed, by Group Finder ID, smallest first", function()
        local player = Planner(nil, nil, { [RUINS_OF_LORDAERON] = true, [DEADMINES] = true }, 1796000000)
        expect(Sharing.Encode("N", "Halsin Pierog", player), "N\tHalsin Pierog\t1796000000\t799,1982")
    end)

    test("Encode also says the record's time, for the outbox", function()
        local text, time = Sharing.Encode("N", "Anna", Planner(nil, nil, { [DEADMINES] = true }, 400))
        expect(text, "N\tAnna\t400\t799")
        expect(time, 400)
    end)

    test("Free times and dungeons entered by hand for someone else aren't shared", function()
        local player = Planner({ ["2:evening"] = true }, nil, { [DEADMINES] = true }, nil)
        expect(Sharing.Encode("T", "Anna", player), nil)
        expect(Sharing.Encode("N", "Anna", player), nil)
    end)

    test("Nothing free and nothing needed is shared too, once you cleared them yourself", function()
        local player = Planner({}, 100, {}, 100)
        expect(Sharing.Encode("T", "Anna", player), "T\tAnna\t100\t")
        expect(Sharing.Encode("N", "Anna", player), "N\tAnna\t100\t")
        expect(Sharing.Decode("T\tAnna\t100\t"), Times("Anna", 100, {}))
        expect(Sharing.Decode("N\tAnna\t100\t"), Needs("Anna", 100, {}))
    end)

    test("Shared free times and dungeons read back the same", function()
        local player = Planner({ ["1:afternoon"] = true, ["1:late"] = true, ["7:afternoon"] = true }, 300,
                               { [DEADMINES] = true, [RUINS_OF_LORDAERON] = true }, 400)
        expect(Sharing.Decode(Sharing.Encode("T", "Anna", player)), Times("Anna", 300, player.slots))
        expect(Sharing.Decode(Sharing.Encode("N", "Anna", player)), Needs("Anna", 400, player.needs))
    end)

    test("Every time free, and every dungeon on Forever needed, still fit in one message each", function()
        local slots, needs = {}, {}
        for day = 1, 7 do
            for _, block in ipairs({ "afternoon", "evening", "late" }) do
                slots[day .. ":" .. block] = true
            end
        end
        -- The Group Finder's dungeons on Forever 1.60.1 (as LFGForever lists them), and room for 10 more.
        for _, id in ipairs({ 796, 797, 798, 799, 800, 801, 802, 803, 804, 805, 806, 807, 808, 809, 810, 811, 812,
                              813, 814, 815, 816, 827, 828, 829, 837, 1603, 1607, 1693, 1978, 1979, 1980, 1981,
                              1982, 1983, 1984, 1985, 1986, 1987, 1988, 1989, 1990, 1991, 1992, 1993, 1994, 1995,
                              1996 }) do
            needs[id] = true
        end
        local player = Planner(slots, 1796000000, needs, 1796000000)
        local name = "Isabella Vonkastilien-Some Realm"
        expect(#Sharing.Encode("T", name, player) <= 255, true)
        expect(#Sharing.Encode("N", name, player) <= 255, true)
    end)

    ---------------------------------------------------------------------------
    -- The messages: wishes (W) and promises to bring them (B)
    ---------------------------------------------------------------------------

    local RAGE_POTION, MAGEROYAL, LINEN_BAG = 5631, 785, 4238

    test("Encode W writes a player's wishes: item ID and how many, smallest ID first", function()
        local player = { wishes = { [RAGE_POTION] = 5, [MAGEROYAL] = 20 }, wishesTime = 1796000000 }
        expect(Sharing.Encode("W", "Ben Jones", player), "W\tBen Jones\t1796000000\t785:20,5631:5")
    end)

    test("Encode B writes what a player promised to bring: whose wish, which item", function()
        local player = { promises = { ["Ben Jones"] = { [RAGE_POTION] = true },
                                      ["Anna Smith"] = { [LINEN_BAG] = true, [MAGEROYAL] = true } },
                         promisesTime = 1796000000 }
        expect(Sharing.Encode("B", "Halsin Pierog", player),
            "B\tHalsin Pierog\t1796000000\tAnna Smith:785;Anna Smith:4238;Ben Jones:5631")
    end)

    test("Shared wishes and promises read back the same", function()
        local player = { wishes = { [RAGE_POTION] = 5, [MAGEROYAL] = 20 }, wishesTime = 300,
                         promises = { ["Ben Jones"] = { [RAGE_POTION] = true, [LINEN_BAG] = true } }, promisesTime = 400 }
        expect(Sharing.Decode(Sharing.Encode("W", "Anna", player)),
            { kind = "W", owner = "Anna", time = 300, data = player.wishes })
        expect(Sharing.Decode(Sharing.Encode("B", "Anna", player)),
            { kind = "B", owner = "Anna", time = 400, data = player.promises })
        expect(Sharing.Decode("W\tAnna\t300\t"), { kind = "W", owner = "Anna", time = 300, data = {} })
        expect(Sharing.Decode("B\tAnna\t300\t"), { kind = "B", owner = "Anna", time = 300, data = {} })
    end)

    test("A full wishlist and every promise allowed fit in one message each, even with long names", function()
        local wishes, promises = {}, {}
        for i = 1, 12 do   -- Wishes.MAX_WISHES, with item IDs as long as Forever's get
            wishes[250000 + i] = 200
        end
        for i = 1, 5 do    -- Wishes.MAX_PROMISES, each to someone with a long name
            promises["Isabella Vonkastilien-Realm " .. i] = { [250000 + i] = true }
        end
        local player = { wishes = wishes, wishesTime = 1796000000, promises = promises, promisesTime = 1796000000 }
        local name = "Isabella Vonkastilien-Some Realm"
        expect(#Sharing.Encode("W", name, player) <= 255, true)
        expect(#Sharing.Encode("B", name, player) <= 255, true)
    end)

    test("Decode turns away broken wishes and promises", function()
        expect(Sharing.Decode("W\tBen\t100\t5631"), nil)                -- how many is missing
        expect(Sharing.Decode("W\tBen\t100\t5631:0"), nil)              -- none
        expect(Sharing.Decode("W\tBen\t100\t5631:201"), nil)            -- more than anyone may wish for
        expect(Sharing.Decode("W\tBen\t100\t5631:5,,785:1"), nil)       -- an empty part
        expect(Sharing.Decode("B\tBen\t100\t:5631"), nil)               -- whose wish is missing
        expect(Sharing.Decode("B\tBen\t100\tAnna:x"), nil)              -- the item isn't a number
        expect(Sharing.Decode("B\tBen\t100\tAnna"), nil)
        local many = {}
        for i = 1, 13 do table.insert(many, i .. ":1") end
        expect(Sharing.Decode("W\tBen\t100\t" .. table.concat(many, ",")), nil)   -- more wishes than allowed
        many = {}
        for i = 1, 6 do table.insert(many, "Anna:" .. i) end
        expect(Sharing.Decode("B\tBen\t100\t" .. table.concat(many, ";")), nil)   -- more promises than allowed
    end)

    test("Apply takes in wishes and promises like the other kinds", function()
        local players = { Ben = { slots = {}, needs = {} } }
        expect(Sharing.Apply(players, { kind = "W", owner = "Ben", time = 100, data = { [RAGE_POTION] = 5 } }, "Me", NOW), "stored")
        expect(players.Ben.wishes, { [RAGE_POTION] = 5 })
        expect(players.Ben.wishesTime, 100)
        expect(Sharing.Apply(players, { kind = "B", owner = "Ben", time = 100, data = { Anna = { [785] = true } } }, "Me", NOW), "stored")
        expect(players.Ben.promises, { Anna = { [785] = true } })
    end)

    ---------------------------------------------------------------------------
    -- Appointments (A) and answers to them (S)
    ---------------------------------------------------------------------------

    test("Encode A writes a player's appointments: when, and a dungeon or a title, soonest first", function()
        local player = { appointments = { [1796137200] = { title = "Guild outing" }, [1796050800] = { dungeon = 799 } },
                         appointmentsTime = 1796000000 }
        expect(Sharing.Encode("A", "Anna Smith", player),
            "A\tAnna Smith\t1796000000\t1796050800:d799;1796137200:tGuild outing")
    end)

    test("Encode S writes a player's answers: whose appointment, when, and the answer", function()
        local player = { signups = { ["Ben Jones"] = { [1796137200] = "M" },
                                     ["Anna Smith"] = { [1796137200] = "N", [1796050800] = "H" } },
                         signupsTime = 1796000000 }
        expect(Sharing.Encode("S", "Halsin Pierog", player),
            "S\tHalsin Pierog\t1796000000\tAnna Smith:1796050800:H;Anna Smith:1796137200:N;Ben Jones:1796137200:M")
    end)

    test("Shared appointments and answers read back the same", function()
        local player = { appointments = { [1796050800] = { dungeon = 799 }, [1796137200] = { title = "Ausflug: Gnomeregan" } },
                         appointmentsTime = 300,
                         signups = { ["Anna Smith"] = { [1796050800] = "T" } }, signupsTime = 400 }
        expect(Sharing.Decode(Sharing.Encode("A", "Anna", player)),
            { kind = "A", owner = "Anna", time = 300, data = player.appointments })
        expect(Sharing.Decode(Sharing.Encode("S", "Anna", player)),
            { kind = "S", owner = "Anna", time = 400, data = player.signups })
        expect(Sharing.Decode("A\tAnna\t300\t"), { kind = "A", owner = "Anna", time = 300, data = {} })
        expect(Sharing.Decode("S\tAnna\t300\t"), { kind = "S", owner = "Anna", time = 300, data = {} })
    end)

    test("Every appointment and answer allowed fits in one message each, even with long names and titles", function()
        local appointments, signups = {}, {}
        for i = 1, 3 do    -- Appointments.MAX_PLANNED, each with the longest title (40 bytes)
            appointments[1796000000 + i] = { title = string.rep("ü", 20) }
        end
        for i = 1, 4 do    -- Appointments.MAX_SIGNUPS, each to someone with a long name
            signups["Isabella Vonkastilien-Realm " .. i] = { [1796000000 + i] = "D" }
        end
        local player = { appointments = appointments, appointmentsTime = 1796000000,
                         signups = signups, signupsTime = 1796000000 }
        local name = "Isabella Vonkastilien-Some Realm"
        expect(#Sharing.Encode("A", name, player) <= 255, true)
        expect(#Sharing.Encode("S", name, player) <= 255, true)
    end)

    test("Decode turns away broken appointments and answers", function()
        expect(Sharing.Decode("A\tAnna\t100\t1796050800"), nil)              -- no dungeon or title
        expect(Sharing.Decode("A\tAnna\t100\t1796050800:d"), nil)            -- the dungeon is missing
        expect(Sharing.Decode("A\tAnna\t100\t1796050800:dx"), nil)           -- the dungeon isn't a number
        expect(Sharing.Decode("A\tAnna\t100\t1796050800:t"), nil)            -- an empty title
        expect(Sharing.Decode("A\tAnna\t100\t1796050800:t|cffff0000Red"), nil)   -- a game code in the title
        expect(Sharing.Decode("A\tAnna\t100\t1796050800:t" .. string.rep("x", 41)), nil)   -- too long a title
        expect(Sharing.Decode("A\tAnna\t100\tsoon:d799"), nil)               -- the time isn't a number
        expect(Sharing.Decode("A\tAnna\t100\t1:d799;2:d799;3:d799;4:d799"), nil)   -- more than allowed
        expect(Sharing.Decode("S\tBen\t100\tAnna:1796050800:X"), nil)       -- an answer that doesn't exist
        expect(Sharing.Decode("S\tBen\t100\tAnna:1796050800"), nil)         -- no answer
        expect(Sharing.Decode("S\tBen\t100\t:1796050800:T"), nil)           -- whose is missing
        local many = {}
        for i = 1, 5 do table.insert(many, "Anna:" .. i .. ":D") end
        expect(Sharing.Decode("S\tBen\t100\t" .. table.concat(many, ";")), nil)   -- more answers than allowed
    end)

    test("Apply takes in appointments and answers like the other kinds", function()
        local players = { Ben = { slots = {}, needs = {} } }
        expect(Sharing.Apply(players, { kind = "A", owner = "Ben", time = 100, data = { [500] = { dungeon = 799 } } }, "Me", NOW), "stored")
        expect(players.Ben.appointments, { [500] = { dungeon = 799 } })
        expect(players.Ben.appointmentsTime, 100)
        expect(Sharing.Apply(players, { kind = "S", owner = "Ben", time = 100, data = { Anna = { [500] = "T" } } }, "Me", NOW), "stored")
        expect(players.Ben.signups, { Anna = { [500] = "T" } })
    end)

    test("The kinds are shared in this order, the new ones last", function()
        expect(Sharing.KIND_ORDER, { "P", "T", "N", "W", "B", "A", "S", "D" })
    end)

    ---------------------------------------------------------------------------
    -- Free (or not) on a date (D)
    ---------------------------------------------------------------------------

    test("Encode D writes a player's dates: by time block, month and day, + free, - not this time", function()
        local player = { days = { ["1205:evening"] = true, ["1204:evening"] = false, ["1204:late"] = true },
                         daysTime = 1796000000 }
        expect(Sharing.Encode("D", "Halsin Pierog", player), "D\tHalsin Pierog\t1796000000\tevening=1204-,1205+;late=1204+")
    end)

    test("Shared dates read back the same", function()
        local player = { days = { ["1205:evening"] = true, ["1231:late"] = false }, daysTime = 300 }
        expect(Sharing.Decode(Sharing.Encode("D", "Anna", player)),
            { kind = "D", owner = "Anna", time = 300, data = player.days })
        expect(Sharing.Decode("D\tAnna\t300\t"), { kind = "D", owner = "Anna", time = 300, data = {} })
    end)

    test("Every time block on each of 7 days fits in one message, even with a long name", function()
        local days = {}
        for day = 1, 7 do
            for _, block in ipairs({ "afternoon", "evening", "late" }) do
                days[string.format("12%02d", day) .. ":" .. block] = day % 2 == 0
            end
        end
        local player = { days = days, daysTime = 1796000000 }
        expect(#Sharing.Encode("D", "Isabella Vonkastilien-Some Realm", player) <= 255, true)
    end)

    test("Decode turns away broken dates", function()
        expect(Sharing.Decode("D\tAnna\t100\tevening=1205"), nil)     -- neither + nor -
        expect(Sharing.Decode("D\tAnna\t100\tevening=1305+"), nil)    -- there is no month 13
        expect(Sharing.Decode("D\tAnna\t100\tevening=1200+"), nil)    -- nor a day 0
        expect(Sharing.Decode("D\tAnna\t100\tevening=125+"), nil)     -- month and day take two digits each
        expect(Sharing.Decode("D\tAnna\t100\t=1205+"), nil)           -- no time block
        expect(Sharing.Decode("D\tAnna\t100\tevening="), nil)         -- a time block without dates
    end)

    test("A record too long for one message isn't sent at all (the game would refuse it)", function()
        local needs = {}
        for id = 1000, 1060 do
            needs[id] = true   -- 61 dungeons: far more than the game has
        end
        expect(Sharing.Encode("N", "Anna", Planner(nil, nil, needs, 100)), nil)
    end)

    test("Decode turns away broken and unknown messages", function()
        expect(Sharing.Decode(nil), nil)
        expect(Sharing.Decode(""), nil)
        expect(Sharing.Decode("hello"), nil)
        expect(Sharing.Decode("X\t1"), nil)                         -- a kind we don't know
        expect(Sharing.Decode("P\tAnna"), nil)                      -- fields missing
        expect(Sharing.Decode("P\t\t100\t165:1:75"), nil)           -- no name
        expect(Sharing.Decode("P\tAnna\tsoon\t165:1:75"), nil)      -- the time isn't a number
        expect(Sharing.Decode("P\tAnna\t100\t165:x:75"), nil)       -- the skill isn't a number
        expect(Sharing.Decode("P\tAnna\t100\t165:200:150"), nil)    -- more skill than the rank allows
        expect(Sharing.Decode("R\t"), nil)                          -- a request without its id
        expect(Sharing.Decode("T\tAnna\t100\tevening=8"), nil)      -- there is no day 8
        expect(Sharing.Decode("T\tAnna\t100\tevening=0"), nil)      -- nor a day 0
        expect(Sharing.Decode("T\tAnna\t100\tevening="), nil)       -- a time block without days
        expect(Sharing.Decode("T\tAnna\t100\t=24"), nil)            -- days without a time block
        expect(Sharing.Decode("T\tAnna\t100\tevening=24;;"), nil)   -- an empty part
        expect(Sharing.Decode("N\tAnna\t100\t799,x"), nil)          -- a dungeon that isn't a number
        expect(Sharing.Decode("N\tAnna\t100\t799,,800"), nil)       -- an empty part
    end)

    test("A request is a short line with a random id", function()
        expect(Sharing.EncodeRequest("4711"), "R\t4711")
        expect(Sharing.Decode("R\t4711"), { kind = "R", id = "4711" })
    end)

    ---------------------------------------------------------------------------
    -- Which data wins: the newest from the player's own game
    ---------------------------------------------------------------------------

    test("Apply saves newer professions, and they always beat ones entered by hand", function()
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 75 } }, nil) }
        local professions = { [LEATHERWORKING] = { max = 150, skill = 120 } }
        expect(Sharing.Apply(players, Record("Anna", 100, professions), "Me", NOW), "stored")
        expect(players.Anna.professions, professions)
        expect(players.Anna.professionsTime, 100)

        local newer = { [LEATHERWORKING] = { max = 150, skill = 121 } }
        expect(Sharing.Apply(players, Record("Anna", 200, newer), "Me", NOW), "stored")
        expect(players.Anna.professions, newer)
    end)

    test("Apply reports older professions, so we can send ours back", function()
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 121 } }, 200) }
        expect(Sharing.Apply(players, Record("Anna", 100, {}), "Me", NOW), "older")
        expect(players.Anna.professionsTime, 200)   -- unchanged
    end)

    test("Apply with the same time is nothing new", function()
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 121 } }, 200) }
        expect(Sharing.Apply(players, Record("Anna", 200, {}), "Me", NOW), "same")
    end)

    test("Apply ignores players who aren't in our list", function()
        local players = {}
        expect(Sharing.Apply(players, Record("Stranger", 100, {}), "Me", NOW), "ignored")
        expect(Sharing.Apply(players, Times("Stranger", 100, {}), "Me", NOW), "ignored")
        expect(players, {})
    end)

    test("Apply turns away records dated in the future: made up or broken", function()
        -- Everyone's game uses the realm's clock, so a real record is never 5 minutes ahead.
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 120 } }, 100) }
        expect(Sharing.Apply(players, Record("Anna", NOW + 3600, {}), "Me", NOW), "future")
        expect(players.Anna.professionsTime, 100)   -- unchanged
        expect(Sharing.Apply(players, Times("Anna", NOW + 3600, {}), "Me", NOW), "future")
        expect(Sharing.Apply(players, Record("Anna", NOW + 60, {}), "Me", NOW), "stored")   -- a minute is fine
    end)

    test("Apply replaces a saved record from the future with a real one", function()
        -- Saved before this check existed: it would otherwise win until that time comes.
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 300, skill = 1 } }, NOW + 99999) }
        local real = { [LEATHERWORKING] = { max = 150, skill = 120 } }
        expect(Sharing.Apply(players, Record("Anna", NOW - 10, real), "Me", NOW), "stored")
        expect(players.Anna.professions, real)
    end)

    test("Apply never overwrites your own professions: your game knows better", function()
        local mine = { [LEATHERWORKING] = { max = 150, skill = 89 } }
        local players = { Me = NewPlayer(mine, 100) }
        expect(Sharing.Apply(players, Record("Me", 50, {}), "Me", NOW), "older")   -- they have old data of yours
        expect(Sharing.Apply(players, Record("Me", 100, mine), "Me", NOW), "same")  -- they have yours
        expect(players.Me.professions, mine)
        expect(players.Me.professionsTime, 100)
    end)

    test("Apply corrects wrong data about you: yours gets a newer time, to send again", function()
        local mine = { [LEATHERWORKING] = { max = 150, skill = 89 } }
        local wrong = { [LEATHERWORKING] = { max = 300, skill = 1 } }

        local players = { Me = NewPlayer(mine, 100) }
        expect(Sharing.Apply(players, Record("Me", 200, wrong), "Me", NOW), "corrected")
        expect(players.Me.professions, mine)          -- still yours
        expect(players.Me.professionsTime, NOW)       -- newer than theirs, so it wins everywhere

        players = { Me = NewPlayer(mine, 100) }
        expect(Sharing.Apply(players, Record("Me", 100, wrong), "Me", NOW), "corrected")   -- same time, other data

        players = { Me = NewPlayer(mine, 100) }      -- a fake a little ahead of the clock: yours goes one second later
        expect(Sharing.Apply(players, Record("Me", NOW + 200, wrong), "Me", NOW), "corrected")
        expect(players.Me.professionsTime, NOW + 201)
    end)

    test("Apply can't correct data about you before your game has read yours", function()
        local players = { Me = NewPlayer({ [LEATHERWORKING] = { max = 75 } }, nil) }   -- entered by hand
        expect(Sharing.Apply(players, Record("Me", 200, {}), "Me", NOW), "ignored")
        expect(players.Me.professions, { [LEATHERWORKING] = { max = 75 } })
    end)

    test("Apply: free times follow the same rules, with a time of their own", function()
        local players = { Anna = Planner({ ["1:late"] = true }, nil) }   -- entered by hand
        local theirs = { ["3:evening"] = true }
        expect(Sharing.Apply(players, Times("Anna", 100, theirs), "Me", NOW), "stored")
        expect(players.Anna.slots, theirs)
        expect(players.Anna.slotsTime, 100)
        expect(players.Anna.professionsTime, nil)   -- the other kinds are untouched
        expect(players.Anna.needsTime, nil)
        expect(Sharing.Apply(players, Times("Anna", 50, {}), "Me", NOW), "older")
        expect(Sharing.Apply(players, Times("Anna", 100, theirs), "Me", NOW), "same")
        expect(players.Anna.slots, theirs)
    end)

    test("Apply: dungeons still needed too", function()
        local players = { Anna = Planner() }
        expect(Sharing.Apply(players, Needs("Anna", 100, { [DEADMINES] = true }), "Me", NOW), "stored")
        expect(players.Anna.needs, { [DEADMINES] = true })
        expect(players.Anna.needsTime, 100)
        expect(players.Anna.slotsTime, nil)
    end)

    test("Apply corrects wrong free times about you, and keeps yours", function()
        local mine = { ["3:evening"] = true }
        local players = { Me = Planner(mine, 100) }
        expect(Sharing.Apply(players, Times("Me", 100, mine), "Me", NOW), "same")
        expect(Sharing.Apply(players, Times("Me", 200, { ["1:late"] = true }), "Me", NOW), "corrected")
        expect(players.Me.slots, mine)
        expect(players.Me.slotsTime, NOW)
    end)

    test("Apply gives you back your own free times and dungeons, if you have none here (a new computer)", function()
        -- Unlike professions, your game can't read these: the guild's copy is all there is.
        local players = { Me = Planner() }
        expect(Sharing.Apply(players, Times("Me", 100, { ["3:evening"] = true }), "Me", NOW), "stored")
        expect(Sharing.Apply(players, Needs("Me", 100, { [DEADMINES] = true }), "Me", NOW), "stored")
        expect(players.Me.slots, { ["3:evening"] = true })
        expect(players.Me.slotsTime, 100)
        expect(players.Me.needs, { [DEADMINES] = true })
    end)

    test("AllShared lists every record that came from the player themselves, by name, then kind", function()
        local some = { [LEATHERWORKING] = { max = 75, skill = 10 } }
        local players = {
            Zed  = NewPlayer(some, 100),
            anna = NewPlayer(some, 100),
            Ben  = NewPlayer(some, nil),          -- entered by hand
            Gone = NewPlayer(some, 100, false),   -- left the guild
        }
        players.anna.needsTime = 100
        players.Ben.slotsTime = 100
        expect(Sharing.AllShared(players), {
            { kind = "P", name = "anna" }, { kind = "N", name = "anna" },
            { kind = "T", name = "Ben" },
            { kind = "P", name = "Zed" },
        })
    end)

    ---------------------------------------------------------------------------
    -- Entering free times and dungeons in the window
    ---------------------------------------------------------------------------

    test("Entered: what you enter for yourself gets a time, so it's shared", function()
        local player = Planner()
        Sharing.Entered(player, "T", true, NOW)
        expect(player.slotsTime, NOW)
        expect(player.needsTime, nil)
        Sharing.Entered(player, "N", true, NOW)
        expect(player.needsTime, NOW)
    end)

    test("Entered: a second change in the same second is still newer than the first", function()
        local player = Planner()
        Sharing.Entered(player, "T", true, NOW)
        Sharing.Entered(player, "T", true, NOW)
        expect(player.slotsTime, NOW + 1)
    end)

    test("Entered: what you enter for someone else is by hand: not shared", function()
        local player = Planner({ ["3:evening"] = true }, 100, { [DEADMINES] = true }, 100)
        Sharing.Entered(player, "T", false, NOW)
        expect(player.slotsTime, nil)
        expect(player.needsTime, 100)   -- only what changed
    end)

    test("ClaimOldEntries: what you entered for yourself before sharing existed gets shared", function()
        local player = Planner({ ["3:evening"] = true }, nil, { [DEADMINES] = true }, nil)
        expect(Sharing.ClaimOldEntries(player, NOW), true)
        expect(player.slotsTime, NOW)
        expect(player.needsTime, NOW)
    end)

    test("ClaimOldEntries leaves empty ones alone: they mustn't wipe out what others entered for you", function()
        local player = Planner()
        expect(Sharing.ClaimOldEntries(player, NOW), false)
        expect(player.slotsTime, nil)
        expect(player.needsTime, nil)
    end)

    test("ClaimOldEntries keeps times that are already there, and never touches professions", function()
        local player = Planner({ ["3:evening"] = true }, 100, { [DEADMINES] = true }, nil)
        player.professions = { [LEATHERWORKING] = { max = 75 } }
        expect(Sharing.ClaimOldEntries(player, NOW), true)
        expect(player.slotsTime, 100)
        expect(player.needsTime, NOW)
        expect(player.professionsTime, nil)   -- professions come from your game, not from here
        expect(Sharing.ClaimOldEntries(player, NOW), false)
    end)

    test("DropHandEntries: what was entered by hand for others goes, what they shared stays", function()
        local players = {
            Anna = Planner({ ["3:evening"] = true }, nil, { [DEADMINES] = true }, 100),   -- times by hand, dungeons hers
            Ben  = NewPlayer({ [LEATHERWORKING] = { max = 75 } }, nil),                  -- professions by hand
            Carl = NewPlayer({ [LEATHERWORKING] = { max = 75, skill = 10 } }, 100),      -- his own
        }
        expect(Sharing.DropHandEntries(players, {}), 2)
        expect(players.Anna.slots, {})
        expect(players.Anna.needs, { [DEADMINES] = true })
        expect(players.Ben.professions, {})
        expect(players.Carl.professions, { [LEATHERWORKING] = { max = 75, skill = 10 } })
        expect(Sharing.DropHandEntries(players, {}), 0)   -- nothing left to drop
    end)

    test("DropHandEntries keeps everything of your own characters, shared yet or not", function()
        local players = {
            Me  = Planner({ ["3:evening"] = true }, nil, { [DEADMINES] = true }, nil),
            Alt = NewPlayer({ [LEATHERWORKING] = { max = 75 } }, nil),
        }
        expect(Sharing.DropHandEntries(players, { Me = true, Alt = true }), 0)
        expect(players.Me.slots, { ["3:evening"] = true })
        expect(players.Me.needs, { [DEADMINES] = true })
        expect(players.Alt.professions, { [LEATHERWORKING] = { max = 75 } })
    end)

    ---------------------------------------------------------------------------
    -- The outbox: messages waiting to be sent, one at a time
    ---------------------------------------------------------------------------

    test("The outbox hands out one message at a time, each once it is due", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { text = "R\t1" }, 10)
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "anna" }, 5)
        expect(Sharing.Next(outbox, 4), nil)
        expect(Sharing.Next(outbox, 5).text, "anna")
        expect(Sharing.Next(outbox, 9), nil)
        expect(Sharing.Next(outbox, 10).text, "R\t1")
        expect(Sharing.Next(outbox, 99), nil)
    end)

    test("A newer record replaces the waiting one, and goes at the earlier time", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "old" }, 30)
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 200, text = "new" }, 40)
        expect(Sharing.Next(outbox, 30).text, "new")
        expect(Sharing.Next(outbox, 99), nil)

        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 300, text = "later" }, 30)
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 400, text = "sooner" }, 5)
        expect(Sharing.Next(outbox, 5).text, "sooner")
    end)

    test("An older record than the waiting one is dropped", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 200, text = "new" }, 30)
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "old" }, 10)
        expect(Sharing.Next(outbox, 29), nil)
        expect(Sharing.Next(outbox, 30).text, "new")
        expect(Sharing.Next(outbox, 99), nil)
    end)

    test("A player's records of different kinds wait side by side", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "professions" }, 10)
        Sharing.Queue(outbox, { kind = "T", owner = "Anna", time = 100, text = "times" }, 10)
        Sharing.Queue(outbox, { kind = "N", owner = "Anna", time = 100, text = "needs" }, 10)
        expect(Sharing.Next(outbox, 10).text, "professions")
        expect(Sharing.Next(outbox, 10).text, "times")
        expect(Sharing.Next(outbox, 10).text, "needs")
    end)

    test("Heard: once someone else sent a player's record, ours isn't needed", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "anna" }, 10)
        Sharing.Queue(outbox, { kind = "P", owner = "Ben", time = 100, text = "ben" }, 10)
        Sharing.Heard(outbox, "P", "Anna", 100)
        expect(Sharing.Next(outbox, 10).text, "ben")
        expect(Sharing.Next(outbox, 10), nil)
    end)

    test("Heard keeps ours when it is newer than what was sent", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 200, text = "anna" }, 10)
        Sharing.Heard(outbox, "P", "Anna", 100)
        expect(Sharing.Next(outbox, 10).text, "anna")
    end)

    test("Heard only drops the kind that was sent", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 100, text = "professions" }, 10)
        Sharing.Queue(outbox, { kind = "T", owner = "Anna", time = 100, text = "times" }, 10)
        Sharing.Heard(outbox, "T", "Anna", 100)
        expect(Sharing.Next(outbox, 10).text, "professions")
        expect(Sharing.Next(outbox, 10), nil)
    end)

    test("PutBack puts a message first in line, to try again", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { kind = "P", owner = "Anna", time = 1, text = "anna" }, 0)
        Sharing.Queue(outbox, { kind = "P", owner = "Ben", time = 1, text = "ben" }, 0)
        local first = Sharing.Next(outbox, 0)
        Sharing.PutBack(outbox, first)
        expect(Sharing.Next(outbox, 0).text, "anna")
        expect(Sharing.Next(outbox, 0).text, "ben")
    end)

    ---------------------------------------------------------------------------
    -- Showing it
    ---------------------------------------------------------------------------

    test("AgeText says roughly how long ago", function()
        expect(Sharing.AgeText(5), "just now")
        expect(Sharing.AgeText(-30), "just now")   -- clocks that disagree a little
        expect(Sharing.AgeText(12 * 60), "12 min ago")
        expect(Sharing.AgeText(3 * 3600 + 100), "3 h ago")
        expect(Sharing.AgeText(86400), "1 day ago")
        expect(Sharing.AgeText(5 * 86400), "5 days ago")
    end)

    test("AgeText speaks your language, given the texts (L, see Locale.lua)", function()
        local L = setmetatable({ ["%d min ago"] = "vor %d Min", ["just now"] = "gerade eben" },
            { __index = function(_, text) return text end })   -- anything else stays English
        expect(Sharing.AgeText(12 * 60, L), "vor 12 Min")
        expect(Sharing.AgeText(5, L), "gerade eben")
        expect(Sharing.AgeText(86400, L), "1 day ago")
    end)
end

if ns then
    ns.DefineSharingTests = DefineTests
end
return DefineTests
