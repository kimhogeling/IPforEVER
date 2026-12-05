-- Tests/GuildSimulation.lua
-- A guild of fake games, each running its own copy of the whole addon, joined
-- by a fake guild channel. It plays out a few evenings (who is online when,
-- skill-ups, made-up messages, German and French game clients) and checks that
-- everyone ends up with the right professions, without ever sending too fast.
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
}

local now = 0                     -- the shared clock, in seconds since the simulation started
local SERVER_START = 1796000000   -- the realm's clock (GetServerTime) at the start
local online = {}                 -- the games online right now, by player name
local saved = {}                  -- each player's saved data (IPforEVERDB) while logged out
local stats = { sent = 0, throttled = 0, worstWindow = 0 }

-- The guild's addon channel: a message reaches every game online, the
-- sender's too. Like the real server, it refuses more than ten messages from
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
        other.Fire("CHAT_MSG_ADDON", prefix, text, channel, game.member.first)
    end
    return results.Success
end

-- One player's game (see Tests/FakeGame.lua), with the addon loaded.
-- professions: what their game reports, { { "Leatherworking", 89, 150 }, ... }
--   (name in the game's language, skill, max). Change it to skill up.
-- gameNames: what C_TradeSkillUI.GetTradeSkillDisplayName answers,
--   { [skill line] = name }; nil for a game that can't say.
local function NewGame(member, professions, gameNames)
    local game = FakeGame.New({
        folder = folder,
        member = member,
        roster = ROSTER,
        isOnline = function(name) return online[name] ~= nil end,
        professions = professions,
        gameNames = gameNames,
        getTime = function() return now end,
        serverTime = function() return SERVER_START + math.floor(now) end,
        send = SendToGuild,
    })
    game.names = gameNames
    return game
end

---------------------------------------------------------------------------
-- Playing it out
---------------------------------------------------------------------------

-- Logging in loads the addon fresh, like the real game: only the saved data
-- (IPforEVERDB) carries over from last time.
local function LogIn(game)
    local fresh = NewGame(game.member, game.profs, game.names)
    fresh.env.IPforEVERDB = saved[game.member.name]
    online[game.member.name] = fresh
    fresh.Fire("PLAYER_LOGIN")
    fresh.Fire("GUILD_ROSTER_UPDATE")
    for key, value in pairs(fresh) do
        game[key] = value   -- so the rest of the file can keep using the same variable
    end
    online[game.member.name] = game
end

local function LogOut(game)
    saved[game.member.name] = game.env.IPforEVERDB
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

print("Evening 1: Halsin and Anna online together")
LogIn(halsin)
halsin.ns.Professions.CycleRank(halsin.ns.db.players["Ben Jones"], MINING)   -- Halsin enters Ben by hand
LogIn(anna)
Run(60)
Check("Halsin got Anna's Alchemy", Skill(halsin, "Anna Smith", ALCHEMY), "120/150")
Check("Anna got Halsin's Leatherworking", Skill(anna, "Halsin Pierog", LEATHERWORKING), "89/150")
Check("Halsin's own data is still his own", Skill(halsin, "Halsin Pierog", SKINNING), "119/150")
Check("Ben is still entered by hand at Halsin", Skill(halsin, "Ben Jones", MINING), "hand 75")

print("Evening 2: Anna is gone; Ben comes online and meets only Halsin")
LogOut(anna)
now = now + 3600
LogIn(ben)
Run(60)
Check("Ben got Anna's Alchemy, passed on by Halsin", Skill(ben, "Anna Smith", ALCHEMY), "120/150")
Check("Ben got Halsin's Skinning", Skill(ben, "Halsin Pierog", SKINNING), "119/150")
Check("Halsin got Ben's Mining, replacing his hand entry", Skill(halsin, "Ben Jones", MINING), "200/225")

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
halsin.Click(halsin.env.IPforEVERWindowTab2)   -- the Professions tab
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
joerg.Click(joerg.env.IPforEVERWindowTab2)
joerg.Click(joerg.PlayerRow("Anna Smith"))
for _, text in ipairs(joerg.Visible("Von ")) do print("   " .. text) end
Check("Jörg's window is German: Anna shared it, hours ago",
    #joerg.Visible("Von Anna Smith selbst geteilt (über IPforEVER), vor "), 1)

print(string.format("\nMessages sent: %d; refused as too fast: %d; most from one player in 10 s: %d",
    stats.sent, stats.throttled, stats.worstWindow))
Check("Never too fast for the server", stats.throttled, 0)
print("SIMULATION OK")
