-- Tests/GuildSimulation.lua
-- A guild of fake games, each running its own copy of the whole addon, joined
-- by a fake guild channel. It plays out a few evenings (who is online when,
-- dungeons and free times entered in the window, an alt, a new computer,
-- made-up messages, a German game client, hand entries from before 0.7,
-- appointments) and checks that everyone ends up with the right free times,
-- dungeons, appointments and answers, without ever sending too fast.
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
    { name = "Demonade Pierog", first = "Demonade", level = 15, class = "WARLOCK", guid = "Player-93-D",
      account = "Halsin Pierog" },   -- Halsin's alt: same account, so the same saved data
    { name = "Martuk Pierog", first = "Martuk", level = 15, class = "WARRIOR", guid = "Player-93-M" },
                                     -- the same surname, but someone else: not Halsin's alt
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
local RAGEFIRE, WAILING, DEADMINES, SHADOWFANG, BLACKFATHOM, SCARLET = 798, 796, 799, 800, 801, 802
local DUNGEONS = {
    [RAGEFIRE]    = { fullName = "Ragefire Chasm",      minLevelSuggestion = 13, maxLevelSuggestion = 18 },
    [WAILING]     = { fullName = "Wailing Caverns",     minLevelSuggestion = 17, maxLevelSuggestion = 24 },
    [DEADMINES]   = { fullName = "Deadmines",           minLevelSuggestion = 17, maxLevelSuggestion = 24 },
    [SHADOWFANG]  = { fullName = "Shadowfang Keep",     minLevelSuggestion = 22, maxLevelSuggestion = 30 },
    [BLACKFATHOM] = { fullName = "Blackfathom Deeps",   minLevelSuggestion = 24, maxLevelSuggestion = 32 },
    [SCARLET]     = { fullName = "Scarlet Monastery",   minLevelSuggestion = 28, maxLevelSuggestion = 38 },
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
local function NewGame(member)
    local game = FakeGame.New({
        folder = folder,
        member = member,
        roster = member.roster or ROSTER,
        guildName = member.guild,
        isOnline = function(name) return online[name] ~= nil end,
        dungeons = DUNGEONS,
        getTime = function() return now end,
        serverTime = function() return SERVER_START + math.floor(now) end,
        send = SendToGuild,
    })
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
    local fresh = NewGame(game.member)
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

-- The dungeons "game" knows "owner" wants to do, smallest ID first: "798,796", or "-" for none.
local function Dungeons(game, owner)
    local player = game.ns.db.players[owner]
    local ids = {}
    for id in pairs(player and player.needs or {}) do
        table.insert(ids, id)
    end
    table.sort(ids)
    return #ids > 0 and table.concat(ids, ",") or "-"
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

-- The visible button with that text, or nil.
local function Button(game, text)
    return game.Find(function(o) return o._kind == "Button" and o._text == text and o:IsVisible() end)
end

-- In a game's window: shows the usual week (or with nextDays, the next 7 days),
-- and picks a player on the left.
local function ShowTimes(game, name, nextDays)
    if not game.env.IPforEVERWindow:IsShown() then
        game.ns.ToggleWindow()
    end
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
    game.Click(game.Find(function(o) return rawget(o, "dungeonID") == id and o:IsVisible() end))
end

-- A player ticks dungeons on their own page, in their own game.
local function Tick(game, ...)
    ShowTimes(game, game.member.name)
    for _, id in ipairs({ ... }) do
        ClickDungeon(game, id)
    end
end

-- The lines a game printed in chat that contain "part" (without color and link codes).
local function Told(game, part)
    local found = {}
    for _, line in ipairs(game.printed) do
        if FakeGame.Plain(line):find(part, 1, true) then table.insert(found, line) end
    end
    return found
end

-- In a game's window: picks a player on the left (nil: Everyone).
local function ShowAppointments(game, name)
    if not game.env.IPforEVERWindow:IsShown() then
        game.ns.ToggleWindow()
    end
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

-- An appointment's row in a game's window.
local function AppointmentRow(game, organizer, start)
    return game.Find(function(o)
        local appointment = rawget(o, "appointment")
        return appointment and appointment.organizer == organizer and appointment.start == start and o:IsVisible()
    end)
end

---------------------------------------------------------------------------
-- The evenings
---------------------------------------------------------------------------

local halsin = NewGame(ROSTER[1])
local anna   = NewGame(ROSTER[2])
local ben    = NewGame(ROSTER[3])
local joerg  = NewGame(ROSTER[4])
local chloe  = NewGame(ROSTER[5])
local demonade = NewGame(ROSTER[6])

-- Halsin used a version before 0.7, where anyone could enter anyone's data.
-- He entered Ben's Shadowfang Keep and Anna's Monday evening by hand.
saved["Halsin Pierog"] = { players = {
    ["Ben Jones"]  = { slots = {}, needs = { [SHADOWFANG] = true } },
    ["Anna Smith"] = { slots = { ["1:evening"] = true }, needs = {} },
} }

print("Evening 1: Halsin and Anna online together")
LogIn(halsin)
Check("Halsin's old hand entry for Ben's dungeon is gone", Dungeons(halsin, "Ben Jones"), "-")
Check("... and the one for Anna's Monday", Free(halsin, "Anna Smith", "1:evening"), false)
LogIn(anna)
Tick(halsin, RAGEFIRE)
Tick(anna, SCARLET)
Run(60)
Check("Halsin got Anna's Scarlet Monastery", Dungeons(halsin, "Anna Smith"), tostring(SCARLET))
Check("Anna got Halsin's Ragefire Chasm", Dungeons(anna, "Halsin Pierog"), tostring(RAGEFIRE))

print("Evening 2: Anna is gone; Ben comes online and meets only Halsin")
LogOut(anna)
now = now + 3600
LogIn(ben)
Tick(ben, SHADOWFANG)
Run(60)
Check("Ben got Anna's dungeon, passed on by Halsin", Dungeons(ben, "Anna Smith"), tostring(SCARLET))
Check("Ben got Halsin's", Dungeons(ben, "Halsin Pierog"), tostring(RAGEFIRE))
Check("Halsin got Ben's, from Ben's own game", Dungeons(halsin, "Ben Jones"), tostring(SHADOWFANG))

print("Halsin ticks two more dungeons, a few seconds apart")
Tick(halsin, WAILING)
Run(5)
Tick(halsin, DEADMINES)
Run(60)
local HALSINS = table.concat({ WAILING, RAGEFIRE, DEADMINES }, ",")
Check("Ben sees all three", Dungeons(ben, "Halsin Pierog"), HALSINS)

print("Evening 3: Anna comes back with old data of Halsin and Ben's new dungeon")
Tick(ben, BLACKFATHOM)
Run(60)
LogOut(ben)
LogIn(anna)
Run(60)
Check("Anna got Halsin's newer list", Dungeons(anna, "Halsin Pierog"), HALSINS)
Check("Anna got Ben's, passed on by Halsin", Dungeons(anna, "Ben Jones"), SHADOWFANG .. "," .. BLACKFATHOM)

-- Made-up messages about Halsin, sent from Anna's game (anyone can send any
-- message; see "Trust" in the README).
local function SendFake(time)
    online["Anna Smith"].env.C_ChatInfo.SendAddonMessage("IPforEVER",
        "N\tHalsin Pierog\t" .. time .. "\t" .. SCARLET, "GUILD")
