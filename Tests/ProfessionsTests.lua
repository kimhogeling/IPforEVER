-- Tests/ProfessionsTests.lua
-- Tests for Professions.lua: the profession list, ranks, and who has what.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local function DefineTests(Professions, test, expect)

    -- Skill line numbers, so the tests read like the game.
    local ALCHEMY, BLACKSMITHING, ENGINEERING, LEATHERWORKING, TAILORING = 171, 164, 202, 165, 197
    local HERBALISM, MINING, SKINNING = 182, 186, 393
    local COOKING, FISHING, FIRST_AID = 185, 356, 129

    -- A player as the addon saves them, with professions { [skill line] = { max = 150 } }.
    local function NewPlayer(professions)
        return { class = "WARRIOR", level = 60, slots = {}, needs = {}, professions = professions }
    end

    -- Just the ids of a list of professions, e.g. { 171, 164 }.
    local function Ids(list)
        local ids = {}
        for _, profession in ipairs(list) do
            table.insert(ids, profession.id)
        end
        return ids
    end

    ---------------------------------------------------------------------------
    -- The professions of this game
    ---------------------------------------------------------------------------

    test("The list has the twelve professions of this game, each once", function()
        expect(#Professions.LIST, 12)
        local seen = {}
        for _, profession in ipairs(Professions.LIST) do
            expect(seen[profession.id], nil)
            seen[profession.id] = true
            expect(Professions.Get(profession.id), profession)
        end
    end)

    test("Crafting first, then gathering, then secondary professions", function()
        local kinds = {}
        for _, profession in ipairs(Professions.LIST) do
            if kinds[#kinds] ~= profession.kind then
                table.insert(kinds, profession.kind)
            end
        end
        expect(kinds, { "craft", "gather", "secondary" })
    end)

    test("ByName finds a profession by its English name", function()
        expect(Professions.ByName("Mining").id, MINING)
        expect(Professions.ByName("First Aid").id, FIRST_AID)
        expect(Professions.ByName("Jewelcrafting"), nil)   -- not in this game
        expect(Professions.ByName(nil), nil)
    end)

    test("ByName knows the German names too: our guild plays in German as well", function()
        expect(Professions.ByName("Bergbau").id, MINING)
        expect(Professions.ByName("Kräuterkunde").id, HERBALISM)
        expect(Professions.ByName("Kürschnerei").id, SKINNING)
        expect(Professions.ByName("Alchemie").id, ALCHEMY)
        expect(Professions.ByName("Erste Hilfe").id, FIRST_AID)
        expect(Professions.ByName("Alchimie"), nil)   -- that's French: the game supplies those (LocalNames)
    end)

    test("Every profession has a German name, and no name stands for two professions", function()
        local seen = {}
        for _, profession in ipairs(Professions.LIST) do
            expect(type(profession.de), "string")
            for _, name in ipairs({ profession.name, profession.de }) do
                expect(seen[name], nil)
                seen[name] = true
                expect(Professions.ByName(name), profession)
            end
        end
    end)

    test("LocalNames: the names the game uses in its language, by skill line", function()
        -- A French game, asked for each profession's name. It knows only two here.
        local french = { [MINING] = "Minage", [HERBALISM] = "Herboristerie", [FISHING] = "", [COOKING] = 42 }
        local names = Professions.LocalNames(function(id) return french[id] end)
        expect(names, { Minage = MINING, Herboristerie = HERBALISM })   -- "" and 42 aren't names
        expect(Professions.LocalNames(function() return nil end), {})   -- a game that can't say
    end)

    test("ByName finds names from the game's language, given LocalNames", function()
        local names = { Minage = MINING }
        expect(Professions.ByName("Minage", names).id, MINING)
        expect(Professions.ByName("Minage"), nil)
        expect(Professions.ByName("Mining", names).id, MINING)   -- English still works
        expect(Professions.ByName("Minage", { Minage = 12345 }), nil)   -- not a profession of this game
    end)

    test("SuppliersOf: which gathering professions bring the materials", function()
        expect(Ids(Professions.SuppliersOf(ALCHEMY)), { HERBALISM })
        expect(Ids(Professions.SuppliersOf(BLACKSMITHING)), { MINING })
        expect(Ids(Professions.SuppliersOf(ENGINEERING)), { MINING })
        expect(Ids(Professions.SuppliersOf(LEATHERWORKING)), { SKINNING })
        expect(Ids(Professions.SuppliersOf(COOKING)), { FISHING })
        expect(Ids(Professions.SuppliersOf(TAILORING)), {})   -- cloth drops from monsters
    end)

    ---------------------------------------------------------------------------
    -- Ranks
    ---------------------------------------------------------------------------

    test("RankName names the four ranks by their highest skill", function()
        expect(Professions.RankName(75), "Apprentice")
        expect(Professions.RankName(150), "Journeyman")
        expect(Professions.RankName(225), "Expert")
        expect(Professions.RankName(300), "Artisan")
        expect(Professions.RankName(0), nil)
    end)

    test("CycleRank goes Apprentice, Journeyman, Expert, Artisan, then none", function()
        local player = NewPlayer(nil)   -- saved before professions existed
        expect(Professions.CycleRank(player, MINING), 75)
        expect(Professions.CycleRank(player, MINING), 150)
        expect(Professions.CycleRank(player, MINING), 225)
        expect(Professions.CycleRank(player, MINING), 300)
        expect(Professions.CycleRank(player, MINING), nil)
        expect(player.professions, {})   -- removed, so the saved file stays small
    end)

    test("CycleRank on a profession read from the game drops its skill", function()
        local player = NewPlayer({ [MINING] = { max = 150, skill = 142 } })
        expect(Professions.CycleRank(player, MINING), 225)
        expect(player.professions[MINING], { max = 225 })
    end)

    test("Remove takes a profession away", function()
        local player = NewPlayer({ [MINING] = { max = 150 }, [HERBALISM] = { max = 75 } })
        Professions.Remove(player, MINING)
        expect(player.professions, { [HERBALISM] = { max = 75 } })
        Professions.Remove(NewPlayer(nil), MINING)   -- nothing to remove: no error
    end)

    test("Changing professions by hand marks them as entered by hand (no time)", function()
        local player = NewPlayer({ [MINING] = { max = 150, skill = 142 } })
        player.professionsTime = 1000   -- read by the player's own game, at that time
        Professions.CycleRank(player, MINING)
        expect(player.professionsTime, nil)

        player.professionsTime = 1000
        Professions.Remove(player, HERBALISM)   -- they don't have it: nothing changes
        expect(player.professionsTime, 1000)
        Professions.Remove(player, MINING)
        expect(player.professionsTime, nil)
    end)

    test("LevelText shows the skill read from the game, or the rank entered by hand", function()
        expect(Professions.LevelText({ max = 150, skill = 142 }), "142/150")
        expect(Professions.LevelText({ max = 225 }), "Expert")
        expect(Professions.LevelText(nil), "")
    end)

    test("MainCount counts crafting and gathering, not secondary professions", function()
        local player = NewPlayer({ [ALCHEMY] = { max = 75 }, [HERBALISM] = { max = 75 },
            [COOKING] = { max = 75 }, [FISHING] = { max = 75 } })
        expect(Professions.MainCount(player), 2)
        expect(Professions.MainCount(NewPlayer(nil)), 0)
    end)

    ---------------------------------------------------------------------------
    -- Who has what
    ---------------------------------------------------------------------------

    test("Holders: the highest skill first, then by name", function()
        local players = {
            Zed  = NewPlayer({ [MINING] = { max = 150 } }),
            anna = NewPlayer({ [MINING] = { max = 150 } }),
            Ben  = NewPlayer({ [MINING] = { max = 300, skill = 280 } }),
            Carl = NewPlayer({ [HERBALISM] = { max = 75 } }),
            Dora = NewPlayer(nil),
        }
        local names = { "Zed", "anna", "Ben", "Carl", "Dora" }
        expect(Professions.Holders(players, names, MINING), { "Ben", "anna", "Zed" })
        expect(Professions.Holders(players, names, TAILORING), {})
    end)

    test("Holders only counts the given players, and skips unknown names", function()
        local players = {
            Anna = NewPlayer({ [MINING] = { max = 75 } }),
            Ben  = NewPlayer({ [MINING] = { max = 75 } }),
        }
        expect(Professions.Holders(players, { "Ben", "Ghost" }, MINING), { "Ben" })
    end)

    test("Overview lists every profession in order, with who has it", function()
        local players = {
            Anna = NewPlayer({ [HERBALISM] = { max = 75 }, [ALCHEMY] = { max = 150 } }),
        }
        local overview = Professions.Overview(players, { "Anna" })
        expect(#overview, #Professions.LIST)
        for i, entry in ipairs(overview) do
            expect(entry.profession, Professions.LIST[i])
        end
        expect(overview[1].profession.id, ALCHEMY)
        expect(overview[1].names, { "Anna" })
        expect(overview[2].names, {})   -- nobody has Blacksmithing
    end)

    test("SupplyGaps: crafters whose materials nobody gathers", function()
        local players = {
            Anna = NewPlayer({ [ALCHEMY] = { max = 150 }, [LEATHERWORKING] = { max = 75 } }),
            Ben  = NewPlayer({ [SKINNING] = { max = 75 }, [TAILORING] = { max = 75 } }),
        }
        local gaps = Professions.SupplyGaps(players, { "Anna", "Ben" })
        -- Alchemy needs Herbalism, which nobody has. Leatherworking is fine (Ben skins),
        -- Tailoring needs no gatherer, and nobody here mines or cooks.
        expect(#gaps, 1)
        expect(gaps[1].profession.id, ALCHEMY)
        expect(gaps[1].names, { "Anna" })
        expect(Ids(gaps[1].gatherers), { HERBALISM })
    end)

    test("SupplyGaps: one gatherer is enough, and players not given don't count", function()
        local players = {
            Anna = NewPlayer({ [BLACKSMITHING] = { max = 75 }, [ENGINEERING] = { max = 75 } }),
            Ben  = NewPlayer({ [MINING] = { max = 75 } }),
        }
        expect(Professions.SupplyGaps(players, { "Anna", "Ben" }), {})
        expect(#Professions.SupplyGaps(players, { "Anna" }), 2)
    end)

    test("SupplyGaps: cooks without a fisher are fine, meat drops from monsters too", function()
        local players = { Anna = NewPlayer({ [COOKING] = { max = 75 } }) }
        expect(Professions.SupplyGaps(players, { "Anna" }), {})
    end)

    ---------------------------------------------------------------------------
    -- Your own characters, read from the game
    ---------------------------------------------------------------------------

    test("SetFromGame keeps what the game reports, matched by English name", function()
        local player = NewPlayer({ [TAILORING] = { max = 300 } })   -- entered by hand earlier
        local changed = Professions.SetFromGame(player, {
            { name = "Mining", skill = 142, max = 150 },
            { name = "Fishing", skill = 1, max = 75 },
            { name = "Poisons", skill = 100, max = 300 },   -- not a profession here: skipped
        }, 1000)
        expect(changed, true)
        expect(player.professions, {
            [MINING] = { max = 150, skill = 142 },
            [FISHING] = { max = 75, skill = 1 },
        })
        expect(player.professionsTime, 1000)   -- when the game read them
    end)

    test("SetFromGame reads a German game, and any language the game names (LocalNames)", function()
        local player = NewPlayer(nil)
        expect(Professions.SetFromGame(player, {
            { name = "Bergbau", skill = 120, max = 150 },
            { name = "Angeln", skill = 10, max = 75 },
        }, 1000), true)
        expect(player.professions, { [MINING] = { max = 150, skill = 120 }, [FISHING] = { max = 75, skill = 10 } })

        local other = NewPlayer(nil)
        expect(Professions.SetFromGame(other, { { name = "Minage", skill = 5, max = 75 } }, 1000,
            { Minage = MINING }), true)
        expect(other.professions, { [MINING] = { max = 75, skill = 5 } })
    end)

    test("SetFromGame with nothing it knows changes nothing", function()
        local player = NewPlayer({ [TAILORING] = { max = 300 } })
        expect(Professions.SetFromGame(player, {}, 1000), false)
        expect(Professions.SetFromGame(player, { { name = "Poisons", skill = 1, max = 300 } }, 1000), false)
        expect(player.professions, { [TAILORING] = { max = 300 } })
        expect(player.professionsTime, nil)
    end)

    test("SetFromGame with the same professions again keeps the old time", function()
        local player = NewPlayer(nil)
        local mining = { { name = "Mining", skill = 142, max = 150 } }
        Professions.SetFromGame(player, mining, 1000)
        expect(Professions.SetFromGame(player, mining, 2000), false)
        expect(player.professionsTime, 1000)   -- nothing new to share

        expect(Professions.SetFromGame(player, { { name = "Mining", skill = 143, max = 150 } }, 3000), true)
        expect(player.professionsTime, 3000)
    end)
end

if ns then
    ns.DefineProfessionsTests = DefineTests
end
return DefineTests
