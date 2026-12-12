-- DungeonsTab.lua
-- The Dungeons tab: the week at the top, the dungeons below.
--
-- For you (and your other characters): click the times you can usually play,
-- and tick the dungeons you still need. They're shared with the guild
-- (Comm.lua). Everyone else's come from their own IPforEVER: you can look at
-- them (their week, and only the dungeons they still need), not change them.
-- For Everyone: the week counts who is free when; click a time to see who is
-- free then and what they still need. Free times and dungeons nobody changed
-- for 30 days don't count there (Planner.IsOld): that player may have stopped
-- playing. Your own page then asks if they're still right.

local _, ns = ...
local Planner = ns.Planner
local Sharing = ns.Sharing
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local ROW_H, RIGHT_X, RIGHT_W, WINDOW_H = UI.ROW_H, UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local LABEL_W = 50                       -- the time labels left of the grid
local CELL_W, CELL_H, GAP = 56, 24, 2    -- one grid cell, and the space between cells
local GRID_TOP = UI.PAGE_TOP             -- top of the day names
local INFO_Y = GRID_TOP - 16 - #ns.BLOCKS * (CELL_H + GAP) - 8
local DUNGEON_TITLE_Y = INFO_Y - 34
local DUNGEON_Y = DUNGEON_TITLE_Y - 18
local DUNGEON_W = RIGHT_W - 26           -- leaves room for the scroll bar

local NO_DUNGEONS_TEXT = L["The Group Finder hasn't listed any dungeons yet. Close this window and open it again in a moment."]

local page = UI.CreatePage(L["Dungeons"])

-- In the Everyone view, a clicked time: { day = 4, blockID = "evening" }.
local selectedSlot = nil

-- Clicking another player lets go of the picked time.
function page:OnSelectPlayer()
    selectedSlot = nil
end

-- "Thu 18-21".
local function SlotText(day, blockID)
    return ns.DAYS[day] .. " " .. ns.BlockLabel(blockID)
end

---------------------------------------------------------------------------
-- Top: the week
---------------------------------------------------------------------------

for day, dayName in ipairs(ns.DAYS) do
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOP", page, "TOPLEFT", RIGHT_X + LABEL_W + (day - 1) * (CELL_W + GAP) + CELL_W / 2, GRID_TOP)
    text:SetText(dayName)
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

-- True when the page shows one of your characters: only then can you change it.
local function ShowsYours()
    return UI.selectedName ~= nil and ns.IsYours(UI.selectedName)
end

-- Clicking a cell: for you, free <-> not free.
-- In the Everyone view: pick that time to plan it (click again to let go).
local function OnCellClick(cell)
    if UI.selectedName then
        if not ShowsYours() then
            return   -- someone else's week: only they can change it
        end
        Planner.ToggleSlot(ns.db.players[UI.selectedName], cell.day, cell.blockID)
        ns.Entered(UI.selectedName, "T")   -- shared with the guild (Comm.lua)
    elseif selectedSlot and selectedSlot.day == cell.day and selectedSlot.blockID == cell.blockID then
        selectedSlot = nil
    else
        selectedSlot = { day = cell.day, blockID = cell.blockID }
    end
    ns.RefreshWindow()
end

-- In the Everyone view, hovering a cell lists who is free then.
local function ShowCellTooltip(cell)
    if UI.selectedName then
        return
    end
    local names = Planner.FreePlayers(ns.db.players, cell.day, cell.blockID, GetServerTime())
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:SetText(SlotText(cell.day, cell.blockID))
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
        cell.day, cell.blockID = day, block.id

        cell.border = cell:CreateTexture(nil, "BACKGROUND")   -- gold frame around a picked time
        cell.border:SetAllPoints()
        cell.border:SetColorTexture(1, 0.82, 0, 1)
        cell.border:Hide()

        cell.fill = cell:CreateTexture(nil, "BORDER")         -- the cell's color
        cell.fill:SetPoint("TOPLEFT", 2, -2)
        cell.fill:SetPoint("BOTTOMRIGHT", -2, 2)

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

-- One or two lines under the grid: what to do, or who is free.
local info = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
info:SetPoint("TOPLEFT", RIGHT_X, INFO_Y)
info:SetWidth(RIGHT_W)
info:SetJustifyH("LEFT")
info:SetMaxLines(2)   -- a long list of names ends in "..."; hover the time to see them all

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
    local player = ns.db.players[name]
    -- Only what you entered: an empty list has nothing to keep counting.
    if next(player.slots) ~= nil then
        ns.Entered(name, "T")
    end
    if next(player.needs) ~= nil then
        ns.Entered(name, "N")
    end
    ns.RefreshWindow()
