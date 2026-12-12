-- Main.lua
-- Startup, the minimap button and the /ip commands.

local _, ns = ...
local L = ns.L   -- texts in your game's language (Locale.lua)
local LDB = LibStub("LibDataBroker-1.1")
local LDBIcon = LibStub("LibDBIcon-1.0")

---------------------------------------------------------------------------
-- The minimap button
---------------------------------------------------------------------------

local dataObject = LDB:NewDataObject("IPforEVER", {
    type = "launcher",
    text = "IPforEVER",
    icon = "Interface\\Icons\\INV_Misc_Map_01",

    OnClick = function(self, mouseButton)
        ns.ToggleWindow()
    end,

    OnTooltipShow = function(tooltip)
        tooltip:AddLine("IPforEVER")
        local guild = ns.GuildLabel()
        if guild then
            tooltip:AddLine(guild)
        end
        tooltip:AddLine(L["Click to open or close the window."], 1, 1, 1)
        tooltip:AddLine(L["Drag to move this button."], 1, 1, 1)
    end,
})

-- Hides the minimap button, or shows it again. The choice is saved.
local function ToggleMinimapButton()
    local settings = ns.db.minimap
    settings.hide = not settings.hide
    if settings.hide then
        LDBIcon:Hide("IPforEVER")
        ns.Say(L["Minimap button hidden. Type /ip minimap to show it again."])
    else
        LDBIcon:Show("IPforEVER")
        ns.Say(L["Minimap button shown."])
    end
end

---------------------------------------------------------------------------
-- Startup and game events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")          -- you are in the world, saved data is loaded
events:RegisterEvent("PLAYER_GUILD_UPDATE")   -- your guild info arrived or changed
events:RegisterEvent("GUILD_ROSTER_UPDATE")   -- the server sent (part of) the guild roster
events:RegisterEvent("SKILL_LINES_CHANGED")   -- you learned a profession or gained a skill point
-- Your profession window opened, or its recipes changed. pcall: the game
-- refuses events it doesn't know, and a missing one shouldn't stop the addon.
pcall(events.RegisterEvent, events, "TRADE_SKILL_SHOW")
pcall(events.RegisterEvent, events, "TRADE_SKILL_LIST_UPDATE")

events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        ns.InitData()
        ns.RestoreWindowPosition()
        LDBIcon:Register("IPforEVER", dataObject, ns.db.minimap)
        ns.RequestRoster()
    elseif event == "PLAYER_GUILD_UPDATE" and ns.db then
        -- At login the game may not know your guild yet; ask again once it does,
        -- and redraw so the guild's name shows up.
        ns.RequestRoster()
        ns.RefreshWindow()
    elseif event == "GUILD_ROSTER_UPDATE" and ns.db then
        -- "and ns.db": this event can come before PLAYER_LOGIN, before our data is ready.
        ns.ReadRoster()
        ns.ReadOwnProfessions()   -- you may have just been added to the player list
        ns.StartSharing()         -- once per login: share yours, ask for the others'
        ns.RefreshWindow()
    elseif event == "SKILL_LINES_CHANGED" and ns.db then
        if ns.ReadOwnProfessions() then
            ns.RefreshWindow()
        end
    elseif (event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE") and ns.db then
        -- What can you make now? Maybe something a guild member wishes for (WishesTab.lua).
        if ns.ReadOwnRecipes() then
            ns.TellWishesForYou()
            ns.RefreshWindow()
        end
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

-- /ip            open or close the window
-- /ip minimap    hide or show the minimap button
-- /ip test       run the addon's tests (see the Tests folder)
-- /ipf and /ipforever do the same, in case another addon ever takes /ip.
SLASH_IPFOREVER1 = "/ip"
SLASH_IPFOREVER2 = "/ipf"
SLASH_IPFOREVER3 = "/ipforever"
SlashCmdList["IPFOREVER"] = function(msg)
    local command = strtrim(msg):lower()

    if command == "" then
        ns.ToggleWindow()
    elseif command == "minimap" then
        ToggleMinimapButton()
    elseif command == "test" then
        ns.RunTests({
            { { Locale = ns.Locale }, ns.DefineLocaleTests },
            { ns.Planner, ns.DefinePlannerTests },
            { ns.Professions, ns.DefineProfessionsTests },
            { ns.Sharing, ns.DefineSharingTests },
            { ns.Wishes, ns.DefineWishesTests },
            { ns.Appointments, ns.DefineAppointmentsTests },
        }, ns.Say)
    else
        ns.Say(L["Commands:"])
        ns.Say(L["/ip - open or close the window"])
        ns.Say(L["/ip minimap - hide or show the minimap button"])
        ns.Say(L["/ip test - run the addon's tests"])
    end
end
