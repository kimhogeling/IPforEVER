-- Tests/WindowTest.lua
-- Opens the addon's window in a fake game (Tests/FakeGame.lua) and clicks
-- through it like a player: the Everyone view, entering your own evenings and
-- dungeons (others' can't be clicked), planning and answering appointments,
-- chat messages, tooltips, a player leaving the guild, the minimap button and
-- the /ip commands.
--
-- It does all of that twice: in an English game, then in a German one. In
-- German, everything the window, its tooltips and its messages show must be
-- German: it fails if an English text is left.
--
-- Run it on your Mac (like the tests, it needs Lua: brew install lua):
--
--     lua Tests/WindowTest.lua         run it
--     lua Tests/WindowTest.lua show    also print every text it sees, for example to read the German
--
-- It stops at the first check that fails, prints "WRONG: <what it got>,
-- expected <what it should be>", and exits with an error. All good: "WINDOW TEST OK".
--
-- The checks look for the addon's own texts (L["..."], see Locale.lua), so
-- they work in both languages. Run it whenever you change the window or its texts.
--
-- This file is not in the .toc, so the game never loads it.

-- The addon folder, worked out from where this file is (like Tests/run.lua).
local script = (arg and arg[0]) or ""
local folder = script:match("^(.*)Tests[/\\]WindowTest%.lua$")
if not folder then
    folder = (script == "WindowTest.lua") and "../" or ""   -- started from inside Tests/
end
local FakeGame = dofile(folder .. "Tests/FakeGame.lua")
local Check = FakeGame.Check
local SHOW = arg and arg[1] == "show"


-- What the game calls things, in each language. The addon gets these from
-- the game; it doesn't translate them itself.
local GAME_TEXTS = {
    enUS = { Deadmines = "The Deadmines" },
    deDE = { Deadmines = "Die Todesminen" },
}

-- What English looks like, to find it in a German window: each English text
-- that has a different German one, split at its placeholders (%s).
-- Whole words only, so "Expert" isn't found in
-- "Experte"; and words German uses too (like "Dungeons") don't count.
local function EnglishPatterns(ns)
    local german = {}
    for _, text in pairs(ns.Locale.TRANSLATIONS.deDE) do
        table.insert(german, text)
    end
    local patterns = {}
    local function Add(part)
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        if not part:find("%a%a%a") then
            return   -- too short to tell apart from German
        end
        local pattern = part:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        if part:find("^%w") then pattern = "%f[%w]" .. pattern end
        if part:find("%w$") then pattern = pattern .. "%f[%W]" end
        for _, text in ipairs(german) do
            if text:find(pattern) then
                return   -- German says it the same way
            end
        end
        table.insert(patterns, { part = part, pattern = pattern })
    end
    for english, german in pairs(ns.Locale.TRANSLATIONS.deDE) do
        if english ~= german then
            local split = english:gsub("%%[-+ #0-9.]*[%a%%]", "\1") .. "\1"
            for part in split:gmatch("([^\1]*)\1") do
                Add(part)
            end
        end
    end
    return patterns
end