end

print("A fake message about Halsin, dated far in the future, changes nothing anywhere")
SendFake(SERVER_START + 999999)
Run(30)
Check("Halsin's own dungeons", Dungeons(halsin, "Halsin Pierog"), HALSINS)
Check("Anna didn't take the fake from the future", Dungeons(anna, "Halsin Pierog"), HALSINS)

print("A sneakier fake, dated right now: Halsin's game corrects it")
SendFake(SERVER_START + math.floor(now))
Check("At first Anna takes it: nobody can tell yet", Dungeons(anna, "Halsin Pierog"), tostring(SCARLET))
Run(30)
Check("Halsin's game sent his real ones: Anna has them again", Dungeons(anna, "Halsin Pierog"), HALSINS)
Check("Halsin's own dungeons, still", Dungeons(halsin, "Halsin Pierog"), HALSINS)

print("The same fake while Halsin is offline: fixed when he logs in")
LogOut(halsin)
now = now + 600
SendFake(SERVER_START + math.floor(now))
Check("Anna takes it while Halsin is away", Dungeons(anna, "Halsin Pierog"), tostring(SCARLET))
LogIn(halsin)
Run(60)
Check("Halsin logged in and corrected it: Anna has his real ones", Dungeons(anna, "Halsin Pierog"), HALSINS)

