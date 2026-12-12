-- UI.lua
-- The window: players on the left, and tabs along the bottom (Dungeons,
-- Professions, Wishes, Appointments) that change what the right-hand side shows.
--
-- Click a player to see what they shared; on your own name, you fill in yours.
-- Click "Everyone" to see the whole guild at once.
--
-- Each tab's page lives in its own file (DungeonsTab.lua, ProfessionsTab.lua,
-- WishesTab.lua, AppointmentsTab.lua) and uses the helpers in ns.UI below.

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
-- Tabs: one page each
---------------------------------------------------------------------------

local pages, tabs = {}, {}
local currentPage = 1

-- Shows one tab's page and hides the others. Remembered for next time.
function UI.ShowPage(index)
    if not pages[index] then
        index = 1
    end
    currentPage = index
    ns.db.tab = index
    PanelTemplates_SetTab(window, index)   -- draws that tab as the selected one
    for i, page in ipairs(pages) do
        page:SetShown(i == index)
    end
    ns.RefreshWindow()
end

-- Makes a new page with a tab button under the window. The page covers the
-- whole window, so a page's file can place things with the same numbers as
-- the window (UI.RIGHT_X and so on). It doesn't catch the mouse itself,
-- so the player list underneath still works.
-- A page fills itself in with page:Refresh(), and may reset its own choices
-- in page:OnSelectPlayer() when another player is clicked.
function UI.CreatePage(label)
    local index = #pages + 1

    local page = CreateFrame("Frame", nil, window)
    page:SetAllPoints()
    page:Hide()
    page.index = index   -- for UI.ShowPage(page.index)

    -- Blizzard's tab functions find the tabs by name: <window name>Tab1, Tab2, ...
    local tab = CreateFrame("Button", "IPforEVERWindowTab" .. index, window, "PanelTabButtonTemplate")
    tab:SetID(index)
    tab:SetText(label)
    PanelTemplates_TabResize(tab, 0)   -- as wide as its text
    if index == 1 then
        tab:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 12, 2)
    else
        tab:SetPoint("TOPLEFT", tabs[index - 1], "TOPRIGHT", 3, 0)
    end
    tab:SetScript("OnClick", function(self)
        if SOUNDKIT then
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        end
        UI.ShowPage(self:GetID())
    end)

    pages[index], tabs[index] = page, tab
    window.Tabs = tabs
    PanelTemplates_SetNumTabs(window, #tabs)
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
    for _, page in ipairs(pages) do
        if page.OnSelectPlayer then
            page:OnSelectPlayer()
        end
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

local function RefreshPlayerList()
    local names = Planner.SortedNames(ns.db.players)

    local everyone = GetPlayerRow(1)
    everyone.playerName = nil
    everyone.text:SetText("|cffffd100" .. L["Everyone"] .. "|r")
    everyone.selected:SetShown(UI.selectedName == nil)
    everyone:Show()

    for i, name in ipairs(names) do
        local row = GetPlayerRow(i + 1)
        local player = ns.db.players[name]
        row.playerName = name
        row.text:SetText(UI.PlayerText(name) .. "  |cff999999" .. (player.level or "") .. "|r")
        row.selected:SetShown(UI.selectedName == name)
        row:Show()
    end
    for i = #names + 2, #playerRows do
        playerRows[i]:Hide()
    end

    listEmpty:SetShown(#names == 0)
    UI.SetContentHeight(listScroll, listContent, (#names + 1) * ROW_H)
end

---------------------------------------------------------------------------
-- Top right: who is selected
---------------------------------------------------------------------------

local header = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
header:SetPoint("TOPLEFT", UI.RIGHT_X, -32)
header:SetWidth(UI.RIGHT_W)
header:SetJustifyH("LEFT")
header:SetWordWrap(false)

local function RefreshHeader()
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

-- Redraws the window: the player list, the header, and the open page.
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
    local page = pages[currentPage]
    if page and page.Refresh then
        page:Refresh()
    end
end

-- Each time the window opens: ask for a fresh roster, use what we have now,
-- and show the tab you had open last. When the fresh roster arrives,
-- Main.lua redraws again.
window:SetScript("OnShow", function()
    ns.RequestRoster()
    ns.ReadRoster()
    ns.ReadOwnProfessions()
    UI.ShowPage(ns.db.tab or 1)
end)
