-- Data.lua
-- What the addon remembers, and where it gets it from: the saved file,
-- the guild roster, and the Group Finder's list of dungeons.

local _, ns = ...
local Planner = ns.Planner

-- The weekly grid: days across, time blocks down.
-- Change the labels to suit your guild. Keep the ids: they are what gets saved.
ns.DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
ns.BLOCKS = {
    { id = "afternoon", label = "14-18" },
    { id = "evening",   label = "18-21" },
    { id = "late",      label = "21-24" },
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
    print("|cff33ff99Guild Dungeon Planner:|r " .. text)
end

-- Some game values can be "secret" on this client (for example in combat or
-- inside a dungeon), and addons may not use them. This turns those into nil.
local function Plain(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return value
end

---------------------------------------------------------------------------
-- Your guild
---------------------------------------------------------------------------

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

-- Call at PLAYER_LOGIN: by then the game has loaded GuildDungeonPlannerDB from disk.
function ns.InitData()
    GuildDungeonPlannerDB = GuildDungeonPlannerDB or {}
    GuildDungeonPlannerDB.players = GuildDungeonPlannerDB.players or {}
    GuildDungeonPlannerDB.minimap = GuildDungeonPlannerDB.minimap or {}
    ns.db = GuildDungeonPlannerDB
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

-- Copies every guild member's name, class and level into our saved players.
function ns.ReadRoster()
    if not IsInGuild() then
        return
    end
    local roster = {}
    local count = Plain(GetNumGuildMembers()) or 0
    for i = 1, count do
        -- GetGuildRosterInfo returns many values; we need the 1st, 4th and 11th.
        local name, _, _, level, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
        name, level, class = Plain(name), Plain(level), Plain(class)
        if name and level and class then
            table.insert(roster, { name = name, level = level, class = class })
        end
    end
    Planner.MergeRoster(ns.db.players, roster)
end

---------------------------------------------------------------------------
-- Your own professions
---------------------------------------------------------------------------

-- The name you have in the saved players (the guild roster's name for you),
-- or nil if you're not in the list yet.
function ns.OwnPlayerKey()
    local name = Plain(UnitName("player"))
    if not name then
        return nil
    end
    if ns.db.players[name] then
        return name
    end
    -- Some realms list guild members as "Name-Realm".
    local realm = GetNormalizedRealmName and Plain(GetNormalizedRealmName())
    if realm and ns.db.players[name .. "-" .. realm] then
        return name .. "-" .. realm
    end
    return nil
end

-- What the game says about your professions: { { name = "Mining", skill = 142, max = 150 }, ... }
-- Asks two ways, like other addons on this client do, and keeps each name once.
-- Names that aren't professions (weapon skills, languages) are sorted out later.
local function ReadProfessionsFromGame()
    local readings, seen = {}, {}
    local function Add(name, skill, max)
        name, skill, max = Plain(name), Plain(skill), Plain(max)
        if name and skill and max and not seen[name] then
            seen[name] = true
            table.insert(readings, { name = name, skill = skill, max = max })
        end
    end

    -- 1. Your professions, by their place in the spellbook. Empty places are nil,
    --    so walk all the values GetProfessions returns instead of stopping at a gap.
    local function AddByIndexes(...)
        for i = 1, select("#", ...) do
            local index = select(i, ...)
            if index then
                local ok, name, _, skill, max = pcall(GetProfessionInfo, index)
                if ok then
                    Add(name, skill, max)
                end
            end
        end
    end
    if GetProfessions and GetProfessionInfo then
        AddByIndexes(GetProfessions())
    end

    -- 2. The character sheet's skill list (with headers like "Professions" in between).
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, Plain(GetNumSkillLines()) or 0 do
            local name, isHeader, _, skill, _, _, max = GetSkillLineInfo(i)
            if not isHeader then
                Add(name, skill, max)
            end
        end
    end
    return readings
end

-- Fills in your current character's professions from the game.
-- Returns true if they changed. Does nothing until you're in the player list.
function ns.ReadOwnProfessions()
    local key = ns.OwnPlayerKey()
    if not key then
        return false
    end
    return ns.Professions.SetFromGame(ns.db.players[key], ReadProfessionsFromGame())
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
