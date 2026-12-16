-- AppointmentsChat.lua
-- Appointments in chat: new ones, yours today, and a reminder 15 minutes
-- before one you're coming to. Also how appointments are written in the
-- window and in chat (ns.WhenText and friends), for TimesPage.lua.
--
-- The rules are in Appointments.lua. Appointments ("A") and answers ("S") are
-- shared like everything else (Comm.lua). The window part is TimesPage.lua.

local _, ns = ...
local Appointments = ns.Appointments
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- The answers' names, by their letter (see Appointments.ANSWERS).
ns.ANSWER_TEXT = { T = L["Tank"], H = L["Healer"], D = L["Damage"], M = L["Maybe"], N = L["No"] }

---------------------------------------------------------------------------
-- Dates and names, the way the window and chat show them
---------------------------------------------------------------------------

-- Is "when" on the same day as "other" (in your computer's time)?
function ns.SameDay(when, other)
    return date("%Y-%m-%d", when) == date("%Y-%m-%d", other)
end

-- "Today", "Tomorrow", or "Thu 18.12.".
function ns.DayText(when)
    local now = GetServerTime()
    if ns.SameDay(when, now) then
        return L["Today"]
    elseif ns.SameDay(when, Appointments.At(now, 1, 12, 0, date, time)) then
        return L["Tomorrow"]
    end
    local day = date("*t", when)
    return string.format("%s %02d.%02d.", ns.DAYS[Appointments.Weekday(when, date)], day.day, day.month)
end

-- "19:30".
function ns.ClockText(when)
    local day = date("*t", when)
    return string.format("%02d:%02d", day.hour, day.min)
end

-- "Today 19:30", "Thu 18.12. 19:30".
function ns.WhenText(when)
    return ns.DayText(when) .. " " .. ns.ClockText(when)
end

-- A dungeon from the Group Finder's list, by its ID, or nil.
local function Dungeon(id)
    for _, dungeon in ipairs(ns.GetDungeons()) do
        if dungeon.id == id then
            return dungeon
        end
    end
    return nil
end

-- What an appointment is about: the dungeon's name, or its title.
function ns.WhatText(appointment)
    if appointment.dungeon then
        local dungeon = Dungeon(appointment.dungeon)
        return dungeon and dungeon.name or L["a dungeon"]
    end
    return appointment.title
end

-- "Tank 1, Healer 0, Damage 3, Maybe 1".
function ns.CountText(appointment)
    local tanks, healers, damage, maybe = Appointments.Count(appointment)
    return string.format(L["Tank %d, Healer %d, Damage %d, Maybe %d"], tanks, healers, damage, maybe)
end

---------------------------------------------------------------------------
-- Chat: new appointments, yours today, and a reminder before they start
---------------------------------------------------------------------------

-- What we told you since you logged in, so each thing is said once: "new:Anna:1796050800" = true.
local told = {}

local function TellOnce(key, text)
    if not told[key] then
        told[key] = true
        ns.Say(text)
    end
end

local function Key(appointment)
    return appointment.organizer .. ":" .. appointment.start
end

-- Your answer to an appointment, from any of your characters, or nil.
local function YourAnswer(appointment)
    for _, answer in ipairs(Appointments.ANSWERS) do
        for _, name in ipairs(appointment.answers[answer]) do
            if ns.IsYours(name) then
                return answer
            end
        end
    end
    return nil
end

-- Tells you about appointments others planned that you haven't answered yet,
-- and about the ones today you planned or are coming to.
function ns.TellAppointments()
    if not ns.OwnPlayerKey() then
        return
    end
    local now = GetServerTime()
    local yours = ns.YourCharacters()
    local upcoming = Appointments.Upcoming(ns.db.players, now)
    for _, appointment in ipairs(Appointments.NewForYou(upcoming, yours)) do
        TellOnce("new:" .. Key(appointment), string.format(L["New appointment: %s, %s, planned by %s. Open /ip to answer."],
            ns.WhenText(appointment.start), ns.WhatText(appointment), UI.ShortName(appointment.organizer)))
    end
    for _, appointment in ipairs(upcoming) do
        local answer = YourAnswer(appointment)
        local coming = yours[appointment.organizer] or (answer and answer ~= "N")
        if coming and appointment.start > now and ns.SameDay(appointment.start, now) then
            TellOnce("today:" .. Key(appointment), string.format(L["Today at %s: %s, planned by %s. %s."],
                ns.ClockText(appointment.start), ns.WhatText(appointment), UI.ShortName(appointment.organizer),
                ns.CountText(appointment)))
        end
    end
end

-- 15 minutes before an appointment you planned or are coming to (Appointments.REMIND).
local function RemindDue()
    if not (ns.db and ns.OwnPlayerKey()) then
        return
    end
    local now = GetServerTime()
    local upcoming = Appointments.Upcoming(ns.db.players, now)
    for _, appointment in ipairs(Appointments.Due(upcoming, ns.YourCharacters(), now)) do
        local minutes = math.ceil((appointment.start - now) / 60)
        TellOnce("soon:" .. Key(appointment), string.format(L["In %d minutes: %s, planned by %s. %s."],
            minutes, ns.WhatText(appointment), UI.ShortName(appointment.organizer), ns.CountText(appointment)))
    end
end
C_Timer.NewTicker(30, RemindDue)

-- Call when an appointment list arrived from the guild, and at login: drops
-- your appointments and answers that are over or cancelled, shares that, and
-- tells you what's new.
function ns.AppointmentsChanged()
    local now = GetServerTime()
    for name in pairs(ns.YourCharacters()) do
        local player = ns.db.players[name]
        -- inGuild: an alt in another guild has nothing to do with our appointments.
        if player and player.inGuild ~= false then
            if Appointments.DropOver(player, now) then
                ns.Entered(name, "A")
            end
            if Appointments.PruneClosed(player, ns.db.players, now) then
                ns.Entered(name, "S")
            end
        end
    end
    ns.TellAppointments()
end
