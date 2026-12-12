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
-- hour: when the block starts, for an appointment planned from the grid (TimesTab.lua).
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
-- members would mix with ours, and tidying up would drop your promises and
-- answers to IPforEVER's wishes and appointments (their players aren't in
-- that guild). For now: IPforEVER only.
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
    -- The window remembers its tab by number. When the tabs change places
    -- (0.8: Times & Appointments first, the Dungeons tab gone), start on the
    -- first one once.
    if IPforEVERDB.tabOrder ~= 3 then
        IPforEVERDB.tab = nil
        IPforEVERDB.tabOrder = 3
    end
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
-- Your own professions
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

-- Asks the game for a profession's name in your game's language, by its skill
-- line: 165 -> "Lederverarbeitung" in German. Nil if the game can't say.
local function AskGameForName(id)
    local NameOf = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
    if not NameOf then
        return nil
    end
    local ok, name = pcall(NameOf, id)   -- pcall: a failing question shouldn't stop the addon
    name = ok and Plain(name)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

-- The professions' names in your game's language, e.g. { Minage = 186 } in French.
-- English and German work even without this (Professions.lua knows them).
local function ProfessionNamesFromGame()
    return ns.Professions.LocalNames(AskGameForName)
end

-- A profession's name to show in the window: the game's own name in your
-- language, or else the German or English name from Professions.LIST.
function ns.ProfessionName(profession)
    return AskGameForName(profession.id)
        or (ns.locale == "deDE" and profession.de)
        or profession.name
end

-- Fills in your current character's professions from the game, and shares
-- them with the guild when they changed (Comm.lua). Returns true if they changed.
-- Does nothing until you're in the player list.
function ns.ReadOwnProfessions()
    local key = ns.OwnPlayerKey()
    if not key then
        return false
    end
    -- GetServerTime: the realm's clock, the same for everyone. Newest data wins.
    local changed = ns.Professions.SetFromGame(ns.db.players[key], ReadProfessionsFromGame(), GetServerTime(),
        ProfessionNamesFromGame())
    if changed then
        ns.ShareYours("P", key)
    end
    return changed
end

---------------------------------------------------------------------------
-- Items and recipes, for the wishlist (Wishes.lua, WishesTab.lua)
---------------------------------------------------------------------------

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

-- What the game knows about an item: { name = "Rage Potion", link = "|c...|h[Rage Potion]|h|r",
-- icon = 136224 }, or nil if there's no item with that ID.
-- The game only knows the names of items it has seen lately. For the others,
-- name and link are nil: this asks the server, and the game sends the
-- GET_ITEM_INFO_RECEIVED event when the answer is there (see WishesTab.lua).
-- The icon is always known.
function ns.ItemInfo(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfo) then
        return nil
    end
    -- pcall: a strange item ID shouldn't stop the addon.
    local ok, id, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, itemID)
    if not ok or not Plain(id) then
        return nil   -- no such item
    end
    local name, link
    ok, name, link = pcall(C_Item.GetItemInfo, itemID)
    if not ok then
        name, link = nil, nil
    end
    name, link = Plain(name), Plain(link)
    if not name and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    return { name = name, link = link, icon = Plain(icon) }
end

-- An item for chat and the window: its link ("[Rage Potion]" in the color of
-- its quality), or "Item 5631" while the game doesn't know its name yet.
function ns.ItemText(itemID)
    local info = ns.ItemInfo(itemID)
    return info and info.link or string.format(L["Item %d"], itemID)
end

-- How many of an item you have, in your bags and your bank.
function ns.ItemCount(itemID)
    if not (C_Item and C_Item.GetItemCount) then
        return 0
    end
    local ok, count = pcall(C_Item.GetItemCount, itemID, true)   -- true: count the bank too
    return ok and Plain(count) or 0
end

-- Reads which items your open profession window can make, and remembers them
-- for this character (Wishes.SetCrafts), so the addon can tell you when a guild
-- member wishes for one. Someone else's window (linked in chat) or the guild's
-- list of crafters don't count. Returns true if what you can make changed.
function ns.ReadOwnRecipes()
    local key = ns.OwnPlayerKey()
    local T = C_TradeSkillUI
    if not (key and T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetRecipeSchematic) then
        return false
    end
    -- pcall: these functions differ between game versions; a surprise shouldn't stop the addon.
    local ok, changed = pcall(function()
        if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild()) then
            return false
        end
        local items = {}
        for _, recipeID in ipairs(T.GetAllRecipeIDs() or {}) do
            local recipe = T.GetRecipeInfo(recipeID)
            if recipe and Plain(recipe.learned) then
                local schematic = T.GetRecipeSchematic(recipeID, false)
                local itemID = schematic and Plain(schematic.outputItemID)
                if itemID then
                    table.insert(items, itemID)
                end
            end
        end
        if #items == 0 then
            return false   -- the list isn't there yet, or the profession makes no items (Enchanting): keep what we had
        end
        -- The profession's name, to keep each profession's items apart.
        local profession = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
        local name = profession and (Plain(profession.professionName) or Plain(profession.professionID))
        return ns.Wishes.SetCrafts(ns.db.players[key], tostring(name or "?"), items)
    end)
    return ok and changed == true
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