end)

---------------------------------------------------------------------------
-- Bottom: the dungeons
---------------------------------------------------------------------------

local dungeonTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
dungeonTitle:SetPoint("TOPLEFT", RIGHT_X, DUNGEON_TITLE_Y)
dungeonTitle:SetWidth(RIGHT_W)
dungeonTitle:SetJustifyH("LEFT")
dungeonTitle:SetWordWrap(false)

-- With a time picked in the Everyone view: plan an appointment then, for the
-- dungeon the players free then need most (AppointmentsTab.lua).
local PLAN_W = 120
local topDungeonID = nil   -- the first dungeon in the list, filled in by RefreshDungeons
local planButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
planButton:SetSize(PLAN_W, 20)
planButton:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT_X + RIGHT_W, DUNGEON_TITLE_Y + 3)
planButton:SetText(L["Plan this time"])
planButton:Hide()
planButton:SetScript("OnClick", function()
    if not selectedSlot then
        return
    end
    local hour = 18
    for _, block in ipairs(ns.BLOCKS) do
        if block.id == selectedSlot.blockID then
            hour = block.hour
        end
    end
    local start = ns.Appointments.NextStart(GetServerTime(), selectedSlot.day, hour, date, time)
    ns.StartPlanning(start, topDungeonID)
end)

local dungeonScroll, dungeonContent = UI.CreateScrollArea(page, RIGHT_X, DUNGEON_Y, DUNGEON_W, WINDOW_H + DUNGEON_Y - 16)

local dungeonEmpty = dungeonContent:CreateFontString(nil, "OVERLAY", "GameFontDisable")
dungeonEmpty:SetPoint("TOPLEFT", 4, -4)
dungeonEmpty:SetWidth(DUNGEON_W - 8)
dungeonEmpty:SetJustifyH("LEFT")

local dungeonRows = {}

local NAME_W = 230             -- the dungeon's name, when the level range sits next to it
local WIDE_W = DUNGEON_W - 32  -- a line that may use the rest of the row
local NAMES_TOP = ROW_H - 2    -- where the second line (who needs it) starts in a row

-- A dungeon row. Its first line is ROW_H high and sits at the top of the row,
-- so it stays in place when a row grows taller to fit a list of names.
local function GetDungeonRow(index)
    if not dungeonRows[index] then
        local row = UI.CreateRow(dungeonContent, DUNGEON_W, index)

        -- A checkbox, drawn with Blizzard's own checkbox pictures.
        -- The whole row is the button, so you can click anywhere on it.
        row.box = row:CreateTexture(nil, "ARTWORK")
        row.box:SetSize(ROW_H, ROW_H)
        row.box:SetPoint("TOPLEFT", 0, 0)
        row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        row.check = row:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(ROW_H, ROW_H)
        row.check:SetPoint("TOPLEFT", 0, 0)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

        -- Everyone view: how many players need this dungeon.
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.count:SetPoint("TOPLEFT", 0, 0)
        row.count:SetSize(22, ROW_H)
        row.count:SetJustifyH("RIGHT")

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 28, 0)
        row.name:SetSize(NAME_W, ROW_H)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        -- Player view: the dungeon's level range, in a column of its own.
        row.range = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.range:SetPoint("TOPLEFT", 28 + NAME_W + 6, 0)
        row.range:SetSize(DUNGEON_W - (28 + NAME_W + 10), ROW_H)
        row.range:SetJustifyH("LEFT")

        -- Everyone view: who needs it, on the line below the dungeon's name.
        -- A long list carries on onto the next line instead of being cut off.
        row.names = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.names:SetPoint("TOPLEFT", 28, -NAMES_TOP)
        row.names:SetWidth(WIDE_W)
        row.names:SetJustifyH("LEFT")
        row.names:SetWordWrap(true)

        row:SetScript("OnClick", function(self)
            if ShowsYours() and self.dungeonID then
                Planner.ToggleNeed(ns.db.players[UI.selectedName], self.dungeonID)
                ns.Entered(UI.selectedName, "N")
                ns.RefreshWindow()
            end
        end)

        dungeonRows[index] = row
    end
    return dungeonRows[index]
end

