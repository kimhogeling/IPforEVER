-- AppointmentsTab.lua
-- The Appointments tab: dungeon runs and meetups someone planned, and who comes.
--
-- Your own page (or your alt's): pick a day, a time, and a dungeon or a title
-- of your own, and click "Plan". Below: what you planned, and what you signed
-- up for. On your own appointment, "Cancel" takes it off (click twice).
-- Everyone, or another player's page: under each appointment, answer with
-- Tank, Healer, Damage, Maybe or No; click your answer again to take it back.
-- The Dungeons tab can start a plan too: pick a time in the week, then "Plan
-- this time".
--
-- The rules are in Appointments.lua. Appointments ("A") and answers ("S") are
-- shared like everything else (Comm.lua). Your game tells you in chat about
-- new appointments, yours today, and 15 minutes before one you're coming to.

local _, ns = ...
local Appointments = ns.Appointments
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local RIGHT_X, RIGHT_W, WINDOW_H = UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local TITLE_Y = UI.PAGE_TOP
local NOTE_Y = TITLE_Y - 20               -- what to do here, under the title
local LIST_W = RIGHT_W - 26               -- leaves room for the scroll bar
local ROW_H = 66                          -- an appointment: two lines, then the answer buttons
local FORM_H = 56                         -- the two lines to plan one
local ARROW_W, BUTTON_H = 24, 22
local ANSWER_W = 66

-- The answers' names on the buttons and in the window, by their letter (see Appointments.ANSWERS).
local ANSWER_TEXT = { T = L["Tank"], H = L["Healer"], D = L["Damage"], M = L["Maybe"], N = L["No"] }

local page = UI.CreatePage(L["Appointments"])

local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", RIGHT_X, TITLE_Y)
title:SetWidth(RIGHT_W)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
note:SetPoint("TOPLEFT", RIGHT_X + 4, NOTE_Y)
note:SetWidth(LIST_W - 8)
note:SetJustifyH("LEFT")
note:SetWordWrap(true)

local scroll, content = UI.CreateScrollArea(page, RIGHT_X, NOTE_Y, LIST_W, WINDOW_H + NOTE_Y - 16)

---------------------------------------------------------------------------
-- Dates and names, the way the window and chat show them
---------------------------------------------------------------------------

-- Is "when" on the same day as "other" (in your computer's time)?
local function SameDay(when, other)
    return date("%Y-%m-%d", when) == date("%Y-%m-%d", other)
end

-- "Today", "Tomorrow", or "Thu 18.12.".
local function DayText(when)
    local now = GetServerTime()
    if SameDay(when, now) then
        return L["Today"]
    elseif SameDay(when, Appointments.At(now, 1, 12, 0, date, time)) then
        return L["Tomorrow"]
    end
    local day = date("*t", when)
    return string.format("%s %02d.%02d.", ns.DAYS[Appointments.Weekday(when, date)], day.day, day.month)
end

-- "19:30".
local function ClockText(when)
    local day = date("*t", when)
    return string.format("%02d:%02d", day.hour, day.min)
end

-- "Today 19:30", "Thu 18.12. 19:30".
function ns.WhenText(when)
    return DayText(when) .. " " .. ClockText(when)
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
local function WhatText(appointment)
    if appointment.dungeon then
        local dungeon = Dungeon(appointment.dungeon)
        return dungeon and dungeon.name or L["a dungeon"]
    end
    return appointment.title
end

-- "Tank 1, Healer 0, Damage 3, Maybe 1".
local function CountText(appointment)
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
            ns.WhenText(appointment.start), WhatText(appointment), UI.ShortName(appointment.organizer)))
    end
    for _, appointment in ipairs(upcoming) do
        local answer = YourAnswer(appointment)
        local coming = yours[appointment.organizer] or (answer and answer ~= "N")
        if coming and appointment.start > now and SameDay(appointment.start, now) then
            TellOnce("today:" .. Key(appointment), string.format(L["Today at %s: %s, planned by %s. %s."],
                ClockText(appointment.start), WhatText(appointment), UI.ShortName(appointment.organizer),
                CountText(appointment)))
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
            minutes, WhatText(appointment), UI.ShortName(appointment.organizer), CountText(appointment)))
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

