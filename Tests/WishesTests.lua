-- Tests/WishesTests.lua
-- Tests for Wishes.lua: making wishes, promising to bring them, and who can help.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local function DefineTests(Wishes, test, expect)

    local RAGE_POTION, MAGEROYAL, LINEN_BAG = 5631, 785, 4238
    local NOW = 1796000000
    local DAY = 86400

    -- A player as the addon saves them, with wishes and promises.
    local function Player(wishes, wishesTime, promises, inGuild)
        return { class = "WARRIOR", level = 20, slots = {}, needs = {}, inGuild = inGuild,
                 wishes = wishes, wishesTime = wishesTime, promises = promises }
    end

    ---------------------------------------------------------------------------
    -- Reading an item from what you typed or shift-clicked
    ---------------------------------------------------------------------------

    test("ItemID reads a shift-clicked item link", function()
        expect(Wishes.ItemID("|cffffffff|Hitem:5631::::::::20:::::|h[Rage Potion]|h|r"), RAGE_POTION)
        expect(Wishes.ItemID("item:785"), MAGEROYAL)
    end)

    test("ItemID reads a typed item ID, with spaces around it", function()
        expect(Wishes.ItemID("5631"), RAGE_POTION)
        expect(Wishes.ItemID("  4238 "), LINEN_BAG)
    end)

    test("ItemID turns away anything else", function()
        expect(Wishes.ItemID(nil), nil)
        expect(Wishes.ItemID(""), nil)
        expect(Wishes.ItemID("Rage Potion"), nil)   -- a name: the game can't look that up for us
        expect(Wishes.ItemID("0"), nil)
        expect(Wishes.ItemID("12x"), nil)
        expect(Wishes.ItemID("|Hspell:2575|h[Mining]|h"), nil)   -- a link, but not to an item
    end)

    ---------------------------------------------------------------------------
    -- Your wishes
    ---------------------------------------------------------------------------

    test("Add puts an item on your wishlist, with how many", function()
        local me = Player()
        expect(Wishes.Add(me, RAGE_POTION, 5), "added")
        expect(me.wishes, { [RAGE_POTION] = 5 })
    end)

    test("Add for an item you already wish for changes how many", function()
        local me = Player({ [RAGE_POTION] = 5 })
        expect(Wishes.Add(me, RAGE_POTION, 10), "changed")
        expect(me.wishes, { [RAGE_POTION] = 10 })
    end)

    test("Add keeps the number sensible: at least 1, at most 200, whole", function()
        local me = Player()
        Wishes.Add(me, RAGE_POTION, 0)
        Wishes.Add(me, MAGEROYAL, 9999)
        Wishes.Add(me, LINEN_BAG, 2.7)
        expect(me.wishes, { [RAGE_POTION] = 1, [MAGEROYAL] = 200, [LINEN_BAG] = 2 })
        Wishes.Add(me, LINEN_BAG, nil)
        expect(me.wishes[LINEN_BAG], 1)
    end)

    test("Add refuses a 13th wish: they must fit in one message", function()
        local me = Player()
        for id = 1, Wishes.MAX_WISHES do
            expect(Wishes.Add(me, id, 1), "added")
        end
        expect(Wishes.Add(me, 999, 1), "full")
        expect(me.wishes[999], nil)
        expect(Wishes.Add(me, 1, 3), "changed")   -- changing one that's there still works
    end)

    test("Remove takes a wish off your list", function()
        local me = Player({ [RAGE_POTION] = 5, [MAGEROYAL] = 20 })
        expect(Wishes.Remove(me, RAGE_POTION), true)
        expect(me.wishes, { [MAGEROYAL] = 20 })
        expect(Wishes.Remove(me, RAGE_POTION), false)
    end)

    ---------------------------------------------------------------------------
    -- Promising to bring something
    ---------------------------------------------------------------------------

    test("TogglePromise: click once to promise, again to take it back", function()
        local anna = Player()
        expect(Wishes.TogglePromise(anna, "Ben", RAGE_POTION), true)
        expect(anna.promises, { Ben = { [RAGE_POTION] = true } })
        expect(Wishes.TogglePromise(anna, "Ben", RAGE_POTION), false)
        expect(anna.promises, {})
    end)

    test("TogglePromise refuses a promise too many, so they fit in one message", function()
        local anna = Player()
        for id = 1, Wishes.MAX_PROMISES do
            expect(Wishes.TogglePromise(anna, "Ben", id), true)
        end
        local promised, why = Wishes.TogglePromise(anna, "Carl", RAGE_POTION)
        expect(promised, nil)
        expect(why, "full")
        expect(anna.promises.Carl, nil)
        expect(Wishes.TogglePromise(anna, "Ben", 1), false)   -- taking one back still works
    end)

    test("Promised says whether a helper promised that wish", function()
        local anna = Player(nil, nil, { Ben = { [RAGE_POTION] = true } })
        expect(Wishes.Promised(anna, "Ben", RAGE_POTION), true)
        expect(Wishes.Promised(anna, "Ben", MAGEROYAL), false)
        expect(Wishes.Promised(Player(), "Ben", RAGE_POTION), false)
    end)

    test("PruneDone drops promises to wishes that were taken off the list", function()
        local anna = Player(nil, nil, { Ben = { [RAGE_POTION] = true, [MAGEROYAL] = true }, Carl = { [LINEN_BAG] = true } })
        expect(Wishes.PruneDone(anna, "Ben", { [MAGEROYAL] = 20 }), true)
        expect(anna.promises, { Ben = { [MAGEROYAL] = true }, Carl = { [LINEN_BAG] = true } })
        expect(Wishes.PruneDone(anna, "Ben", { [MAGEROYAL] = 20 }), false)   -- nothing more to drop
        expect(Wishes.PruneDone(anna, "Ben", {}), true)
        expect(anna.promises, { Carl = { [LINEN_BAG] = true } })
    end)

    test("PruneClosed drops promises to wishes that aren't open any more", function()
        local anna = Player(nil, nil, {
            Ben  = { [RAGE_POTION] = true, [MAGEROYAL] = true },   -- Ben got the Mageroyal already
            Carl = { [LINEN_BAG] = true },                          -- Carl forgot his wishes long ago
            Dana = { [RAGE_POTION] = true },                        -- Dana left the guild
            Emil = { [RAGE_POTION] = true },                        -- Emil, still waiting
        })
        local players = {
            Ben  = Player({ [RAGE_POTION] = 5 }, NOW),
            Carl = Player({ [LINEN_BAG] = 1 }, NOW - 31 * DAY),
            Dana = Player({ [RAGE_POTION] = 5 }, NOW, nil, false),
            Emil = Player({ [RAGE_POTION] = 5 }, NOW),
        }
        expect(Wishes.PruneClosed(anna, players, NOW), true)
        expect(anna.promises, { Ben = { [RAGE_POTION] = true }, Emil = { [RAGE_POTION] = true } })
        expect(Wishes.PruneClosed(anna, players, NOW), false)   -- nothing more to drop
        expect(Wishes.PruneClosed(Player(), players, NOW), false)
    end)

    test("PruneClosed drops promises to players it doesn't know at all", function()
        local anna = Player(nil, nil, { Ghost = { [RAGE_POTION] = true } })
        expect(Wishes.PruneClosed(anna, {}, NOW), true)
        expect(anna.promises, {})
    end)

    ---------------------------------------------------------------------------
    -- The guild's open wishes
    ---------------------------------------------------------------------------

    test("Open lists every wish in the guild, by wisher A to Z, with who brings it", function()
        local players = {
            Ben  = Player({ [RAGE_POTION] = 5, [MAGEROYAL] = 20 }, NOW),
            anna = Player({ [LINEN_BAG] = 1 }, NOW, { Ben = { [RAGE_POTION] = true } }),
            Carl = Player(nil, nil, { Ben = { [RAGE_POTION] = true } }),
        }
        expect(Wishes.Open(players, NOW), {
            { wisher = "anna", itemID = LINEN_BAG, count = 1, helpers = {} },
            { wisher = "Ben", itemID = MAGEROYAL, count = 20, helpers = {} },
            { wisher = "Ben", itemID = RAGE_POTION, count = 5, helpers = { "anna", "Carl" } },
        })
    end)

    test("Open leaves out players who left the guild, as wishers and as helpers", function()
        local players = {
            Ben  = Player({ [RAGE_POTION] = 5 }, NOW),
            Gone = Player({ [MAGEROYAL] = 1 }, NOW, { Ben = { [RAGE_POTION] = true } }, false),
        }
        expect(Wishes.Open(players, NOW), {
            { wisher = "Ben", itemID = RAGE_POTION, count = 5, helpers = {} },
        })
    end)

    test("Open hides wishes nobody touched for 30 days", function()
        local players = {
            Ben  = Player({ [RAGE_POTION] = 5 }, NOW - 31 * DAY),
            Anna = Player({ [MAGEROYAL] = 20 }, NOW - 29 * DAY),
        }
        expect(#Wishes.Open(players, NOW), 1)
        expect(Wishes.Open(players, NOW)[1].wisher, "Anna")
    end)

    test("Open without a clock hides nothing: your own page shows all your wishes", function()
        local players = { Ben = Player({ [RAGE_POTION] = 5 }, NOW - 31 * DAY) }
        expect(#Wishes.Open(players, nil, "Ben"), 1)
    end)

    test("Open only shows one player's wishes when asked", function()
        local players = {
            Ben  = Player({ [RAGE_POTION] = 5 }, NOW),
            Anna = Player({ [MAGEROYAL] = 20 }, NOW),
        }
        expect(Wishes.Open(players, NOW, "Anna"), { { wisher = "Anna", itemID = MAGEROYAL, count = 20, helpers = {} } })
    end)

    ---------------------------------------------------------------------------
    -- Who can help: what you can make, what you have
    ---------------------------------------------------------------------------

    test("SetCrafts remembers what a profession of yours can make; CanMake asks", function()
        local me = Player()
        Wishes.SetCrafts(me, "Alchemy", { RAGE_POTION })
        Wishes.SetCrafts(me, "Tailoring", { LINEN_BAG })
        expect(Wishes.CanMake(me, RAGE_POTION), true)
        expect(Wishes.CanMake(me, LINEN_BAG), true)
        expect(Wishes.CanMake(me, MAGEROYAL), false)
        expect(Wishes.CanMake(Player(), RAGE_POTION), false)
    end)

    test("SetCrafts replaces what that profession could make before, and only that", function()
        local me = Player()
        Wishes.SetCrafts(me, "Alchemy", { RAGE_POTION })
        Wishes.SetCrafts(me, "Tailoring", { LINEN_BAG })
        Wishes.SetCrafts(me, "Alchemy", { 118 })   -- read again later
        expect(Wishes.CanMake(me, RAGE_POTION), false)
        expect(Wishes.CanMake(me, 118), true)
        expect(Wishes.CanMake(me, LINEN_BAG), true)
    end)

    test("SetCrafts says whether anything changed, so a profession window read again is cheap", function()
        local me = Player()
        expect(Wishes.SetCrafts(me, "Alchemy", { RAGE_POTION, 118 }), true)
        expect(Wishes.SetCrafts(me, "Alchemy", { 118, RAGE_POTION }), false)   -- same items, other order
        expect(Wishes.SetCrafts(me, "Alchemy", { 118 }), true)                 -- one fewer
        expect(Wishes.SetCrafts(me, "Alchemy", { 118, RAGE_POTION }), true)    -- one more
        expect(Wishes.SetCrafts(me, "Tailoring", {}), true)                    -- a new profession, even empty
        expect(Wishes.SetCrafts(me, "Tailoring", {}), false)
    end)

    test("ForYou picks the wishes you can help with, and why", function()
        local open = {
            { wisher = "Ben", itemID = RAGE_POTION, count = 5, helpers = {} },
            { wisher = "Ben", itemID = MAGEROYAL, count = 20, helpers = {} },
            { wisher = "Ben", itemID = LINEN_BAG, count = 1, helpers = {} },
        }
        local canMake = { [RAGE_POTION] = true }
        local inBags = { [MAGEROYAL] = 12 }
        local found = Wishes.ForYou(open, { Me = true },
            function(id) return canMake[id] == true end, function(id) return inBags[id] or 0 end)
        expect(found, {
            { wish = open[1], make = true, have = 0 },
            { wish = open[2], make = false, have = 12 },
        })
    end)

    test("ForYou skips your own wishes, and ones you already promised", function()
        local open = {
            { wisher = "Me", itemID = RAGE_POTION, count = 5, helpers = {} },
            { wisher = "Alt", itemID = RAGE_POTION, count = 5, helpers = {} },
            { wisher = "Ben", itemID = RAGE_POTION, count = 5, helpers = { "Me" } },
            { wisher = "Carl", itemID = RAGE_POTION, count = 5, helpers = { "Anna" } },
        }
        local found = Wishes.ForYou(open, { Me = true, Alt = true },
            function() return true end, function() return 0 end)
        expect(#found, 1)
        expect(found[1].wish.wisher, "Carl")
    end)
end

if ns then
    ns.DefineWishesTests = DefineTests
end
return DefineTests