---------------------------------------------------------------------------
-- Filling it in
---------------------------------------------------------------------------

local function RefreshGrid()
    -- Someone else's week doesn't take the mouse: no highlight, nothing to click.
    local clickable = UI.selectedName == nil or ShowsYours()
    for _, cell in ipairs(cells) do
        cell:EnableMouse(clickable)
        if UI.selectedName then
            local player = ns.db.players[UI.selectedName]
            if Planner.IsFree(player, cell.day, cell.blockID) then
                cell.fill:SetColorTexture(0.1, 0.6, 0.1, 0.9)
                cell.text:SetText(L["free"])
            else
                cell.fill:SetColorTexture(0.12, 0.12, 0.12, 0.9)
                cell.text:SetText("")
            end
            cell.border:Hide()
        else
            local count = #Planner.FreePlayers(ns.db.players, cell.day, cell.blockID, GetServerTime())
            local r, g, b = CountColor(count)
            cell.fill:SetColorTexture(r, g, b, 0.9)
            cell.text:SetText(count > 0 and tostring(count) or "")
            cell.border:SetShown(selectedSlot ~= nil
                and selectedSlot.day == cell.day and selectedSlot.blockID == cell.blockID)
        end
    end
end

-- What the line under the grid says for one player: how to fill in your
-- week, or where someone else's came from.
local function PlayerInfoText(name)
    local player = ns.db.players[name]
    local now = GetServerTime()
    if ns.IsYours(name) then
        if Planner.NeedsReview(player, now) then
            return L["Your times and dungeons are over 30 days old and don't count for Everyone. Still right?"]
        end
        return L["Click the times you can usually play, and tick the dungeons you still need. Guild members with IPforEVER see them."]
    end
    local shared = math.max(player.slotsTime or 0, player.needsTime or 0)
    if shared > 0 then
        -- Shared by their own addon: how long ago they last changed it.
        local age = Sharing.AgeText(now - shared, L)
        if Planner.IsOld(shared, now) then
            return "|cff999999" .. string.format(L["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."],
                UI.ShortName(name), age) .. "|r"
        end
        return "|cff80c0ff" .. string.format(L["Shared by %s's own IPforEVER, %s."], UI.ShortName(name), age) .. "|r"
    end
    return string.format(L["%s hasn't shared any times or dungeons yet. Each player enters their own, in their own IPforEVER."],
        UI.ShortName(name))
end

