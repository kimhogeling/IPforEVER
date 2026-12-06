-- ProfessionsTab.lua
-- The Professions tab: who has which profession, and who gathers for whom.
--
-- For one player: click a profession to raise its rank (Apprentice,
-- Journeyman, Expert, Artisan, then none again), right-click to remove it.
-- Your own characters are filled in from the game.
-- For Everyone: every profession with who has it, and tips about what the
-- guild is missing.

local _, ns = ...
local Planner = ns.Planner
local Professions = ns.Professions
local Sharing = ns.Sharing
local UI = ns.UI
local L = ns.L   -- texts in your game's language (Locale.lua)

-- Sizes and positions, in pixels.
local ROW_H, RIGHT_X, RIGHT_W, WINDOW_H = UI.ROW_H, UI.RIGHT_X, UI.RIGHT_W, UI.WINDOW_H
local TITLE_Y = UI.PAGE_TOP
local LIST_Y = TITLE_Y - 20
local LIST_W = RIGHT_W - 26               -- leaves room for the scroll bar
local ICON_SIZE = ROW_H - 2
local NAME_X, NAME_W = 26, 120            -- the profession's name
local LEVEL_X, LEVEL_W = NAME_X + NAME_W + 6, 70    -- player view: their rank or skill
local LINK_X = LEVEL_X + LEVEL_W + 6      -- "gathers for ..." / "materials from ..."
local LINK_W = LIST_W - LINK_X - 4
local NAMES_TOP = ROW_H - 2               -- Everyone view: where the second line (who has it) starts

local SECTION_TITLES = { craft = L["Crafting"], gather = L["Gathering"], secondary = L["Secondary skills"] }

-- The rank names in your language. Written out one by one, so that
-- lua Tests/run.lua finds them and checks their translation (Locale.lua).
local RANK_TEXT = { [75] = L["Apprentice"], [150] = L["Journeyman"], [225] = L["Expert"], [300] = L["Artisan"] }

local page = UI.CreatePage(L["Professions"])

local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", RIGHT_X, TITLE_Y)
title:SetWidth(RIGHT_W)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local scroll, content = UI.CreateScrollArea(page, RIGHT_X, LIST_Y, LIST_W, WINDOW_H + LIST_Y - 16)

-- A few lines above the list: what to do, or tips for the guild.
local note = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
note:SetWidth(LIST_W - 8)
note:SetJustifyH("LEFT")
note:SetWordWrap(true)

-- "Crafting", "Gathering", "Secondary skills" above their professions.
local headings = {}
for kind, text in pairs(SECTION_TITLES) do
    local heading = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetText(text)
    headings[kind] = heading
end

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

