-- TimesPage.lua
-- The window's right-hand side: who is free when, what they want to do, and
-- what's planned. Doing things together starts here.
--
-- At the top, the evenings (ns.BLOCKS: from 20:00), in two views. "Next 7 days" (the one it opens with):
-- today and the six days after it, with their dates. "Usual week": Monday to
-- Sunday, when you can mostly play. A click in the next 7 days counts for
-- that date only ("free tonight", "not this Thursday", Planner.ToggleDay);
-- everything else there comes from the usual week.
--
-- Your own page (or your alt's): click the evenings you can play, and below,
-- tick the dungeons you want to do. They're shared with the guild (Comm.lua).
-- Everyone else's come from their own IPforEVER: you can look at them, not
-- change them.
--
-- Everyone: the days count who is free when, and the line below suggests the
-- best evening. Click one to plan something then: who is free, what they
-- want to do together, and a form, set to that evening and the dungeon most
-- of them want (or a title of your own). Below: everything planned. Answer
-- with Tank, Healer, Damage, Maybe or No; click your answer again to take it
-- back. On your own appointment, "Cancel" takes it off (click twice).
--
-- Free times nobody changed for 30 days don't count for Everyone
-- (Planner.IsOld): that player may have stopped playing. Your own page then
-- asks if they're still right.
--
-- The rules are in Planner.lua and Appointments.lua; appointments in chat in
-- AppointmentsChat.lua.

local _, ns = ...
local Planner = ns.Planner
local Appointments = ns.Appointments
local Sharing = ns.Sharing
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local ROW_H, RIGHT_X, RIGHT_W, WINDOW_H = UI.ROW_H, UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local LABEL_W = 60                       -- the time labels left of the grid
local CELL_W, CELL_H, GAP = 56, 24, 2    -- one grid cell, and the space between cells
local GRID_TOP = UI.PAGE_TOP             -- top of the day names
local INFO_Y = GRID_TOP - 16 - #ns.BLOCKS * (CELL_H + GAP) - 6
local LIST_W = RIGHT_W - 26              -- leaves room for the scroll bar
local APPOINTMENT_H = 66                 -- an appointment: two lines, then the answer buttons
local FORM_H = 56                        -- the two lines to plan one
local TITLE_H = 18                       -- the line above a list
local NAME_W = 300                       -- a dungeon's name; its level range sits next to it
local ARROW_W, BUTTON_H = 24, 22
local ANSWER_W = 66
local STEP = 30                                                -- the form's minutes go in steps of 30
local LAST_DAY = math.floor(Appointments.AHEAD / 86400) - 1   -- 13: plan within two weeks

local page = UI.CreatePage()

---------------------------------------------------------------------------
-- What the page shows right now
---------------------------------------------------------------------------

-- Which view of the days: false for the next 7 days, true for the usual week.
local showWeek = false

-- In the Everyone view: true while the form to plan something is open.
-- What it plans: days from today, minutes after midnight, and the dungeon
-- (its place in ns.GetDungeons(); 0: a title of your own instead).
local planning = false
local form = { daysAhead = 1, minutes = 19 * 60, dungeonIndex = 0 }

-- The appointment whose "Cancel" was clicked once: "Anna:1796050800". A second click cancels it.
local confirming = nil

-- Clicking a player closes the form, and forgets a first "Cancel" click.
function page:OnSelectPlayer()
    planning = false
    confirming = nil
end

-- The next 7 days, as Planner.NextDays gives them. Worked out again at every
-- redraw, so after midnight "today" moves on.
local function NextDays()
    return Planner.NextDays(GetServerTime(), #ns.DAYS, date, time)
end

-- A date from NextDays: "Thu 18.12.", or "Thu 18." when short (the column heads).
local function DateText(day, short)
    if short then
        return string.format("%s %d.", ns.DAYS[day.weekday], day.day)
    end
    return string.format("%s %d.%d.", ns.DAYS[day.weekday], day.day, day.month)
end

-- The hour a time block starts, by its id.
local function BlockHour(blockID)
    for _, block in ipairs(ns.BLOCKS) do
        if block.id == blockID then
            return block.hour
        end
    end
    return 18
end

-- True when the page shows one of your characters: only then can you change it.
local function ShowsYours()
    return UI.selectedName ~= nil and ns.IsYours(UI.selectedName)
end

-- The person a character belongs to: its main (Planner.MainOf). Evenings
-- belong to the person, so an alt's page shows and changes its main's.
local function PersonOf(name)
    return Planner.MainOf(ns.db.players, name)
end

-- True when someone in "coming" (Planner.PlannedOn) is one of that person's characters.
local function PersonComes(coming, person)
    for name in pairs(coming) do
        if PersonOf(name) == person then
            return true
        end
    end
    return false
end

-- The start the form shows.
local function FormStart()
    return Appointments.At(GetServerTime(), form.daysAhead, math.floor(form.minutes / 60), form.minutes % 60, date, time)
end

-- The date (like NextDays has it) and time block of "start". The block is
-- nil before the first one of the day, like in the morning.
local function DayAndBlock(start)
    local clock = date("*t", start)
    return Planner.DayAt(start, GetServerTime(), date, time), Planner.BlockAt(clock.hour, clock.min, ns.BLOCKS)
end

-- The appointments coming up, by date and time block, and who comes to them
-- (Planner.PlannedOn).
local function Planned()
    return Planner.PlannedOn(Appointments.Upcoming(ns.db.players, GetServerTime()), ns.BLOCKS, date)
end

-- Who in the guild is free at "start", on that date: the exceptions for that
-- date count, else the usual week; and whoever comes to an appointment then.
local function FreeAt(start)
    local day, blockID = DayAndBlock(start)
    if not blockID then
        return {}
    end
    return Planner.FreeOn(ns.db.players, day, blockID, GetServerTime(), Planned())
end

-- What the players "names" want to do, the most-wanted first, at their level:
-- "Ragefire Chasm (2), Wailing Caverns (1)" (the first three), and the
-- dungeon most of them want with how many want it, or nil.
local function WantText(names)
    local ranked = Planner.RankDungeons(ns.db.players, names, ns.GetDungeons(), GetServerTime())
    local parts = {}
    for i = 1, math.min(3, #ranked) do
        table.insert(parts, string.format("%s (%d)", ranked[i].dungeon.name, #ranked[i].names))
    end
    return table.concat(parts, ", "), ranked[1] and ranked[1].dungeon, ranked[1] and #ranked[1].names
end

-- At login (Comm.lua): your characters' free times in time blocks that are
-- gone (ns.BLOCKS changed) are dropped, and that's shared.
function ns.TidyTimes()
    for name in pairs(ns.YourCharacters()) do
        local player = ns.db.players[name]
        -- inGuild: an alt in another guild is left alone.
        if player and player.inGuild ~= false then
            local slots, days = Planner.DropOtherBlocks(player, ns.BLOCKS)
            if slots then
                ns.Entered(name, "T")
            end
            if days then
                ns.Entered(name, "D")
            end
        end
    end
end

---------------------------------------------------------------------------
-- Top: the days
---------------------------------------------------------------------------

-- The column heads: "Mon" ... "Sun", or "Today", "Fri 13." ... (filled in by RefreshGrid).
local dayLabels = {}
for day = 1, #ns.DAYS do
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOP", page, "TOPLEFT", RIGHT_X + LABEL_W + (day - 1) * (CELL_W + GAP) + CELL_W / 2, GRID_TOP)
    dayLabels[day] = text
end

-- Top right, in the header's line: switches between the two views. It names
-- the view you get with a click.
local VIEW_W = 120
local viewButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
viewButton:SetSize(VIEW_W, 22)
viewButton:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT_X + RIGHT_W, -28)
viewButton:SetScript("OnClick", function()
    showWeek = not showWeek
    ns.RefreshWindow()
end)

-- Who in the guild is free in that column ("day") and time block, in the view that's open.
local function FreeThen(day, blockID)
    if showWeek then
        return Planner.FreePlayers(ns.db.players, day, blockID, GetServerTime())
    end
    return Planner.FreeOn(ns.db.players, NextDays()[day], blockID, GetServerTime(), Planned())
end

-- What's planned in that cell, in the next 7 days: { appointments, coming }, or nil.
local function PlannedIn(cell, planned)
    if showWeek then
        return nil   -- the usual week has no dates
    end
    return (planned or Planned())[NextDays()[cell.day].key .. ":" .. cell.blockID]
end

-- "Thu from 20:00" in the usual week, "Thu 18.12. from 20:00" in the next 7 days.
local function CellText(cell)
    if showWeek then
        return ns.DAYS[cell.day] .. " " .. ns.BlockLabel(cell.blockID)
    end
    return DateText(NextDays()[cell.day]) .. " " .. ns.BlockLabel(cell.blockID)
end

-- Is this cell the time being planned? In the usual week: the same weekday.
local function IsPicked(cell)
    if not planning then
        return false
    end
    local day, blockID = DayAndBlock(FormStart())
    if cell.blockID ~= blockID then
        return false
    elseif showWeek then
        return cell.day == day.weekday
    end
    return cell.day == day.offset + 1
end

-- The color of a cell in the Everyone view. 5 players make a dungeon group.
local function CountColor(count)
    if count >= 5 then
        return 0.1, 0.6, 0.1       -- a full group: green
    elseif count >= 3 then
        return 0.65, 0.55, 0.05    -- nearly: yellow
    elseif count >= 1 then
        return 0.6, 0.2, 0.1       -- a few: red
    end
    return 0.12, 0.12, 0.12        -- nobody: dark
end

-- Opens the form, set to the time of that cell: its date in the next 7 days,
-- or the next such weekday in the usual week. The dungeon: the one the
-- players free then need most, if any.
local function PlanFrom(cell)
    local now = GetServerTime()
    local hour = BlockHour(cell.blockID)
    local start
    if showWeek then
        start = Appointments.NextStart(now, cell.day, hour, date, time)
    else
        start = Appointments.At(now, NextDays()[cell.day].offset, hour, 0, date, time)
        if start <= now then
            -- Today, and that time has begun: the next half hour instead.
            local clock = date("*t", now)
            local minutes = math.floor((clock.hour * 60 + clock.min) / STEP + 1) * STEP
            start = Appointments.At(now, 0, math.floor(minutes / 60), minutes % 60, date, time)
        end
    end
    local clock = date("*t", start)
    form.daysAhead = Planner.DayAt(start, now, date, time).offset
    form.minutes = clock.hour * 60 + clock.min
    form.dungeonIndex = 0
    local _, best = WantText(FreeAt(start))
    for i, dungeon in ipairs(ns.GetDungeons()) do
        if best and dungeon.id == best.id then
            form.dungeonIndex = i
        end
    end
    planning = true
end

-- Clicking a cell: for you, free <-> not free (in the next 7 days: on that
-- date only). In the Everyone view: plan something then (click it again to close).
local function OnCellClick(cell)
    if UI.selectedName then
        if not ShowsYours() then
            return   -- someone else's: only they can change it
        end
        -- The person's evenings: on an alt's page, its main's.
        local person = PersonOf(UI.selectedName)
        local player = ns.db.players[person]
        if showWeek then
            Planner.ToggleSlot(player, cell.day, cell.blockID)
            ns.Entered(person, "T")   -- shared with the guild (Comm.lua)
        else
            -- That date only. First away with dates that are over: the message stays short.
            local days = NextDays()
            Planner.KeepDays(player, days, GetServerTime())
            Planner.ToggleDay(player, days[cell.day], cell.blockID)
            ns.Entered(person, "D")
        end
    elseif IsPicked(cell) then
        planning = false
    else
        PlanFrom(cell)
    end
    ns.RefreshWindow()
end

-- In the Everyone view, hovering a cell lists what's planned then, and who is free.
local function ShowCellTooltip(cell)
    if UI.selectedName then
        return
    end
    local names = FreeThen(cell.day, cell.blockID)
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:SetText(CellText(cell))
    local planned = PlannedIn(cell)
    for _, appointment in ipairs(planned and planned.appointments or {}) do
        GameTooltip:AddLine(ns.ClockText(appointment.start) .. " " .. ns.WhatText(appointment) .. ", "
            .. string.format(L["planned by %s"], UI.ShortName(appointment.organizer)), 1, 0.82, 0)
    end
    if #names == 0 then
        GameTooltip:AddLine(L["Nobody is free."], 1, 1, 1)
    else
        for _, name in ipairs(names) do
            GameTooltip:AddLine(UI.PlayerText(name))
        end
    end
    GameTooltip:Show()
end

local cells = {}
for blockIndex, block in ipairs(ns.BLOCKS) do
    local top = GRID_TOP - 16 - (blockIndex - 1) * (CELL_H + GAP)

    local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", page, "TOPLEFT", RIGHT_X, top - CELL_H / 2)
    label:SetText(block.label)

    for day = 1, #ns.DAYS do
        local cell = CreateFrame("Button", nil, page)
        cell:SetSize(CELL_W, CELL_H)
        cell:SetPoint("TOPLEFT", RIGHT_X + LABEL_W + (day - 1) * (CELL_W + GAP), top)
        cell.day, cell.blockID = day, block.id   -- day: the column

        cell.border = cell:CreateTexture(nil, "BACKGROUND")   -- gold frame around the time being planned
        cell.border:SetAllPoints()
        cell.border:SetColorTexture(1, 0.82, 0, 1)
        cell.border:Hide()

        cell.fill = cell:CreateTexture(nil, "BORDER")         -- the cell's color
        cell.fill:SetPoint("TOPLEFT", 2, -2)
        cell.fill:SetPoint("BOTTOMRIGHT", -2, 2)

        cell.planned = cell:CreateTexture(nil, "ARTWORK")     -- gold strip: something is planned that evening
        cell.planned:SetPoint("BOTTOMLEFT", 2, 2)
        cell.planned:SetPoint("BOTTOMRIGHT", -2, 2)
        cell.planned:SetHeight(3)
        cell.planned:SetColorTexture(1, 0.82, 0, 1)
        cell.planned:Hide()

        local highlight = cell:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(cell.fill)
        highlight:SetColorTexture(1, 1, 1, 0.15)

        cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        cell.text:SetPoint("CENTER")

        cell:SetScript("OnClick", OnCellClick)
        cell:SetScript("OnEnter", ShowCellTooltip)
        cell:SetScript("OnLeave", UI.HideTooltip)
        table.insert(cells, cell)
    end
end

-- One or two lines under the days: what to do, or who is free.
local info = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
info:SetPoint("TOPLEFT", RIGHT_X, INFO_Y)
info:SetWidth(RIGHT_W)
info:SetJustifyH("LEFT")
info:SetMaxLines(2)   -- a long list of names ends in "..."; hover the time to see them all

-- Everyone, while planning: what the players free then want to do together.
local together = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
together:SetWidth(RIGHT_W)
together:SetJustifyH("LEFT")
together:SetMaxLines(2)

-- On your own page, when your times and dungeons got old: one click says
-- they're still right. They get a new time, count again, and are shared.
local STILL_RIGHT_W = 110
local stillRight = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
stillRight:SetSize(STILL_RIGHT_W, 22)
stillRight:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT_X + RIGHT_W, INFO_Y + 2)
stillRight:SetText(L["Still right"])
stillRight:Hide()
stillRight:SetScript("OnClick", function()
    local name = UI.selectedName
    if not (name and ns.IsYours(name)) then
        return
    end
    local player, person = ns.db.players[name], PersonOf(name)
    -- Only what you entered: an empty list has nothing to keep counting.
    -- The evenings are the person's (on an alt's page: its main's).
    if next(ns.db.players[person].slots) ~= nil then
        ns.Entered(person, "T")
    end
    if next(player.needs) ~= nil then
        ns.Entered(name, "N")
    end
    ns.RefreshWindow()
end)

---------------------------------------------------------------------------
-- The form to plan something (Everyone, after clicking a time):
--   When: [<] Tomorrow [>]  [<] 19:00 [>]
--   What: [<] Deadmines [>]  (or a title of your own)  [Plan]
-- It plans for the character you're playing: each player plans their own.
---------------------------------------------------------------------------

local planner = CreateFrame("Frame", nil, page)
planner:SetSize(LIST_W, FORM_H)
planner:Hide()

local function Label(text, y)
    local label = planner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 4, y - 5)
    label:SetText(text)
    return label
end

-- The arrows go round: after the last choice comes the first again. The
-- days above follow: the time being planned has a gold frame.
local function Step(button)
    form[button.field] = (form[button.field] + button.by) % button.count()
    ns.RefreshWindow()
end

-- An arrow that changes one of the form's fields by "by"; count(): how many choices there are.
local function ArrowButton(text, x, y, field, by, count)
    local button = CreateFrame("Button", nil, planner, "UIPanelButtonTemplate")
    button:SetSize(ARROW_W, BUTTON_H)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text)
    button.field, button.by, button.count = field, by, count
    button:SetScript("OnClick", Step)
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

-- Named: InputBoxTemplate wants a name in some game versions, and the tests find it by it.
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

local function RefreshForm()
    dayText:SetText(ns.DayText(FormStart()))
    clockText:SetText(ns.ClockText(FormStart()))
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

local function Days() return LAST_DAY + 1 end
local function Minutes() return 24 * 60 end
local function Dungeons() return #ns.GetDungeons() + 1 end   -- and "a title of your own"
ArrowButton("<", 50, 0, "daysAhead", -1, Days)
ArrowButton(">", 184, 0, "daysAhead", 1, Days)
ArrowButton("<", 214, 0, "minutes", -STEP, Minutes)
ArrowButton(">", 294, 0, "minutes", STEP, Minutes)
ArrowButton("<", 50, -28, "dungeonIndex", -1, Dungeons)
ArrowButton(">", 224, -28, "dungeonIndex", 1, Dungeons)

local WHY_NOT = {
    empty = L["Pick a dungeon with the arrows, or type a title."],
    past = L["That time is over already. Pick a later one."],
    far = L["You can plan up to two weeks ahead."],
    taken = L["You have an appointment at that time already."],
}

-- Plans what the form shows, for the character you're playing.
local function Plan()
    local me = ns.OwnPlayerKey()
    if not me then
        return
    end
    local dungeon = ns.GetDungeons()[form.dungeonIndex]
    local what = dungeon and { dungeon = dungeon.id } or { title = titleBox:GetText() }
    local result = Appointments.Plan(ns.db.players[me], FormStart(), what, GetServerTime())
    if result == "full" then
        ns.Say(string.format(L["You have %d appointments planned already. Cancel one first."], Appointments.MAX_PLANNED))
        return
    elseif result ~= "added" then
        ns.Say(WHY_NOT[result])
        return
    end
    ns.Entered(me, "A")   -- shared with the guild (Comm.lua)
    titleBox:SetText("")
    titleBox:ClearFocus()
    planning = false      -- done: it's in the list below now
    ns.RefreshWindow()
end
planButton:SetScript("OnClick", Plan)
titleBox:SetScript("OnEnterPressed", Plan)

---------------------------------------------------------------------------
-- Below: the appointments, one row each
---------------------------------------------------------------------------

local listTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
listTitle:SetWidth(RIGHT_W)
listTitle:SetJustifyH("LEFT")
listTitle:SetWordWrap(false)

local scroll, content = UI.CreateScrollArea(page, RIGHT_X, INFO_Y, LIST_W, 100)

local listEmpty = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
listEmpty:SetPoint("TOPLEFT", 4, -4)
listEmpty:SetWidth(LIST_W - 8)
listEmpty:SetJustifyH("LEFT")

local function Key(appointment)
    return appointment.organizer .. ":" .. appointment.start
end

-- Hovering an appointment lists who gave which answer.
local function ShowRowTooltip(row)
    local appointment = row.appointment
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.WhenText(appointment.start) .. "  " .. ns.WhatText(appointment))
    for _, answer in ipairs(Appointments.ANSWERS) do
        local names = appointment.answers[answer]
        local who = #names > 0 and UI.NamesText(names) or "-"
        GameTooltip:AddLine(string.format(L["%s: %s"], ns.ANSWER_TEXT[answer], who), 1, 1, 1)
    end
    GameTooltip:Show()
