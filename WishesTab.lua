-- WishesTab.lua
-- The Wishes tab: what guild members wish for, and who promised to bring it.
--
-- Your own page (or your alt's): shift-click an item into the box, or type its
-- item ID, say how many, and click "Add wish". Right-click a wish to take it off
-- your list once you have it.
-- Everyone, or another player's page: click a wish to promise you'll bring it;
-- click again to take the promise back.
--
-- The rules (how many wishes, which ones are open, who can help) are in
-- Wishes.lua. Wishes and promises are shared like everything else (Comm.lua).
-- Your game also tells you in chat about wishes you could help with: items one
-- of your professions can make (read when you open its window), or that you
-- have in your bags or bank.

local _, ns = ...
local Wishes = ns.Wishes
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local RIGHT_X, RIGHT_W, WINDOW_H = UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local TITLE_Y = UI.PAGE_TOP
local NOTE_Y = TITLE_Y - 20               -- what to do here, under the title
local LIST_W = RIGHT_W - 26               -- leaves room for the scroll bar
local ROW_H = 38                          -- a wish: two lines next to the item's icon
local ICON_SIZE = 32
local TEXT_X = ICON_SIZE + 10
local ADDER_H = 30                        -- the line with the boxes to make a wish

-- Chat lines about wishes you could help with, at most, in one go.
local MAX_TOLD_AT_ONCE = 3

-- Shown for an item while the game doesn't know its icon.
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local page = UI.CreatePage(L["Wishes"])

local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", RIGHT_X, TITLE_Y)
title:SetWidth(RIGHT_W)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

-- A few lines under the title: what to do here.
local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
note:SetPoint("TOPLEFT", RIGHT_X + 4, NOTE_Y)
note:SetWidth(LIST_W - 8)
note:SetJustifyH("LEFT")
note:SetWordWrap(true)

-- The wishes. page:Refresh moves the list down when the line to make a wish shows.
local scroll, content = UI.CreateScrollArea(page, RIGHT_X, NOTE_Y, LIST_W, WINDOW_H + NOTE_Y - 16)

---------------------------------------------------------------------------
-- Making a wish: [item box]  How many: [5]  [Add wish]
-- Only on your own characters' pages: each player makes their own wishes.
---------------------------------------------------------------------------

-- On the page, not in the scrolling list: it stays in view when the list is
-- long, and nothing in the list can lie on top of the boxes and catch your
-- clicks. Raised above the list for the same reason.
local adder = CreateFrame("Frame", nil, page)
adder:SetSize(LIST_W, ADDER_H)
adder:SetFrameLevel(scroll:GetFrameLevel() + 10)

-- Named, because InputBoxTemplate's border pieces are named after their box in
-- some game versions; the tests find the boxes by these names too.
local itemBox = CreateFrame("EditBox", "IPforEVERWishItem", adder, "InputBoxTemplate")
itemBox:SetSize(220, 20)
itemBox:SetPoint("LEFT", 10, 0)   -- the template's border sticks out a few pixels on the left
itemBox:SetAutoFocus(false)       -- don't start typing as soon as the page shows

local countLabel = adder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
countLabel:SetPoint("LEFT", itemBox, "RIGHT", 10, 0)
countLabel:SetText(L["How many:"])

local countBox = CreateFrame("EditBox", "IPforEVERWishCount", adder, "InputBoxTemplate")
countBox:SetSize(40, 20)
countBox:SetPoint("LEFT", countLabel, "RIGHT", 10, 0)
countBox:SetAutoFocus(false)
countBox:SetJustifyH("CENTER")
countBox:SetText("1")

-- Digits only, at most 3. We check that ourselves instead of using the game's
-- SetNumeric and SetMaxLetters: in version 0.6, with those, the box took no
-- typing in the game. They're one suspect; the boxes also sat in the
-- scrolling list then (see above).
countBox:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    local digits = text:gsub("%D", ""):sub(1, 3)
    if digits ~= text then
        self:SetText(digits)   -- this calls OnTextChanged again, with only digits: nothing more to do then
    end
end)

-- Clicking into the box selects the number, so what you type replaces it.
-- A function of our own, not countBox.HighlightText itself: the game passes
-- the handler more than the box, and HighlightText would take that extra
-- value as the position to start selecting at (a Lua error in 0.6.1).
countBox:HookScript("OnEditFocusGained", function(self)
    self:HighlightText()
end)

