-- Data.lua
-- What the addon remembers, and where it gets it from: the saved file,
-- the guild roster, and the Group Finder's list of dungeons.

local _, ns = ...
local Planner = ns.Planner

-- The addon's texts in your game's language, e.g. "deDE" for German (see Locale.lua).
-- Everything after this file uses ns.L; languages without a translation stay English.
ns.locale = GetLocale()
ns.L = ns.Locale.New(ns.Locale.TRANSLATIONS[ns.locale])
local L = ns.L

-- The grid: days across, time blocks down. We meet in the evening, from 20:00,
-- so there's one block. Keep the ids: they are what gets saved and shared.
-- Entries in blocks that are gone (there were "afternoon" and "late" until
-- 0.8) are dropped at login (ns.TidyTimes).
ns.DAYS = { L["Mon"], L["Tue"], L["Wed"], L["Thu"], L["Fri"], L["Sat"], L["Sun"] }
-- hour: when the block starts, for an appointment planned from the grid (TimesPage.lua).
ns.BLOCKS = {
    { id = "evening", label = L["from 20:00"], hour = 20 },
}

-- The label of a time block, by its id.
function ns.BlockLabel(blockID)
    for _, block in ipairs(ns.BLOCKS) do
        if block.id == blockID then
            return block.label
        end
    end
    return blockID
end

-- Prints a line in chat with our green label in front.
function ns.Say(text)
    print("|cff33ff99IPforEVER:|r " .. text)
end

-- Some game values can be "secret" on this client (for example in combat or
-- inside a dungeon), and addons may not use them. This turns those into nil.
local function Plain(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return value
end
ns.Plain = Plain

---------------------------------------------------------------------------
-- Your guild
---------------------------------------------------------------------------

-- The guild the addon works in. In any other guild (or none) it stays quiet:
-- it reads no roster, sends and takes in no messages, and changes no saved
-- data. The saved data is one list for your whole account, so another guild's
-- members would mix with ours, and tidying up would drop your answers to
-- IPforEVER's appointments (their players aren't in that guild). For now:
-- IPforEVER only.
ns.GUILD = "IPforEVER"

