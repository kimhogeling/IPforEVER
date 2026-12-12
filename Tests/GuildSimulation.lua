-- Tests/GuildSimulation.lua
-- A guild of fake games, each running its own copy of the whole addon, joined
-- by a fake guild channel. It plays out a few evenings (who is online when,
-- skill-ups, free times entered in the window, an alt, a new computer, made-up
-- messages, German and French game clients, a wish, hand entries from before
-- 0.7, an appointment) and checks that everyone
-- ends up with the right professions, free times, dungeons, wishes,
-- promises, appointments and answers, without ever sending too fast.
--
-- Run it on your Mac (like the tests, it needs Lua: brew install lua):
--
--     lua Tests/GuildSimulation.lua
--
-- It stops at the first check that fails, prints "WRONG: <what it got>, expected
-- <what it should be>", and exits with an error. All good: "SIMULATION OK".
--
-- Tests/run.lua tests the rules one by one (Sharing.lua and friends). This
-- tests them working together, through Comm.lua, Data.lua and the window,
-- over time. Run it whenever you change how sharing works.
--
-- This file is not in the .toc, so the game never loads it.
--
-- How it works:
--   * NewGame builds one player's game with Tests/FakeGame.lua: fake versions of
--     the WoW functions the addon calls, then the addon's files loaded into it,
--     in .toc order, like the game.
--   * A message one game sends arrives at every game that is online, like the
--     guild's addon channel. The fake server refuses more than ten messages from
--     one player in ten seconds, like the real one.
--   * Run(seconds) moves the shared clock forward, so the addons' timers fire.
--   * LogIn loads the addon fresh with that player's saved data; LogOut saves it.
--     Characters on the same account share their saved data, like in the game.
--
-- Adding a scenario: add players to ROSTER and NewGame below, then use LogIn,
-- LogOut, Run, and Check(what, actual, expected) at the end of the file.

---------------------------------------------------------------------------
-- Where the addon is
---------------------------------------------------------------------------

-- The addon folder, worked out from where this file is (like Tests/run.lua).
local script = (arg and arg[0]) or ""
local folder = script:match("^(.*)Tests[/\\]GuildSimulation%.lua$")
if not folder then
    folder = (script == "GuildSimulation.lua") and "../" or ""   -- started from inside Tests/
end
local FakeGame = dofile(folder .. "Tests/FakeGame.lua")   -- the fake WoW each player's game runs in
local Check = FakeGame.Check

math.randomseed(42)   -- the addons wait random times: the same ones on every run

---------------------------------------------------------------------------
-- The guild
---------------------------------------------------------------------------

-- The guild roster, as GetGuildRosterInfo reports it. "first" is what
-- UnitName("player") gives on WoW Forever: the first name only.
local ROSTER = {
    { name = "Halsin Pierog", first = "Halsin", level = 16, class = "DRUID",   guid = "Player-93-H" },
    { name = "Anna Smith",    first = "Anna",   level = 30, class = "PRIEST",  guid = "Player-93-A" },
    { name = "Ben Jones",     first = "Ben",    level = 25, class = "WARRIOR", guid = "Player-93-B" },
    { name = "Jörg Weber",    first = "Jörg",   level = 20, class = "HUNTER",  guid = "Player-93-J",
      locale = "deDE" },   -- his game is set to German
    { name = "Chloe Martin",  first = "Chloe",  level = 22, class = "MAGE",    guid = "Player-93-C" },
    { name = "Martuk Pierog", first = "Martuk", level = 15, class = "WARRIOR", guid = "Player-93-M",
      account = "Halsin Pierog" },   -- Halsin's alt: same account, so the same saved data
}

-- Another guild. Sacredo is Halsin's alt (the same account), but in that guild.
local OTHER_GUILD = "Die Anderen"
local OTHER_ROSTER = {
    { name = "Sacredo Pierog", first = "Sacredo", level = 20, class = "WARLOCK", guid = "Player-93-S",
      account = "Halsin Pierog", guild = OTHER_GUILD, roster = nil },
    { name = "Stranger Danger", first = "Stranger", level = 30, class = "ROGUE", guid = "Player-93-Z",
      guild = OTHER_GUILD },
}
OTHER_ROSTER[1].roster = OTHER_ROSTER