local addButton = CreateFrame("Button", nil, adder, "UIPanelButtonTemplate")
addButton:SetSize(110, 22)
addButton:SetPoint("LEFT", countBox, "RIGHT", 8, 0)
addButton:SetText(L["Add wish"])

-- Adds the wish in the boxes to the list of the selected character (yours).
local function AddWish()
    local name = UI.selectedName
    if not (name and ns.IsYours(name)) then
        return
    end
    local itemID = Wishes.ItemID(itemBox:GetText())
    if not (itemID and ns.ItemInfo(itemID)) then
        ns.Say(L["That's not an item. Shift-click one into the box, or type its item ID."])
        return
    end
    if Wishes.Add(ns.db.players[name], itemID, tonumber(countBox:GetText())) == "full" then
        ns.Say(string.format(L["You have %d wishes already. Take one off first."], Wishes.MAX_WISHES))
        return
    end
    ns.Entered(name, "W")   -- shared with the guild (Comm.lua)
    itemBox:SetText("")
    countBox:SetText("1")
    itemBox:ClearFocus()
    countBox:ClearFocus()
    ns.RefreshWindow()
end

addButton:SetScript("OnClick", AddWish)
itemBox:SetScript("OnEnterPressed", AddWish)
countBox:SetScript("OnEnterPressed", AddWish)
-- Escape stops typing. Wrapped for the same reason as HighlightText above.
local function StopTyping(self)
    self:ClearFocus()
end
itemBox:SetScript("OnEscapePressed", StopTyping)
countBox:SetScript("OnEscapePressed", StopTyping)
itemBox:SetScript("OnTabPressed", function() countBox:SetFocus() end)
countBox:SetScript("OnTabPressed", function() itemBox:SetFocus() end)

-- Shift-clicking an item (in your bags, in chat, in a profession window) makes
-- the game offer its link to the chat box. We listen in: while you're typing
-- in the item box, the link goes there. hooksecurefunc runs our function after
-- the game's own, without changing what the game does.
-- Some game versions call it ChatFrameUtil.InsertLink, older ones
-- ChatEdit_InsertLink: listen to whichever there is.
--
-- Listening can't tell the game we took the link. So for a stack in your
-- bags, the game also opens its popup to split the stack, and that popup takes
-- the number keys: you couldn't type how many you wish for. We close it right
-- after it opens (next frame), like Auctionator does with its search box.
-- (Replacing the game's function instead, to say "taken", causes errors in the
-- game's own code: Auctionator's notes say so.)
local function CloseStackSplit()
    if StackSplitFrame and StackSplitFrame:IsShown() then
        StackSplitFrame:Hide()
    end
end

local function OnInsertLink(...)
    if not itemBox:HasFocus() then
        return
    end
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        if type(text) == "string" and text:find("item:%d+") then
            itemBox:SetText(text)
            C_Timer.After(0, CloseStackSplit)
            return
        end
    end
end
if ChatFrameUtil and ChatFrameUtil.InsertLink then
    hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink)
end
if ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", OnInsertLink)
end

---------------------------------------------------------------------------
-- Telling you about wishes you could help with
---------------------------------------------------------------------------

-- Wishes we told you about since you logged in: "Ben Jones:5631" = true.
local told = {}

-- Can one of your characters make that item? (from their profession windows)
local function YouCanMake(itemID)
    for name in pairs(ns.YourCharacters()) do
        local player = ns.db.players[name]
        if player and Wishes.CanMake(player, itemID) then
            return true
        end
    end
    return false
end

