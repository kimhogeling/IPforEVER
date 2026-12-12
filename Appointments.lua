-- Appointments.lua
-- Appointments: someone plans a dungeon run or a meetup ("Thursday 19:00,
-- Deadmines" or "Saturday 15:00, Guild outing"), and others sign up as tank,
-- healer or damage, or say maybe or no. Free times say when people usually
-- can; an appointment is when they actually meet.
--
-- Like Planner.lua, this file uses no game functions, so
-- Tests/AppointmentsTests.lua can check all of it, in the game (/ip test) or
-- outside it (Tests/run.lua). Functions that need the date get the game's
-- date() and time() passed in.
-- Sharing.lua shares appointments ("A") and answers ("S") like the other records.
--
-- A player, as saved in IPforEVERDB.players["Name"], with these extra fields:
--   {
--     appointments = {                                -- what they planned, by start time
--       [1796050800] = { dungeon = 799 },             --   (the realm's clock, GetServerTime)
--       [1796137200] = { title = "Guild outing" },
--     },
--     appointmentsTime = 1796000000,                  -- when they last changed them
--     signups = { ["Anna Smith"] = { [1796050800] = "H" } },   -- their answers: to Anna's run, as healer
--     signupsTime = 1796000000,
--   }
--
-- Each player's records are their own, like everything that's shared: only
-- the planner changes their appointments, and only you change your answers.
-- An appointment is known by who planned it and when it starts.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Appointments = {}

-- How many appointments one player can have planned, and answers one player
-- can give, at once: each list must fit in one addon message (255 characters).
Appointments.MAX_PLANNED = 3
Appointments.MAX_SIGNUPS = 4
Appointments.MAX_TITLE = 40              -- bytes: "ü" takes two

Appointments.AHEAD = 14 * 86400          -- how far ahead you can plan: two weeks
Appointments.LASTS = 3 * 3600            -- an appointment is over 3 hours after it started
Appointments.REMIND = 15 * 60            -- the reminder in chat comes 15 minutes before

-- The answers, in the order the window shows them: tank, healer, damage
-- (the three roles), maybe, and no.
Appointments.ANSWERS = { "T", "H", "D", "M", "N" }
local IS_ANSWER = { T = true, H = true, D = true, M = true, N = true }

-- Sorts names A to Z, ignoring upper and lower case.
local function NameLess(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then
        return la < lb
    end
    return a < b
end

local function InGuild(player)
    return player.inGuild ~= false
end

local function CountOf(list)
    local count = 0
    for _ in pairs(list) do
        count = count + 1
    end
    return count
end

---------------------------------------------------------------------------
-- Titles
---------------------------------------------------------------------------

-- The bytes of a letter that starts with this byte (UTF-8): 1 for plain
-- letters, 2 for "ü", up to 4.
local function LetterLength(byte)
    if byte < 0xC0 then
        return 1
    elseif byte < 0xE0 then
        return 2
    elseif byte < 0xF0 then
        return 3
    end
    return 4
end

-- A title as it can be shared: trimmed, without ";" (it splits the records in
-- a message) or "|" (it starts the game's color and link codes), on one line,
-- and at most MAX_TITLE bytes, cut between letters. Nil if nothing is left.
function Appointments.CleanTitle(text)
    if type(text) ~= "string" then
        return nil
    end
    text = text:gsub("[;|]", ""):gsub("%s+", " ")
    if #text > Appointments.MAX_TITLE then
        -- Keep whole letters only: walk them until the next one wouldn't fit.
        local stop, i = 0, 1
        while i <= #text do
            local length = LetterLength(text:byte(i))
            if i + length - 1 > Appointments.MAX_TITLE then
                break
            end
            stop = i + length - 1
            i = i + length
        end
        text = text:sub(1, stop)
    end
    text = text:gsub("^ ", ""):gsub(" $", "")
    if text == "" then
        return nil
    end
    return text
end

---------------------------------------------------------------------------
-- Planning
---------------------------------------------------------------------------

-- True once an appointment that started at "start" is over.
function Appointments.Over(start, now)
    return now >= start + Appointments.LASTS
end

-- Drops the player's own appointments that are over. Returns true if any were.
function Appointments.DropOver(player, now)
    local dropped = false
    for start in pairs(player.appointments or {}) do
        if Appointments.Over(start, now) then
            player.appointments[start] = nil   -- clearing fields while walking them is fine in Lua
            dropped = true
        end
    end
    return dropped
end

-- Plans an appointment at "start" (the realm's clock): what = { dungeon = 799 }
-- or { title = "Guild outing" }. Returns what happened:
--   "added", or nothing planned because of:
--   "empty" (no dungeon and no title), "past" (start isn't after now),
--   "far" (more than AHEAD from now), "taken" (you have one then already),
--   "full" (MAX_PLANNED that aren't over yet).
function Appointments.Plan(player, start, what, now)
    local title = Appointments.CleanTitle(what.title)
    if not what.dungeon and not title then
        return "empty"
    end
    if start <= now then
        return "past"
    end
    if start > now + Appointments.AHEAD then
        return "far"
    end
    player.appointments = player.appointments or {}
    if player.appointments[start] then
        return "taken"
    end
    Appointments.DropOver(player, now)
    if CountOf(player.appointments) >= Appointments.MAX_PLANNED then
        return "full"
    end
    if what.dungeon then
        player.appointments[start] = { dungeon = what.dungeon }
    else
        player.appointments[start] = { title = title }
    end
    return "added"
end

-- Takes an appointment off the planner's list. Returns true if it was there.
function Appointments.Cancel(player, start)
    if not (player.appointments and player.appointments[start]) then
        return false
    end
    player.appointments[start] = nil
    return true
end

---------------------------------------------------------------------------
-- Signing up
---------------------------------------------------------------------------

-- The player's answer to the appointment "organizer" planned at "start":
-- "T", "H", "D", "M", "N", or nil (no answer).
function Appointments.AnswerOf(player, organizer, start)
    local answers = player.signups and player.signups[organizer]
    return answers and answers[start]
end

-- Gives an answer. The same answer again takes it back (a second click).
-- Returns the answer now, false when taken back, or nil for an unknown
-- answer, and nil, "full" when the player has MAX_SIGNUPS answers already.
function Appointments.Answer(player, organizer, start, answer)
    if not IS_ANSWER[answer] then
        return nil
    end
    player.signups = player.signups or {}
    local before = Appointments.AnswerOf(player, organizer, start)
    if before == answer then
        player.signups[organizer][start] = nil
        if next(player.signups[organizer]) == nil then
            player.signups[organizer] = nil   -- nothing left for them: no empty table in the saved file
        end
        return false
    end
    if not before then
        local count = 0
        for _, answers in pairs(player.signups) do
            count = count + CountOf(answers)
        end
        if count >= Appointments.MAX_SIGNUPS then
            return nil, "full"
        end
    end
    player.signups[organizer] = player.signups[organizer] or {}
    player.signups[organizer][start] = answer
    return answer
end

-- Drops the player's answers to appointments that aren't on any more:
-- cancelled, over, or planned by someone who left the guild (or who we never
-- heard of). Returns true if any were dropped.
function Appointments.PruneClosed(player, players, now)
    local dropped = false
    for organizer, answers in pairs(player.signups or {}) do
        local planner = players[organizer]
        local planned = planner and InGuild(planner) and planner.appointments or {}
        for start in pairs(answers) do
            if not planned[start] or Appointments.Over(start, now) then
                answers[start] = nil
                dropped = true
            end
        end
        if next(answers) == nil then
            player.signups[organizer] = nil
        end
    end
    return dropped
end

---------------------------------------------------------------------------
-- What's coming up
---------------------------------------------------------------------------

-- Every appointment that isn't over, soonest first (then by planner A to Z):
--   { { organizer = "Anna", start = 1796050800, dungeon = 799,   (or title = "...")
--       answers = { T = { "Ben" }, H = {}, D = { "Carl", "Dora" }, M = {}, N = { "Ed" } } }, ... }
-- Only guild members count, as planners and as answers; names A to Z.
-- "onlyName" (optional): just the appointments that player planned, or said
-- they'd come to (any answer but no).
function Appointments.Upcoming(players, now, onlyName)
    local list = {}
    for organizer, planner in pairs(players) do
        if InGuild(planner) then
            for start, what in pairs(planner.appointments or {}) do
                if not Appointments.Over(start, now) then
                    table.insert(list, { organizer = organizer, start = start, dungeon = what.dungeon,
                                         title = what.title, answers = { T = {}, H = {}, D = {}, M = {}, N = {} } })
                end
            end
        end
    end
    for _, appointment in ipairs(list) do
        for name, player in pairs(players) do
            local answer = InGuild(player) and Appointments.AnswerOf(player, appointment.organizer, appointment.start)
            if answer then
                table.insert(appointment.answers[answer], name)
            end
        end
        for _, names in pairs(appointment.answers) do
            table.sort(names, NameLess)
        end
    end
    table.sort(list, function(a, b)
        if a.start ~= b.start then
            return a.start < b.start
        end
        return NameLess(a.organizer, b.organizer)
    end)
    if not onlyName then
        return list
    end
    local theirs = {}
    for _, appointment in ipairs(list) do
        local answer = Appointments.AnswerOf(players[onlyName] or {}, appointment.organizer, appointment.start)
        if appointment.organizer == onlyName or (answer and answer ~= "N") then
            table.insert(theirs, appointment)
        end
    end
    return theirs
end

-- How many come: tanks, healers, damage, maybe.
function Appointments.Count(appointment)
    local answers = appointment.answers
    return #answers.T, #answers.H, #answers.D, #answers.M
end

-- Which answer one of "yours" gave ({ ["Halsin Pierog"] = true, ... }), or nil.
local function YourAnswer(appointment, yours)
    for _, answer in ipairs(Appointments.ANSWERS) do
        for _, name in ipairs(appointment.answers[answer]) do
            if yours[name] then
                return answer
            end
        end
    end
    return nil
end

-- The upcoming appointments others planned that none of your characters
-- ("yours") answered yet: worth telling you about.
function Appointments.NewForYou(upcoming, yours)
    local found = {}
    for _, appointment in ipairs(upcoming) do
        if not yours[appointment.organizer] and not YourAnswer(appointment, yours) then
            table.insert(found, appointment)
        end
    end
    return found
end

-- The upcoming appointments that start within REMIND from now, that you
-- planned or are coming to (any answer but no), in the order given.
function Appointments.Due(upcoming, yours, now)
    local found = {}
    for _, appointment in ipairs(upcoming) do
        local soon = appointment.start > now and appointment.start <= now + Appointments.REMIND
        local answer = YourAnswer(appointment, yours)
        if soon and (yours[appointment.organizer] or (answer and answer ~= "N")) then
            table.insert(found, appointment)
        end
    end
    return found
end

---------------------------------------------------------------------------
-- Dates (date and time: the game's date() and time(), in your computer's time)
---------------------------------------------------------------------------

-- The weekday of a time, Monday = 1 to Sunday = 7, like the grid on the
-- Times & Appointments tab. (The game's date() counts Sunday = 1.)
function Appointments.Weekday(when, date)
    return (date("*t", when).wday + 5) % 7 + 1
end

-- The time "daysAhead" days after "now", at hour:minute.
function Appointments.At(now, daysAhead, hour, minute, date, time)
    local today = date("*t", now)
    -- time() turns day 33 into the right day of the next month by itself.
    return time({ year = today.year, month = today.month, day = today.day + daysAhead,
                  hour = hour, min = minute, sec = 0 })
end

-- The next time it's that weekday (Monday = 1) at hour:00, after "now".
function Appointments.NextStart(now, day, hour, date, time)
    for ahead = 0, 7 do
        local start = Appointments.At(now, ahead, hour, 0, date, time)
        if start > now and Appointments.Weekday(start, date) == day then
            return start
        end
    end
    return nil
end

if ns then
    ns.Appointments = Appointments
end
return Appointments
