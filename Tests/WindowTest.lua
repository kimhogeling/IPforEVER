-- Tests/WindowTest.lua
-- Opens the addon's window in a fake game (Tests/FakeGame.lua) and clicks
-- through it like a player: all three tabs, the Everyone view, entering your
-- own times and dungeons (others' can't be clicked), shared professions, making
-- and promising wishes, chat messages, tooltips, a player leaving the guild,
-- the minimap button and the /ip commands.
--
-- It does all of that twice: in an English game, then in a German one. In
-- German, everything the window, its tooltips and its messages show must be
-- German: it fails if an English text or profession name is left.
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

local ALCHEMY, TAILORING, HERBALISM, MINING, FIRST_AID = 171, 197, 182, 186, 129
local RAGE_POTION, MAGEROYAL, LINEN_BAG, NO_SUCH_ITEM = 5631, 785, 4238, 999999

-- What the game calls things, in each language. The addon gets these from
-- the game; it doesn't translate them itself.
local GAME_TEXTS = {
    enUS = { Tailoring = "Tailoring", Cooking = "Cooking", ["First Aid"] = "First Aid", Swords = "Swords",
             Professions = "Professions", Deadmines = "The Deadmines",
             items = { [RAGE_POTION] = "Rage Potion", [MAGEROYAL] = "Mageroyal", [LINEN_BAG] = "Linen Bag" } },
    deDE = { Tailoring = "Schneiderei", Cooking = "Kochkunst", ["First Aid"] = "Erste Hilfe", Swords = "Schwerter",
             Professions = "Berufe", Deadmines = "Die Todesminen",
             items = { [RAGE_POTION] = "Wuttrank", [MAGEROYAL] = "Maguskönigskraut", [LINEN_BAG] = "Leinenbeutel" } },
}