-- The Group Finder's dungeons in every game.
local DEADMINES = 799
local DUNGEONS = { [DEADMINES] = { fullName = "Deadmines", minLevelSuggestion = 17, maxLevelSuggestion = 24 } }

-- The items every game knows, in its own language.
local RAGE_POTION = 5631
local ITEMS = {
    enUS = { [RAGE_POTION] = "Rage Potion" },
    deDE = { [RAGE_POTION] = "Wuttrank" },
}

local now = 0                     -- the shared clock, in seconds since the simulation started
local SERVER_START = 1796000000   -- the realm's clock (GetServerTime) at the start
local online = {}                 -- the games online right now, by player name
local saved = {}                  -- each account's saved data (IPforEVERDB) while logged out
local stats = { sent = 0, throttled = 0, worstWindow = 0 }

-- The guild's addon channel: a message reaches every game online in the
-- sender's guild, the sender's too. Like the real server, it refuses more than ten messages from
-- one player in ten seconds.
local function SendToGuild(game, prefix, text, channel)
    local results = game.env.Enum.SendAddonMessageResult
    local recent = 0
    for _, t in ipairs(game.sentTimes) do
        if now - t < 10 then recent = recent + 1 end
    end
    if recent >= 10 then
        stats.throttled = stats.throttled + 1
        return results.AddonMessageThrottle
    end
    table.insert(game.sentTimes, now)
    stats.worstWindow = math.max(stats.worstWindow, recent + 1)
    stats.sent = stats.sent + 1
    for _, other in pairs(online) do
        if other.guildName == game.guildName then
            other.Fire("CHAT_MSG_ADDON", prefix, text, channel, game.member.first)
        end
    end
    return results.Success
end