end

local function ShowAnswerTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Click your answer again to take it back."], 1, 1, 1)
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
            button:SetText(ns.ANSWER_TEXT[answer])
            button.answer, button.row = answer, row
            button:SetScript("OnClick", OnAnswerClick)
            button:SetScript("OnEnter", ShowAnswerTooltip)
            button:SetScript("OnLeave", UI.HideTooltip)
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

    row.name:SetText("|cffffd100" .. ns.WhenText(appointment.start) .. "|r  " .. ns.WhatText(appointment)
        .. "  |cff999999" .. string.format(L["planned by %s"], UI.PlayerText(appointment.organizer)) .. "|r")
    local text = ns.CountText(appointment)
    if mine then
        text = text .. "   |cff40ff40" .. string.format(L["You: %s"], ns.ANSWER_TEXT[mine]) .. "|r"
    end
    row.info:SetText(text)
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
-- Below, on a player's page: the dungeons they want to do
---------------------------------------------------------------------------

local NO_DUNGEONS_TEXT = L["The Group Finder hasn't listed any dungeons yet. Close this window and open it again in a moment."]

local wantScroll, wantContent = UI.CreateScrollArea(page, RIGHT_X, INFO_Y, LIST_W, 100)

local wantEmpty = wantContent:CreateFontString(nil, "OVERLAY", "GameFontDisable")
wantEmpty:SetPoint("TOPLEFT", 4, -4)
wantEmpty:SetWidth(LIST_W - 8)
wantEmpty:SetJustifyH("LEFT")

