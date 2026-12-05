-- Tests/SharingTests.lua
-- Tests for Sharing.lua: the messages guild members' addons send each other,
-- which data wins, and the line of messages waiting to be sent.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local function DefineTests(Sharing, test, expect)

    local LEATHERWORKING, FIRST_AID = 165, 129
    local NOW = 1000   -- the realm's clock (GetServerTime) when a message arrives

    -- A player as the addon saves them. professionsTime is when their own game
    -- read their professions; nil means you entered them by hand.
    local function NewPlayer(professions, time, inGuild)
        return { class = "DRUID", level = 16, slots = {}, needs = {},
                 professions = professions, professionsTime = time, inGuild = inGuild }
    end

    -- A message as Decode returns it.
    local function Record(owner, time, professions)
        return { kind = "P", owner = owner, time = time, professions = professions }
    end

    ---------------------------------------------------------------------------
    -- The messages
    ---------------------------------------------------------------------------

    test("EncodeProfessions writes a player's professions as one short line", function()
        local player = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 89 },
                                   [FIRST_AID] = { max = 75, skill = 50 } }, 1796000000)
        expect(Sharing.EncodeProfessions("Halsin Pierog", player),
            "P\tHalsin Pierog\t1796000000\t129:50:75,165:89:150")
    end)

    test("EncodeProfessions shares nothing that was entered by hand", function()
        expect(Sharing.EncodeProfessions("Anna", NewPlayer({ [LEATHERWORKING] = { max = 150 } }, nil)), nil)
    end)

    test("EncodeProfessions passes on nothing dated in the future (made up or broken)", function()
        local some = { [LEATHERWORKING] = { max = 150, skill = 89 } }
        expect(Sharing.EncodeProfessions("Anna", NewPlayer(some, NOW + 3600), NOW), nil)
        expect(Sharing.EncodeProfessions("Anna", NewPlayer(some, NOW - 600), NOW), "P\tAnna\t400\t165:89:150")
    end)

    test("A shared line reads back as the same professions", function()
        local player = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 89 },
                                   [FIRST_AID] = { max = 75, skill = 50 } }, 1796000000)
        local message = Sharing.Decode(Sharing.EncodeProfessions("Halsin Pierog", player))
        expect(message, Record("Halsin Pierog", 1796000000, player.professions))
    end)

    test("Even all twelve professions and a long name fit in one message", function()
        local professions = {}
        for _, id in ipairs({ 171, 164, 333, 202, 165, 197, 182, 186, 393, 185, 129, 356 }) do
            professions[id] = { max = 300, skill = 300 }
        end
        local text = Sharing.EncodeProfessions("Isabella Vonkastilien-Some Realm", NewPlayer(professions, 1796000000))
        expect(#text <= 255, true)   -- the most one addon message can carry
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
        expect(players, {})
    end)

    test("Apply turns away records dated in the future: made up or broken", function()
        -- Everyone's game uses the realm's clock, so a real record is never 5 minutes ahead.
        local players = { Anna = NewPlayer({ [LEATHERWORKING] = { max = 150, skill = 120 } }, 100) }
        expect(Sharing.Apply(players, Record("Anna", NOW + 3600, {}), "Me", NOW), "future")
        expect(players.Anna.professionsTime, 100)   -- unchanged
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

    test("AllShared lists the players whose professions came from their own game", function()
        local some = { [LEATHERWORKING] = { max = 75, skill = 10 } }
        local players = {
            Zed  = NewPlayer(some, 100),
            anna = NewPlayer(some, 100),
            Ben  = NewPlayer(some, nil),          -- entered by hand
            Gone = NewPlayer(some, 100, false),   -- left the guild
        }
        expect(Sharing.AllShared(players), { "anna", "Zed" })
    end)

    ---------------------------------------------------------------------------
    -- The outbox: messages waiting to be sent, one at a time
    ---------------------------------------------------------------------------

    test("The outbox hands out one message at a time, each once it is due", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { text = "R\t1" }, 10)
        Sharing.Queue(outbox, { owner = "Anna", time = 100, text = "anna" }, 5)
        expect(Sharing.Next(outbox, 4), nil)
        expect(Sharing.Next(outbox, 5).text, "anna")
        expect(Sharing.Next(outbox, 9), nil)
        expect(Sharing.Next(outbox, 10).text, "R\t1")
        expect(Sharing.Next(outbox, 99), nil)
    end)

    test("A newer record replaces the waiting one, and goes at the earlier time", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { owner = "Anna", time = 100, text = "old" }, 30)
        Sharing.Queue(outbox, { owner = "Anna", time = 200, text = "new" }, 40)
        expect(Sharing.Next(outbox, 30).text, "new")
        expect(Sharing.Next(outbox, 99), nil)

        Sharing.Queue(outbox, { owner = "Anna", time = 300, text = "later" }, 30)
        Sharing.Queue(outbox, { owner = "Anna", time = 400, text = "sooner" }, 5)
        expect(Sharing.Next(outbox, 5).text, "sooner")
    end)

    test("An older record than the waiting one is dropped", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { owner = "Anna", time = 200, text = "new" }, 30)
        Sharing.Queue(outbox, { owner = "Anna", time = 100, text = "old" }, 10)
        expect(Sharing.Next(outbox, 29), nil)
        expect(Sharing.Next(outbox, 30).text, "new")
        expect(Sharing.Next(outbox, 99), nil)
    end)

    test("Heard: once someone else sent a player's record, ours isn't needed", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { owner = "Anna", time = 100, text = "anna" }, 10)
        Sharing.Queue(outbox, { owner = "Ben", time = 100, text = "ben" }, 10)
        Sharing.Heard(outbox, "Anna", 100)
        expect(Sharing.Next(outbox, 10).text, "ben")
        expect(Sharing.Next(outbox, 10), nil)
    end)

    test("Heard keeps ours when it is newer than what was sent", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { owner = "Anna", time = 200, text = "anna" }, 10)
        Sharing.Heard(outbox, "Anna", 100)
        expect(Sharing.Next(outbox, 10).text, "anna")
    end)

    test("PutBack puts a message first in line, to try again", function()
        local outbox = Sharing.NewOutbox()
        Sharing.Queue(outbox, { owner = "Anna", time = 1, text = "anna" }, 0)
        Sharing.Queue(outbox, { owner = "Ben", time = 1, text = "ben" }, 0)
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