-- One player's game (see Tests/FakeGame.lua), with the addon loaded.
-- professions: what their game reports, { { "Leatherworking", 89, 150 }, ... }
--   (name in the game's language, skill, max). Change it to skill up.
-- gameNames: what C_TradeSkillUI.GetTradeSkillDisplayName answers,
--   { [skill line] = name }; nil for a game that can't say.
-- more: { bags = { [item ID] = count }, tradeSkill = <the open profession window> }
--   (see Tests/FakeGame.lua); change them to fill the bags or open the window.
local function NewGame(member, professions, gameNames, more)
    more = more or {}
    more.bags = more.bags or {}
    more.tradeSkill = more.tradeSkill or {}
    local game = FakeGame.New({
        folder = folder,
        member = member,
        roster = member.roster or ROSTER,
        guildName = member.guild,
        isOnline = function(name) return online[name] ~= nil end,
        professions = professions,
        gameNames = gameNames,
        dungeons = DUNGEONS,
        items = ITEMS[member.locale or "enUS"],
        bags = more.bags,
        tradeSkill = more.tradeSkill,
        getTime = function() return now end,
        serverTime = function() return SERVER_START + math.floor(now) end,
        send = SendToGuild,
    })
    game.names = gameNames
    game.more = more
    return game
end

---------------------------------------------------------------------------
-- Playing it out
---------------------------------------------------------------------------

-- Whose saved data a character uses: their account's.
local function Account(member)
    return member.account or member.name
end

-- Logging in loads the addon fresh, like the real game: only the saved data
-- (IPforEVERDB) carries over from last time.
local function LogIn(game)
    local fresh = NewGame(game.member, game.profs, game.names, game.more)
    fresh.env.IPforEVERDB = saved[Account(game.member)]
    online[game.member.name] = fresh
    fresh.Fire("PLAYER_LOGIN")
    fresh.Fire("GUILD_ROSTER_UPDATE")
    for key, value in pairs(fresh) do
        game[key] = value   -- so the rest of the file can keep using the same variable
    end
    online[game.member.name] = game
end

local function LogOut(game)
    saved[Account(game.member)] = game.env.IPforEVERDB
    online[game.member.name] = nil
end

-- Lets time pass, a quarter second at a time, so the timers of every game
-- online fire (Comm.lua sends one waiting message every 2 seconds).
local function Run(seconds)
    local stop = now + seconds
    while now < stop do
        now = now + 0.25
        for _, game in pairs(online) do
            for _, ticker in ipairs(game.tickers) do
                if now >= ticker.due then
                    ticker.due = ticker.due + ticker.interval
                    ticker.fn()
                end
            end
        end
    end
end

-- What "game" knows of a player's profession: "89/150" (from their game),
-- "hand 75" (entered by hand), or "-" (nothing).
local function Skill(game, owner, id)
    return game.Skill(owner, id)
end

-- Whether "game" thinks "owner" is usually free then: slot "4:evening" is Thursday 18-21.
local function Free(game, owner, slot)
    local player = game.ns.db.players[owner]
    return player ~= nil and player.slots[slot] == true
end

-- Whether "game" thinks "owner" still needs that dungeon.
local function Needs(game, owner, id)
    local player = game.ns.db.players[owner]
    return player ~= nil and player.needs[id] == true
end

-- The tabs, in their order.
local TIMES, WISHES, PROFESSIONS = 1, 2, 3

-- The visible button with that text, or nil.
local function Button(game, text)
    return game.Find(function(o) return o._kind == "Button" and o._text == text and o:IsVisible() end)
end

-- In a game's window: opens the Times & Appointments tab, in the usual week
-- (or with nextDays, the next 7 days), and picks a player on the left.
local function ShowTimes(game, name, nextDays)
    if not game.env.IPforEVERWindow:IsShown() then
        game.ns.ToggleWindow()
    end
    game.Click(game.Tab(TIMES))
    local switch = Button(game, nextDays and "Next 7 days" or "Usual week")
    if switch then
        game.Click(switch)
    end
    game.Click(game.PlayerRow(name))
end

-- Clicks a time in the days (free <-> not free), or a dungeon (needed <-> not).
-- "day" is the column: Monday = 1 in the usual week, today = 1 in the next 7 days.
local function ClickTime(game, day, blockID)
    game.Click(game.Find(function(o) return rawget(o, "day") == day and rawget(o, "blockID") == blockID end))
end
local function ClickDungeon(game, id)
    game.Click(game.Find(function(o) return rawget(o, "dungeonID") == id end))
end

-- How many of an item "wisher" wishes for, as "game" knows it (nil: no such wish).
local function Wish(game, wisher, id)
    local player = game.ns.db.players[wisher]
    return player and player.wishes and player.wishes[id]
end

-- Whether "game" knows that "helper" promised to bring "wisher" that item.
local function Promised(game, helper, wisher, id)
    local player = game.ns.db.players[helper]
    return game.ns.Wishes.Promised(player, wisher, id)
end

-- The lines a game printed in chat that contain "part" (without color and link codes).
local function Told(game, part)
    local found = {}
    for _, line in ipairs(game.printed) do
        if FakeGame.Plain(line):find(part, 1, true) then table.insert(found, line) end
    end
    return found
end

-- In a game's window: opens the Wishes tab and picks a player on the left.
local function ShowWishes(game, name)
    if not game.env.IPforEVERWindow:IsShown() then
        game.ns.ToggleWindow()
    end
    game.Click(game.Tab(WISHES))
    game.Click(game.PlayerRow(name))
end

-- A wish in a game's Wishes tab.
local function WishRow(game, wisher, id)
    return game.Find(function(o)
        local wish = rawget(o, "wish")
        return wish and wish.wisher == wisher and wish.itemID == id and o:IsVisible()
    end)
end

-- In a game's window: opens the Times & Appointments tab and picks a player on the left (nil: Everyone).
local function ShowAppointments(game, name)
    if not game.env.IPforEVERWindow:IsShown() then
        game.ns.ToggleWindow()
    end
    game.Click(game.Tab(TIMES))
    if name then
        game.Click(game.PlayerRow(name))
    else
        game.Click(game.Find(function(o)
            local text = rawget(o, "text")
            return rawget(o, "playerName") == nil and text and FakeGame.Plain(text._text) == game.ns.L["Everyone"]
        end))
    end
end

-- Plans tomorrow at 21:00 with a title of its own, like a player would: on
-- Everyone, in the next 7 days, click tomorrow evening (the form opens at 20:00),
-- the clock arrow twice, then the What arrow until there's a title box.
local function PlanTomorrow(game, title)
    ShowAppointments(game, nil)
    local switch = Button(game, "Next 7 days")
    if switch then
        game.Click(switch)
    end
    game.Click(game.Find(function(o) return rawget(o, "day") == 2 and rawget(o, "blockID") == "evening" end))
    local function Arrow(field, by)
        return game.Find(function(o) return rawget(o, "field") == field and rawget(o, "by") == by and o:IsVisible() end)
    end
    game.Click(Arrow("minutes", 30))
    game.Click(Arrow("minutes", 30))
    local box = game.env.IPforEVERAppointmentTitle
    while not box:IsVisible() do
        game.Click(Arrow("dungeonIndex", 1))
    end
    box:SetText(title)
    game.PressEnter(box)
end

-- The title of the appointment "organizer" planned at "start", as "game" knows it (nil: none).
local function Appointment(game, organizer, start)
    local player = game.ns.db.players[organizer]
    local what = player and player.appointments and player.appointments[start]
    return what and what.title
end

-- What "game" knows "name" answered to that appointment: "T", "H", ... or nil.
local function Answered(game, name, organizer, start)
    return game.ns.Appointments.AnswerOf(game.ns.db.players[name], organizer, start)
end

-- An appointment's row in a game's Appointments tab.
local function AppointmentRow(game, organizer, start)
    return game.Find(function(o)
        local appointment = rawget(o, "appointment")
        return appointment and appointment.organizer == organizer and appointment.start == start and o:IsVisible()
    end)
end

---------------------------------------------------------------------------
-- The evenings
---------------------------------------------------------------------------

local LEATHERWORKING, SKINNING, ALCHEMY, MINING, FIRST_AID = 165, 393, 171, 186, 129

local halsin = NewGame(ROSTER[1], { { "Leatherworking", 89, 150 }, { "Skinning", 119, 150 } })
local anna   = NewGame(ROSTER[2], { { "Alchemy", 120, 150 }, { "Herbalism", 130, 150 } })
local ben    = NewGame(ROSTER[3], { { "Mining", 200, 225 } })
local joerg  = NewGame(ROSTER[4], { { "Kürschnerei", 50, 75 }, { "Erste Hilfe", 30, 75 } })   -- German names
local chloe  = NewGame(ROSTER[5], { { "Minage", 60, 75 } },                                     -- French: her game
                       { [186] = "Minage", [182] = "Herboristerie" })                           -- names them
local martuk = NewGame(ROSTER[6], {})

-- Halsin used a version before 0.7, where anyone could enter anyone's data.
-- He entered Ben's Mining and Anna's Monday evening by hand.
saved["Halsin Pierog"] = { players = {
    ["Ben Jones"]  = { slots = {}, needs = {}, professions = { [MINING] = { max = 75 } } },
    ["Anna Smith"] = { slots = { ["1:evening"] = true }, needs = {} },
} }

print("Evening 1: Halsin and Anna online together")
LogIn(halsin)
Check("Halsin's old hand entry for Ben's Mining is gone", Skill(halsin, "Ben Jones", MINING), "-")
Check("... and the one for Anna's Monday", Free(halsin, "Anna Smith", "1:evening"), false)
LogIn(anna)
Run(60)
Check("Halsin got Anna's Alchemy", Skill(halsin, "Anna Smith", ALCHEMY), "120/150")
Check("Anna got Halsin's Leatherworking", Skill(anna, "Halsin Pierog", LEATHERWORKING), "89/150")
Check("Halsin's own data is still his own", Skill(halsin, "Halsin Pierog", SKINNING), "119/150")

print("Evening 2: Anna is gone; Ben comes online and meets only Halsin")
LogOut(anna)
now = now + 3600
LogIn(ben)
Run(60)
Check("Ben got Anna's Alchemy, passed on by Halsin", Skill(ben, "Anna Smith", ALCHEMY), "120/150")
Check("Ben got Halsin's Skinning", Skill(ben, "Halsin Pierog", SKINNING), "119/150")
Check("Halsin got Ben's Mining, from Ben's own game", Skill(halsin, "Ben Jones", MINING), "200/225")

print("Halsin skins a few more wolves")
halsin.profs[2][2] = 120; halsin.Fire("SKILL_LINES_CHANGED")
Run(5)
halsin.profs[2][2] = 121; halsin.Fire("SKILL_LINES_CHANGED")
Run(60)
Check("Ben sees Halsin's new Skinning", Skill(ben, "Halsin Pierog", SKINNING), "121/150")

print("Evening 3: Anna comes back with old data of Halsin and Ben's new Mining")
ben.profs[1][2] = 205; ben.Fire("SKILL_LINES_CHANGED")
Run(60)
LogOut(ben)
LogIn(anna)
Run(60)
Check("Anna got Halsin's newer Skinning", Skill(anna, "Halsin Pierog", SKINNING), "121/150")
Check("Anna got Ben's Mining, passed on by Halsin", Skill(anna, "Ben Jones", MINING), "205/225")

-- Made-up messages about Halsin, sent from Anna's game (anyone can send any
-- message; see "Trust" in the README).
local function SendFake(time)
    online["Anna Smith"].env.C_ChatInfo.SendAddonMessage("IPforEVER",
        "P\tHalsin Pierog\t" .. time .. "\t165:1:300", "GUILD")
