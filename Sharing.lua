-- Sharing.lua
-- What guild members' addons tell each other, and which data wins.
--
-- Like Planner.lua, this file uses no game functions, so its tests can run
-- outside the game too (see Tests/SharingTests.lua). Comm.lua does the
-- actual sending and receiving in the game.
--
-- How it works:
--   * Each player's own game reads their professions (Data.lua) and shares
--     them, with the time they were read. Professions you entered by hand
--     for someone are never shared: only the player's own game knows for sure.
--   * Every addon keeps the newest professions it has seen of everyone, and
--     passes them on. So you get Anna's even if you never play at the same
--     time as her: anyone who was online with her can pass hers on to you.
--   * Newest wins: a player's data replaces yours only if it was read later.
--     Nobody can change your own data: your game knows better. When it hears
--     wrong data about you, it sends yours again with a newer time.
--   * Data dated more than 5 minutes ahead of the realm's clock is made up or
--     broken: it's turned away, so it can't win forever.
--
-- The messages are short lines of text, fields split by tabs:
--   P <name> <time> <id>:<skill>:<max>,...   a player's professions, e.g.
--                                            "P	Halsin Pierog	1796000000	129:50:75,165:89:150"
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

---------------------------------------------------------------------------
-- The messages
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

-- The line that shares a player's professions. Nil if they were entered by
-- hand, or (given the realm's clock "now") if they're dated in the future.
function Sharing.EncodeProfessions(name, player, now)
    if not player.professionsTime or (now and FromTheFuture(player.professionsTime, now)) then
        return nil
    end
    return "P\t" .. name .. "\t" .. player.professionsTime .. "\t" .. ProfessionsText(player.professions)
end

-- The line that asks the others what they know.
function Sharing.EncodeRequest(id)
    return "R\t" .. id
end

-- "165:89:150,129:50:75" -> { [165] = { max = 150, skill = 89 }, ... }, or nil if anything is off.
local function DecodeProfessions(text)
    local professions = {}
    if text == "" then
        return professions
    end
    local count = 0
    for part in (text .. ","):gmatch("([^,]*),") do
        local idText, skillText, maxText = part:match("^(%d+):(%d+):(%d+)$")
        local id, skill, max = WholeNumber(idText), WholeNumber(skillText), WholeNumber(maxText)
        if not (id and skill and max) or skill > max then
            return nil
        end
        count = count + 1
        if count > 20 then
            return nil   -- far more than this game has: not ours
        end
        professions[id] = { max = max, skill = skill }
    end
    return professions
end

-- Reads a line another addon sent. Returns
--   { kind = "P", owner = "Anna", time = 1796000000, professions = { ... } }
--   { kind = "R", id = "4711" }
-- or nil for anything broken or unknown, so a bad message can't do harm.
function Sharing.Decode(text)
    if type(text) ~= "string" or #text > 255 then
        return nil
    end
    local kind, rest = text:match("^(%a)\t(.*)$")
    if kind == "P" then
        local owner, timeText, list = rest:match("^([^\t]+)\t([^\t]+)\t([^\t]*)$")
        local time = WholeNumber(timeText)
        local professions = list and DecodeProfessions(list)
        if owner and time and professions then
            return { kind = "P", owner = owner, time = time, professions = professions }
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

-- Takes in a player's professions that another addon sent. "me" is your own
-- name, "now" the realm's clock (GetServerTime). Returns what happened:
--   "stored"     it was newer than ours (or ours were entered by hand): saved
--   "older"      we have newer data of that player: worth sending ours back
--   "same"       nothing new
--   "corrected"  it's about you, and wrong: your own record now has a newer
--                time, so send it again and it wins everywhere
--   "future"     dated too far ahead to be real: made up or broken, so ignore it
--   "ignored"    not someone in our list, or about you before your game has read yours
function Sharing.Apply(players, message, me, now)
    if FromTheFuture(message.time, now) then
        return "future"
    end
    local player = players[message.owner]
    if not player then
        return "ignored"
    end
    local ours = player.professionsTime
    if ours and FromTheFuture(ours, now) then
        ours = nil   -- saved before this check existed: any real record beats it
    end

    if message.owner == me then
        -- About you: your own game knows best, so nothing here changes your professions.
        if not player.professionsTime then
            return "ignored"   -- your game hasn't read them yet: nothing to answer with
        elseif ours and ours > message.time then
            return "older"
        elseif ours == message.time and ProfessionsText(player.professions) == ProfessionsText(message.professions) then
            return "same"
        end
        -- Wrong data about you is going round. Yours gets a time later than
        -- theirs (and not before now), so the others take yours instead.
        player.professionsTime = math.max(now, message.time + 1)
        return "corrected"
    end

    if ours and ours > message.time then
        return "older"
    elseif ours and ours == message.time then
        return "same"
    end
    player.professions = message.professions
    player.professionsTime = message.time
    return "stored"
end

-- The names of the guild members whose professions came from their own game,
-- A to Z: everything we can pass on.
function Sharing.AllShared(players)
    local names = {}
    for name, player in pairs(players) do
        if player.professionsTime and player.inGuild ~= false then
            table.insert(names, name)
        end
    end
    table.sort(names, NameLess)
    return names
end

---------------------------------------------------------------------------
-- The outbox: messages waiting to be sent
-- The server only allows a few addon messages per second, so they wait in
-- line and Comm.lua sends one at a time. Each one has a time ("at") before
-- which it may not go: answers wait a moment, so if another guild member
-- answers first, we can drop ours (see Heard).
--   message: { owner = "Anna", time = 1796000000, text = "P\t..." }, or { text = "R\t..." }
---------------------------------------------------------------------------

function Sharing.NewOutbox()
    return {}
end

-- Puts a message in line, to go at time "at" or later. A player's record
-- replaces an older one of theirs that is still waiting (and goes at the
-- earlier of the two times); an older record than the waiting one is dropped.
function Sharing.Queue(outbox, message, at)
    if message.owner then
        for _, waiting in ipairs(outbox) do
            if waiting.owner == message.owner then
                if message.time >= waiting.time then
                    waiting.time, waiting.text = message.time, message.text
                    waiting.at = math.min(waiting.at, at)
                end
                return
            end
        end
    end
    table.insert(outbox, { owner = message.owner, time = message.time, text = message.text, at = at })
end

-- Someone else just sent a player's record: ours isn't needed any more,
-- unless ours is newer.
function Sharing.Heard(outbox, owner, time)
    for i = #outbox, 1, -1 do
        local waiting = outbox[i]
        if waiting.owner == owner and waiting.time <= time then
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