local function RefreshInfo()
    local now = GetServerTime()
    -- The "Still right" button, only on your own page when your entries got old.
    local review = ShowsYours() and Planner.NeedsReview(ns.db.players[UI.selectedName], now)
    stillRight:SetShown(review)
    info:SetWidth(review and RIGHT_W - STILL_RIGHT_W - 8 or RIGHT_W)
    if UI.selectedName then
        info:SetText(PlayerInfoText(UI.selectedName))
    elseif selectedSlot then
        local when = SlotText(selectedSlot.day, selectedSlot.blockID)
        local names = Planner.FreePlayers(ns.db.players, selectedSlot.day, selectedSlot.blockID, now)
        if #names == 0 then
            info:SetText(string.format(L["%s: nobody is free."], when))
        else
            info:SetText(string.format(L["%s, %d free: %s"], when, #names, UI.NamesText(names)))
        end
    else
        local best = Planner.BestSlots(ns.db.players, #ns.DAYS, ns.BLOCKS, now)[1]
        if best then
            info:SetText(string.format(L["Best time so far: %s, %d free. Click a time to plan it."],
                SlotText(best.day, best.blockID), #best.names))
        elseif Planner.BestSlots(ns.db.players, #ns.DAYS, ns.BLOCKS)[1] then
            -- There are times, but all of them are old.
            info:SetText(L["Nobody has entered times in the last 30 days. Click your name on the left to enter yours."])
        else
            info:SetText(L["Nobody has shared times yet. Click your name on the left to enter yours."])
        end
    end
end

local function RefreshDungeons()
    local dungeons = ns.GetDungeons()
    local shown = 0
    local emptyText = nil

    -- Rows can have different heights, so each one goes right below the last.
    local y = 0
    local function Place(row, height)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetHeight(height)
        y = y + height
    end

    if UI.selectedName then
        local player = ns.db.players[UI.selectedName]
        local name = UI.ShortName(UI.selectedName)
        local yours = ShowsYours()
        local shared = player.slotsTime or player.needsTime
        local list = {}
        if yours then
            -- Yours: every dungeon, with a box to tick the ones you still need.
            dungeonTitle:SetText(string.format(L["Dungeons %s still needs (click to tick)"], name))
            list = dungeons
        elseif shared then
            -- Someone else's, as they shared it: only the dungeons they still need.
            dungeonTitle:SetText(string.format(L["Dungeons %s still needs"], name))
            for _, dungeon in ipairs(dungeons) do
                if Planner.Needs(player, dungeon.id) then
                    table.insert(list, dungeon)
                end
            end
        else
            dungeonTitle:SetText("")   -- nothing shared yet: the line above the list says so
        end
        for i, dungeon in ipairs(list) do
            local row = GetDungeonRow(i)
            row:Show()
            row:EnableMouse(yours)   -- yours are clickable: ticks and unticks
            row.dungeonID = dungeon.id
            row.box:SetShown(yours)  -- no empty boxes on someone else's list: it can't be clicked
            row.check:SetShown(Planner.Needs(player, dungeon.id))
            row.count:Hide()
            row.names:Hide()
            row.name:SetWidth(NAME_W)
            row.name:SetText(dungeon.name)
            if Planner.LevelFits(player.level, dungeon) then
                row.name:SetTextColor(1, 1, 1)
            else
                row.name:SetTextColor(0.5, 0.5, 0.5)   -- grey: not their level right now
            end
            row.range:SetText(Planner.LevelRangeText(dungeon))
            row.range:Show()
            Place(row, ROW_H)
        end
        shown = #list
        if #dungeons == 0 and (yours or shared) then
            emptyText = NO_DUNGEONS_TEXT
        elseif shown == 0 and shared then
            emptyText = string.format(L["%s has no dungeons ticked."], name)
        end
    else
        -- Everyone: the dungeons people still need, the most-needed first.
        -- With a time picked, only the players free then count.
        local names
        if selectedSlot then
            names = Planner.FreePlayers(ns.db.players, selectedSlot.day, selectedSlot.blockID, GetServerTime())
            dungeonTitle:SetText(string.format(L["What the players free on %s still need"],
                SlotText(selectedSlot.day, selectedSlot.blockID)))
        else
            names = Planner.SortedNames(ns.db.players)
            dungeonTitle:SetText(L["What everyone still needs"])
        end

        local ranked = Planner.RankDungeons(ns.db.players, names, dungeons, GetServerTime())
        topDungeonID = ranked[1] and ranked[1].dungeon.id
        for i, entry in ipairs(ranked) do
            local row = GetDungeonRow(i)
            row:Show()
            row:EnableMouse(false)   -- nothing to click here, so no highlight either
            row.dungeonID = nil
            row.box:Hide()
            row.check:Hide()
            row.range:Hide()
            row.count:SetText(tostring(#entry.names))
            row.count:Show()
            row.name:SetWidth(WIDE_W)
            row.name:SetText(entry.dungeon.name .. "  |cff999999" .. Planner.LevelRangeText(entry.dungeon) .. "|r")
            row.name:SetTextColor(1, 1, 1)
            row.names:SetText(UI.NamesText(entry.names))
            row.names:Show()
            -- Tall enough for the first line, all the names, and a little gap.
            Place(row, NAMES_TOP + math.max(row.names:GetStringHeight(), 12) + 6)
        end
        shown = #ranked
        if shown == 0 then
            if #dungeons == 0 then
                emptyText = NO_DUNGEONS_TEXT
            elseif selectedSlot then
                emptyText = L["The players free then have no dungeons ticked."]
            else
                emptyText = L["No dungeons ticked yet. Click your name on the left and tick the ones you still need."]
            end
        end
    end

    for i = shown + 1, #dungeonRows do
        dungeonRows[i]:Hide()
    end
    dungeonEmpty:SetText(emptyText or "")
    dungeonEmpty:SetShown(emptyText ~= nil)
    UI.SetContentHeight(dungeonScroll, dungeonContent, y)
end

-- UI.lua calls this whenever the window redraws while this tab is open.
function page:Refresh()
    RefreshGrid()
    RefreshInfo()
    RefreshDungeons()
    local canPlan = UI.selectedName == nil and selectedSlot ~= nil and ns.OwnPlayerKey() ~= nil
    planButton:SetShown(canPlan)
    dungeonTitle:SetWidth(canPlan and RIGHT_W - PLAN_W - 8 or RIGHT_W)
end
