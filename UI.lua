-- UI.lua
-- The window: players on the left, and on the right their evenings, the
-- dungeons they want to do, and the guild's appointments.
--
-- Click a player to see what they shared; on your own name, you fill in yours.
-- Click "Everyone" to see the whole guild at once.
--
-- The right-hand side lives in its own file (TimesPage.lua) and uses the
-- helpers in ns.UI below.

local _, ns = ...
local Planner = ns.Planner
local L = ns.L   -- texts in your game's language (Locale.lua)

local UI = {}
ns.UI = UI

-- Sizes and positions, in pixels. Pages use these too.
UI.WINDOW_W, UI.WINDOW_H = 720, 480
UI.LIST_W = 160                            -- the player list on the left
UI.ROW_H = 20                              -- one row in a list
UI.RIGHT_X = 210                           -- where the right-hand side starts
UI.RIGHT_W = UI.WINDOW_W - UI.RIGHT_X - 16
UI.PAGE_TOP = -62                          -- where a page starts, below the header

local WINDOW_W, WINDOW_H, LIST_W, ROW_H = UI.WINDOW_W, UI.WINDOW_H, UI.LIST_W, UI.ROW_H

-- Who is selected right now: a player's name, or nil for "Everyone".
-- Pages read this; clicking a player changes it through UI.SelectPlayer.
UI.selectedName = nil

---------------------------------------------------------------------------
-- Small helpers, for every page
---------------------------------------------------------------------------

-- "Anna-Realm" -> "Anna".
function UI.ShortName(name)
    if Ambiguate then
        return Ambiguate(name, "short")
    end
    return name
end

-- Text in a class's color, e.g. orange for a Druid.
function UI.ClassColored(text, class)
    local color = class and RAID_CLASS_COLORS[class]
    if not color then
        return text
    end
    return string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, text)
end

-- A player's short name in their class color.
function UI.PlayerText(name)
    local player = ns.db.players[name]
    return UI.ClassColored(UI.ShortName(name), player and player.class)
end

-- Several players: "Anna, Ben, Carl", each in their class color.
function UI.NamesText(names)
    local parts = {}
    for _, name in ipairs(names) do
        table.insert(parts, UI.PlayerText(name))
    end
    return table.concat(parts, ", ")
end

function UI.HideTooltip()
    GameTooltip:Hide()
end

-- A clickable row in a list: lights up under the mouse, gold when selected.
function UI.CreateRow(parent, width, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)

    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(1, 0.82, 0, 0.2)
    row.selected:Hide()

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    return row
end

-- A scrolling area: returns the scroll frame and the frame inside it that
-- holds the rows. Blizzard's template adds the scroll bar on the right.
function UI.CreateScrollArea(parent, x, y, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

-- Gives the rows their full height, and shows the scroll bar only when they
-- don't all fit. Without a scroll bar, the list goes back to the top.
function UI.SetContentHeight(scroll, content, height)
    content:SetHeight(math.max(1, height))
    local tooTall = height > scroll:GetHeight()
    scroll.ScrollBar:SetShown(tooTall)
    if not tooTall then
        scroll:SetVerticalScroll(0)
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local window = CreateFrame("Frame", "IPforEVERWindow", UIParent, "BasicFrameTemplateWithInset")
window:SetSize(WINDOW_W, WINDOW_H)
window:SetPoint("CENTER")
window:SetClampedToScreen(true)   -- can't be dragged off the screen
window:Hide()

window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    ns.db.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end)

-- Close with the Escape key.
table.insert(UISpecialFrames, "IPforEVERWindow")

local title = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", window, "TOP", 0, -6)
title:SetText("IPforEVER")

-- Puts the window back where you left it last time.
function ns.RestoreWindowPosition()
    local pos = ns.db.window
    if pos then
        window:ClearAllPoints()
        window:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    end
end

function ns.ToggleWindow()
    if window:IsShown() then
        window:Hide()
    elseif not ns.InOurGuild() then
        ns.Say(string.format(L["IPforEVER only works in the guild %s for now."], "<" .. ns.GUILD .. ">"))
    else
        window:Show()
    end
end

---------------------------------------------------------------------------
-- The page: the right-hand side (TimesPage.lua)
---------------------------------------------------------------------------

local page = nil

-- Makes the window's page. It covers the whole window, so its file can place
-- things with the same numbers as the window (UI.RIGHT_X and so on). It
-- doesn't catch the mouse itself, so the player list underneath still works.
-- The page fills itself in with page:Refresh(), and may reset its own choices
-- in page:OnSelectPlayer() when another player is clicked.
function UI.CreatePage()
    page = CreateFrame("Frame", nil, window)
    page:SetAllPoints()
    return page
end

---------------------------------------------------------------------------
-- Left: the player list
---------------------------------------------------------------------------

local listScroll, listContent = UI.CreateScrollArea(window, 12, -30, LIST_W, WINDOW_H - 44)