local function RunWindowTest(locale)
    local T = GAME_TEXTS[locale]
    local START = 1796000000   -- the realm's clock when the test starts
    local clock = START         -- moves on near the end, to see old free times stop counting

    -- The guild. Two players called Kim: only the one with your character ID is you.
    local roster = {
        { name = "Kim Surname", first = "Kim", level = 60, class = "MAGE", guid = "Player-93-K", locale = locale },
        { name = "Kim Other",   first = "Kim", level = 60, class = "MAGE",    guid = "Player-93-X" },
        { name = "Anna",        first = "Anna", level = 42, class = "DRUID",  guid = "Player-93-A" },
        { name = "Ben",         first = "Ben", level = 60, class = "WARRIOR", guid = "Player-93-B" },
        { name = "Carl",        first = "Carl", level = 25, class = "PRIEST", guid = "Player-93-C" },
        { name = "Mira Surname", first = "Mira", level = 20, class = "PRIEST", guid = "Player-93-M" },   -- your alt
    }
    local game = FakeGame.New({
        folder = folder,
        member = roster[1],
        roster = roster,
        dungeons = {
            [799] = { fullName = T.Deadmines, minLevelSuggestion = 17, maxLevelSuggestion = 24 },
            [816] = { fullName = "Stratholme", minLevelSuggestion = 58, maxLevelSuggestion = 60 },
        },
        serverTime = function() return clock end,
    })
    local ns = game.ns

    -- Every text seen along the way, to look for English in the German run.
    local seen = {}
    local function Look(where, texts)
        texts = texts or game.Texts()
        if SHOW then print("   -- " .. where) end
        for _, text in ipairs(texts) do
            text = FakeGame.Plain(text)
            table.insert(seen, { where = where, text = text })
            if SHOW then print("      " .. text:gsub("\n", "\n      ")) end
        end
    end
    local function Shows(text)
        return #game.Visible(text) > 0
    end
    local function Has(lines, text)
        for _, line in ipairs(lines) do
            if FakeGame.Plain(line):find(text, 1, true) then return true end
        end
        return false
    end
    local function Cell(day, blockID)
        return game.Find(function(o) return rawget(o, "day") == day and rawget(o, "blockID") == blockID end)
    end
    local function EveryoneRow()
        return game.Find(function(o)
            local text = rawget(o, "text")
            return rawget(o, "playerName") == nil and text and FakeGame.Plain(text._text) == ns.L["Everyone"]
        end)
    end

    print(locale == "deDE" and "In a German game" or "In an English game")
    game.Fire("PLAYER_LOGIN")
    game.Fire("GUILD_ROSTER_UPDATE")
    local L = ns.L

    ns.ToggleWindow()
    Check("You were found by your character ID", ns.OwnPlayerKey(), "Kim Surname")
    Check("The window has one page: no tabs under it", game.env.IPforEVERWindowTab1, nil)
    Check("It says nobody has shared evenings yet",
        Shows(L["Nobody has shared evenings yet. Click your name on the left to enter yours."]), true)
    Look("Everyone")
    game.Hover(Cell(4, "evening"))
    Check("A time's tooltip says who is free", Has(game.tooltip, L["Nobody is free."]), true)
    Look("Tooltip of Thursday 18-21", game.tooltip)

    game.Click(game.PlayerRow("Carl"))
    local function DungeonRow(id)
        return game.Find(function(o) return rawget(o, "dungeonID") == id and o:IsVisible() end)
    end
    Check("Carl hasn't shared evenings: his page says each player enters their own",
        Shows(string.format(L["%s hasn't shared any evenings yet. Each player enters their own, in their own IPforEVER."], "Carl")), true)
    Check("... nor dungeons: no list, and the page says why",
        tostring(Shows(string.format(L["%s hasn't shared any dungeons yet. Each player enters their own, in their own IPforEVER."], "Carl")))
        .. " " .. tostring(DungeonRow(799) ~= nil), "true false")
    Check("... his evenings can't be clicked", Cell(1, "evening"):IsMouseEnabled(), false)
    game.Click(Cell(1, "evening"))
    Check("... so clicking them changes nothing", tostring(next(ns.db.players.Carl.slots)) .. " " .. tostring(ns.db.players.Carl.days), "nil nil")
    -- A click that gets through anyway (straight to the handler, past the mouse) does nothing either.
    Cell(1, "evening")._scripts.OnClick(Cell(1, "evening"), "LeftButton")
    Check("... not even a click that gets past the mouse", tostring(next(ns.db.players.Carl.slots)) .. " " .. tostring(ns.db.players.Carl.days), "nil nil")
    Look("Carl")

    -- The next 7 days: the view the window opens with. Column 2 is tomorrow. One row: the evening.
    local days = ns.Planner.NextDays(START, 7, os.date, os.time)
    local function ViewButton(text)
        return game.Find(function(o) return o._kind == "Button" and o._text == text and o:IsVisible() end)
    end
    local function DateText(day)
        return string.format("%s %d.%d.", ns.DAYS[day.weekday], day.day, day.month)
    end
    local function CellText(day)
        return FakeGame.Plain(Cell(day, "evening").text._text)
    end
    Check("The window opens on the next 7 days, today first, evenings from 20:00, with a button for the usual week",
        tostring(Shows(L["Today"])) .. " " .. tostring(Shows(L["from 20:00"])) .. " " .. tostring(ViewButton(L["Usual week"]) ~= nil)
        .. " " .. tostring(Cell(1, "afternoon") ~= nil), "true true true false")
    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your next 7 days: a click counts for that date only",
        Shows(L["Click an evening to say you're free (or not) on that date only. 'usually': from your usual week."]), true)
    game.Click(Cell(2, "evening"))
    local mine = ns.db.players["Kim Surname"]
    Check("A click marks tomorrow evening free, that date only, with a time to be shared",
        tostring(mine.days[days[2].key .. ":evening"]) .. " " .. tostring(mine.daysTime) .. " " .. tostring(next(mine.slots)),
        "true 1796000000 nil")
    Check("... and the cell says free", CellText(2), L["free"])

    -- Below your evenings: what you want to do. The dungeons at your level (60), to tick.
    Check("Your page lists the dungeons at your level, to tick",
        tostring(Shows(string.format(L["What %s wants to do (click to tick)"], "Kim Surname"))) .. " "
        .. tostring(DungeonRow(816) ~= nil) .. " " .. tostring(DungeonRow(799) ~= nil), "true true false")
    game.Click(DungeonRow(816))
    Check("A click ticks Stratholme, shared too", tostring(mine.needs[816]) .. " " .. tostring(mine.needsTime), "true 1796000000")
    Look("you, next 7 days")

    game.Click(EveryoneRow())
    Check("Everyone: tomorrow evening counts you", CellText(2), "1")
    Check("... and it's the best evening so far, with what you want to do",
        Shows(string.format(L["Best evening so far: %s, %d free; %d of them want %s. Click an evening to plan it."],
            DateText(days[2]) .. " " .. L["from 20:00"], 1, 1, "Stratholme")), true)
    Look("Everyone, next 7 days")
    game.Click(ViewButton(L["Usual week"]))
    Check("The button switches to the usual week, Monday first, and back",
        tostring(Shows(ns.DAYS[1])) .. " " .. tostring(Shows(L["Today"])) .. " " .. tostring(ViewButton(L["Next 7 days"]) ~= nil),
        "true false true")
    Check("... where tomorrow's exception doesn't count", CellText(days[2].weekday), "")

    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your own week can be clicked", Cell(4, "evening"):IsMouseEnabled(), true)
    game.Click(Cell(4, "evening"))
    Check("Your own week says the guild sees it",
        Shows(L["Click the evenings you can usually play. Guild members with IPforEVER see them."]), true)
    Check("A click marks your Thursday evening free", Shows(L["free"]), true)
    Check("What you enter for yourself gets a time, to be shared", mine.slotsTime, 1796000000)
    Look("you")

    -- Back in the next 7 days, your usual Thursday shows as "usually"; a click says "not this time".
    game.Click(ViewButton(L["Next 7 days"]))
    local thursday = 1
    while days[thursday].weekday ~= 4 do thursday = thursday + 1 end
    Check("The next 7 days show your usual Thursday evening as usually", CellText(thursday), L["usually"])
    game.Click(Cell(thursday, "evening"))
    Check("A click: not this Thursday", tostring(mine.days[days[thursday].key .. ":evening"]) .. " " .. CellText(thursday),
        "false " .. L["not"])
    Look("you, not this Thursday")
    game.Click(Cell(thursday, "evening"))
    Check("Another click: back to the usual week, the exception is gone", mine.days[days[thursday].key .. ":evening"], nil)
    game.Click(ViewButton(L["Usual week"]))

    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "T\tAnna\t1796000000\tevening=4", "GUILD", "Anna")
    game.Click(game.PlayerRow("Anna"))
    Check("Anna's shared week says where it came from",
        Shows(string.format(L["Shared by %s's own IPforEVER, %s."], "Anna", L["just now"])), true)
    Check("... and her Thursday evening is free", ns.db.players.Anna.slots["4:evening"], true)
    Check("She shared no dungeons: her page says so",
        Shows(string.format(L["%s hasn't shared any dungeons yet. Each player enters their own, in their own IPforEVER."], "Anna")), true)
    Look("Anna (shared her week)")

    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "N\tAnna\t1796000000\t799", "GUILD", "Anna")
    Check("Then her dungeons arrive: the list has her name in its title, and no \"click to tick\"",
        tostring(Shows(string.format(L["What %s wants to do"], "Anna")))
        .. " " .. tostring(Shows(string.format(L["What %s wants to do (click to tick)"], "Anna"))), "true false")
    Check("... only the dungeons she ticked",
        tostring(Shows(T.Deadmines)) .. " " .. tostring(Shows("Stratholme")), "true false")
    Check("... ticked, without a box", tostring(DungeonRow(799).check:IsShown()) .. " " .. tostring(DungeonRow(799).box:IsShown()),
        "true false")
    Check("... and they can't be clicked", DungeonRow(799):IsMouseEnabled(), false)
    DungeonRow(799)._scripts.OnClick(DungeonRow(799), "LeftButton")
    Check("... not even past the mouse", ns.db.players.Anna.needs[799], true)
    Look("Anna (shared by her)")

    -- Picking an evening on Everyone: who is free then, what they want to do, and a form to plan it.
    game.Click(EveryoneRow())
    Check("Everyone's week can be clicked again", Cell(4, "evening"):IsMouseEnabled(), true)
    game.Click(Cell(4, "evening"))
    local nextThursday = ns.Appointments.NextStart(START, 4, 20, os.date, os.time)
    local when = ns.WhenText(nextThursday)
    Check("Everyone: picking an evening says who is free then",
        Shows(string.format(L["%s, %d free: %s"], when, 2, "Anna, Kim Surname")), true)
    Check("... and what they want to do together, at their level (Anna is too high for the Deadmines)",
        Shows(string.format(L["They want to do: %s"], "Stratholme (1)")), true)
    Check("... frames it in gold, and opens the form at 20:00, with that dungeon",
        tostring(Cell(4, "evening").border:IsShown()) .. " " .. tostring(Shows("20:00")) .. " " .. tostring(Shows(L["When:"])),
        "true true true")
    Look("Everyone, Thursday evening picked")
    game.Click(Cell(4, "evening"))
    Check("Clicking the evening again closes the form", Shows(L["When:"]), false)

    game.Click(game.PlayerRow("Carl"))
    table.remove(roster, 5)          -- Carl leaves the guild while he's selected
    game.Fire("GUILD_ROSTER_UPDATE")
    Check("Carl left: the window goes back to Everyone", ns.UI.selectedName, nil)
    Look("After Carl left")


    -- Appointments.
    local Appointments = ns.Appointments
    local function ButtonWithText(text, parent)
        return game.Find(function(o)
            return o._kind == "Button" and o._text == text and o:IsVisible() and (not parent or rawget(o, "row") == parent)
        end)
    end
    local function AppointmentRow(organizer, start)
        return game.Find(function(o)
            local appointment = rawget(o, "appointment")
            return appointment and appointment.organizer == organizer and appointment.start == start and o:IsVisible()
        end)
    end
    local function AnswerButton(row, answer)
        return row.answerButtons[answer]
    end
    local function Arrow(field, by)
        return game.Find(function(o) return rawget(o, "field") == field and rawget(o, "by") == by and o:IsVisible() end)
    end
    game.Click(EveryoneRow())
    Check("Nothing planned yet: it says how to plan",
        Shows(L["Nothing planned yet. Click an evening above to plan a dungeon run or a meetup."]), true)
    Look("Everyone, nothing planned")
    local titleBox = game.env.IPforEVERAppointmentTitle
    Check("No form to plan until you click an evening", titleBox:IsVisible(), false)

    game.Click(ViewButton(L["Next 7 days"]))
    game.Click(Cell(2, "evening"))
    Check("An evening in the next 7 days opens the form on that date: tomorrow 20:00, Stratholme (you're free and want it)",
        tostring(Shows(L["Tomorrow"])) .. " " .. tostring(Shows("20:00")) .. " " .. tostring(Shows("Stratholme"))
        .. " " .. tostring(titleBox:IsVisible()), "true true true false")
    game.Click(Arrow("minutes", 30)); game.Click(Arrow("minutes", 30))
    Check("The arrows change the time, and the gold frame stays on that evening",
        tostring(Shows("21:00")) .. " " .. tostring(Cell(2, "evening").border:IsShown()), "true true")
    while not titleBox:IsVisible() do
        game.Click(Arrow("dungeonIndex", 1))   -- after the last dungeon: a title of your own
    end
    Look("Everyone, the form")
    game.printed = {}
    game.Click(ButtonWithText(L["Plan"]))
    Check("Planning without a title says what's missing",
        Has(game.printed, L["Pick a dungeon with the arrows, or type a title."]), true)
    titleBox:SetText("Guild outing")
    game.Click(ButtonWithText(L["Plan"]))
    local outing = Appointments.At(clock, 1, 21, 0, os.date, os.time)
    Check("\"Plan\" plans it, shared with the guild",
        tostring(mine.appointments[outing] and mine.appointments[outing].title) .. " " .. tostring(mine.appointmentsTime),
        "Guild outing " .. clock)
    Check("... and it shows in the list, with a button to cancel it",
        tostring(AppointmentRow("Kim Surname", outing) ~= nil) .. " "
        .. tostring(ButtonWithText(L["Cancel"], AppointmentRow("Kim Surname", outing)) ~= nil), "true true")
    Check("... and the form closes, its title box empty again", tostring(titleBox:IsVisible()) .. " [" .. titleBox:GetText() .. "]", "false []")
    Look("Everyone, one planned")

    -- Anna plans the Deadmines in two days.
    local deadmines = START + 2 * 86400
    game.printed = {}
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "A\tAnna\t" .. START .. "\t" .. deadmines .. ":d799", "GUILD", "Anna")
    Check("Chat tells you about Anna's new appointment", Has(game.printed, string.format(
        L["New appointment: %s, %s, planned by %s. Open /ip to answer."], ns.WhenText(deadmines), T.Deadmines, "Anna")), true)
    Look("Chat about a new appointment", game.printed)
    game.Click(EveryoneRow())
    Check("Everyone: both appointments, soonest first",
        tostring(AppointmentRow("Kim Surname", outing) ~= nil) .. " " .. tostring(AppointmentRow("Anna", deadmines) ~= nil),
        "true true")
    local row = AppointmentRow("Anna", deadmines)
    Check("... and Anna's has no cancel button for you", ButtonWithText(L["Cancel"], row), nil)

    -- In the grid: the evenings with an appointment have a gold strip.
    local column = ns.Planner.DayAt(deadmines, clock, os.date, os.time).offset + 1
    local function Strips()
        local shown = {}
        for day = 1, 7 do
            if Cell(day, "evening").planned:IsShown() then table.insert(shown, day) end
        end
        return table.concat(shown, ",")
    end
    Check("The evenings with an appointment have a gold strip: tomorrow, and Anna's", Strips(), "2," .. column)
    game.Hover(Cell(column, "evening"))
    Check("Hovering one lists what's planned", Has(game.tooltip, ns.ClockText(deadmines) .. " " .. T.Deadmines .. ", "
        .. string.format(L["planned by %s"], "Anna")), true)
    Check("... and you're not free then yet", Has(game.tooltip, "Kim"), false)
    Look("Tooltip of an evening with an appointment", game.tooltip)

    game.Click(AnswerButton(row, "H"))
    Check("\"Healer\" signs you up as healer, shared with the guild",
        tostring(Appointments.AnswerOf(mine, "Anna", deadmines)) .. " " .. tostring(mine.signupsTime), "H " .. clock)
    Check("... and the appointment says so", Shows(string.format(L["You: %s"], L["Healer"])), true)
    Check("... and counts you", Shows(string.format(L["Tank %d, Healer %d, Damage %d, Maybe %d"], 0, 1, 0, 0)), true)
    game.Hover(AppointmentRow("Anna", deadmines))
    Check("Hovering it lists who answered what", Has(game.tooltip, string.format(L["%s: %s"], L["Healer"], "Kim Surname")), true)
    Look("Tooltip of Anna's appointment", game.tooltip)
    game.Hover(AnswerButton(row, "H"))
    Check("Hovering an answer says how to take it back", Has(game.tooltip, L["Click your answer again to take it back."]), true)
    Look("Everyone, signed up")
    game.Click(AnswerButton(AppointmentRow("Anna", deadmines), "H"))
    Check("Clicking \"Healer\" again takes it back", Appointments.AnswerOf(mine, "Anna", deadmines), nil)
    game.Click(AnswerButton(AppointmentRow("Anna", deadmines), "D"))
    Check("Then \"Damage\"", Appointments.AnswerOf(mine, "Anna", deadmines), "D")
    game.Hover(Cell(column, "evening"))
    Check("Coming to it, you count as free that evening", Has(game.tooltip, "Kim"), true)
    game.Click(AnswerButton(AppointmentRow("Anna", deadmines), "M"))
    game.Hover(Cell(column, "evening"))
    Check("... but not with \"Maybe\"", Has(game.tooltip, "Kim"), false)
    game.Click(AnswerButton(AppointmentRow("Anna", deadmines), "D"))

    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your page: a gold strip on the evenings you plan or come to", Strips(), "2," .. column)

    game.Click(game.PlayerRow("Anna"))
    Check("A player's page lists what they want to do, not the appointments", AppointmentRow("Anna", deadmines), nil)
    Look("Anna, with appointments planned")

    game.Click(EveryoneRow())
    local cancel = ButtonWithText(L["Cancel"], AppointmentRow("Kim Surname", outing))
    game.Click(cancel)
    Check("Cancel asks first", tostring(cancel._text == L["Really cancel?"]) .. " " .. tostring(mine.appointments[outing] ~= nil),
        "true true")
    game.Click(cancel)
    Check("... and the second click cancels it", mine.appointments[outing], nil)
    Check("Anna's is still there, you're coming", AppointmentRow("Anna", deadmines) ~= nil, true)

    -- In the usual week, an evening plans the next such day: Thursday, the next Thursday 20:00.
    game.Click(ViewButton(L["Usual week"]))
    game.Click(Cell(4, "evening"))
    Check("In the usual week, an evening plans the next such day", Shows(ns.WhenText(Appointments.NextStart(clock, 4, 20, os.date, os.time))), true)
    Look("Everyone, planning from the usual week")
    game.Click(Cell(4, "evening"))

    -- Today, an evening that has begun already: the next half hour instead. START is a Monday at 01:53,
    -- so pretend it's 20:40 for a moment.
    local before = clock
    clock = Appointments.At(START, 0, 20, 40, os.date, os.time)
    game.Click(ViewButton(L["Next 7 days"]))
    game.Click(Cell(1, "evening"))
    Check("Today's evening at 20:40 plans today 21:00", Shows(ns.WhenText(Appointments.At(START, 0, 21, 0, os.date, os.time))), true)
    game.Click(Cell(1, "evening"))
    clock = before
    game.Click(ViewButton(L["Usual week"]))

    -- Ten minutes before Anna's run, the reminder.
    clock = deadmines - 10 * 60
    game.printed = {}
    for _, ticker in ipairs(game.tickers) do ticker.fn() end
    Check("Ten minutes before, chat reminds you", Has(game.printed, string.format(L["In %d minutes: %s, planned by %s. %s."],
        10, T.Deadmines, "Anna", string.format(L["Tank %d, Healer %d, Damage %d, Maybe %d"], 0, 0, 1, 0))), true)
    for _, ticker in ipairs(game.tickers) do ticker.fn() end
    Check("... once", #game.printed, 1)
    Look("Chat reminder", game.printed)

    -- A month later, nobody has changed their week: old free times and dungeons stop counting.
    clock = START + 31 * 24 * 60 * 60
    game.Click(EveryoneRow())
    Check("A month later: your and Anna's Thursday evening don't count for Everyone any more",
        FakeGame.Plain(Cell(4, "evening").text._text), "")
    Check("... and the line under the week says nobody entered evenings lately",
        Shows(L["Nobody has entered evenings in the last 30 days. Click your name on the left to enter yours."]), true)
    Look("Everyone, a month later")
    game.Click(game.PlayerRow("Anna"))
    Check("Anna's page says her week is old and not counted",
        Shows(string.format(L["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."],
            "Anna", string.format(L["%d days ago"], 31))), true)
    Look("Anna, a month later")
    local function StillRightButton()
        return game.Find(function(o) return o._kind == "Button" and o._text == L["Still right"] end)
    end
    Check("Anna's page has no button to keep her times: only she can", StillRightButton():IsVisible(), false)
    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your page asks if your times and dungeons are still right",
        tostring(Shows(L["Your evenings and dungeons are over 30 days old and don't count for Everyone. Still right?"]))
        .. " " .. tostring(StillRightButton():IsVisible()), "true true")
    Look("you, a month later")
    game.Click(StillRightButton())
    local mine = ns.db.players["Kim Surname"]
    Check("\"Still right\" makes them fresh, to be shared again", mine.slotsTime .. " " .. mine.needsTime, clock .. " " .. clock)
    Check("... and the question goes away", StillRightButton():IsVisible(), false)
    Check("... and your week still has Thursday evening", mine.slots["4:evening"], true)
    game.Click(EveryoneRow())
    Check("Everyone counts your Thursday evening again", FakeGame.Plain(Cell(4, "evening").text._text), "1")

    -- Your alt: you played Mira on this computer before. At the next login
    -- your characters become one person (Comm.lua, ns.GroupYourCharacters).
    ns.db.yourCharacters["Mira Surname"] = true
    ns.GroupYourCharacters()
    game.Click(EveryoneRow())
    Check("Your alt is right under you in the list, indented", #game.Visible("    Mira Surname"), 1)
    Check("... and belongs to you: Everyone counts you once on Thursday",
        FakeGame.Plain(Cell(4, "evening").text._text), "1")
    local function MainButton()
        return game.Find(function(o) return o._kind == "Button" and o._text == L["Make main"] end)
    end
    Check("Your own main's page has no button to make it your main", MainButton():IsVisible(), false)
    game.Click(game.PlayerRow("Mira Surname"))
    Check("Mira's page has the button", MainButton():IsVisible(), true)
    Look("Your alt's page")
    game.Hover(MainButton())
    Look("Tooltip of the main button", game.tooltip)
    game.Click(MainButton())
    Check("Mira is your main now, and has your evenings",
        tostring(ns.db.main) .. " " .. tostring(ns.db.players["Mira Surname"].slots["4:evening"]), "Mira Surname true")
    Check("... and Kim is her alt, without evenings of his own",
        ns.Planner.MainOf(ns.db.players, "Kim Surname") .. " " .. tostring(next(mine.slots)), "Mira Surname nil")
    Check("... so the list shows Kim under Mira, and her page no button", 
        #game.Visible("    Kim Surname") .. " " .. tostring(MainButton():IsVisible()), "1 false")

    local tooltip = {}
    game.minimapButton.OnTooltipShow({ AddLine = function(_, text) table.insert(tooltip, text) end })
    Check("The minimap button's tooltip says what clicking does", Has(tooltip, L["Click to open or close the window."]), true)
    Look("Minimap button tooltip", tooltip)

    game.printed = {}
    game.env.SlashCmdList.IPFOREVER("help")
    game.env.SlashCmdList.IPFOREVER("minimap")
    game.env.SlashCmdList.IPFOREVER("minimap")
    Check("/ip help lists the commands", Has(game.printed, L["Commands:"]), true)
    Check("/ip minimap hides and shows the button", Has(game.printed, L["Minimap button shown."]), true)
    Look("Chat after /ip help and /ip minimap twice", game.printed)

    game.printed = {}
    game.env.SlashCmdList.IPFOREVER("test")
    Check("/ip test: all tests pass in the game", Has(game.printed, " 0 failed."), true)

    if locale ~= "enUS" then
        local english = {}
        for _, pattern in ipairs(EnglishPatterns(ns)) do
            for _, item in ipairs(seen) do
                if item.text:find(pattern.pattern) then
                    table.insert(english, item.where .. ': "' .. pattern.part .. '" in "' .. item.text .. '"')
                end
            end
        end
        for _, line in ipairs(english) do print("   English: " .. line) end
        Check("No English left anywhere (" .. #seen .. " texts looked at)", #english, 0)
    end
end

RunWindowTest("enUS")
RunWindowTest("deDE")
print("WINDOW TEST OK")
