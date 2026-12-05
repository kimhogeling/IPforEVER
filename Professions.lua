-- Professions.lua
-- Who has which profession, and who gathers for whom.
--
-- Like Planner.lua, this file uses no game functions, so its tests can run
-- outside the game too (see Tests/ProfessionsTests.lua).
--
-- A player's professions are saved by skill line number:
--   player.professions = { [186] = { max = 150, skill = 142 }, [182] = { max = 75 } }
-- "max" is the rank's highest skill (75 Apprentice ... 300 Artisan).
-- "skill" is only there when it was read from the game (your own characters);
-- professions you enter by hand for others only have a rank.
-- player.professionsTime says when the player's own game read them (server
-- time, in seconds). It is nil when you entered them by hand. Sharing.lua
-- uses it to decide which data is newest.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Professions = {}

-- The professions of this game, in the order the window shows them.
-- kind: "craft" makes things, "gather" collects materials, "secondary" anyone can learn.
-- supplies: the professions this one gathers materials for.
-- name: the game's English name, shown in the window.
-- de: the German name. Both are used to recognise your own professions in the
-- game (see SetFromGame). Other languages: see LocalNames.
Professions.LIST = {
    { id = 171, name = "Alchemy",        de = "Alchemie",          kind = "craft",
      icon = "Interface\\Icons\\Trade_Alchemy" },
    { id = 164, name = "Blacksmithing",  de = "Schmiedekunst",     kind = "craft",
      icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { id = 333, name = "Enchanting",     de = "Verzauberkunst",    kind = "craft",
      icon = "Interface\\Icons\\Trade_Engraving" },
    { id = 202, name = "Engineering",    de = "Ingenieurskunst",   kind = "craft",
      icon = "Interface\\Icons\\Trade_Engineering" },
    { id = 165, name = "Leatherworking", de = "Lederverarbeitung", kind = "craft",
      icon = "Interface\\Icons\\Trade_LeatherWorking" },
    { id = 197, name = "Tailoring",      de = "Schneiderei",       kind = "craft",
      icon = "Interface\\Icons\\Trade_Tailoring" },
    { id = 182, name = "Herbalism",      de = "Kräuterkunde",      kind = "gather",
      icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow", supplies = { 171 } },
    { id = 186, name = "Mining",         de = "Bergbau",           kind = "gather",
      icon = "Interface\\Icons\\Trade_Mining", supplies = { 164, 202 } },
    { id = 393, name = "Skinning",       de = "Kürschnerei",       kind = "gather",
      icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", supplies = { 165 } },
    { id = 185, name = "Cooking",        de = "Kochkunst",         kind = "secondary",
      icon = "Interface\\Icons\\INV_Misc_Food_15" },
    { id = 129, name = "First Aid",      de = "Erste Hilfe",       kind = "secondary",
      icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
    { id = 356, name = "Fishing",        de = "Angeln",            kind = "secondary",
      icon = "Interface\\Icons\\Trade_Fishing", supplies = { 185 } },
}

-- The ranks: each one raises the highest skill you can reach.
Professions.RANKS = { 75, 150, 225, 300 }
local RANK_NAMES = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }

-- Look-ups, built once from the list above.
local byID, byName = {}, {}
for _, profession in ipairs(Professions.LIST) do
    byID[profession.id] = profession
    byName[profession.name] = profession
    byName[profession.de] = profession
end

-- Sorts names alphabetically, ignoring upper and lower case ("anna" before "Ben").
local function NameLess(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then
        return la < lb
    end
    return a < b
end

---------------------------------------------------------------------------
-- The professions of this game
---------------------------------------------------------------------------

-- A profession by its skill line number, e.g. 186 -> Mining.
function Professions.Get(id)
    return byID[id]
end

-- A profession by its English or German name, e.g. "Mining" or "Bergbau".
-- localNames (optional, from LocalNames) adds the names in your game's language.
-- Nil if this game has no profession by that name.
function Professions.ByName(name, localNames)
    if not name then
        return nil
    end
    return byName[name] or (localNames and byID[localNames[name]])
end

-- The professions' names in your game's language, e.g. { Minage = 186 } in French.
-- nameOf(id) asks the game for the name of a skill line; Data.lua passes it in,
-- so this file stays free of game functions.
function Professions.LocalNames(nameOf)
    local names = {}
    for _, profession in ipairs(Professions.LIST) do
        local name = nameOf(profession.id)
        if type(name) == "string" and name ~= "" then
            names[name] = profession.id
        end
    end
    return names
end

-- The gathering professions that bring the materials for a profession, e.g. Alchemy -> { Herbalism }.
function Professions.SuppliersOf(id)
    local suppliers = {}
    for _, profession in ipairs(Professions.LIST) do
        for _, suppliedID in ipairs(profession.supplies or {}) do
            if suppliedID == id then
                table.insert(suppliers, profession)
            end
        end
    end
    return suppliers
end

---------------------------------------------------------------------------
-- Ranks
---------------------------------------------------------------------------

-- 150 -> "Journeyman". Nil for a number that isn't a rank.
function Professions.RankName(max)
    return RANK_NAMES[max]
end

-- What a player has of a profession: { max = 150, skill = 142 }, or nil.
function Professions.Of(player, id)
    return player.professions and player.professions[id]
end

-- One click on a profession: no rank -> Apprentice -> Journeyman -> Expert
-- -> Artisan -> no rank again. Returns the new rank's highest skill, or nil.
function Professions.CycleRank(player, id)
    player.professions = player.professions or {}
    local current = player.professions[id]
    local nextMax = Professions.RANKS[1]
    if current then
        nextMax = nil   -- past Artisan (or an odd number): back to none
        for i, max in ipairs(Professions.RANKS) do
            if max == current.max then
                nextMax = Professions.RANKS[i + 1]
            end
        end
    end
    -- A rank picked by hand has no exact skill, so an old skill is dropped.
    player.professions[id] = nextMax and { max = nextMax } or nil
    player.professionsTime = nil   -- entered by hand now
    return nextMax
end

-- Takes a profession away from a player.
function Professions.Remove(player, id)
    if player.professions and player.professions[id] then
        player.professions[id] = nil
        player.professionsTime = nil   -- entered by hand now
    end
end

-- How far someone is in a profession, for sorting: the exact skill if known, else the rank.
local function Level(entry)
    return entry.skill or entry.max or 0
end

-- "142/150" when read from the game, "Journeyman" when entered by hand.
function Professions.LevelText(entry)
    if not entry then
        return ""
    end
    if entry.skill then
        return entry.skill .. "/" .. entry.max
    end
    return Professions.RankName(entry.max) or tostring(entry.max)
end

-- How many main professions (crafting or gathering) a player has. A character can learn two.
function Professions.MainCount(player)
    local count = 0
    for id in pairs(player.professions or {}) do
        local profession = byID[id]
        if profession and profession.kind ~= "secondary" then
            count = count + 1
        end
    end
    return count
end

---------------------------------------------------------------------------
-- Who has what
---------------------------------------------------------------------------

-- Who of the given players has a profession: the highest skill first, then by name.
function Professions.Holders(players, names, id)
    local holders = {}
    for _, name in ipairs(names) do
        local player = players[name]
        if player and Professions.Of(player, id) then
            table.insert(holders, name)
        end
    end
    table.sort(holders, function(a, b)
        local la = Level(Professions.Of(players[a], id))
        local lb = Level(Professions.Of(players[b], id))
        if la ~= lb then
            return la > lb
        end
        return NameLess(a, b)
    end)
    return holders
end

-- Every profession, in the list's order, with who of the given players has it:
--   { { profession = Alchemy, names = { "Anna" } }, { profession = Blacksmithing, names = {} }, ... }
function Professions.Overview(players, names)
    local overview = {}
    for _, profession in ipairs(Professions.LIST) do
        table.insert(overview, {
            profession = profession,
            names = Professions.Holders(players, names, profession.id),
        })
    end
    return overview
end

-- The crafting professions someone has, but whose materials nobody gathers:
--   { { profession = Alchemy, names = { "Anna" }, gatherers = { Herbalism } }, ... }
-- Professions that need no gatherer (like Tailoring) are never listed, and
-- neither is Cooking: much of its meat drops from monsters.
function Professions.SupplyGaps(players, names)
    local gaps = {}
    for _, profession in ipairs(Professions.LIST) do
        local holders = Professions.Holders(players, names, profession.id)
        local gatherers = Professions.SuppliersOf(profession.id)
        if profession.kind == "craft" and #holders > 0 and #gatherers > 0 then
            local supplied = false
            for _, gatherer in ipairs(gatherers) do
                if #Professions.Holders(players, names, gatherer.id) > 0 then
                    supplied = true
                end
            end
            if not supplied then
                table.insert(gaps, { profession = profession, names = holders, gatherers = gatherers })
            end
        end
    end
    return gaps
end

---------------------------------------------------------------------------
-- Your own characters, read from the game
---------------------------------------------------------------------------

-- True if two players' professions are exactly the same.
local function SameProfessions(a, b)
    for id, entry in pairs(a) do
        local other = b[id]
        if not other or other.max ~= entry.max or other.skill ~= entry.skill then
            return false
        end
    end
    for id in pairs(b) do
        if not a[id] then
            return false
        end
    end
    return true
end

-- Replaces a player's professions with what the game reports, at time "now":
--   readings = { { name = "Mining", skill = 142, max = 150 }, ... }
-- The names can be English, German, or in localNames (see LocalNames).
-- Names this game has no profession for (like "Poisons") are skipped.
-- If none is left, nothing changes: the game may not have sent them yet.
-- Returns true if something changed (then there's something new to share).
function Professions.SetFromGame(player, readings, now, localNames)
    local professions = {}
    local found = false
    for _, reading in ipairs(readings) do
        local profession = Professions.ByName(reading.name, localNames)
        if profession then
            professions[profession.id] = { max = reading.max, skill = reading.skill }
            found = true
        end
    end
    if not found then
        return false
    end
    if player.professionsTime and SameProfessions(professions, player.professions or {}) then
        return false   -- the same as last time: keep its time
    end
    player.professions = professions
    player.professionsTime = now
    return true
end

if ns then
    ns.Professions = Professions
end
return Professions
