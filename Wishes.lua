-- Wishes.lua
-- The guild's wishlist: what players wish for, who promised to bring it, and
-- whether you could help (you can make it, or you have some).
--
-- Like Planner.lua, this file uses no game functions, so Tests/WishesTests.lua
-- can check all of it, in the game (/ip test) or outside it (Tests/run.lua).
-- Sharing.lua shares wishes ("W") and promises ("B") like the other records.
--
-- A player, as saved in IPforEVERDB.players["Name"], with these extra fields:
--   {
--     wishes = { [5631] = 5 },                       -- wishes for 5 Rage Potions (item ID 5631)
--     wishesTime = 1796000000,                       -- when they last changed their wishes
--     promises = { ["Ben Jones"] = { [785] = true } },  -- promised to bring Ben the Mageroyal he wished for
--     promisesTime = 1796000000,
--     crafts = { Alchemy = { [5631] = true } },      -- only your characters: what each of your
--   }                                                --   professions can make. Never shared.
--
-- Only you change your wishes, and only a helper changes their promises: each
-- player's records are their own, like everything that's shared.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Wishes = {}

-- The most wishes one player can have, and promises one player can make: each
-- list must fit in one addon message (255 characters, see Sharing.lua).
Wishes.MAX_WISHES = 12
Wishes.MAX_PROMISES = 5
Wishes.MAX_COUNT = 200

-- Wishes nobody touched for this long are hidden: probably forgotten.
Wishes.KEEP = 30 * 86400