-- What English looks like, to find it in a German window: each English text
-- that has a different German one, split at its placeholders (%s), and each
-- English profession name. Whole words only, so "Expert" isn't found in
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
    for _, profession in ipairs(ns.Professions.LIST) do
        if profession.de ~= profession.name then
            Add(profession.name)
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
    }
    local game = FakeGame.New({
        folder = folder,
        member = roster[1],
        roster = roster,
        -- Spellbook slots 2 and 3 are empty, like in the real game.
        professions = { [1] = { T.Tailoring, 120, 150 }, [4] = { T.Cooking, 50, 75 } },
        skillLines = { { T.Professions, true }, { T.Tailoring, false, 120, 150 },
                       { T["First Aid"], false, 30, 75 }, { T.Swords, false, 200, 300 } },
        dungeons = {
            [799] = { fullName = T.Deadmines, minLevelSuggestion = 17, maxLevelSuggestion = 24 },
            [816] = { fullName = "Stratholme", minLevelSuggestion = 58, maxLevelSuggestion = 60 },
        },
        items = T.items,
        bags = { [MAGEROYAL] = 7 },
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
    local function ProfessionRow(id)
        return game.Find(function(o) local p = rawget(o, "profession"); return p and p.id == id end)
    end
    local function Cell(day, blockID)
        return game.Find(function(o) return rawget(o, "day") == day and rawget(o, "blockID") == blockID end)
    end
    local function WishRow(wisher, itemID)
        return game.Find(function(o)
            local wish = rawget(o, "wish")
            return wish and wish.wisher == wisher and wish.itemID == itemID and o:IsVisible()
        end)
    end
    local function AddButton()
        return game.Find(function(o) return o._kind == "Button" and o._text == ns.L["Add"] end)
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
    local TIMES, WISHES, PROFESSIONS = 1, 2, 3   -- the tabs, in their order

    ns.ToggleWindow()
    Check("The window opens on the Times & Appointments tab", game.selectedTab, TIMES)
    Check("It says nobody has shared evenings yet",
        Shows(L["Nobody has shared evenings yet. Click your name on the left to enter yours."]), true)
    Look("Times tab, Everyone")
    game.Hover(Cell(4, "evening"))
    Check("A time's tooltip says who is free", Has(game.tooltip, L["Nobody is free."]), true)
    Look("Tooltip of Thursday 18-21", game.tooltip)

    game.Click(game.Tab(PROFESSIONS))
    Check("The Professions tab opens", game.selectedTab, PROFESSIONS)
    Check("... and is remembered for next time", ns.db.tab, PROFESSIONS)
    Check("You were found by your character ID", ns.OwnPlayerKey(), "Kim Surname")
    Check("Your Tailoring was read from the game", game.Skill("Kim Surname", TAILORING), "120/150")
    Check("Your First Aid too, from the skill list", game.Skill("Kim Surname", FIRST_AID), "30/75")
    Check("The other Kim got nothing", ns.db.players["Kim Other"].professions, nil)
    Check("Everyone's view: who has which profession", Shows(L["Who has which profession"]), true)
    local function ProfessionName(id) return ns.ProfessionName(ns.Professions.Get(id)) end
    Check("Mining gathers for two professions, joined with \"and\"", Shows(string.format(L["gathers for %s"],
        string.format(L["%s and %s"], ProfessionName(164), ProfessionName(202)))), true)
    Look("Professions tab, Everyone")

    game.Click(game.PlayerRow("Anna"))
    Check("Anna hasn't shared hers: her page says they'd come by themselves",
        Shows(string.format(L["If %s installs IPforEVER, their own professions arrive by themselves."], "Anna")), true)
    Check("... and her professions can't be clicked", ProfessionRow(ALCHEMY):IsMouseEnabled(), false)
    game.Click(ProfessionRow(ALCHEMY)); game.Click(ProfessionRow(MINING), "RightButton")
    Check("... so they stay as they are: only her own game knows them", ns.db.players.Anna.professions, nil)
    Check("... and no count of her main professions: nobody knows it",
        Shows(string.format(L["Main professions (crafting and gathering): %d of 2."], 0)), false)
    Check("... and no list of professions at all",
        tostring(ProfessionRow(ALCHEMY):IsVisible()) .. " " .. tostring(Shows(L["Crafting"])), "false false")
    Look("Professions tab, Anna")

    -- Ben's arrive from his own game: Alchemy, Mining and Tailoring, one main profession too many.
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "P\tBen\t1796000000\t171:100:150,186:80:150,197:60:75", "GUILD", "Ben")
    game.Click(game.PlayerRow("Ben"))
    Check("Ben's page says he shared them",
        Shows(string.format(L["Shared by %s's own IPforEVER, %s."], "Ben", L["just now"])), true)
    Check("... and warns about three main professions",
        Shows(string.format(L["Main professions: %d, but a character can only learn 2."], 3)), true)
    Check("His list has only his professions",
        tostring(ProfessionRow(ALCHEMY):IsVisible()) .. " " .. tostring(ProfessionRow(MINING):IsVisible())
        .. " " .. tostring(ProfessionRow(HERBALISM):IsVisible()), "true true false")
    Check("... under their headings, and no heading without any",
        tostring(Shows(L["Gathering"])) .. " " .. tostring(Shows(L["Secondary skills"])), "true false")
    Look("Professions tab, Ben")

    -- Carl's game shares that he has no professions at all.
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "P\tCarl\t1796000000\t", "GUILD", "Carl")
    game.Click(game.PlayerRow("Carl"))
    Check("Carl shared that he has none: his page says so",
        Shows(string.format(L["%s has no professions yet."], "Carl")), true)
    Check("... with no list, and no count",
        tostring(ProfessionRow(ALCHEMY):IsVisible()) .. " "
        .. tostring(Shows(string.format(L["Main professions (crafting and gathering): %d of 2."], 0))), "false false")
    Look("Professions tab, Carl")

    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your own page says it's read from the game",
        Shows(L["This is you: read from the game whenever your skills change, and shared with guild members who use IPforEVER."]), true)
    Check("... and lists every profession, also the ones you don't have", ProfessionRow(HERBALISM):IsVisible(), true)
    Look("Professions tab, you")

    game.Click(EveryoneRow())
    Check("Everyone: every profession is listed", ProfessionRow(HERBALISM):IsVisible(), true)
    Check("... with a tip that nobody gathers for Ben's Alchemy",
        Shows(string.format(L["%s (%s) needs %s, which nobody has yet."], ProfessionName(ALCHEMY), "Ben", ProfessionName(HERBALISM))), true)
    Look("Professions tab, Everyone, with tips")

    game.Click(game.Tab(TIMES))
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
    Look("Times tab, Carl")

    -- The next 7 days: the view the tab opens with. Column 2 is tomorrow. One row: the evening.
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
    Check("The tab opens on the next 7 days, today first, evenings from 20:00, with a button for the usual week",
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
    Look("Times tab, you, next 7 days")

    game.Click(EveryoneRow())
    Check("Everyone: tomorrow evening counts you", CellText(2), "1")
    Check("... and it's the best evening so far, with what you want to do",
        Shows(string.format(L["Best evening so far: %s, %d free; %d of them want %s. Click an evening to plan it."],
            DateText(days[2]) .. " " .. L["from 20:00"], 1, 1, "Stratholme")), true)
    Look("Times tab, Everyone, next 7 days")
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
    Look("Times tab, you")

    -- Back in the next 7 days, your usual Thursday shows as "usually"; a click says "not this time".
    game.Click(ViewButton(L["Next 7 days"]))
    local thursday = 1
    while days[thursday].weekday ~= 4 do thursday = thursday + 1 end
    Check("The next 7 days show your usual Thursday evening as usually", CellText(thursday), L["usually"])
    game.Click(Cell(thursday, "evening"))
    Check("A click: not this Thursday", tostring(mine.days[days[thursday].key .. ":evening"]) .. " " .. CellText(thursday),
        "false " .. L["not"])
    Look("Times tab, you, not this Thursday")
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
    Look("Times tab, Anna (shared her week)")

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
    Look("Times tab, Anna (shared by her)")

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
    Look("Times tab, Everyone, Thursday evening picked")
    game.Click(Cell(4, "evening"))
    Check("Clicking the evening again closes the form", Shows(L["When:"]), false)

    game.Click(game.PlayerRow("Carl"))
    table.remove(roster, 5)          -- Carl leaves the guild while he's selected
    game.Fire("GUILD_ROSTER_UPDATE")
    Check("Carl left: the window goes back to Everyone", ns.UI.selectedName, nil)
    Look("Times tab after Carl left")

    game.Fire("SKILL_LINES_CHANGED")
    ns.ToggleWindow(); ns.ToggleWindow()
    Check("Closed and opened again: still on the last tab", game.selectedTab, TIMES)

    -- The wishlist.
    local item = T.items
    game.Click(game.Tab(WISHES))
    Check("The Wishes tab opens", game.selectedTab, WISHES)
    Check("Nobody wishes for anything yet", Shows(L["Nobody needs anything yet."]), true)
    Check("No box to make a wish in the Everyone view", game.env.IPforEVERWishItem:IsVisible(), false)
    Look("Wishes tab, Everyone, empty")

    game.Click(game.PlayerRow("Kim Surname"))
    local itemBox, countBox = game.env.IPforEVERWishItem, game.env.IPforEVERWishCount
    Check("Your own page has a box for the item", itemBox:IsVisible(), true)
    game.ShiftClickItem(RAGE_POTION)
    Check("A shift-click doesn't land in the box while you're not typing in it", itemBox:GetText(), "")
    itemBox:SetFocus()
    game.ShiftClickItem(RAGE_POTION, 20)   -- a stack of 20
    Check("A shift-clicked item lands in the box you're typing in", itemBox:GetText(), game.ItemLink(RAGE_POTION))
    Check("... and for a stack, the game opens its popup to split it", game.env.StackSplitFrame:IsShown(), true)
    game.NextFrame()
    Check("... which the addon closes, so it can't take the amount's keys", game.env.StackSplitFrame:IsShown(), false)
    game.Type(countBox, "5")
    Check("Clicking into the amount and typing 5 replaces the 1", countBox:GetText(), "5")
    game.Click(AddButton())
    local mine = ns.db.players["Kim Surname"]
    Check("Add wish: you wish for 5 Rage Potions", mine.wishes and mine.wishes[RAGE_POTION], 5)
    Check("... with a time, to be shared", mine.wishesTime, 1796000000)
    Check("... and the boxes are empty again", itemBox:GetText() .. "/" .. countBox:GetText(), "/1")
    Check("Your wish shows, with how many", Shows("[" .. item[RAGE_POTION] .. "]  x5"), true)
    itemBox:SetText(" 785 ")
    game.Type(countBox, "2x0")
    Check("Only digits go into the amount", countBox:GetText(), "20")
    game.PressEnter(itemBox)
    Check("A typed item ID works too, with Enter", mine.wishes[MAGEROYAL], 20)
    game.printed = {}
    itemBox:SetText(item[LINEN_BAG])
    game.PressEnter(itemBox)
    itemBox:SetText(tostring(NO_SUCH_ITEM))
    game.PressEnter(itemBox)
    Check("A name or a wrong ID isn't an item: chat says how it works",
        #game.printed .. " " .. tostring(Has(game.printed, L["That's not an item. Shift-click one into the box, or type its item ID."])), "2 true")
    Check("... and makes no wish", mine.wishes[NO_SUCH_ITEM], nil)
    Look("Chat after a wish that isn't an item", game.printed)
    Look("Wishes tab, you")
    game.Hover(WishRow("Kim Surname", RAGE_POTION))
    Check("Hovering a wish shows the item", game.tooltip[1], item[RAGE_POTION])
    Check("... and how to take it off", Has(game.tooltip, L["Right-click: take it off your list"]), true)
    Look("Tooltip of your wish", game.tooltip)
    game.Click(WishRow("Kim Surname", MAGEROYAL), "RightButton")
    Check("Right-click took the Mageroyal off your list", mine.wishes[MAGEROYAL], nil)

    -- Ben's wish arrives from his own game; the game doesn't know the item's name yet.
    game.loading[LINEN_BAG] = true
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "W\tBen\t1796000000\t4238:2,785:3", "GUILD", "Ben")
    game.Click(game.PlayerRow("Ben"))
    Check("Ben's wish shows while the item's name is on its way",
        Shows(string.format(L["Item %d"], LINEN_BAG) .. "  x2"), true)
    game.loading[LINEN_BAG] = nil
    game.Fire("GET_ITEM_INFO_RECEIVED", LINEN_BAG, true)
    Check("... and with its name once the game knows it", Shows("[" .. item[LINEN_BAG] .. "]  x2"), true)
    Check("You have 7 Mageroyal: his wish for it says so", Shows(string.format(L["You have %d."], 7)), true)
    Check("Ben's page has no box: wishes are each player's own", itemBox:IsVisible(), false)

    -- You're a tailor: opening your Tailoring window finds that you can make his Linen Bag.
    game.printed = {}
    game.tradeSkill.name = T.Tailoring
    game.tradeSkill.recipes = { { id = 3755, learned = true, output = LINEN_BAG }, { id = 3756, learned = false, output = 4240 } }
    game.tradeSkill.linked = true
    game.Fire("TRADE_SKILL_SHOW")
    Check("Someone else's profession window (linked in chat) counts for nothing", mine.crafts, nil)
    game.tradeSkill.linked = false
    game.Fire("TRADE_SKILL_SHOW")
    Check("Your own window: you can make Linen Bags", mine.crafts and mine.crafts[T.Tailoring][LINEN_BAG], true)
    Check("... not what you haven't learned", mine.crafts[T.Tailoring][4240], nil)
    local told = FakeGame.Plain(string.format(L["%s needs %s x%d: you can make it. Open /ip to promise it."],
        "Ben", game.ItemLink(LINEN_BAG), 2))
    Check("Chat tells you that you can make Ben's wish", Has(game.printed, told), true)
    game.Fire("TRADE_SKILL_LIST_UPDATE")
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "W\tBen\t1796000001\t4238:3,785:3", "GUILD", "Ben")
    local count = 0
    for _, line in ipairs(game.printed) do
        if FakeGame.Plain(line):find("[" .. item[LINEN_BAG] .. "]", 1, true) then count = count + 1 end
    end
    Check("... only once, however often the lists change", count, 1)
    Look("Chat about wishes you can help with", game.printed)
    Check("His page says you can make it", Shows(L["You can make it."]), true)
    Look("Wishes tab, Ben")

    game.Hover(WishRow("Ben", LINEN_BAG))
    Check("Hovering his wish says a click promises it", Has(game.tooltip, L["Click: I'll bring it"]), true)
    Look("Tooltip of Ben's wish", game.tooltip)
    game.Click(WishRow("Ben", LINEN_BAG))
    Check("A click promises to bring it", mine.promises and mine.promises.Ben and mine.promises.Ben[LINEN_BAG], true)
    Check("... shared with the guild", mine.promisesTime, 1796000000)
    Check("The wish says who brings it", Shows(string.format(L["Bringing it: %s"], "Kim Surname")), true)
    Check("... and hovering it again says how to take that back", Has(game.tooltip, L["Click: take back your promise"]), true)
    Look("Wishes tab, Ben, after promising")

    game.Click(EveryoneRow())
    Check("Everyone: the guild's wishes", Shows(L["What the guild needs"]), true)
    Check("... with who wished for each", Shows(string.format(L["for %s"], "Ben")), true)
    Check("... yours too", Shows(string.format(L["for %s"], "Kim Surname")), true)
    Look("Wishes tab, Everyone")

    -- Anna wishes for five things you have: chat names three, and counts the rest.
    game.printed = {}
    for _, id in ipairs({ 118, 765, 2447, 2449, 2450 }) do game.bags[id] = 1 end
    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "W\tAnna\t1796000000\t118:1,765:1,2447:1,2449:1,2450:1", "GUILD", "Anna")
    Check("Many wishes you can help with: chat names three, then counts the rest",
        #game.printed .. " " .. tostring(Has(game.printed, string.format(L["... and %d more you could help with. Open /ip to see them."], 2))),
        "4 true")
    Look("Chat about many wishes you can help with", game.printed)

    game.Fire("CHAT_MSG_ADDON", "IPforEVER", "W\tBen\t1796000002\t785:3", "GUILD", "Ben")
    Check("Ben got his Linen Bag: your promise is dropped", mine.promises.Ben, nil)
    Check("... and that's shared, so everyone knows", mine.promisesTime, 1796000001)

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
    game.Click(game.Tab(TIMES))
    game.Click(EveryoneRow())
    Check("Nothing planned yet: it says how to plan",
        Shows(L["Nothing planned yet. Click an evening above to plan a dungeon run or a meetup."]), true)
    Look("Times tab, Everyone, nothing planned")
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
    Look("Times tab, Everyone, the form")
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
    Look("Times tab, Everyone, one planned")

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
    Look("Times tab, Everyone, signed up")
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
    Look("Times tab, Anna, with appointments planned")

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
    Look("Times tab, Everyone, planning from the usual week")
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
    game.Click(game.Tab(TIMES))
    game.Click(EveryoneRow())
    Check("A month later: your and Anna's Thursday evening don't count for Everyone any more",
        FakeGame.Plain(Cell(4, "evening").text._text), "")
    Check("... and the line under the week says nobody entered evenings lately",
        Shows(L["Nobody has entered evenings in the last 30 days. Click your name on the left to enter yours."]), true)
    Look("Times tab, Everyone, a month later")
    game.Click(game.PlayerRow("Anna"))
    Check("Anna's page says her week is old and not counted",
        Shows(string.format(L["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."],
            "Anna", string.format(L["%d days ago"], 31))), true)
    Look("Times tab, Anna, a month later")
    local function StillRightButton()
        return game.Find(function(o) return o._kind == "Button" and o._text == L["Still right"] end)
    end
    Check("Anna's page has no button to keep her times: only she can", StillRightButton():IsVisible(), false)
    game.Click(game.PlayerRow("Kim Surname"))
    Check("Your page asks if your times and dungeons are still right",
        tostring(Shows(L["Your evenings and dungeons are over 30 days old and don't count for Everyone. Still right?"]))
        .. " " .. tostring(StillRightButton():IsVisible()), "true true")
    Look("Times tab, you, a month later")
    game.Click(StillRightButton())
    local mine = ns.db.players["Kim Surname"]
    Check("\"Still right\" makes them fresh, to be shared again", mine.slotsTime .. " " .. mine.needsTime, clock .. " " .. clock)
    Check("... and the question goes away", StillRightButton():IsVisible(), false)
    Check("... and your week still has Thursday evening", mine.slots["4:evening"], true)
    game.Click(EveryoneRow())
    Check("Everyone counts your Thursday evening again", FakeGame.Plain(Cell(4, "evening").text._text), "1")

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
