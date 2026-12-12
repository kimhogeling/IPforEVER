-- Sharing.lua
-- What guild members' addons tell each other, and which data wins.
--
-- Like Planner.lua, this file uses no game functions, so its tests can run
-- outside the game too (see Tests/SharingTests.lua). Comm.lua does the
-- actual sending and receiving in the game.
--
-- Five kinds of records are shared, each with a time of its own:
--   P  a player's professions, as their own game read them   (professions, professionsTime)
--   T  the times a player can usually play                   (slots, slotsTime)
--   N  the dungeons a player still needs                     (needs, needsTime)
--   W  what a player wishes for (see Wishes.lua)              (wishes, wishesTime)
--   B  what a player promised to bring for others' wishes     (promises, promisesTime)
--   A  the appointments a player planned (see Appointments.lua) (appointments, appointmentsTime)
--   S  a player's answers to appointments: tank, healer, ...   (signups, signupsTime)
--   D  free (or not) on a date of the next 7 days (see Planner.lua) (days, daysTime)
--
-- How it works:
--   * Each player's own game reads their professions (Data.lua) and shares
--     them, with the time they were read. Free times, dungeons and wishes are
--     shared when you enter them for yourself (Sharing.Entered). Nobody enters
--     them for someone else: only they know for sure.
--   * Every addon keeps the newest records it has seen of everyone, and
--     passes them on. So you get Anna's even if you never play at the same
--     time as her: anyone who was online with her can pass hers on to you.
--   * Newest wins: a player's record replaces yours only if it is newer.
--     Nobody can change your own data: you know better. When your addon hears
--     wrong data about you, it sends yours again with a newer time.
--   * Data dated more than 5 minutes ahead of the realm's clock is made up or
--     broken: it's turned away, so it can't win forever.
--
-- The messages are short lines of text, fields split by tabs:
--   P <name> <time> <id>:<skill>:<max>,...   a player's professions, e.g.
--                                            "P	Halsin Pierog	1796000000	129:50:75,165:89:150"
--   T <name> <time> <block>=<days>;...       when a player is usually free, e.g. Tuesday and
--                                            Thursday evenings, Friday late:
--                                            "T	Halsin Pierog	1796000000	evening=24;late=5"
--   N <name> <time> <dungeon>,...            the dungeons a player still needs (Group Finder IDs):
--                                            "N	Halsin Pierog	1796000000	799,1982"
--   W <name> <time> <item>:<count>,...       a player's wishes: 5 Rage Potions, 20 Mageroyal:
--                                            "W	Ben Jones	1796000000	785:20,5631:5"
--   B <name> <time> <wisher>:<item>;...      what a player promised to bring, to whom:
--                                            "B	Anna Smith	1796000000	Ben Jones:5631"
--   A <name> <time> <start>:d<dungeon>;...   a player's appointments: when they start, and a
--                   <start>:t<title>;...     dungeon (Group Finder ID) or a title of their own:
--                                            "A	Anna Smith	1796000000	1796050800:d799;1796137200:tGuild outing"
--   S <name> <time> <planner>:<start>:<answer>;...   a player's answers (T tank, H healer, D damage,
--                                            M maybe, N no): "S	Ben Jones	1796000000	Anna Smith:1796050800:T"
--   D <name> <time> <block>=<MMDD><+|->,...;...   free (+) or not this time (-) on a date, by time
--                                            block A to Z, then by month and day: free on 5 December
--                                            evening, not on the 4th: "D	Halsin Pierog	1796000000	evening=1204-,1205+"
--   R <id>                                   "I just came online: what do you know?"
--                                            (the id is random, so we can ignore our own)

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Sharing = {}

-- The name our messages go under. Only addons listening for it receive them.
Sharing.PREFIX = "IPforEVER"

-- How far ahead of the realm's clock a record's time may be, in seconds.
-- Everyone's game uses the same clock (GetServerTime), so real records are
-- never this far ahead; such a record is made up or broken.
Sharing.MAX_AHEAD = 300

-- The most one addon message can carry.
local MAX_LENGTH = 255

-- True for a time too far ahead of the realm's clock "now" to be real.
local function FromTheFuture(time, now)
    return time > now + Sharing.MAX_AHEAD
end

