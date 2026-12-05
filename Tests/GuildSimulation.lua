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
--   * NewGame builds one player's game: fake versions of the WoW functions the
--     addon calls (CreateFrame, GetGuildRosterInfo, C_ChatInfo.SendAddonMessage,
--     ...), then loads the addon's files into it, in .toc order, like the game.
--   * A message one game sends arrives at every game that is online, like the
--     guild's addon channel. The fake server refuses more than ten messages from
--     one player in ten seconds, like the real one.
--   * Run(seconds) moves the shared clock forward, so the addons' timers fire.
--   * LogIn loads the addon fresh with that player's saved data; LogOut saves it.
--
-- Adding a scenario: add players to ROSTER and NewGame below, then use LogIn,
-- LogOut, Run, and Check(what, actual, expected) at the end of the file.

---------------------------------------------------------------------------
-- Where the addon is, and Lua version differences
---------------------------------------------------------------------------

-- The addon folder, worked out from where this file is (like Tests/run.lua).
local script = (arg and arg[0]) or ""
local folder = script:match("^(.*)Tests[/\\]GuildSimulation%.lua$")
if not folder then
    folder = (script == "GuildSimulation.lua") and "../" or ""   -- started from inside Tests/
end

-- Lua 5.1 (like the game) and newer Lua differ in two places used here.
local unpack = table.unpack or unpack
local function LoadInto(path, env)
    local chunk = assert(loadfile(path, "t", env))   -- newer Lua: env is the file's globals
    if setfenv then
        setfenv(chunk, env)                          -- Lua 5.1: set them this way instead
    end
    return chunk
end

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

---------------------------------------------------------------------------
-- One fake game
---------------------------------------------------------------------------