local dungeonRows = {}

-- A dungeon row: a box to tick (yours only), the name, the level range.
-- The whole row is the button, so you can click anywhere on it.
local function GetDungeonRow(index)
    if not dungeonRows[index] then
        local row = UI.CreateRow(wantContent, LIST_W, index)

        -- A checkbox, drawn with Blizzard's own checkbox pictures.
        row.box = row:CreateTexture(nil, "ARTWORK")
        row.box:SetSize(ROW_H, ROW_H)
        row.box:SetPoint("TOPLEFT", 0, 0)
        row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        row.check = row:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(ROW_H, ROW_H)
        row.check:SetPoint("TOPLEFT", 0, 0)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 28, 0)
        row.name:SetSize(NAME_W, ROW_H)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        row.range = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.range:SetPoint("TOPLEFT", 28 + NAME_W + 6, 0)
        row.range:SetSize(LIST_W - (28 + NAME_W + 10), ROW_H)
        row.range:SetJustifyH("LEFT")

        row:SetScript("OnClick", function(self)
            if ShowsYours() and self.dungeonID then
                Planner.ToggleNeed(ns.db.players[UI.selectedName], self.dungeonID)
                ns.Entered(UI.selectedName, "N")   -- shared with the guild (Comm.lua)
                ns.RefreshWindow()
            end
        end)
        dungeonRows[index] = row
    end
    return dungeonRows[index]
