-- DungeonsTab.lua
-- The Dungeons tab: which dungeons players still need.
--
-- For you (and your other characters): tick the dungeons you still need.
-- They're shared with the guild (Comm.lua). Everyone else's come from their
-- own IPforEVER: you can look at them (only the dungeons they still need),
-- not change them.
-- Everyone: the dungeons people still need, the most-needed first. A player
-- counts only while their level fits the dungeon, and not when they haven't
-- changed their dungeons for 30 days (Planner.IsOld). While something is
-- being planned on the Times & Appointments tab, only the players free then
-- count (ns.PickedTime).

local _, ns = ...
local Planner = ns.Planner
local Sharing = ns.Sharing
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local ROW_H, RIGHT_X, RIGHT_W, WINDOW_H = UI.ROW_H, UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local TITLE_Y = UI.PAGE_TOP              -- the list's title
local INFO_Y = TITLE_Y - 20              -- what to do, on a player's page
local DUNGEON_W = RIGHT_W - 26           -- leaves room for the scroll bar

local NO_DUNGEONS_TEXT = L["The Group Finder hasn't listed any dungeons yet. Close this window and open it again in a moment."]

local page = UI.CreatePage(L["Dungeons"])

-- True when the page shows one of your characters: only then can you change it.
local function ShowsYours()
    return UI.selectedName ~= nil and ns.IsYours(UI.selectedName)
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local dungeonTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
dungeonTitle:SetPoint("TOPLEFT", RIGHT_X, TITLE_Y)
dungeonTitle:SetWidth(RIGHT_W)
dungeonTitle:SetJustifyH("LEFT")
dungeonTitle:SetWordWrap(false)

-- One or two lines under the title, on a player's page: what to do, or where theirs came from.
local info = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
info:SetPoint("TOPLEFT", RIGHT_X, INFO_Y)
info:SetWidth(RIGHT_W)
info:SetJustifyH("LEFT")
info:SetMaxLines(2)

local dungeonScroll, dungeonContent = UI.CreateScrollArea(page, RIGHT_X, INFO_Y, DUNGEON_W, 100)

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
        local shared = player.needsTime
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
        local start, names = ns.PickedTime()
        if start then
            dungeonTitle:SetText(string.format(L["What the players free on %s still need"], ns.WhenText(start)))
        else
            names = Planner.SortedNames(ns.db.players)
            dungeonTitle:SetText(L["What everyone still needs"])
        end

        local ranked = Planner.RankDungeons(ns.db.players, names, dungeons, GetServerTime())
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
            elseif start then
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

-- The line under the title on a player's page: how to tick yours, or where
-- someone else's came from.
local function PlayerInfoText(name)
    local player = ns.db.players[name]
    if ns.IsYours(name) then
        return L["Tick the dungeons you still need. Guild members with IPforEVER see them."]
    end
    if player.needsTime then
        -- Shared by their own addon: how long ago they last changed it.
        local now = GetServerTime()
        local age = Sharing.AgeText(now - player.needsTime, L)
        if Planner.IsOld(player.needsTime, now) then
            return "|cff999999" .. string.format(L["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."],
                UI.ShortName(name), age) .. "|r"
        end
        return "|cff80c0ff" .. string.format(L["Shared by %s's own IPforEVER, %s."], UI.ShortName(name), age) .. "|r"
    end
    return string.format(L["%s hasn't shared any dungeons yet. Each player enters their own, in their own IPforEVER."],
        UI.ShortName(name))
end

-- UI.lua calls this whenever the window redraws while this tab is open.
function page:Refresh()
    -- On a player's page, the line under the title; the list goes below it.
    local top = TITLE_Y - 22
    if UI.selectedName then
        info:SetText(PlayerInfoText(UI.selectedName))
        info:Show()
        top = INFO_Y - math.max(info:GetStringHeight(), 14) - 8
    else
        info:Hide()
    end
    dungeonScroll:ClearAllPoints()
    dungeonScroll:SetPoint("TOPLEFT", RIGHT_X, top)
    dungeonScroll:SetSize(DUNGEON_W, WINDOW_H + top - 16)
    RefreshDungeons()
end