---------------------------------------------------------------------------
-- Planning one: [<] Tomorrow [>]  [<] 19:00 [>]
--               [<] Deadmines [>]  (or a title of your own)  [Plan]
-- Only on your own characters' pages: each player plans their own.
---------------------------------------------------------------------------

-- What the form shows: days from today, minutes after midnight, and the
-- dungeon (0: a title of your own instead).
local form = { daysAhead = 1, minutes = 19 * 60, dungeonIndex = 0 }
local LAST_DAY = math.floor(Appointments.AHEAD / 86400) - 1   -- 13: within two weeks
local STEP = 30                                                -- minutes

-- On the page, above the list, like the line to make a wish (WishesTab.lua).
local planner = CreateFrame("Frame", nil, page)
planner:SetSize(LIST_W, FORM_H)
planner:SetFrameLevel(scroll:GetFrameLevel() + 10)

local function Label(text, y)
    local label = planner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 4, y - 5)
    label:SetText(text)
    return label
end

local function ArrowButton(text, x, y, onClick)
    local button = CreateFrame("Button", nil, planner, "UIPanelButtonTemplate")
    button:SetSize(ARROW_W, BUTTON_H)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function ValueText(x, y, width)
    local text = planner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", x, y - 4)
    text:SetSize(width, 14)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    return text
end

Label(L["When:"], 0)
Label(L["What:"], -28)

local dayText = ValueText(80, 0, 100)
local clockText = ValueText(242, 0, 50)
local whatText = ValueText(80, -28, 140)

-- Named, like the wish boxes: InputBoxTemplate wants a name in some game versions, and the tests find it by it.
local titleBox = CreateFrame("EditBox", "IPforEVERAppointmentTitle", planner, "InputBoxTemplate")
titleBox:SetSize(130, 20)
titleBox:SetPoint("TOPLEFT", 262, -29)
titleBox:SetAutoFocus(false)
titleBox:SetMaxLetters(Appointments.MAX_TITLE)   -- letters, not bytes: Appointments.CleanTitle cuts to bytes
titleBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

local planButton = CreateFrame("Button", nil, planner, "UIPanelButtonTemplate")
planButton:SetSize(64, BUTTON_H)
planButton:SetPoint("TOPLEFT", 400, -28)
planButton:SetText(L["Plan"])

-- The start time the form shows.
local function FormStart()
    return Appointments.At(GetServerTime(), form.daysAhead, math.floor(form.minutes / 60), form.minutes % 60, date, time)
end

local function RefreshForm()
    dayText:SetText(DayText(FormStart()))
    clockText:SetText(ClockText(FormStart()))
    local dungeon = ns.GetDungeons()[form.dungeonIndex]
    if dungeon then
        whatText:SetText(dungeon.name)
        titleBox:Hide()
        titleBox:ClearFocus()
    else
        whatText:SetText(L["Title:"])
        titleBox:Show()
    end
end

-- The arrows go round: after the last choice comes the first again.
local function Step(field, by, count)
    form[field] = (form[field] + by) % count
    RefreshForm()