-- Sorts names alphabetically, ignoring upper and lower case ("anna" before "Ben").
local function NameLess(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then
        return la < lb
    end
    return a < b
end

-- A whole number from text like "150", or nil.
local function WholeNumber(text)
    if not text or not text:match("^%d+$") or #text > 12 then
        return nil
    end
    return tonumber(text)
end

-- Splits "a,b,c" at sep into { "a", "b", "c" }. "" gives {}.
local function Split(text, sep)
    local parts = {}
    if text == "" then
        return parts
    end
    for part in (text .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do
        table.insert(parts, part)
    end
    return parts
end

---------------------------------------------------------------------------
-- What each kind of record carries, as text and back
-- Each Read returns nil if anything is off, so a broken message does no harm.
---------------------------------------------------------------------------

-- { [165] = { max = 150, skill = 89 }, [129] = ... } -> "129:50:75,165:89:150", the IDs in order.
local function ProfessionsText(professions)
    local ids = {}
    for id in pairs(professions or {}) do
        table.insert(ids, id)
    end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do
        local entry = professions[id]
        table.insert(parts, id .. ":" .. (entry.skill or 0) .. ":" .. entry.max)
    end
    return table.concat(parts, ",")
end

-- "165:89:150,129:50:75" -> { [165] = { max = 150, skill = 89 }, ... }
local function ReadProfessions(text)
    local professions = {}
    local parts = Split(text, ",")
    if #parts > 20 then
        return nil   -- far more than this game has: not ours
    end
    for _, part in ipairs(parts) do
        local idText, skillText, maxText = part:match("^(%d+):(%d+):(%d+)$")
        local id, skill, max = WholeNumber(idText), WholeNumber(skillText), WholeNumber(maxText)
        if not (id and skill and max) or skill > max then
            return nil
        end
        professions[id] = { max = max, skill = skill }
    end
    return professions
end

-- { ["2:evening"] = true, ["4:evening"] = true, ["5:late"] = true } -> "evening=24;late=5":
-- for each time block (A to Z), the days it's free (Monday = 1).
local function SlotsText(slots)
    local daysOf = {}
    for key in pairs(slots or {}) do
        local day, blockID = key:match("^([1-7]):([%w_]+)$")
        if day then
            daysOf[blockID] = daysOf[blockID] or {}
            table.insert(daysOf[blockID], day)
        end
    end
    local blockIDs = {}
    for blockID, days in pairs(daysOf) do
        table.sort(days)
        table.insert(blockIDs, blockID)
    end
    table.sort(blockIDs)
    local parts = {}
    for _, blockID in ipairs(blockIDs) do
        table.insert(parts, blockID .. "=" .. table.concat(daysOf[blockID]))
    end
    return table.concat(parts, ";")
end

-- "evening=24;late=5" -> { ["2:evening"] = true, ["4:evening"] = true, ["5:late"] = true }
local function ReadSlots(text)
    local slots = {}
    local parts = Split(text, ";")
    if #parts > 20 then
        return nil
    end
    for _, part in ipairs(parts) do
        local blockID, days = part:match("^([%w_]+)=([1-7]+)$")
        if not blockID then
            return nil
        end
        for day in days:gmatch("%d") do
            slots[day .. ":" .. blockID] = true
        end
    end
    return slots
end

-- { [1982] = true, [799] = true } -> "799,1982", smallest first.
local function NeedsText(needs)
    local ids = {}
    for id in pairs(needs or {}) do
        table.insert(ids, id)
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

-- "799,1982" -> { [799] = true, [1982] = true }
local function ReadNeeds(text)
    local needs = {}
    local parts = Split(text, ",")
    if #parts > 60 then
        return nil
    end
    for _, part in ipairs(parts) do
        local id = WholeNumber(part)
        if not id then
            return nil
        end
        needs[id] = true
    end
    return needs
end

-- The most wishes and promises one player can have (the same as in Wishes.lua),
-- and how many of an item one may wish for.
local MAX_WISHES, MAX_PROMISES, MAX_COUNT = 12, 5, 200

-- { [5631] = 5, [785] = 20 } -> "785:20,5631:5", smallest item ID first.
local function WishesText(wishes)
    local ids = {}
    for id in pairs(wishes or {}) do
        table.insert(ids, id)
    end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do
        table.insert(parts, id .. ":" .. wishes[id])
    end
    return table.concat(parts, ",")
end

-- "785:20,5631:5" -> { [785] = 20, [5631] = 5 }
local function ReadWishes(text)
    local wishes = {}
    local parts = Split(text, ",")
    if #parts > MAX_WISHES then
        return nil
    end
    for _, part in ipairs(parts) do
        local idText, countText = part:match("^(%d+):(%d+)$")
        local id, count = WholeNumber(idText), WholeNumber(countText)
        if not (id and count) or count < 1 or count > MAX_COUNT then
            return nil
        end
        wishes[id] = count
    end
    return wishes
end

-- { ["Ben Jones"] = { [5631] = true } } -> "Ben Jones:5631": by wisher A to Z, then item ID.
local function PromisesText(promises)
    local wishers = {}
    for wisher in pairs(promises or {}) do
        table.insert(wishers, wisher)
    end
    table.sort(wishers, NameLess)
    local parts = {}
    for _, wisher in ipairs(wishers) do
        local ids = {}
        for id in pairs(promises[wisher]) do
            table.insert(ids, id)
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            table.insert(parts, wisher .. ":" .. id)
        end
    end
    return table.concat(parts, ";")
end

-- "Ben Jones:5631;Carl:785" -> { ["Ben Jones"] = { [5631] = true }, Carl = { [785] = true } }
local function ReadPromises(text)
    local promises = {}
    local parts = Split(text, ";")
    if #parts > MAX_PROMISES then
        return nil
    end
    for _, part in ipairs(parts) do
        local wisher, idText = part:match("^(.+):(%d+)$")
        local id = WholeNumber(idText)
        if not (wisher and id) then
            return nil
        end
        promises[wisher] = promises[wisher] or {}
        promises[wisher][id] = true
    end
    return promises
end

-- The most appointments one player can have planned, and answers one player
-- can give (the same as in Appointments.lua), and the longest title, in bytes.
local MAX_PLANNED, MAX_SIGNUPS, MAX_TITLE = 3, 4, 40

-- { [1796137200] = { title = "Guild outing" }, [1796050800] = { dungeon = 799 } }
--   -> "1796050800:d799;1796137200:tGuild outing", soonest first.
local function AppointmentsText(appointments)
    local starts = {}
    for start in pairs(appointments or {}) do
        table.insert(starts, start)
    end
    table.sort(starts)
    local parts = {}
    for _, start in ipairs(starts) do
        local what = appointments[start]
        if what.dungeon then
            table.insert(parts, start .. ":d" .. what.dungeon)
        else
            table.insert(parts, start .. ":t" .. what.title)
        end
    end
    return table.concat(parts, ";")
end

-- "1796050800:d799;1796137200:tGuild outing" -> { [1796050800] = { dungeon = 799 }, ... }
-- A title must be short, and free of the game's codes ("|") and line breaks.
local function ReadAppointments(text)
    local appointments = {}
    local parts = Split(text, ";")
    if #parts > MAX_PLANNED then
        return nil
    end
    for _, part in ipairs(parts) do
        local startText, dungeonText = part:match("^(%d+):d(%d+)$")
        local titleStart, title = part:match("^(%d+):t(.+)$")
        local start = WholeNumber(startText or titleStart)
        local dungeon = WholeNumber(dungeonText)
        if start and dungeon then
            appointments[start] = { dungeon = dungeon }
        elseif start and title and #title <= MAX_TITLE and not title:find("[|\t\r\n]") then
            appointments[start] = { title = title }
        else
            return nil
        end
    end
    return appointments
end

-- { ["Anna Smith"] = { [1796050800] = "H" } } -> "Anna Smith:1796050800:H":
-- by planner A to Z, then by start time.
local function SignupsText(signups)
    local organizers = {}
    for organizer in pairs(signups or {}) do
        table.insert(organizers, organizer)
    end
    table.sort(organizers, NameLess)
    local parts = {}
    for _, organizer in ipairs(organizers) do
        local starts = {}
        for start in pairs(signups[organizer]) do
            table.insert(starts, start)
        end
        table.sort(starts)
        for _, start in ipairs(starts) do
            table.insert(parts, organizer .. ":" .. start .. ":" .. signups[organizer][start])
        end
    end
    return table.concat(parts, ";")
end

-- "Anna Smith:1796050800:H;..." -> { ["Anna Smith"] = { [1796050800] = "H" } }
local function ReadSignups(text)
    local signups = {}
    local parts = Split(text, ";")
    if #parts > MAX_SIGNUPS then
        return nil
    end
    for _, part in ipairs(parts) do
        local organizer, startText, answer = part:match("^(.+):(%d+):([THDMN])$")
        local start = WholeNumber(startText)
        if not (organizer and start) then
            return nil
        end
        signups[organizer] = signups[organizer] or {}
        signups[organizer][start] = answer
    end
    return signups
end

-- { ["1205:evening"] = true, ["1204:evening"] = false, ["1204:late"] = true }
--   -> "evening=1204-,1205+;late=1204+": by time block A to Z, then by date.
local function DaysText(days)
    local datesOf = {}
    for key, free in pairs(days or {}) do
        local date, blockID = key:match("^(%d%d%d%d):([%w_]+)$")
        if date then
            datesOf[blockID] = datesOf[blockID] or {}
            table.insert(datesOf[blockID], date .. (free and "+" or "-"))
        end
    end
    local blockIDs = {}
    for blockID, dates in pairs(datesOf) do
        table.sort(dates)
        table.insert(blockIDs, blockID)
    end
    table.sort(blockIDs)
    local parts = {}
    for _, blockID in ipairs(blockIDs) do
        table.insert(parts, blockID .. "=" .. table.concat(datesOf[blockID], ","))
    end
    return table.concat(parts, ";")
end

-- "evening=1204-,1205+" -> { ["1204:evening"] = false, ["1205:evening"] = true }
local function ReadDays(text)
    local days = {}
    local parts = Split(text, ";")
    if #parts > 20 then
        return nil
    end
    for _, part in ipairs(parts) do
        local blockID, list = part:match("^([%w_]+)=(.+)$")
        if not blockID then
            return nil
        end
        local dates = Split(list, ",")
        if #dates > 10 then
            return nil
        end
        for _, entry in ipairs(dates) do
            local month, day, sign = entry:match("^(%d%d)(%d%d)([%+%-])$")
            month, day = tonumber(month), tonumber(day)
            if not (month and month >= 1 and month <= 12 and day >= 1 and day <= 31) then
                return nil
            end
            days[string.format("%02d%02d", month, day) .. ":" .. blockID] = sign == "+"
        end
    end
    return days
end

-- Where each kind lives in a saved player, and how it's written.
-- fromGame: your own game reads it, so nobody else can tell you yours.
local KINDS = {
    P = { data = "professions", time = "professionsTime", Text = ProfessionsText, Read = ReadProfessions, fromGame = true },
    T = { data = "slots",       time = "slotsTime",       Text = SlotsText,       Read = ReadSlots },
    N = { data = "needs",       time = "needsTime",       Text = NeedsText,       Read = ReadNeeds },
    W = { data = "wishes",      time = "wishesTime",      Text = WishesText,      Read = ReadWishes },
    B = { data = "promises",    time = "promisesTime",    Text = PromisesText,    Read = ReadPromises },
    A = { data = "appointments", time = "appointmentsTime", Text = AppointmentsText, Read = ReadAppointments },
    S = { data = "signups",     time = "signupsTime",     Text = SignupsText,     Read = ReadSignups },
    D = { data = "days",        time = "daysTime",        Text = DaysText,        Read = ReadDays },
}
local KIND_ORDER = { "P", "T", "N", "W", "B", "A", "S", "D" }

-- Every kind of record, in the order they're sent: { "P", "T", "N", "W", "B", "A", "S", "D" }.
Sharing.KIND_ORDER = KIND_ORDER

---------------------------------------------------------------------------
-- The messages
---------------------------------------------------------------------------

-- The line that shares a player's record of one kind ("P", "T" or "N"), and the
-- record's time. Nil if it was entered by hand, if (given the realm's clock
-- "now") it's dated in the future, or if it's too long for one message.
function Sharing.Encode(kind, name, player, now)
    local info = KINDS[kind]
    local time = player[info.time]
    if not time or (now and FromTheFuture(time, now)) then
        return nil
    end
    local text = kind .. "\t" .. name .. "\t" .. time .. "\t" .. info.Text(player[info.data])
    if #text > MAX_LENGTH then
        return nil
    end
    return text, time
end

-- The line that asks the others what they know.
function Sharing.EncodeRequest(id)
    return "R\t" .. id
end

-- Reads a line another addon sent. Returns
--   { kind = "P", owner = "Anna", time = 1796000000, data = { professions } }   (or "T", "N")
--   { kind = "R", id = "4711" }
-- or nil for anything broken or unknown, so a bad message can't do harm.
function Sharing.Decode(text)
    if type(text) ~= "string" or #text > MAX_LENGTH then
        return nil
    end
    local kind, rest = text:match("^(%a)\t(.*)$")
    if KINDS[kind] then
        local owner, timeText, list = rest:match("^([^\t]+)\t([^\t]+)\t([^\t]*)$")
        local time = WholeNumber(timeText)
        local data = list and KINDS[kind].Read(list)
        if owner and time and data then
            return { kind = kind, owner = owner, time = time, data = data }
        end
    elseif kind == "R" then
        local id = rest:match("^(%w+)$")
        if id then
            return { kind = "R", id = id }
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Which data wins
---------------------------------------------------------------------------

-- Takes in a player's record that another addon sent. "me" is your own
-- name, "now" the realm's clock (GetServerTime). Returns what happened:
--   "stored"     it was newer than ours (or ours was entered by hand): saved
--   "older"      we have a newer record of that player: worth sending ours back
--   "same"       nothing new
--   "corrected"  it's about you, and wrong: your own record now has a newer
--                time, so send it again and it wins everywhere
--   "future"     dated too far ahead to be real: made up or broken, so ignore it
--   "ignored"    not someone in our list, or professions about you before your game has read yours
function Sharing.Apply(players, message, me, now)
    local info = KINDS[message.kind]
    if FromTheFuture(message.time, now) then
        return "future"
    end
    local player = players[message.owner]
    if not info or not player then
        return "ignored"
    end
    local ours = player[info.time]
    if ours and FromTheFuture(ours, now) then
        ours = nil   -- saved before this check existed: any real record beats it
    end

    if message.owner == me and player[info.time] then
        -- About you: you know best, so nothing here changes your own record.
        if ours and ours > message.time then
            return "older"
        elseif ours == message.time and info.Text(player[info.data]) == info.Text(message.data) then
            return "same"
        end
        -- Wrong data about you is going round. Yours gets a time later than
        -- theirs (and not before now), so the others take yours instead.
        player[info.time] = math.max(now, message.time + 1)
        return "corrected"
    elseif message.owner == me and info.fromGame then
        return "ignored"   -- your game hasn't read them yet: it will, and nothing else knows better
    end
    -- Anyone else's (or your free times and dungeons, when this computer has
    -- none of yours, like a new computer: the guild's copy is all there is).

    if ours and ours > message.time then
        return "older"
    elseif ours and ours == message.time then
        return "same"
    end
    player[info.data] = message.data
    player[info.time] = message.time
    return "stored"
end

-- Every record we can pass on: those that came from the player themselves,
-- of guild members, A to Z by name, then by kind (professions, times, dungeons, wishes, promises):
--   { { kind = "P", name = "Anna" }, { kind = "T", name = "Anna" }, ... }
function Sharing.AllShared(players)
    local names = {}
    for name, player in pairs(players) do
        if player.inGuild ~= false then
            table.insert(names, name)
        end
    end
    table.sort(names, NameLess)
    local records = {}
    for _, name in ipairs(names) do
        for _, kind in ipairs(KIND_ORDER) do
            if players[name][KINDS[kind].time] then
                table.insert(records, { kind = kind, name = name })
            end
        end
    end
    return records
end

---------------------------------------------------------------------------
-- Entering free times and dungeons in the window
---------------------------------------------------------------------------

-- Call after changing a player's free times ("T"), dungeons ("N"), wishes ("W")
-- or promises ("B") in the window.
-- isYours: the player is you (or another of your characters). Then it gets a
-- time, later than its last one, so it's shared and wins. Otherwise it's
-- entered by hand: not shared, and replaced when their own record arrives.
function Sharing.Entered(player, kind, isYours, now)
    local field = KINDS[kind].time
    if isYours then
        player[field] = math.max(now, (player[field] or 0) + 1)
    else
        player[field] = nil
    end
end

-- Your own free times and dungeons, entered before they were shared, have no
-- time yet: give them one, so they're shared. Empty ones stay without: there's
-- nothing to share, and they mustn't wipe out what others entered for you.
-- Returns true if anything changed.
function Sharing.ClaimOldEntries(player, now)
    local changed = false
    for _, kind in ipairs(KIND_ORDER) do
        local info = KINDS[kind]
        if not info.fromGame and not player[info.time] and next(player[info.data] or {}) ~= nil then
            player[info.time] = now
            changed = true
        end
    end
    return changed
end

-- Before version 0.7, anyone could enter anyone's free times, dungeons and
-- professions in the window. Those entries were never shared, and only the
-- players themselves know for sure. Now each player enters only their own, so
-- this removes what was entered by hand (no time) for others. What they shared
-- themselves stays, and so does everything of yours (yours: { [name] = true }).
-- Returns how many records were removed.
function Sharing.DropHandEntries(players, yours)
    local dropped = 0
    for name, player in pairs(players) do
        if not yours[name] then
            for _, kind in ipairs(KIND_ORDER) do
                local info = KINDS[kind]
                if not player[info.time] and next(player[info.data] or {}) ~= nil then
                    player[info.data] = {}
                    dropped = dropped + 1
                end
            end
        end
    end
    return dropped
end

---------------------------------------------------------------------------
-- The outbox: messages waiting to be sent
-- The server only allows a few addon messages per second, so they wait in
-- line and Comm.lua sends one at a time. Each one has a time ("at") before
-- which it may not go: answers wait a moment, so if another guild member
-- answers first, we can drop ours (see Heard).
--   message: { kind = "P", owner = "Anna", time = 1796000000, text = "P\t..." }, or { text = "R\t..." }
---------------------------------------------------------------------------

function Sharing.NewOutbox()
    return {}
end

-- Puts a message in line, to go at time "at" or later. A player's record
-- replaces an older one of the same kind that is still waiting (and goes at
-- the earlier of the two times); an older record than the waiting one is dropped.
function Sharing.Queue(outbox, message, at)
    if message.owner then
        for _, waiting in ipairs(outbox) do
            if waiting.kind == message.kind and waiting.owner == message.owner then
                if message.time >= waiting.time then
                    waiting.time, waiting.text = message.time, message.text
                    waiting.at = math.min(waiting.at, at)
                end
                return
            end
        end
    end
    table.insert(outbox, { kind = message.kind, owner = message.owner, time = message.time,
                           text = message.text, at = at })
end

-- Someone else just sent a player's record of this kind: ours isn't needed
-- any more, unless ours is newer.
function Sharing.Heard(outbox, kind, owner, time)
    for i = #outbox, 1, -1 do
        local waiting = outbox[i]
        if waiting.kind == kind and waiting.owner == owner and waiting.time <= time then
            table.remove(outbox, i)
        end
    end
end

-- Takes the first message that may go at time "now" out of the line, or returns nil.
function Sharing.Next(outbox, now)
    for i, waiting in ipairs(outbox) do
        if waiting.at <= now then
            return table.remove(outbox, i)
        end
    end
    return nil
end

-- The game said "too fast": puts the message back, first in line.
function Sharing.PutBack(outbox, message)
    table.insert(outbox, 1, message)
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------

-- Without L, every text is its own English text (see Locale.lua).
local ENGLISH = setmetatable({}, { __index = function(_, text) return text end })

-- "just now", "12 min ago", "3 h ago", "1 day ago", "5 days ago".
-- L: the texts in your language (ns.L in the game); English if left out.
function Sharing.AgeText(seconds, L)
    L = L or ENGLISH
    if seconds < 60 then
        return L["just now"]
    elseif seconds < 3600 then
        return string.format(L["%d min ago"], math.floor(seconds / 60))
    elseif seconds < 86400 then
        return string.format(L["%d h ago"], math.floor(seconds / 3600))
    end
    local days = math.floor(seconds / 86400)
    if days == 1 then
        return L["1 day ago"]
    end
    return string.format(L["%d days ago"], days)
end

if ns then
    ns.Sharing = Sharing
end
return Sharing