end

print("A fake message about Halsin, dated far in the future, changes nothing anywhere")
SendFake(SERVER_START + 999999)
Run(30)
Check("Halsin's own Leatherworking", Skill(halsin, "Halsin Pierog", LEATHERWORKING), "89/150")
Check("Anna didn't take the fake from the future", Skill(anna, "Halsin Pierog", LEATHERWORKING), "89/150")

print("A sneakier fake, dated right now: Halsin's game corrects it")
SendFake(SERVER_START + math.floor(now))
Check("At first Anna takes it: nobody can tell yet", Skill(anna, "Halsin Pierog", LEATHERWORKING), "1/300")
Run(30)
Check("Halsin's game sent his real one: Anna has it again", Skill(anna, "Halsin Pierog", LEATHERWORKING), "89/150")
Check("Halsin's own Leatherworking, still", Skill(halsin, "Halsin Pierog", LEATHERWORKING), "89/150")

print("The same fake while Halsin is offline: fixed when he logs in")
LogOut(halsin)
now = now + 600
SendFake(SERVER_START + math.floor(now))
Check("Anna takes it while Halsin is away", Skill(anna, "Halsin Pierog", LEATHERWORKING), "1/300")
LogIn(halsin)
Run(60)
Check("Halsin logged in and corrected it: Anna has his real one", Skill(anna, "Halsin Pierog", LEATHERWORKING), "89/150")