end
ArrowButton("<", 50, 0, function() Step("daysAhead", -1, LAST_DAY + 1) end)
ArrowButton(">", 184, 0, function() Step("daysAhead", 1, LAST_DAY + 1) end)
ArrowButton("<", 214, 0, function() Step("minutes", -STEP, 24 * 60) end)
ArrowButton(">", 294, 0, function() Step("minutes", STEP, 24 * 60) end)
ArrowButton("<", 50, -28, function() Step("dungeonIndex", -1, #ns.GetDungeons() + 1) end)
ArrowButton(">", 224, -28, function() Step("dungeonIndex", 1, #ns.GetDungeons() + 1) end)

local WHY_NOT = {
    empty = L["Pick a dungeon with the arrows, or type a title."],
    past = L["That time is over already. Pick a later one."],
    far = L["You can plan up to two weeks ahead."],
    taken = L["You have an appointment at that time already."],
}

-- Plans what the form shows, for the selected character (yours).
local function Plan()
    local name = UI.selectedName
    if not (name and ns.IsYours(name)) then
        return
    end
    local dungeon = ns.GetDungeons()[form.dungeonIndex]
    local what = dungeon and { dungeon = dungeon.id } or { title = titleBox:GetText() }
    local result = Appointments.Plan(ns.db.players[name], FormStart(), what, GetServerTime())
    if result == "full" then
        ns.Say(string.format(L["You have %d appointments planned already. Cancel one first."], Appointments.MAX_PLANNED))
        return
    elseif result ~= "added" then
        ns.Say(WHY_NOT[result])
        return
    end
    ns.Entered(name, "A")   -- shared with the guild (Comm.lua)
    titleBox:SetText("")
    titleBox:ClearFocus()
    ns.RefreshWindow()
end
planButton:SetScript("OnClick", Plan)
titleBox:SetScript("OnEnterPressed", Plan)

-- From the Dungeons tab: opens your own page here, with the form set to "start"
-- and that dungeon (nil: a title of your own).
function ns.StartPlanning(start, dungeonID)
    local me = ns.OwnPlayerKey()
    if not me then
        return
    end
    local now = GetServerTime()
    for ahead = 0, LAST_DAY do
        if SameDay(Appointments.At(now, ahead, 12, 0, date, time), start) then
            form.daysAhead = ahead
        end
    end
    local day = date("*t", start)
    form.minutes = day.hour * 60 + day.min
    form.dungeonIndex = 0
    for i, dungeon in ipairs(ns.GetDungeons()) do
        if dungeon.id == dungeonID then
            form.dungeonIndex = i
        end
    end
    UI.SelectPlayer(me)
    UI.ShowPage(page.index)
end

---------------------------------------------------------------------------
-- The rows: one per appointment
---------------------------------------------------------------------------

-- The appointment whose "Cancel" was clicked once: "Anna:1796050800". A second click cancels it.
local confirming = nil

function page:OnSelectPlayer()
    confirming = nil
end

-- Hovering an appointment lists who gave which answer.
local function ShowRowTooltip(row)
    local appointment = row.appointment
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.WhenText(appointment.start) .. "  " .. WhatText(appointment))
    for _, answer in ipairs(Appointments.ANSWERS) do
        local names = appointment.answers[answer]
        local who = #names > 0 and UI.NamesText(names) or "-"
        GameTooltip:AddLine(string.format(L["%s: %s"], ANSWER_TEXT[answer], who), 1, 1, 1)
    end
    GameTooltip:Show()
end

-- An answer button: your answer (as the character you're playing now). The
-- same answer again takes it back.
local function OnAnswerClick(button)
    local appointment, me = button.row.appointment, ns.OwnPlayerKey()
    if not me then
        return
    end
    local _, why = Appointments.Answer(ns.db.players[me], appointment.organizer, appointment.start, button.answer)
    if why == "full" then
        ns.Say(string.format(L["You have answered %d appointments already. Take an answer back first."],
            Appointments.MAX_SIGNUPS))
        return
    end
    ns.Entered(me, "S")
    ns.RefreshWindow()
end

-- "Cancel" on your own appointment: the first click asks, the second cancels.
local function OnCancelClick(button)
    local appointment = button.row.appointment
    if not ns.IsYours(appointment.organizer) then
        return
    end
    if confirming ~= Key(appointment) then
        confirming = Key(appointment)
    else
        confirming = nil
        Appointments.Cancel(ns.db.players[appointment.organizer], appointment.start)
        ns.Entered(appointment.organizer, "A")
    end
    ns.RefreshWindow()
end

local rows = {}

local function GetRow(index)
    if not rows[index] then
        local row = UI.CreateRow(content, LIST_W, index)

        -- "Tomorrow 19:00  Deadmines  planned by Anna"
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 4, -4)
        row.name:SetWidth(LIST_W - 8)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        -- "Tank 1, Healer 0, Damage 3, Maybe 1   You: Healer"
        row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.info:SetPoint("TOPLEFT", 4, -22)
        row.info:SetWidth(LIST_W - 8)
        row.info:SetJustifyH("LEFT")
        row.info:SetWordWrap(false)

        row.answerButtons = {}
        for i, answer in ipairs(Appointments.ANSWERS) do
            local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            button:SetSize(ANSWER_W, 20)
            button:SetPoint("TOPLEFT", 4 + (i - 1) * (ANSWER_W + 2), -40)
            button:SetText(ANSWER_TEXT[answer])
            button.answer, button.row = answer, row
            button:SetScript("OnClick", OnAnswerClick)
            row.answerButtons[answer] = button
        end

        row.cancel = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.cancel:SetSize(110, 20)
        row.cancel:SetPoint("TOPRIGHT", -4, -40)
        row.cancel.row = row
        row.cancel:SetScript("OnClick", OnCancelClick)

        row:SetScript("OnEnter", ShowRowTooltip)
        row:SetScript("OnLeave", UI.HideTooltip)
        rows[index] = row
    end
    return rows[index]
end

local function FillRow(row, appointment)
    row.appointment = appointment
    local me = ns.OwnPlayerKey()
    local mine = me and Appointments.AnswerOf(ns.db.players[me], appointment.organizer, appointment.start)

    row.name:SetText("|cffffd100" .. ns.WhenText(appointment.start) .. "|r  " .. WhatText(appointment)
        .. "  |cff999999" .. string.format(L["planned by %s"], UI.PlayerText(appointment.organizer)) .. "|r")
    local info = CountText(appointment)
    if mine then
        info = info .. "   |cff40ff40" .. string.format(L["You: %s"], ANSWER_TEXT[mine]) .. "|r"
    end
    row.info:SetText(info)
    row.selected:SetShown(mine ~= nil and mine ~= "N")   -- gold: you're coming

    for answer, button in pairs(row.answerButtons) do
        button:SetShown(me ~= nil)
        if answer == mine then
            button:LockHighlight()     -- your answer stays lit
        else
            button:UnlockHighlight()
        end
    end
    row.cancel:SetShown(ns.IsYours(appointment.organizer))
    row.cancel:SetText(confirming == Key(appointment) and L["Really cancel?"] or L["Cancel"])
end

---------------------------------------------------------------------------
-- Filling it in
---------------------------------------------------------------------------

-- The title, and the text above the list.
local function Texts(name, count)
    if not name then
        if count == 0 then
            return L["What's planned"], L["Nothing planned yet. To plan a dungeon run or a meetup, click your name on the left."]
        end
        return L["What's planned"], L["Answer with the buttons under an appointment; click your answer again to take it back. To plan one, click your name on the left."]
    end
    local short = UI.ShortName(name)
    local titleText = name == ns.OwnPlayerKey() and L["Your appointments"] or string.format(L["%s's appointments"], short)
    if ns.IsYours(name) then
        return titleText, L["Plan a dungeon run or a meetup: pick the day and time, then a dungeon or a title of your own. Guild members with IPforEVER see it. Below: what you planned, and what you're coming to."]
    end
    if count == 0 then
        return titleText, string.format(L["%s hasn't planned anything, and isn't coming to anything yet."], short)
    end
    return titleText, string.format(L["What %s planned, and what they're coming to."], short)
end

-- UI.lua calls this whenever the window redraws while this tab is open.
function page:Refresh()
    local name = UI.selectedName
    local yours = name ~= nil and ns.IsYours(name)
    local list = Appointments.Upcoming(ns.db.players, GetServerTime(), name)

    local titleText, noteText = Texts(name, #list)
    title:SetText(titleText)
    note:SetText(noteText)

    -- Under the note: the form to plan (your own pages), then the list.
    local top = NOTE_Y - note:GetStringHeight() - 8
    planner:SetShown(yours)
    if yours then
        planner:ClearAllPoints()
        planner:SetPoint("TOPLEFT", RIGHT_X, top)
        RefreshForm()
        top = top - FORM_H - 4
    else
        titleBox:ClearFocus()
    end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", RIGHT_X, top)
    scroll:SetSize(LIST_W, WINDOW_H + top - 16)

    local y = 0
    for i, appointment in ipairs(list) do
        local row = GetRow(i)
        FillRow(row, appointment)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetHeight(ROW_H)
        row:Show()
        y = y + ROW_H
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    UI.SetContentHeight(scroll, content, y)
end