-- member: their ROSTER line.
-- professions: what their game reports, { { "Leatherworking", 89, 150 }, ... }
--   (name in the game's language, skill, max). Change it to skill up.
-- gameNames: what C_TradeSkillUI.GetTradeSkillDisplayName answers,
--   { [skill line] = name }; nil for a game that can't say.
local function NewGame(member, professions, gameNames)
    local game = { member = member, profs = professions, names = gameNames,
                   frames = {}, tickers = {}, sentTimes = {} }
    -- The addon's globals live here; anything not faked comes from plain Lua (_G).
    local env = setmetatable({}, { __index = _G })
    game.env = env

    -- Frames, font strings and textures: they remember text, visibility and
    -- scripts. Any method not written out here does nothing.
    local Methods = {}
    local MT = { __index = function(_, key) return Methods[key] or function() end end }
    local function New(kind, parent)
        local o = setmetatable({ _kind = kind, _shown = true, _scripts = {}, _text = "", _h = 1,
                                 _events = {}, _parent = parent }, MT)
        table.insert(game.frames, o)
        return o
    end
    function Methods:Show()
        if not self._shown then
            self._shown = true
            if self._scripts.OnShow then self._scripts.OnShow(self) end
        end
    end
    function Methods:Hide() self._shown = false end
    function Methods:SetShown(show) if show then self:Show() else self:Hide() end end
    function Methods:IsShown() return self._shown end
    function Methods:IsVisible()
        local parent = rawget(self, "_parent")
        return self._shown and (not parent or parent:IsVisible())
    end
    function Methods:SetScript(name, fn) self._scripts[name] = fn end
    function Methods:CreateFontString() return New("FontString", self) end
    function Methods:CreateTexture() return New("Texture", self) end
    function Methods:SetText(text) self._text = text or "" end
    function Methods:GetText() return self._text end
    function Methods:GetStringHeight() return 12 end
    function Methods:SetHeight(h) self._h = h end
    function Methods:SetSize(_, h) self._h = h end
    function Methods:GetHeight() return self._h end
    function Methods:SetID(id) self._id = id end
    function Methods:GetID() return self._id end
    function Methods:RegisterEvent(event) self._events[event] = true end
    function Methods:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end

    env.CreateFrame = function(kind, name, parent, template)
        local o = New(kind, parent)
        if template == "UIPanelScrollFrameTemplate" then
            o.ScrollBar = New("Slider", o)
        end
        if name then
            env[name] = o   -- named frames are globals in the game too
        end
        return o
    end
    env.UIParent = New("Frame")
    env.UISpecialFrames = {}
    env.GameTooltip = New("GameTooltip")
    env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 0, b = 1 } end })
    env.ChatTypeInfo = { GUILD = { r = 0, g = 1, b = 0 } }
    env.Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    env.PanelTemplates_SetTab = function() end
    env.PanelTemplates_SetNumTabs = function() end
    env.PanelTemplates_TabResize = function() end
    env.PlaySound = function() end
    env.SlashCmdList = {}
    env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    env.LibStub = function()
        return { NewDataObject = function(_, _, t) return t end,
                 Register = function() end, Hide = function() end, Show = function() end }
    end

    -- You, your guild, and your game's language.
    env.IsInGuild = function() return true end
    env.GetGuildInfo = function() return "IPforEVER" end
    env.C_GuildInfo = { GuildRoster = function() end }
    env.GetNumGuildMembers = function() return #ROSTER end
    env.GetGuildRosterInfo = function(i)
        local m = ROSTER[i]   -- name 1st, level 4th, online 9th, class 11th, character ID 17th
        return m.name, nil, nil, m.level, nil, nil, nil, nil, online[m.name] ~= nil, nil, m.class,
            nil, nil, nil, nil, nil, m.guid
    end
    env.UnitName = function() return member.first end
    env.UnitGUID = function() return member.guid end
    env.UnitLevel = function() return member.level end
    env.UnitClass = function() return "Class", member.class end
    env.GetLocale = function() return member.locale or "enUS" end

    -- Your professions. 8000 stands for the wrong skill line IDs WoW Forever reports.
    env.GetProfessions = function()
        local indexes = {}
        for i = 1, #game.profs do indexes[i] = i end
        return unpack(indexes)
    end
    env.GetProfessionInfo = function(i)
        local p = game.profs[i]
        return p[1], "icon", p[2], p[3], nil, nil, 8000, 0
    end
    env.GetNumSkillLines = function() return 0 end
    env.GetSkillLineInfo = function() end
    if gameNames then
        env.C_TradeSkillUI = { GetTradeSkillDisplayName = function(id) return gameNames[id] end }
    end
    env.C_LFGList = { GetAvailableActivities = function() return {} end, GetActivityInfoTable = function() end }

    -- Time, timers, and the guild's addon channel.
    env.GetTime = function() return now end
    env.GetServerTime = function() return SERVER_START + math.floor(now) end
    env.C_Timer = {
        NewTicker = function(interval, fn)
            table.insert(game.tickers, { interval = interval, fn = fn, due = now + interval })
        end,
    }
    env.Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3 } }
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() end,
        SendAddonMessage = function(prefix, text, channel)
            assert(#text <= 255, "message too long: " .. text)
            -- The server's limit: about ten messages in ten seconds from one player.
            local recent = 0
            for _, t in ipairs(game.sentTimes) do
                if now - t < 10 then recent = recent + 1 end
            end
            if recent >= 10 then
                stats.throttled = stats.throttled + 1
                return env.Enum.SendAddonMessageResult.AddonMessageThrottle
            end
            table.insert(game.sentTimes, now)
            stats.worstWindow = math.max(stats.worstWindow, recent + 1)
            stats.sent = stats.sent + 1
            for _, other in pairs(online) do   -- everyone online in the guild, the sender included
                other.Fire("CHAT_MSG_ADDON", prefix, text, channel, member.first)
            end
            return env.Enum.SendAddonMessageResult.Success
        end,
    }

    -- Sends a game event to every frame that registered for it.
    function game.Fire(event, ...)
        for _, o in ipairs(game.frames) do
            if o._events[event] and o._scripts.OnEvent then
                o._scripts.OnEvent(o, event, ...)
            end
        end
    end
    -- The first frame for which test(frame) is true.
    function game.Find(test)
        for _, o in ipairs(game.frames) do
            if test(o) then return o end
        end
    end
    -- The visible texts that contain "word", without color codes.
    function game.Visible(word)
        local found = {}
        for _, o in ipairs(game.frames) do
            if o._kind == "FontString" and o:IsVisible() then
                local plain = o._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                if plain:find(word, 1, true) then
                    table.insert(found, plain)
                end
            end
        end
        return found
    end
    -- Clicks something (a tab, a player row, ...).
    function game.Click(frame)
        frame._scripts.OnClick(frame, "LeftButton")
    end
    -- The row of a player in the window's list.
    function game.PlayerRow(name)
        return game.Find(function(o) return rawget(o, "playerName") == name end)
    end

    -- Load the addon, like the game: every file in the .toc, in order, all
    -- sharing one table (ns). The libraries are faked above (LibStub).
    game.ns = {}
    for line in io.lines(folder .. "IPforEVER.toc") do
        if line:match("%.lua$") and not line:match("^Libs/") then
            LoadInto(folder .. line, env)("IPforEVER", game.ns)
        end
    end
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
    local player = game.ns.db.players[owner]
    local entry = player and player.professions and player.professions[id]
    if not entry then
        return "-"
    end
    return entry.skill and (entry.skill .. "/" .. entry.max) or ("hand " .. entry.max)
end

-- Prints one check, and stops everything at the first one that's wrong.
local function Check(what, actual, expected)
    local _, accents = what:gsub("[\128-\191]", "")   -- letters like ö take two bytes, but one column
    local padding = string.rep(" ", math.max(1, 63 - (#what - accents)))
    if actual == expected then
        print(what .. padding .. "ok")
    else
        print(what .. padding .. "WRONG: " .. tostring(actual) .. ", expected " .. tostring(expected))
        os.exit(1)
    end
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