print("The window shows where the data came from")
halsin.ns.ToggleWindow()
halsin.Click(halsin.Tab(PROFESSIONS))
halsin.Click(halsin.PlayerRow("Anna Smith"))
for _, text in ipairs(halsin.Visible("Shared by")) do print("   " .. text) end
Check("Anna's page says it was shared", #halsin.Visible("Shared by Anna Smith's own IPforEVER"), 1)

print("Evening 4: Jörg (German game) and Chloe (French game) come online with Halsin")
LogIn(joerg)
LogIn(chloe)
Run(60)
Check("Jörg's game read his Kürschnerei as Skinning", Skill(joerg, "Jörg Weber", SKINNING), "50/75")
Check("Halsin got Jörg's Skinning", Skill(halsin, "Jörg Weber", SKINNING), "50/75")
Check("Halsin got Jörg's First Aid", Skill(halsin, "Jörg Weber", FIRST_AID), "30/75")
Check("Chloe's game named Minage, so Halsin got her Mining", Skill(halsin, "Chloe Martin", MINING), "60/75")
Check("Jörg got Chloe's Mining too", Skill(joerg, "Chloe Martin", MINING), "60/75")
Check("Jörg got Halsin's real Leatherworking, not a fake", Skill(joerg, "Halsin Pierog", LEATHERWORKING), "89/150")
joerg.ns.ToggleWindow()
joerg.Click(joerg.Tab(PROFESSIONS))
joerg.Click(joerg.PlayerRow("Anna Smith"))
for _, text in ipairs(joerg.Visible("Von ")) do print("   " .. text) end
Check("Jörg's window is German: Anna shared it, hours ago",
    #joerg.Visible("Von Anna Smith selbst geteilt (über IPforEVER), vor "), 1)

print("Evening 5: free times and dungeons. Halsin played his alt Martuk once before")
for _, game in ipairs({ halsin, anna, joerg, chloe }) do
    LogOut(game)
end
now = now + 3600
LogIn(martuk)
Run(10)
LogOut(martuk)
-- Anna typed in her own Wednesday evening with an older version, before it was shared,
-- and her Friday 21-24, from when there were three time blocks a day.
saved["Anna Smith"].players["Anna Smith"].slots["3:evening"] = true
saved["Anna Smith"].players["Anna Smith"].slots["5:late"] = true
LogIn(halsin)
LogIn(ben)
ShowTimes(halsin, "Halsin Pierog")
ClickTime(halsin, 4, "evening")          -- Halsin: Thursday 18-21
ClickDungeon(halsin, DEADMINES)
Check("Halsin's own page says the guild sees it",
    #halsin.Visible("Guild members with IPforEVER see them."), 1)
ShowTimes(halsin, "Martuk Pierog")
ClickTime(halsin, 5, "evening")          -- and for his alt: Friday evening
halsin.Click(halsin.Tab(PROFESSIONS))
Check("Martuk's Professions page says they're read when Halsin plays him",
    #halsin.Visible("One of your characters: read from the game when you play Martuk Pierog."), 1)
ShowTimes(ben, "Ben Jones")
ClickTime(ben, 6, "evening")             -- Ben: Saturday 18-21
ShowTimes(ben, "Anna Smith")
ClickTime(ben, 1, "evening")             -- Ben tries Anna's Monday evening
Check("Ben can't change Anna's week: only she can", Free(ben, "Anna Smith", "1:evening"), false)
Run(60)
Check("Ben got Halsin's Thursday evening", Free(ben, "Halsin Pierog", "4:evening"), true)
Check("Ben got that Halsin needs Deadmines", Needs(ben, "Halsin Pierog", DEADMINES), true)
Check("Ben got Martuk's Friday: Halsin may enter his alt's", Free(ben, "Martuk Pierog", "5:evening"), true)
Check("Halsin got Ben's Saturday evening", Free(halsin, "Ben Jones", "6:evening"), true)
ShowTimes(ben, "Halsin Pierog")
for _, text in ipairs(ben.Visible("Shared by")) do print("   " .. text) end
Check("Ben's window says Halsin shared it", #ben.Visible("Shared by Halsin Pierog's own IPforEVER, "), 1)

print("Anna comes online with her times from the older version")
LogIn(anna)
Run(60)
Check("Ben got Anna's Wednesday evening", Free(ben, "Anna Smith", "3:evening"), true)

print("Made-up free times for Halsin: his game corrects them")
online["Anna Smith"].env.C_ChatInfo.SendAddonMessage("IPforEVER",
    "T\tHalsin Pierog\t" .. (SERVER_START + math.floor(now)) .. "\tevening=1234567", "GUILD")
Check("At first Ben takes them", Free(ben, "Halsin Pierog", "1:evening"), true)
Run(30)
Check("Then Halsin's real ones are back at Ben's", Free(ben, "Halsin Pierog", "1:evening"), false)
Check("... with his Thursday evening", Free(ben, "Halsin Pierog", "4:evening"), true)

print("Halsin and Anna log off; Jörg meets only Ben")
LogOut(halsin)
LogOut(anna)
LogIn(joerg)
Run(90)
Check("Jörg got Halsin's Thursday, passed on by Ben", Free(joerg, "Halsin Pierog", "4:evening"), true)
Check("Jörg got Anna's Wednesday, passed on by Ben", Free(joerg, "Anna Smith", "3:evening"), true)
Check("... but not her old Friday 21-24: her game dropped it at login",
    tostring(Free(anna, "Anna Smith", "5:late")) .. " " .. tostring(Free(joerg, "Anna Smith", "5:late")), "false false")
Check("Jörg got Ben's own Saturday", Free(joerg, "Ben Jones", "6:evening"), true)

print("Ben plays on a new computer: nothing saved there")
LogOut(ben)
saved["Ben Jones"] = nil
LogIn(ben)
Run(90)
Check("Ben's own Saturday came back from Jörg", Free(ben, "Ben Jones", "6:evening"), true)
Check("... and Ben got Halsin's Thursday again", Free(ben, "Halsin Pierog", "4:evening"), true)

print("Evening 6: the wishlist. Jörg (German game) wishes for Rage Potions; Ben has 3 in his bank")
LogOut(joerg)
LogOut(ben)
now = now + 3600
ben.more.bags[RAGE_POTION] = 3
LogIn(joerg)
LogIn(ben)
ShowWishes(joerg, "Jörg Weber")
local itemBox = joerg.env.IPforEVERWishItem
itemBox:SetFocus()
joerg.ShiftClickItem(RAGE_POTION)        -- a German link: [Wuttrank]
joerg.env.IPforEVERWishCount:SetText("5")
joerg.PressEnter(itemBox)
Check("Jörg wishes for 5 Rage Potions", Wish(joerg, "Jörg Weber", RAGE_POTION), 5)
Run(60)
Check("Ben got Jörg's wish", Wish(ben, "Jörg Weber", RAGE_POTION), 5)
for _, line in ipairs(Told(ben, "wishes for")) do print("   " .. FakeGame.Plain(line)) end
Check("Ben's game (English) told him he has some",
    #Told(ben, "Jörg Weber wishes for [Rage Potion] x5: you have 3. Open /ip to promise it."), 1)

print("Anna comes online and opens her Alchemy window")
LogIn(anna)
Run(60)
Check("Anna got Jörg's wish, from Jörg or Ben", Wish(anna, "Jörg Weber", RAGE_POTION), 5)
Check("Her game said nothing yet: it doesn't know she can make it", #Told(anna, "wishes for"), 0)
anna.more.tradeSkill.name = "Alchemy"
anna.more.tradeSkill.recipes = { { id = 6617, learned = true, output = RAGE_POTION } }
anna.Fire("TRADE_SKILL_SHOW")
for _, line in ipairs(Told(anna, "wishes for")) do print("   " .. FakeGame.Plain(line)) end
Check("Then it told her she can make it",
    #Told(anna, "Jörg Weber wishes for [Rage Potion] x5: you can make it. Open /ip to promise it."), 1)
ShowWishes(anna, "Jörg Weber")
anna.Click(WishRow(anna, "Jörg Weber", RAGE_POTION))   -- "I'll bring it"
Run(60)
Check("Ben knows Anna brings it", Promised(ben, "Anna Smith", "Jörg Weber", RAGE_POTION), true)
ShowWishes(joerg, "Jörg Weber")
for _, text in ipairs(joerg.Visible("Bringt es")) do print("   " .. text) end
Check("Jörg's window (German) says Anna brings it", #joerg.Visible("Bringt es mit: Anna Smith"), 1)

print("Anna brings the potions; Jörg takes the wish off his list")
joerg.Click(WishRow(joerg, "Jörg Weber", RAGE_POTION), "RightButton")
Run(90)
Check("Ben's game knows the wish is gone", Wish(ben, "Jörg Weber", RAGE_POTION), nil)
Check("Anna's game dropped her promise by itself", Promised(anna, "Anna Smith", "Jörg Weber", RAGE_POTION), false)
Check("... and shared that: Jörg's game knows", Promised(joerg, "Anna Smith", "Jörg Weber", RAGE_POTION), false)
Check("... and Ben's", Promised(ben, "Anna Smith", "Jörg Weber", RAGE_POTION), false)

print("Chloe makes her first wish ever, and logs off at once, before her game shared it")
LogIn(chloe)
Run(30)
ShowWishes(chloe, "Chloe Martin")
chloe.env.IPforEVERWishItem:SetText(tostring(RAGE_POTION))   -- typed, not shift-clicked
chloe.PressEnter(chloe.env.IPforEVERWishItem)
LogOut(chloe)
Run(60)
Check("Nobody got it yet", Wish(ben, "Chloe Martin", RAGE_POTION), nil)
LogIn(chloe)
Run(30)
Check("She logs in again: her game shares it, and Ben gets it", Wish(ben, "Chloe Martin", RAGE_POTION), 1)

print("Next day, Ben logs in while nobody else is online")
for _, game in ipairs({ joerg, anna, chloe, ben }) do
    LogOut(game)
end
now = now + 86400
LogIn(ben)
Run(30)
for _, line in ipairs(Told(ben, "wishes for")) do print("   " .. FakeGame.Plain(line)) end
Check("His game remembers Chloe's wish, and that he has some",
    #Told(ben, "Chloe Martin wishes for [Rage Potion] x1: you have 3."), 1)

print("Evening 7: Anna plans a run for tomorrow; Ben, online, signs up as tank")
LogIn(anna)
Run(30)
PlanTomorrow(anna, "Deadmines with the guild")
local run = anna.ns.Appointments.At(SERVER_START + math.floor(now), 1, 21, 0, os.date, os.time)
Check("Anna planned it", Appointment(anna, "Anna Smith", run), "Deadmines with the guild")
Run(40)
Check("Ben got Anna's appointment", Appointment(ben, "Anna Smith", run), "Deadmines with the guild")
for _, line in ipairs(Told(ben, "New appointment")) do print("   " .. FakeGame.Plain(line)) end
Check("... and his game told him about it", #Told(ben, "New appointment"), 1)
ShowAppointments(ben, nil)
ben.Click(AppointmentRow(ben, "Anna Smith", run).answerButtons.T)
Run(40)
Check("Anna's game knows Ben comes as tank", Answered(anna, "Ben Jones", "Anna Smith", run), "T")

print("Halsin logs in later: he gets the appointment and Ben's answer from the others")
LogIn(halsin)
Run(90)
Check("Halsin got Anna's appointment", Appointment(halsin, "Anna Smith", run), "Deadmines with the guild")
Check("... and that Ben comes as tank", Answered(halsin, "Ben Jones", "Anna Smith", run), "T")

print("Anna cancels it: Ben's answer goes by itself, everywhere")
ShowAppointments(anna, nil)   -- the appointments are on Everyone
local cancel = AppointmentRow(anna, "Anna Smith", run).cancel
anna.Click(cancel)
anna.Click(cancel)
Run(90)
Check("Ben's game knows it's cancelled", Appointment(ben, "Anna Smith", run), nil)
Check("... and dropped his answer", Answered(ben, "Ben Jones", "Anna Smith", run), nil)
Check("... and Halsin's game knows that too", Answered(halsin, "Ben Jones", "Anna Smith", run), nil)

print("Evening 8: Halsin says he'll come to Anna's next run as healer")
PlanTomorrow(anna, "Scarlet Monastery")
local scarlet = anna.ns.Appointments.At(SERVER_START + math.floor(now), 1, 21, 0, os.date, os.time)
Run(40)
ShowAppointments(halsin, nil)
halsin.Click(AppointmentRow(halsin, "Anna Smith", scarlet).answerButtons.H)
Run(40)
Check("Anna's game knows Halsin comes as healer", Answered(anna, "Halsin Pierog", "Anna Smith", scarlet), "H")

print("Evening 9: Halsin is free on an evening he usually isn't, that date only")
local days = anna.ns.Planner.NextDays(SERVER_START + math.floor(now), 7, os.date, os.time)
local column = 2
while halsin.ns.Planner.IsFree(halsin.ns.db.players["Halsin Pierog"], days[column].weekday, "evening") do
    column = column + 1
end
ShowTimes(halsin, "Halsin Pierog", true)
ClickTime(halsin, column, "evening")
Run(40)
Check("Anna's game knows Halsin is free that evening",
    tostring(anna.ns.db.players["Halsin Pierog"].days[days[column].key .. ":evening"]), "true")
Check("... and counts him free then",
    (","  .. table.concat(anna.ns.Planner.FreeOn(anna.ns.db.players, days[column], "evening"), ",") .. ","):find(",Halsin Pierog,") ~= nil, true)

print("Then Halsin plays his alt Sacredo, who is in another guild")
LogOut(halsin)
local sacredo = NewGame(OTHER_ROSTER[1], {})
LogIn(sacredo)
Run(60)
Check("Sacredo's game, in another guild, sent nothing", #sacredo.sentTimes, 0)
Check("... and kept nothing of that guild", sacredo.ns.db.players["Stranger Danger"], nil)
sacredo.ns.ToggleWindow()
for _, line in ipairs(sacredo.printed) do print("   " .. FakeGame.Plain(line)) end
Check("/ip says IPforEVER works in its guild only: no window",
    tostring(sacredo.env.IPforEVERWindow:IsShown()) .. " " .. #Told(sacredo, "only works in the guild <IPforEVER>"), "false 1")
LogOut(sacredo)
LogIn(halsin)
Run(60)
Check("Back on Halsin: his answer is still there", Answered(halsin, "Halsin Pierog", "Anna Smith", scarlet), "H")
Check("... and Anna's game still knows it", Answered(anna, "Halsin Pierog", "Anna Smith", scarlet), "H")

print(string.format("\nMessages sent: %d; refused as too fast: %d; most from one player in 10 s: %d",
    stats.sent, stats.throttled, stats.worstWindow))
Check("Never too fast for the server", stats.throttled, 0)
print("SIMULATION OK")