-- Your guild's name, or nil when you're not in a guild (or the game
-- doesn't know it yet, right after logging in).
function ns.GuildName()
    if not IsInGuild() then
        return nil
    end
    local name = Plain(GetGuildInfo("player"))   -- the first of several values: the name
    if not name or name == "" then
        return nil
    end
    return name
end

-- True when the character you play is in ns.GUILD (and the game knows it already).
function ns.InOurGuild()
    return ns.GuildName() == ns.GUILD
end

-- Your guild's name the way the game shows it under a character's name,
-- "<Name>", in the color of your guild chat. nil when you're not in a guild.
function ns.GuildLabel()
    local name = ns.GuildName()
    if not name then
        return nil
    end
    local r, g, b = 0.25, 1, 0.25   -- the game's standard guild chat green
    local color = ChatTypeInfo and ChatTypeInfo["GUILD"]
    if color and color.r then
        r, g, b = color.r, color.g, color.b   -- your own guild chat color, if you changed it
    end
    return string.format("|cff%02x%02x%02x<%s>|r", r * 255, g * 255, b * 255, name)
end

---------------------------------------------------------------------------
-- The saved file
---------------------------------------------------------------------------

-- Call at PLAYER_LOGIN: by then the game has loaded IPforEVERDB from disk.
function ns.InitData()
    IPforEVERDB = IPforEVERDB or {}
    IPforEVERDB.players = IPforEVERDB.players or {}
    IPforEVERDB.minimap = IPforEVERDB.minimap or {}
    -- Your characters: the ones you played since version 0.5, by their roster name.
    -- The saved file is the same for all characters of your account, so this
    -- fills up as you play them. See ns.IsYours.
    IPforEVERDB.yourCharacters = IPforEVERDB.yourCharacters or {}
    -- Until 0.9 the window had tabs, and remembered which one was open.
    IPforEVERDB.tab, IPforEVERDB.tabOrder = nil, nil
    -- Until 0.9 the addon also kept professions and a wishlist (the Need tab).
    ns.Sharing.DropRemovedKinds(IPforEVERDB.players)
    ns.db = IPforEVERDB
end

---------------------------------------------------------------------------
-- The guild roster
---------------------------------------------------------------------------

-- Asks the server for a fresh guild roster. The answer comes a moment later,
-- as the GUILD_ROSTER_UPDATE event (see Main.lua).
function ns.RequestRoster()
    if not IsInGuild() then
        return
    end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

-- You, the way the game describes you: { name = "Halsin", level = 16, class = "DRUID", guid = "Player-..." }
local function Me()
    local _, class = UnitClass("player")   -- the 2nd value is "DRUID", the 1st is "Druid" in your language
    return {
        name = Plain(UnitName("player")),
        level = Plain(UnitLevel("player")),
        class = Plain(class),
        guid = UnitGUID and Plain(UnitGUID("player")),
    }
end

-- Copies every guild member's name, class and level into our saved players,
-- and works out which of them is you (see Planner.OwnName). Only in our guild:
-- everything else waits for that (ns.OwnPlayerKey stays nil).
function ns.ReadRoster()
    if not ns.InOurGuild() then
        return
    end
    local roster = {}
    local count = Plain(GetNumGuildMembers()) or 0
    for i = 1, count do
        -- GetGuildRosterInfo returns many values: the name is the 1st, level 4th,
        -- online 9th, class 11th, and the character's ID (guid) 17th.
        local name, _, _, level, _, _, _, _, online, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        name, level, class = Plain(name), Plain(level), Plain(class)
        if name and level and class then
            table.insert(roster, { name = name, level = level, class = class,
                online = Plain(online), guid = Plain(guid) })
        end
    end
    Planner.MergeRoster(ns.db.players, roster)
    ns.ownName = Planner.OwnName(roster, Me()) or ns.ownName
    if ns.OwnPlayerKey() then
        ns.db.yourCharacters[ns.ownName] = true
    end
end

---------------------------------------------------------------------------
-- You and your characters
---------------------------------------------------------------------------

-- The name you have in the saved players (the guild roster's name for you,
-- like "Halsin Pierog"), or nil until the roster has been read.
function ns.OwnPlayerKey()
    if ns.ownName and ns.db.players[ns.ownName] then
        return ns.ownName
    end
    return nil
end

-- True for you, and for your other characters that you played before (on this
-- computer). What you enter for them in the window is yours to share.
function ns.IsYours(name)
    return name ~= nil and (name == ns.OwnPlayerKey() or ns.db.yourCharacters[name] == true)
end

-- Your characters, { ["Halsin Pierog"] = true, ["Martuk Pierog"] = true }: the
-- one you're on, and the others you played on this computer (see ns.IsYours).
function ns.YourCharacters()
    local yours = {}
    for name in pairs(ns.db.yourCharacters) do
        yours[name] = true
    end
    local me = ns.OwnPlayerKey()
    if me then
        yours[me] = true
    end
    return yours
end

---------------------------------------------------------------------------
-- The dungeons
---------------------------------------------------------------------------

-- The Group Finder knows every dungeon, with its level range and its name in
-- your game's language. Its category 2 is "Dungeons".
local DUNGEON_CATEGORY = 2

-- Returns the dungeon list, lowest level first. Asks the Group Finder the
-- first time, and again later if it had nothing to say yet.
function ns.GetDungeons()
    if ns.dungeons and #ns.dungeons > 0 then
        return ns.dungeons
    end
    if C_LFGList and C_LFGList.GetAvailableActivities and C_LFGList.GetActivityInfoTable then
        local activityIDs = C_LFGList.GetAvailableActivities(DUNGEON_CATEGORY)
        ns.dungeons = Planner.BuildDungeonList(activityIDs, C_LFGList.GetActivityInfoTable)
    else
        ns.dungeons = {}
    end
    return ns.dungeons
end