end

-- The title above the list, the list, and what it says when it's empty.
-- Yours: the dungeons at your level or within 2 levels, and the ones you
-- ticked before (to untick them). Someone else's: only the ones they ticked.
local function RefreshWants(top)
    local name = UI.selectedName
    local player = ns.db.players[name]
    local short = UI.ShortName(name)
    local yours = ShowsYours()
    local dungeons = ns.GetDungeons()
    local list, emptyText = {}, nil
    for _, dungeon in ipairs(dungeons) do
        local wants = Planner.Needs(player, dungeon.id)
        if wants or (yours and Planner.LevelSoon(player.level, dungeon)) then
            table.insert(list, dungeon)
        end
    end
    if yours then
        listTitle:SetText(string.format(L["What %s wants to do (click to tick)"], short))
        if #dungeons == 0 then
            emptyText = NO_DUNGEONS_TEXT
        end
    else
        listTitle:SetText(string.format(L["What %s wants to do"], short))
        if not player.needsTime then
            emptyText = string.format(L["%s hasn't shared any dungeons yet. Each player enters their own, in their own IPforEVER."], short)
        elseif #list == 0 then
            emptyText = string.format(L["%s has no dungeons ticked."], short)
        end
    end
    listTitle:ClearAllPoints()
    listTitle:SetPoint("TOPLEFT", RIGHT_X, top)
    top = top - TITLE_H
    wantScroll:ClearAllPoints()
    wantScroll:SetPoint("TOPLEFT", RIGHT_X, top)
    wantScroll:SetSize(LIST_W, WINDOW_H + top - 16)

    for i, dungeon in ipairs(list) do
        local row = GetDungeonRow(i)
        row:Show()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:EnableMouse(yours)   -- yours are clickable: ticks and unticks
        row.dungeonID = dungeon.id
        row.box:SetShown(yours)  -- no empty boxes on someone else's list: it can't be clicked
        row.check:SetShown(Planner.Needs(player, dungeon.id))
        row.name:SetText(dungeon.name)
        if Planner.LevelFits(player.level, dungeon) then
            row.name:SetTextColor(1, 1, 1)
        else
            row.name:SetTextColor(0.5, 0.5, 0.5)   -- grey: not their level any more
        end
        row.range:SetText(Planner.LevelRangeText(dungeon))
    end
    for i = #list + 1, #dungeonRows do
        dungeonRows[i]:Hide()
    end
    wantEmpty:SetText(emptyText or "")
    wantEmpty:SetShown(emptyText ~= nil)
    UI.SetContentHeight(wantScroll, wantContent, #list * ROW_H)
end

---------------------------------------------------------------------------
-- Filling it in
---------------------------------------------------------------------------

-- A player's cell in the next 7 days: their exception for that date if
-- there is one, else their usual week ("usually").
local function ShowDayCell(cell, player, day, now)
    local exception = Planner.DayException(player, day, cell.blockID, now)
    if exception == true then
        cell.fill:SetColorTexture(0.1, 0.6, 0.1, 0.9)
        cell.text:SetText(L["free"])
    elseif exception == false then
        cell.fill:SetColorTexture(0.12, 0.12, 0.12, 0.9)
        cell.text:SetText("|cff999999" .. L["not"] .. "|r")
    elseif Planner.IsFree(player, day.weekday, cell.blockID) then
        cell.fill:SetColorTexture(0.1, 0.3, 0.1, 0.9)
        cell.text:SetText("|cffb0d0b0" .. L["usually"] .. "|r")
    else
        cell.fill:SetColorTexture(0.12, 0.12, 0.12, 0.9)
        cell.text:SetText("")
    end
end

local function RefreshGrid()
    local now = GetServerTime()
    local days = NextDays()
    viewButton:SetText(showWeek and L["Next 7 days"] or L["Usual week"])
    for column, label in ipairs(dayLabels) do
        if showWeek then
            label:SetText(ns.DAYS[column])
        elseif column == 1 then
            label:SetText(L["Today"])
        else
            label:SetText(DateText(days[column], true))
        end
    end
    -- Someone else's days don't take the mouse: no highlight, nothing to click.
    local clickable = UI.selectedName == nil or ShowsYours()
    local planned = Planned()
    for _, cell in ipairs(cells) do
        cell:EnableMouse(clickable)
        -- The gold strip: on Everyone, any appointment then; on a player's
        -- page, one they plan or come to.
        local there = PlannedIn(cell, planned)
        local person = UI.selectedName and PersonOf(UI.selectedName)
        cell.planned:SetShown(there ~= nil and (person == nil or PersonComes(there.coming, person)))
        if person then
            local player = ns.db.players[person]   -- the person's evenings: on an alt's page, its main's
            if not showWeek then
                ShowDayCell(cell, player, days[cell.day], now)
            elseif Planner.IsFree(player, cell.day, cell.blockID) then
                cell.fill:SetColorTexture(0.1, 0.6, 0.1, 0.9)
                cell.text:SetText(L["free"])
            else
                cell.fill:SetColorTexture(0.12, 0.12, 0.12, 0.9)
                cell.text:SetText("")
            end
            cell.border:Hide()
        else
            local count = #FreeThen(cell.day, cell.blockID)
            local r, g, b = CountColor(count)
            cell.fill:SetColorTexture(r, g, b, 0.9)
            cell.text:SetText(count > 0 and tostring(count) or "")
            cell.border:SetShown(IsPicked(cell))
        end
    end
end

-- What the line under the days says for one player: how to fill in yours,
-- or where someone else's came from.
-- True when your evenings (kept on your main) or this character's dungeons got old.
local function NeedsReview(name, now)
    return Planner.NeedsReview(ns.db.players[name], now) or Planner.NeedsReview(ns.db.players[PersonOf(name)], now)
end

local function PlayerInfoText(name)
    local player = ns.db.players[name]
    local person = ns.db.players[PersonOf(name)]
    local now = GetServerTime()
    if ns.IsYours(name) then
        if NeedsReview(name, now) then
            return L["Your evenings and dungeons are over 30 days old and don't count for Everyone. Still right?"]
        elseif not showWeek then
            return L["Click an evening to say you're free (or not) on that date only. 'usually': from your usual week."]
        end
        return L["Click the evenings you can usually play. Guild members with IPforEVER see them."]
    end
    local shared = math.max(person.slotsTime or 0, person.daysTime or 0, player.needsTime or 0)
    if shared > 0 then
        -- Shared by their own addon: how long ago they last changed it.
        local age = Sharing.AgeText(now - shared, L)
        if Planner.IsOld(shared, now) then
            return "|cff999999" .. string.format(L["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."],
                UI.ShortName(name), age) .. "|r"
        end
        return "|cff80c0ff" .. string.format(L["Shared by %s's own IPforEVER, %s."], UI.ShortName(name), age) .. "|r"
    end
    return string.format(L["%s hasn't shared any evenings yet. Each player enters their own, in their own IPforEVER."],
        UI.ShortName(name))
end

local function RefreshInfo()
    local now = GetServerTime()
    -- The "Still right" button, only on your own page when your entries got old.
    local review = ShowsYours() and NeedsReview(UI.selectedName, now)
    stillRight:SetShown(review)
    info:SetWidth(review and RIGHT_W - STILL_RIGHT_W - 8 or RIGHT_W)
    if UI.selectedName then
        info:SetText(PlayerInfoText(UI.selectedName))
    elseif planning then
        local start = FormStart()
        local names = FreeAt(start)
        if #names == 0 then
            info:SetText(string.format(L["%s: nobody is free."], ns.WhenText(start)))
        else
            info:SetText(string.format(L["%s, %d free: %s"], ns.WhenText(start), #names, UI.NamesText(names)))
        end
    else
        local best, bestWhen
        if showWeek then
            best = Planner.BestSlots(ns.db.players, #ns.DAYS, ns.BLOCKS, now)[1]
            bestWhen = best and ns.DAYS[best.day] .. " " .. ns.BlockLabel(best.blockID)
        else
            best = Planner.BestDays(ns.db.players, NextDays(), ns.BLOCKS, now, Planned())[1]
            bestWhen = best and DateText(best.day) .. " " .. ns.BlockLabel(best.blockID)
        end
        local _, dungeon, wanting = WantText(best and best.names or {})
        if dungeon then
            info:SetText(string.format(L["Best evening so far: %s, %d free; %d of them want %s. Click an evening to plan it."],
                bestWhen, #best.names, wanting, dungeon.name))
        elseif best then
            info:SetText(string.format(L["Best evening so far: %s, %d free. Click an evening to plan it."], bestWhen, #best.names))
        elseif Planner.BestSlots(ns.db.players, #ns.DAYS, ns.BLOCKS)[1] then
            -- There are times, but all of them are old.
            info:SetText(L["Nobody has entered evenings in the last 30 days. Click your name on the left to enter yours."])
        else
            info:SetText(L["Nobody has shared evenings yet. Click your name on the left to enter yours."])
        end
    end
end

-- Everyone: the appointments, soonest first.
local function RefreshList(top)
    local list = Appointments.Upcoming(ns.db.players, GetServerTime())
    listTitle:ClearAllPoints()
    listTitle:SetPoint("TOPLEFT", RIGHT_X, top)
    listTitle:SetText(L["What's planned"])
    top = top - TITLE_H

    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", RIGHT_X, top)
    scroll:SetSize(LIST_W, WINDOW_H + top - 16)

    local y = 0
    for i, appointment in ipairs(list) do
        local row = GetRow(i)
        FillRow(row, appointment)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetHeight(APPOINTMENT_H)
        row:Show()
        y = y + APPOINTMENT_H
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    listEmpty:SetText(L["Nothing planned yet. Click an evening above to plan a dungeon run or a meetup."])
    listEmpty:SetShown(#list == 0)
    UI.SetContentHeight(scroll, content, y)
end

-- UI.lua calls this whenever the window redraws.
function page:Refresh()
    planning = planning and UI.selectedName == nil
    RefreshGrid()
    RefreshInfo()
    local top = INFO_Y - math.max(info:GetStringHeight(), 14) - 8
    -- A player's page: what they want to do. The appointments are on Everyone.
    local onPlayer = UI.selectedName ~= nil
    wantScroll:SetShown(onPlayer)
    scroll:SetShown(not onPlayer)
    if onPlayer then
        together:Hide()
        planner:Hide()
        titleBox:ClearFocus()
        RefreshWants(top)
        return
    end
    -- Everyone, while planning: what the players free then want to do, and the form.
    local wanted = planning and WantText(FreeAt(FormStart())) or ""
    together:SetShown(wanted ~= "")
    if wanted ~= "" then
        together:ClearAllPoints()
        together:SetPoint("TOPLEFT", RIGHT_X, top + 4)
        together:SetText(string.format(L["They want to do: %s"], wanted))
        top = top - math.max(together:GetStringHeight(), 12) - 4
    end
    planner:SetShown(planning)
    if planning then
        planner:ClearAllPoints()
        planner:SetPoint("TOPLEFT", RIGHT_X, top)
        RefreshForm()
        top = top - FORM_H
    else
        titleBox:ClearFocus()
    end
    RefreshList(top)
end