print("The window shows where the data came from")
ShowTimes(halsin, "Anna Smith")
for _, text in ipairs(halsin.Visible("Shared by")) do print("   " .. text) end
Check("Anna's page says she shared it", #halsin.Visible("Shared by Anna Smith's own IPforEVER"), 1)

print("Evening 4: Jörg (German game) and Chloe come online with Halsin")
LogIn(joerg)
LogIn(chloe)
Tick(joerg, WAILING)
Tick(chloe, SHADOWFANG)
Run(60)
Check("Halsin got Jörg's", Dungeons(halsin, "Jörg Weber"), tostring(WAILING))
Check("Jörg got Chloe's", Dungeons(joerg, "Chloe Martin"), tostring(SHADOWFANG))
Check("Jörg got Anna's, passed on by Halsin", Dungeons(joerg, "Anna Smith"), tostring(SCARLET))
Check("Jörg got Halsin's real ones, not a fake", Dungeons(joerg, "Halsin Pierog"), HALSINS)
ShowTimes(joerg, "Anna Smith")
for _, text in ipairs(joerg.Visible("Von ")) do print("   " .. text) end
Check("Jörg's window is German: Anna shared it, hours ago",
    #joerg.Visible("Von Anna Smith selbst geteilt (über IPforEVER), vor "), 1)

print("Evening 5: free times and dungeons. Halsin played his alt Demonade once before")
for _, game in ipairs({ halsin, anna, joerg, chloe }) do
    LogOut(game)
end
now = now + 3600
LogIn(demonade)
Run(10)
LogOut(demonade)
-- Anna typed in her own Wednesday evening with an older version, before it was shared,
-- and her Friday 21-24, from when there were three time blocks a day.
saved["Anna Smith"].players["Anna Smith"].slots["3:evening"] = true
saved["Anna Smith"].players["Anna Smith"].slots["5:late"] = true
LogIn(halsin)
LogIn(ben)
ShowTimes(halsin, "Halsin Pierog")
ClickTime(halsin, 4, "evening")          -- Halsin: Thursday 18-21
ClickDungeon(halsin, DEADMINES)          -- and he's done Deadmines: unticked
Check("Halsin's own page says the guild sees it",
    #halsin.Visible("Guild members with IPforEVER see them."), 1)
ShowTimes(halsin, "Demonade Pierog")
ClickTime(halsin, 5, "evening")          -- and on his alt's page: Friday evening
ShowTimes(ben, "Ben Jones")
ClickTime(ben, 6, "evening")             -- Ben: Saturday 18-21
ShowTimes(ben, "Anna Smith")
ClickTime(ben, 1, "evening")             -- Ben tries Anna's Monday evening
Check("Ben can't change Anna's week: only she can", Free(ben, "Anna Smith", "1:evening"), false)
Run(60)
Check("Ben got Halsin's Thursday evening", Free(ben, "Halsin Pierog", "4:evening"), true)
Check("Ben got that Halsin is done with Deadmines", Needs(ben, "Halsin Pierog", DEADMINES), false)
Check("Ben knows Demonade is Halsin's alt", ben.ns.Planner.MainOf(ben.ns.db.players, "Demonade Pierog"), "Halsin Pierog")
Check("... but not Martuk, with the same surname", ben.ns.Planner.MainOf(ben.ns.db.players, "Martuk Pierog"), "Martuk Pierog")
Check("The Friday Halsin clicked on Demonade's page is Halsin's: evenings belong to the person",
    tostring(Free(ben, "Halsin Pierog", "5:evening")) .. " " .. tostring(Free(ben, "Demonade Pierog", "5:evening")), "true false")
local thursday = ben.ns.Planner.FreePlayers(ben.ns.db.players, 4, "evening")
Check("Everyone counts Halsin once on Thursday, not his alt too", table.concat(thursday, ","), "Halsin Pierog")
ShowTimes(ben, nil)
Check("Ben's player list has Demonade right under Halsin, indented",
    ben.Visible("Halsin Pierog")[1] ~= nil and #ben.Visible("    Demonade Pierog") == 1, true)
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

print("Next day, Ben logs in while nobody else is online")
for _, game in ipairs({ joerg, ben }) do
    LogOut(game)
end
now = now + 86400
LogIn(ben)
Run(30)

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