-- Joins words into a list: all but the last with commas, then "last" (a
-- text like "%s or %s") puts the last one on.
local function Join(words, last)
    if #words <= 1 then
        return words[1] or ""
    end
    return string.format(last, table.concat(words, ", ", 1, #words - 1), words[#words])
end

-- "Anna, Ben or Carl".
local function JoinOr(words)
    return Join(words, L["%s or %s"])
end

-- "Anna, Ben and Carl".
local function JoinAnd(words)
    return Join(words, L["%s and %s"])
end

-- "89/150" when the skill came from the game, or else the rank's name, e.g. "Journeyman".
local function LevelText(entry)
    if entry and not entry.skill and RANK_TEXT[entry.max] then
        return RANK_TEXT[entry.max]
    end
    return Professions.LevelText(entry)
end

-- How a profession works with others: "gathers for Alchemy" or "materials from Herbalism".
local function LinkText(profession)
    local names = {}
    if profession.supplies then
        for _, id in ipairs(profession.supplies) do
            table.insert(names, ns.ProfessionName(Professions.Get(id)))
        end
        return string.format(L["gathers for %s"], JoinAnd(names))
    end
    for _, gatherer in ipairs(Professions.SuppliersOf(profession.id)) do
        table.insert(names, ns.ProfessionName(gatherer))
    end
    if #names > 0 then
        return string.format(L["materials from %s"], JoinOr(names))
    end
    return ""
end

-- "Ben 280/300, Anna Journeyman": names in class color, levels in grey.
local function HoldersText(names, id)
    local parts = {}
    for _, name in ipairs(names) do
        local entry = Professions.Of(ns.db.players[name], id)
        table.insert(parts, UI.PlayerText(name) .. " |cff999999" .. LevelText(entry) .. "|r")
    end
    return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- The rows: one per profession, always in the same order
---------------------------------------------------------------------------

-- Hovering a profession in the player view says what clicking does.
local function ShowRowTooltip(row)
    if not UI.selectedName then
        return
    end
    local entry = Professions.Of(ns.db.players[UI.selectedName], row.profession.id)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.ProfessionName(row.profession))
    if entry then
        GameTooltip:AddLine(LevelText(entry), 1, 1, 1)
    end
    GameTooltip:AddLine(L["Click: next rank (Apprentice, Journeyman, Expert, Artisan)"], 0.7, 0.7, 0.7)
    GameTooltip:AddLine(L["Right-click: remove"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function OnRowClick(row, button)
    if not UI.selectedName then
        return
    end
    local player = ns.db.players[UI.selectedName]
    if button == "RightButton" then
        Professions.Remove(player, row.profession.id)
    else
        Professions.CycleRank(player, row.profession.id)
    end
    ns.RefreshWindow()
    ShowRowTooltip(row)   -- the tooltip shows the new rank
end

local rows = {}
for i, profession in ipairs(Professions.LIST) do
    local row = UI.CreateRow(content, LIST_W, i)
    row.profession = profession
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.icon:SetPoint("TOPLEFT", 2, -1)
    row.icon:SetTexture(profession.icon)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", NAME_X, 0)
    row.name:SetSize(NAME_W, ROW_H)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)   -- its text is set in page:Refresh, in your game's language

    row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.level:SetPoint("TOPLEFT", LEVEL_X, 0)
    row.level:SetSize(LEVEL_W, ROW_H)
    row.level:SetJustifyH("LEFT")

    row.link = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.link:SetPoint("TOPLEFT", LINK_X, 0)
    row.link:SetSize(LINK_W, ROW_H)
    row.link:SetJustifyH("LEFT")
    row.link:SetWordWrap(false)

    -- Everyone view: who has it, on the line below. Long lists wrap.
    row.names = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.names:SetPoint("TOPLEFT", NAME_X, -NAMES_TOP)
    row.names:SetWidth(LIST_W - NAME_X - 4)
    row.names:SetJustifyH("LEFT")
    row.names:SetWordWrap(true)

    row:SetScript("OnClick", OnRowClick)
    row:SetScript("OnEnter", ShowRowTooltip)
    row:SetScript("OnLeave", UI.HideTooltip)
    rows[i] = row
end

-- Full color for professions someone has, faded for the others.
local function ShowAsHeld(row, held)
    row.icon:SetDesaturated(not held)
    row.icon:SetAlpha(held and 1 or 0.5)
    if held then
        row.name:SetTextColor(1, 1, 1)
    else
        row.name:SetTextColor(0.5, 0.5, 0.5)
    end
end

---------------------------------------------------------------------------
-- The text above the list
---------------------------------------------------------------------------

local function PlayerNoteText(name)
    local player = ns.db.players[name]
    local lines = {}
    if name == ns.OwnPlayerKey() then
        table.insert(lines, L["This is you: read from the game whenever your skills change, and shared with guild members who use IPforEVER."])
    elseif player.professionsTime then
        -- Shared by their own addon: how long ago their game read them.
        local age = Sharing.AgeText(GetServerTime() - player.professionsTime, L)
        table.insert(lines, "|cff80c0ff" .. string.format(L["Shared by %s's own IPforEVER, %s."], UI.ShortName(name), age)
            .. "|r " .. L["Changes you make here only last until they share again."])
    else
        table.insert(lines, L["Click a profession for the next rank, right-click to remove it."] .. " "
            .. string.format(L["If %s installs IPforEVER, their own professions arrive by themselves."], UI.ShortName(name)))
    end
    local count = Professions.MainCount(player)
    if count > 2 then
        table.insert(lines, "|cffff8040" .. string.format(L["Main professions: %d, but a character can only learn 2."], count) .. "|r")
    else
        table.insert(lines, string.format(L["Main professions (crafting and gathering): %d of 2."], count))
    end
    return table.concat(lines, "\n")
end

-- Tips for the guild: crafters nobody gathers for, and professions nobody has.
local function EveryoneNoteText(names, overview)
    local anyone = false
    local missing = {}
    for _, entry in ipairs(overview) do
        if #entry.names > 0 then
            anyone = true
        elseif entry.profession.kind ~= "secondary" then
            table.insert(missing, ns.ProfessionName(entry.profession))
        end
    end
    if not anyone then
        return L["No professions entered yet. Click a player on the left, then click their professions."]
    end

    local lines = {}
    for _, gap in ipairs(Professions.SupplyGaps(ns.db.players, names)) do
        local gatherers = {}
        for _, gatherer in ipairs(gap.gatherers) do
            table.insert(gatherers, ns.ProfessionName(gatherer))
        end
        table.insert(lines, string.format(L["%s (%s) needs %s, which nobody has yet."],
            "|cffffb000" .. ns.ProfessionName(gap.profession) .. "|r", UI.NamesText(gap.names), JoinOr(gatherers)))
    end
    if #missing > 0 then
        table.insert(lines, string.format(L["Nobody has %s yet."], JoinOr(missing)))
    end
    table.insert(lines, "|cff999999"
        .. L["Skills like 89/150 come from the players' own IPforEVER; a rank name means you entered it by hand."] .. "|r")
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Filling it in
---------------------------------------------------------------------------

-- UI.lua calls this whenever the window redraws while this tab is open.
function page:Refresh()
    local selectedName = UI.selectedName
    local player = selectedName and ns.db.players[selectedName]
    local names = Planner.SortedNames(ns.db.players)
    local overview = Professions.Overview(ns.db.players, names)

    -- Everything goes one below the other, starting at the top.
    local y = 0

    local noteText
    if player then
        title:SetText(string.format(L["%s's professions"], UI.ShortName(selectedName)))
        noteText = PlayerNoteText(selectedName)
    else
        title:SetText(L["Who has which profession"])
        noteText = EveryoneNoteText(names, overview)
    end
    note:SetText(noteText)
    note:SetShown(noteText ~= "")
    if noteText ~= "" then
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", 4, -y)
        y = y + note:GetStringHeight() + 8
    end

    local lastKind = nil
    for i, entry in ipairs(overview) do
        local profession = entry.profession
        local row = rows[i]

        -- A heading where a new kind of profession starts.
        if profession.kind ~= lastKind then
            lastKind = profession.kind
            local heading = headings[profession.kind]
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", 2, -(y + 6))
            y = y + 24
        end

        row.name:SetText(ns.ProfessionName(profession))
        row.link:SetText(LinkText(profession))

        local height
        if player then
            -- One player: their rank or skill in each profession; click to change it.
            local mine = Professions.Of(player, profession.id)
            row:EnableMouse(true)
            ShowAsHeld(row, mine ~= nil)
            row.level:SetText(mine and LevelText(mine) or "")
            row.level:Show()
            row.names:Hide()
            height = ROW_H
        else
            -- Everyone: who has it, the highest skill first.
            row:EnableMouse(false)   -- nothing to click here, so no highlight either
            ShowAsHeld(row, #entry.names > 0)
            row.level:Hide()
            if #entry.names > 0 then
                row.names:SetText(HoldersText(entry.names, profession.id))
            else
                row.names:SetText("|cff808080" .. L["Nobody yet"] .. "|r")
            end
            row.names:Show()
            height = NAMES_TOP + math.max(row.names:GetStringHeight(), 12) + 6
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetHeight(height)
        y = y + height
    end

    UI.SetContentHeight(scroll, content, y)
end