local listEmpty = listContent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
listEmpty:SetPoint("TOPLEFT", 6, -ROW_H - 6)
listEmpty:SetWidth(LIST_W - 12)
listEmpty:SetJustifyH("LEFT")
listEmpty:SetText(L["No players yet. Your guild members appear here once the game has sent the guild roster."])

-- Picks a player (nil: Everyone) and redraws.
function UI.SelectPlayer(name)
    UI.selectedName = name
    if page and page.OnSelectPlayer then
        page:OnSelectPlayer()
    end
    ns.RefreshWindow()
end

-- Rows are made when first needed, then reused.
local playerRows = {}

local function GetPlayerRow(index)
    if not playerRows[index] then
        local row = UI.CreateRow(listContent, LIST_W, index)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("LEFT", 6, 0)
        row.text:SetPoint("RIGHT", -6, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            UI.SelectPlayer(self.playerName)   -- nil on the Everyone row
        end)
        playerRows[index] = row
    end
    return playerRows[index]
end

-- One row per person, A to Z, with their alts indented under them (Planner.PeopleRows).
local function RefreshPlayerList()
    local people = Planner.PeopleRows(ns.db.players)

    local everyone = GetPlayerRow(1)
    everyone.playerName = nil
    everyone.text:SetText("|cffffd100" .. L["Everyone"] .. "|r")
    everyone.selected:SetShown(UI.selectedName == nil)
    everyone:Show()

    for i, person in ipairs(people) do
        local row = GetPlayerRow(i + 1)
        local name = person.name
        local player = ns.db.players[name]
        row.playerName = name
        row.text:SetText((person.alt and "    " or "") .. UI.PlayerText(name)
            .. "  |cff999999" .. (player.level or "") .. "|r")
        row.selected:SetShown(UI.selectedName == name)
        row:Show()
    end
    for i = #people + 2, #playerRows do
        playerRows[i]:Hide()
    end

    listEmpty:SetShown(#people == 0)
    UI.SetContentHeight(listScroll, listContent, (#people + 1) * ROW_H)
end

---------------------------------------------------------------------------
-- Top right: who is selected
---------------------------------------------------------------------------

local header = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
header:SetPoint("TOPLEFT", UI.RIGHT_X, -32)
header:SetWidth(UI.RIGHT_W)
header:SetJustifyH("LEFT")
header:SetWordWrap(false)

-- On the page of one of your other characters: make it your main
-- (ns.SetMain, Comm.lua). Left of the page's own button in the top right.
local MAIN_W, BUTTON_W = 130, 120
local mainButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
mainButton:SetSize(MAIN_W, 22)
mainButton:SetPoint("TOPRIGHT", window, "TOPLEFT", UI.RIGHT_X + UI.RIGHT_W - BUTTON_W - 6, -28)
mainButton:SetText(L["Make main"])
mainButton:Hide()
mainButton:SetScript("OnClick", function()
    ns.SetMain(UI.selectedName)
end)
mainButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Make main"])
    GameTooltip:AddLine(L["Your characters are one person: the guild sees you once, by your main's name. Your evenings count for all of them."], 1, 1, 1, true)
    GameTooltip:Show()
end)
mainButton:SetScript("OnLeave", UI.HideTooltip)

local function RefreshHeader()
    -- The button only on your characters that aren't your main.
    local name = UI.selectedName
    local canMakeMain = name ~= nil and ns.IsYours(name) and not Planner.IsMain(ns.db.players, name)
    mainButton:SetShown(canMakeMain)
    header:SetWidth(UI.RIGHT_W - BUTTON_W - 8 - (canMakeMain and MAIN_W + 6 or 0))
    if UI.selectedName then
        local player = ns.db.players[UI.selectedName]
        header:SetText(UI.PlayerText(UI.selectedName) .. "  |cffffffff"
            .. string.format(L["Level %s"], player.level or "?") .. "|r")
    else
        -- Your guild's name, "<Name>" in guild chat green; "Everyone" without a guild.
        header:SetText(ns.GuildLabel() or L["Everyone"])
    end
end

---------------------------------------------------------------------------
-- Filling everything in
---------------------------------------------------------------------------

-- Redraws the window: the player list, the header, and the page.
-- Does nothing while the window is closed.
function ns.RefreshWindow()
    if not window:IsShown() then
        return
    end
    -- A player who left the guild since you picked them: back to Everyone.
    local selectedPlayer = UI.selectedName and ns.db.players[UI.selectedName]
    if UI.selectedName and not (selectedPlayer and Planner.InGuild(selectedPlayer)) then
        UI.SelectPlayer(nil)   -- redraws
        return
    end
    RefreshPlayerList()
    RefreshHeader()
    if page and page.Refresh then
        page:Refresh()
    end
end

-- Each time the window opens: ask for a fresh roster, and show what we have
-- now. When the fresh roster arrives, Main.lua redraws again.
window:SetScript("OnShow", function()
    ns.RequestRoster()
    ns.ReadRoster()
    ns.RefreshWindow()
end)
