-- Main.lua
-- Startup, the minimap button and the /gdp commands.

local _, ns = ...
local LDB = LibStub("LibDataBroker-1.1")
local LDBIcon = LibStub("LibDBIcon-1.0")

---------------------------------------------------------------------------
-- The minimap button
---------------------------------------------------------------------------

local dataObject = LDB:NewDataObject("GuildDungeonPlanner", {
    type = "launcher",
    text = "Guild Dungeon Planner",
    icon = "Interface\\Icons\\INV_Misc_Map_01",

    OnClick = function(self, mouseButton)
        ns.ToggleWindow()
    end,

    OnTooltipShow = function(tooltip)
        tooltip:AddLine("Guild Dungeon Planner")
        local guild = ns.GuildLabel()
        if guild then
            tooltip:AddLine(guild)
        end
        tooltip:AddLine("Click to open or close the planner.", 1, 1, 1)
        tooltip:AddLine("Drag to move this button.", 1, 1, 1)
    end,
})

-- Hides the minimap button, or shows it again. The choice is saved.
local function ToggleMinimapButton()
    local settings = ns.db.minimap
    settings.hide = not settings.hide
    if settings.hide then
        LDBIcon:Hide("GuildDungeonPlanner")
        ns.Say("Minimap button hidden. Type /gdp minimap to show it again.")
    else
        LDBIcon:Show("GuildDungeonPlanner")
        ns.Say("Minimap button shown.")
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

events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        ns.InitData()
        ns.RestoreWindowPosition()
        LDBIcon:Register("GuildDungeonPlanner", dataObject, ns.db.minimap)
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
        ns.RefreshWindow()
    elseif event == "SKILL_LINES_CHANGED" and ns.db then
        if ns.ReadOwnProfessions() then
            ns.RefreshWindow()
        end
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

-- /gdp           open or close the planner
-- /gdp minimap   hide or show the minimap button
-- /gdp test      run the addon's tests (see the Tests folder)
SLASH_GUILDDUNGEONPLANNER1 = "/gdp"
SLASH_GUILDDUNGEONPLANNER2 = "/guilddungeonplanner"
SlashCmdList["GUILDDUNGEONPLANNER"] = function(msg)
    local command = strtrim(msg):lower()

    if command == "" then
        ns.ToggleWindow()
    elseif command == "minimap" then
        ToggleMinimapButton()
    elseif command == "test" then
        ns.RunTests({
            { ns.Planner, ns.DefinePlannerTests },
            { ns.Professions, ns.DefineProfessionsTests },
        }, ns.Say)
    else
        ns.Say("Commands:")
        ns.Say("/gdp - open or close the planner")
        ns.Say("/gdp minimap - hide or show the minimap button")
        ns.Say("/gdp test - run the addon's tests")
    end
end