-- Sorts names A to Z, ignoring upper and lower case.
local function NameLess(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then
        return la < lb
    end
    return a < b
end

---------------------------------------------------------------------------
-- Reading an item from what you typed or shift-clicked
---------------------------------------------------------------------------

-- The item ID in an item link ("|Hitem:5631:...|h[Rage Potion]|h"), in
-- "item:5631", or typed as a number ("5631"). Nil for anything else: the
-- game can't look up an item by its name for us.
function Wishes.ItemID(text)
    if type(text) ~= "string" then
        return nil
    end
    local id = text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$")
    id = tonumber(id)
    if id and id > 0 then
        return id
    end
    return nil
end

---------------------------------------------------------------------------
-- Your wishes
---------------------------------------------------------------------------

local function CountOf(wishes)
    local count = 0
    for _ in pairs(wishes) do
        count = count + 1
    end
    return count
end

-- Wishes for "count" of an item (a whole number from 1 to MAX_COUNT).
-- Returns "added", "changed" (you already wished for it: now that many),
-- or "full" (MAX_WISHES already: take one off first).
function Wishes.Add(player, itemID, count)
    player.wishes = player.wishes or {}
    count = math.floor(tonumber(count) or 1)
    count = math.max(1, math.min(Wishes.MAX_COUNT, count))
    if player.wishes[itemID] then
        player.wishes[itemID] = count
        return "changed"
    end
    if CountOf(player.wishes) >= Wishes.MAX_WISHES then
        return "full"
    end
    player.wishes[itemID] = count
    return "added"
end

-- Takes a wish off the list (you got it, or don't need it any more).
-- Returns true if it was there.
function Wishes.Remove(player, itemID)
    if not (player.wishes and player.wishes[itemID]) then
        return false
    end
    player.wishes[itemID] = nil
    return true
end

---------------------------------------------------------------------------
-- Promising to bring something
---------------------------------------------------------------------------

-- Did "helper" promise to bring "wisher" that item?
function Wishes.Promised(helper, wisher, itemID)
    local items = helper.promises and helper.promises[wisher]
    return items ~= nil and items[itemID] == true
end

local function PromiseCount(promises)
    local count = 0
    for _, items in pairs(promises) do
        count = count + CountOf(items)
    end
    return count
end

-- "I'll bring it" <-> "never mind". Returns true (promised now) or false
-- (taken back); nil, "full" when the helper has MAX_PROMISES already.
function Wishes.TogglePromise(helper, wisher, itemID)
    helper.promises = helper.promises or {}
    if Wishes.Promised(helper, wisher, itemID) then
        helper.promises[wisher][itemID] = nil
        if next(helper.promises[wisher]) == nil then
            helper.promises[wisher] = nil   -- nothing left for them: no empty table in the saved file
        end
        return false
    end
    if PromiseCount(helper.promises) >= Wishes.MAX_PROMISES then
        return nil, "full"
    end
    helper.promises[wisher] = helper.promises[wisher] or {}
    helper.promises[wisher][itemID] = true
    return true
end

-- The wisher's list changed: drops the helper's promises to wishes that are
-- no longer on it (they got it). Returns true if any were dropped.
function Wishes.PruneDone(helper, wisher, wishes)
    local items = helper.promises and helper.promises[wisher]
    if not items then
        return false
    end
    local dropped = false
    for itemID in pairs(items) do
        if not (wishes and wishes[itemID]) then
            items[itemID] = nil
            dropped = true
        end
    end
    if next(items) == nil then
        helper.promises[wisher] = nil
    end
    return dropped
end

-- Is this player in the roster you saw last? (like Planner.InGuild)
local function InGuild(player)
    return player.inGuild ~= false
end

-- Did the player touch their wishes in the last KEEP seconds? "now" is the
-- realm's clock; nil means "don't ask": every wish counts as fresh.
local function Fresh(player, now)
    return not now or not player.wishesTime or now - player.wishesTime <= Wishes.KEEP
end

-- Drops the helper's promises to wishes that aren't open any more: taken off
-- the list (they got it), untouched for KEEP, or the wisher left the guild.
-- Returns true if any were dropped.
function Wishes.PruneClosed(helper, players, now)
    local dropped = false
    -- PruneDone may clear helper.promises[wisher] while we walk the table:
    -- Lua allows clearing fields during pairs (only adding new ones is not allowed).
    for wisher in pairs(helper.promises or {}) do
        local player = players[wisher]
        local wishes = player and InGuild(player) and Fresh(player, now) and player.wishes or nil
        if Wishes.PruneDone(helper, wisher, wishes) then
            dropped = true
        end
    end
    return dropped
end

---------------------------------------------------------------------------
-- The guild's open wishes
---------------------------------------------------------------------------

-- Who promised to bring "wisher" that item: guild members, A to Z.
local function Helpers(players, wisher, itemID)
    local names = {}
    for name, player in pairs(players) do
        if InGuild(player) and Wishes.Promised(player, wisher, itemID) then
            table.insert(names, name)
        end
    end
    table.sort(names, NameLess)
    return names
end

-- Every open wish in the guild, by wisher A to Z, then by item ID:
--   { { wisher = "Ben", itemID = 5631, count = 5, helpers = { "Anna" } }, ... }
-- "now" is the realm's clock: wishes nobody touched for KEEP are left out
-- (nil: none are left out). "onlyWisher": just that player's wishes (optional).
function Wishes.Open(players, now, onlyWisher)
    local wishers = {}
    for name, player in pairs(players) do
        if InGuild(player) and player.wishes and Fresh(player, now) and (not onlyWisher or name == onlyWisher) then
            table.insert(wishers, name)
        end
    end
    table.sort(wishers, NameLess)

    local open = {}
    for _, wisher in ipairs(wishers) do
        local itemIDs = {}
        for itemID in pairs(players[wisher].wishes) do
            table.insert(itemIDs, itemID)
        end
        table.sort(itemIDs)
        for _, itemID in ipairs(itemIDs) do
            table.insert(open, { wisher = wisher, itemID = itemID, count = players[wisher].wishes[itemID],
                                 helpers = Helpers(players, wisher, itemID) })
        end
    end
    return open
end

---------------------------------------------------------------------------
-- Who can help: what you can make, what you have
---------------------------------------------------------------------------

-- Remembers which items one of your professions can make (read from its
-- profession window). Replaces what that profession could make before.
--   profession: a name for it, e.g. "Alchemy"; itemIDs: { 5631, 118, ... }
-- Returns true if that changed anything. (The game tells us the window
-- changed often, for example after every craft: mostly nothing new.)
function Wishes.SetCrafts(player, profession, itemIDs)
    player.crafts = player.crafts or {}
    local before = player.crafts[profession]
    local items, changed = {}, before == nil
    for _, itemID in ipairs(itemIDs) do
        items[itemID] = true
        if not changed and not before[itemID] then
            changed = true   -- one it couldn't make before
        end
    end
    for itemID in pairs(before or {}) do
        if not items[itemID] then
            changed = true   -- one it can't make any more
        end
    end
    player.crafts[profession] = items
    return changed
end

-- Can any of this character's professions make that item?
function Wishes.CanMake(player, itemID)
    for _, items in pairs(player.crafts or {}) do
        if items[itemID] then
            return true
        end
    end
    return false
end

-- The open wishes you could help with: { { wish = <from Open>, make = true, have = 3 }, ... }
--   yours:    your characters, { ["Halsin Pierog"] = true, ... }: their own wishes and
--             the ones they already promised are left out
--   canMake:  function(itemID) -> true if one of your characters can make it
--   haveHow:  function(itemID) -> how many you have
function Wishes.ForYou(open, yours, canMake, haveHow)
    local found = {}
    for _, wish in ipairs(open) do
        local promised = false
        for _, helper in ipairs(wish.helpers) do
            if yours[helper] then
                promised = true
            end
        end
        if not yours[wish.wisher] and not promised then
            local make, have = canMake(wish.itemID) == true, haveHow(wish.itemID) or 0
            if make or have > 0 then
                table.insert(found, { wish = wish, make = make, have = have })
            end
        end
    end
    return found
end

if ns then
    ns.Wishes = Wishes
end
return Wishes