-- Says in chat which open wishes you can make, or have: each one once per login.
function ns.TellWishesForYou()
    if not ns.OwnPlayerKey() then
        return
    end
    local open = Wishes.Open(ns.db.players, GetServerTime())
    local new = {}
    for _, found in ipairs(Wishes.ForYou(open, ns.YourCharacters(), YouCanMake, ns.ItemCount)) do
        local key = found.wish.wisher .. ":" .. found.wish.itemID
        if not told[key] then
            told[key] = true
            table.insert(new, found)
        end
    end
    for i, found in ipairs(new) do
        if i > MAX_TOLD_AT_ONCE then
            ns.Say(string.format(L["... and %d more you could help with. Open /ip to see them."], #new - MAX_TOLD_AT_ONCE))
            return
        end
        local wish = found.wish
        local who, item = UI.ShortName(wish.wisher), ns.ItemText(wish.itemID)
        if found.make then
            ns.Say(string.format(L["%s wishes for %s x%d: you can make it. Open /ip to promise it."], who, item, wish.count))
        else
            ns.Say(string.format(L["%s wishes for %s x%d: you have %d. Open /ip to promise it."], who, item, wish.count,
                found.have))
        end
    end
end

-- Call when a wish list arrived from the guild, and at login: drops your
-- promises to wishes that closed (they got it, forgot it, or left the guild),
-- shares that, and tells you about wishes you could help with.
function ns.WishesChanged()
    local now = GetServerTime()
    for name in pairs(ns.YourCharacters()) do
        local player = ns.db.players[name]
        -- inGuild: an alt in another guild has nothing to do with our wishes.
        if player and player.inGuild ~= false and Wishes.PruneClosed(player, ns.db.players, now) then
            ns.Entered(name, "B")
        end
    end
    ns.TellWishesForYou()
end

---------------------------------------------------------------------------
-- The rows: one per wish
---------------------------------------------------------------------------

-- Did you (this character) promise to bring that wish?
local function YouPromised(wish)
    local me = ns.OwnPlayerKey()
    return me ~= nil and Wishes.Promised(ns.db.players[me], wish.wisher, wish.itemID)
end

-- Hovering a wish shows the item, and what clicking does.
local function ShowRowTooltip(row)
    local wish = row.wish
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. wish.itemID)   -- the game's own tooltip of that item
    if ns.IsYours(wish.wisher) then
        GameTooltip:AddLine(L["Right-click: take it off your list"], 0.7, 0.7, 0.7)
    elseif YouPromised(wish) then
        GameTooltip:AddLine(L["Click: take back your promise"], 0.7, 0.7, 0.7)
    else
        GameTooltip:AddLine(L["Click: I'll bring it"], 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

-- Your own wish: right-click takes it off. Someone else's: click promises to
-- bring it, or takes the promise back.
local function OnRowClick(row, button)
    local wish, me = row.wish, ns.OwnPlayerKey()
    if ns.IsYours(wish.wisher) then
        if button ~= "RightButton" then
            return
        end
        Wishes.Remove(ns.db.players[wish.wisher], wish.itemID)
        ns.Entered(wish.wisher, "W")
    elseif me and button ~= "RightButton" then
        local _, why = Wishes.TogglePromise(ns.db.players[me], wish.wisher, wish.itemID)
        if why == "full" then
            ns.Say(string.format(L["You have promised %d things already. Bring something first, or take a promise back."],
                Wishes.MAX_PROMISES))
            return
        end
        ns.Entered(me, "B")
    else
        return
    end
    ns.RefreshWindow()
    if row:IsShown() then
        ShowRowTooltip(row)   -- the row may show another wish now, or the same one changed
    end
end

-- Rows are made when first needed, then reused.
local rows = {}

local function GetRow(index)
    if not rows[index] then
        local row = UI.CreateRow(content, LIST_W, index)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ICON_SIZE, ICON_SIZE)
        row.icon:SetPoint("TOPLEFT", 2, -3)

        -- "[Rage Potion]  x5  for Ben"
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", TEXT_X, -4)
        row.name:SetWidth(LIST_W - TEXT_X - 4)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        -- "Bringing it: Anna. You can make it."
        row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.info:SetPoint("TOPLEFT", TEXT_X, -21)
        row.info:SetWidth(LIST_W - TEXT_X - 4)
        row.info:SetJustifyH("LEFT")
        row.info:SetWordWrap(false)

        row:SetScript("OnClick", OnRowClick)
        row:SetScript("OnEnter", ShowRowTooltip)
        row:SetScript("OnLeave", UI.HideTooltip)
        rows[index] = row
    end
    return rows[index]
end

-- Item IDs shown without a name, because the game didn't know them yet.
local waitingForNames = {}

-- The second line of a wish: who brings it, and whether you could.
local function InfoText(wish)
    local parts = {}
    if #wish.helpers > 0 then
        table.insert(parts, string.format(L["Bringing it: %s"], UI.NamesText(wish.helpers)))
    else
        table.insert(parts, "|cff999999" .. L["Nobody has promised it yet."] .. "|r")
    end
    if not ns.IsYours(wish.wisher) then
        if YouCanMake(wish.itemID) then
            table.insert(parts, "|cff40ff40" .. L["You can make it."] .. "|r")
        end
        local have = ns.ItemCount(wish.itemID)
        if have > 0 then
            table.insert(parts, "|cff40ff40" .. string.format(L["You have %d."], have) .. "|r")
        end
    end
    return table.concat(parts, "  ")
end

local function FillRow(row, wish, showWisher)
    row.wish = wish
    local info = ns.ItemInfo(wish.itemID)
    if not (info and info.name) then
        waitingForNames[wish.itemID] = true
    end
    row.icon:SetTexture(info and info.icon or UNKNOWN_ICON)
    local text = ns.ItemText(wish.itemID) .. "  |cffffffffx" .. wish.count .. "|r"
    if showWisher then
        text = text .. "  " .. string.format(L["for %s"], UI.PlayerText(wish.wisher))
    end
    row.name:SetText(text)
    row.info:SetText(InfoText(wish))
    row.selected:SetShown(YouPromised(wish))   -- gold: you bring it
end

---------------------------------------------------------------------------
-- Filling it in
---------------------------------------------------------------------------

-- The title, and the text above the list.
local function Texts(name, wishCount)
    if not name then
        local makeOne = L["To make a wish, click your name on the left."]
        if wishCount == 0 then
            return L["What the guild wishes for"], L["Nobody wishes for anything yet."] .. " " .. makeOne
        end
        return L["What the guild wishes for"],
            L["Click a wish to promise you'll bring it; click again to take the promise back."] .. " " .. makeOne
    end
    local short = UI.ShortName(name)
    local titleText = name == ns.OwnPlayerKey() and L["Your wishes"] or string.format(L["%s's wishes"], short)
    if ns.IsYours(name) then
        local how = L["Shift-click an item (bags, chat, profession window) to put it in the box, or type its item ID. Right-click a wish to take it off the list."]
        if wishCount == 0 then
            return titleText, how .. "\n" .. L["No wishes yet."]
        end
        return titleText, how
    end
    if wishCount == 0 then
        return titleText, string.format(L["%s has no wishes."], short) .. " "
            .. L["Each player makes their own wishes, in their own IPforEVER."]
    end
    return titleText, L["Click a wish to promise you'll bring it; click again to take the promise back."]
end

-- UI.lua calls this whenever the window redraws while this tab is open.
function page:Refresh()
    local name = UI.selectedName
    local yours = name ~= nil and ns.IsYours(name)
    -- Your own page shows all your wishes; elsewhere, ones nobody touched in a month are hidden.
    local open = Wishes.Open(ns.db.players, not yours and GetServerTime() or nil, name)

    local titleText, noteText = Texts(name, #open)
    title:SetText(titleText)
    note:SetText(noteText)

    -- Under the note: the line to make a wish (your own pages), then the list.
    local top = NOTE_Y - note:GetStringHeight() - 8
    adder:SetShown(yours)
    if yours then
        adder:ClearAllPoints()
        adder:SetPoint("TOPLEFT", RIGHT_X, top)
        top = top - ADDER_H - 4
    else
        itemBox:ClearFocus()
        countBox:ClearFocus()
    end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", RIGHT_X, top)
    scroll:SetSize(LIST_W, WINDOW_H + top - 16)

    local y = 0

    for i, wish in ipairs(open) do
        local row = GetRow(i)
        FillRow(row, wish, name == nil)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetHeight(ROW_H)
        row:Show()
        y = y + ROW_H
    end
    for i = #open + 1, #rows do
        rows[i]:Hide()
    end

    UI.SetContentHeight(scroll, content, y)
end

-- The game learned an item's name we were waiting for: show it.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function(self, event, itemID)
    itemID = ns.Plain(itemID)
    if itemID and waitingForNames[itemID] then
        waitingForNames[itemID] = nil
        ns.RefreshWindow()
    end
end)
