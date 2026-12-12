-- Tests/FakeGame.lua
-- A fake World of Warcraft for testing the whole addon on your Mac:
-- just enough of the game's functions (frames, the guild roster, your
-- professions, timers, addon messages) for IPforEVER to load and run.
-- Tests/WindowTest.lua and Tests/GuildSimulation.lua use it.
--
-- When the addon starts calling a game function that isn't faked here, the
-- tests stop with "attempt to call a nil value": add a fake for it below.
--
-- This file is not in the .toc, so the game never loads it.

local FakeGame = {}

-- Lua 5.1 (like the game) and newer Lua differ in two places used here.
local unpack = table.unpack or unpack
local function LoadInto(path, env)
    local chunk = assert(loadfile(path, "t", env))   -- newer Lua: env is the file's globals
    if setfenv then
        setfenv(chunk, env)                          -- Lua 5.1: set them this way instead
    end
    return chunk
end

-- Creates one player's game and loads the addon into it. options:
--   folder       the addon folder, ending in "/"
--   member       you: { name = "Halsin Pierog", first = "Halsin", level = 16, class = "DRUID",
--                guid = "Player-93-H", locale = "deDE" (optional, default English) }
--   roster       the guild: a list of members like the one above. Change it, then
--                Fire("GUILD_ROSTER_UPDATE"), to have someone join or leave.
--   guildName    the guild's name (default "IPforEVER")
--   isOnline     function(name): is that member online? (default: everyone is)
--   professions  what GetProfessions and GetProfessionInfo report, by spellbook slot:
--                { [1] = { "Tailoring", 120, 150 }, [4] = { "Cooking", 50, 75 } }
--                (name in the game's language, skill, max). Empty slots are gaps, like
--                in the game. Change a skill, then Fire("SKILL_LINES_CHANGED").
--   skillLines   the character sheet's skill list: { { "Professions", true },
--                { "First Aid", false, 30, 75 } } (name, is it a header, skill, max)
--   gameNames    what C_TradeSkillUI.GetTradeSkillDisplayName answers: { [186] = "Minage" };
--                leave out for a game that can't say
--   items        the items the game knows, by item ID, named in the game's language:
--                { [5631] = "Rage Potion" }. Put an ID in game.loading to have the game
--                not know its name yet (then Fire("GET_ITEM_INFO_RECEIVED", id, true)).
--   bags         how many of an item you have in your bags and bank: { [5631] = 3 }
--   tradeSkill   your open profession window: { name = "Alchemy", linked = false,
--                recipes = { { id = 2337, learned = true, output = 5631 } } }. Change it,
--                then Fire("TRADE_SKILL_SHOW"). linked = true: someone else's, from chat.
--   dungeons     the Group Finder's dungeons: { [799] = { fullName = "The Deadmines",
--                minLevelSuggestion = 17, maxLevelSuggestion = 24 } }
--   getTime      function: GetTime(), in seconds (default 0)
--   serverTime   function: GetServerTime(), the realm's clock (default 1796000000)
--   send         function(game, prefix, text, channel): the guild channel. Returns
--                what SendAddonMessage returns (default: sent, to nobody)
--   echo         true: also print what the addon prints in chat
--
-- Returns the game: game.ns is the addon's shared table, game.env its globals.
-- See the helpers at the end (Fire, Click, Texts, ...).
function FakeGame.New(options)
    local member, roster = options.member, options.roster
    local game = {
        member = member,
        profs = options.professions or {},
        frames = {},         -- every frame, font string and texture the addon made
        tickers = {},        -- C_Timer.NewTicker timers: { interval, fn, due }
        sentTimes = {},      -- when this game sent addon messages (for the speed limit)
        later = {},          -- C_Timer.After timers: { due, fn }; see game.NextFrame
        printed = {},        -- what the addon printed in chat
        tooltip = {},        -- the lines of the tooltip shown last
        selectedTab = nil,   -- the tab PanelTemplates_SetTab selected
        focus = nil,         -- the edit box you're typing in
        items = options.items or {},
        loading = {},        -- item IDs whose names the game doesn't know yet
        bags = options.bags or {},
        tradeSkill = options.tradeSkill or {},
    }
    -- The addon's globals live here; anything not faked comes from plain Lua (_G).
    local env = setmetatable({}, { __index = _G })
    game.env = env

    local function Now() return options.getTime and options.getTime() or 0 end

    ---------------------------------------------------------------- frames
    -- Frames, font strings and textures remember their text, whether they're
    -- shown, and their scripts. Any method not written out here does nothing.
    local Methods = {}
    local MT = { __index = function(_, key) return Methods[key] or function() end end }
    local function New(kind, parent)
        local o = setmetatable({ _kind = kind, _shown = true, _scripts = {}, _text = "", _h = 1,
                                 _events = {}, _parent = parent, _selected = false }, MT)
        table.insert(game.frames, o)
        return o
    end
    function Methods:Show()
        if not self._shown then
            self._shown = true
            if self._scripts.OnShow then self._scripts.OnShow(self) end
        end
    end
    function Methods:Hide() self._shown = false end
    function Methods:SetShown(show) if show then self:Show() else self:Hide() end end
    function Methods:IsShown() return self._shown end
    function Methods:IsVisible()
        local parent = rawget(self, "_parent")
        return self._shown and (not parent or parent:IsVisible())
    end
    function Methods:SetScript(name, fn) self._scripts[name] = fn end
    -- A frame that doesn't take the mouse gets no clicks and no hover (see game.Click).
    function Methods:EnableMouse(on) self._mouse = on and true or false end
    function Methods:IsMouseEnabled() return self._mouse ~= false end
    function Methods:HookScript(name, fn)   -- runs fn after the script that's there
        local before = self._scripts[name]
        self._scripts[name] = before and function(...) before(...); fn(...) end or fn
    end
    local function Run(o, script, ...)
        if o._scripts[script] then o._scripts[script](o, ...) end
    end
    function Methods:CreateFontString() return New("FontString", self) end
    function Methods:CreateTexture() return New("Texture", self) end
    function Methods:SetText(text)
        self._text = text or ""
        if self._kind == "EditBox" then Run(self, "OnTextChanged", false) end   -- false: not typed by you
    end
    function Methods:GetText() return self._text end
    function Methods:GetStringHeight() return 12 end
    function Methods:SetHeight(h) self._h = h end
    function Methods:SetSize(_, h) self._h = h end
    function Methods:GetHeight() return self._h end
    function Methods:SetID(id) self._id = id end
    function Methods:GetID() return self._id end
    function Methods:RegisterEvent(event) self._events[event] = true end
    function Methods:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
    -- Edit boxes: only one has the focus (the blinking cursor) at a time.
    function Methods:SetFocus()
        if game.focus == self then return end
        local before = game.focus
        game.focus = self
        if before then before._selected = false; Run(before, "OnEditFocusLost", "extra") end
        -- The game passes focus handlers more than the box (seen in the game: 0.6.1 broke on
        -- self.HighlightText as the handler). "extra" stands for that.
        Run(self, "OnEditFocusGained", "extra")
    end
    function Methods:ClearFocus()
        if game.focus ~= self then return end
        game.focus, self._selected = nil, false
        Run(self, "OnEditFocusLost", "extra")
    end
    -- Selects text in an edit box: all of it without arguments. Like the game, it
    -- refuses arguments that aren't positions.
    function Methods:HighlightText(start, stop)
        for i, value in ipairs({ start or 0, stop or 0 }) do
            if type(value) ~= "number" or value % 1 ~= 0 or math.abs(value) > 2147483647 then
                error("bad argument #" .. (i + 1) .. " to 'HighlightText' - Usage: self:HighlightText([start, stop])", 2)
            end
        end
        self._selected = start == nil
    end
    -- Frame levels: a frame is drawn (and clicked) above its parent, and above lower levels.
    function Methods:GetFrameLevel()
        local level, parent = rawget(self, "_level"), rawget(self, "_parent")
        return level or (parent and parent:GetFrameLevel() + 1) or 1
    end
    function Methods:SetFrameLevel(level) self._level = level end   -- selects all the text in an edit box
    function Methods:HasFocus() return game.focus == self end

    env.CreateFrame = function(kind, name, parent, template)
        local o = New(kind, parent)
        if template == "UIPanelScrollFrameTemplate" then
            o.ScrollBar = New("Slider", o)
        end
        if name then
            env[name] = o   -- named frames are globals in the game too
        end
        return o
    end
    env.UIParent = New("Frame")
    env.UISpecialFrames = {}

    -- The tooltip keeps its lines, so tests can read what it says.
    env.GameTooltip = New("GameTooltip")
    function env.GameTooltip:SetText(text) game.tooltip = { text } end
    function env.GameTooltip:AddLine(text) table.insert(game.tooltip, text) end
    function env.GameTooltip:SetHyperlink(link)   -- the game fills in the item: here, just its name
        local id = tonumber(link:match("item:(%d+)"))
        game.tooltip = { id and game.items[id] or link }
    end

    env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 0, b = 1 } end })
    env.ChatTypeInfo = { GUILD = { r = 0, g = 1, b = 0 } }
    env.Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    env.PanelTemplates_SetTab = function(_, index) game.selectedTab = index end
    env.PanelTemplates_SetNumTabs = function() end
    env.PanelTemplates_TabResize = function() end
    env.PlaySound = function() end
    env.SOUNDKIT = { IG_CHARACTER_INFO_TAB = 1 }
    env.SlashCmdList = {}
    env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    -- Runs fn after the game's own function, with the same arguments:
    -- hooksecurefunc(table, "Name", fn), or hooksecurefunc("GlobalName", fn).
    env.hooksecurefunc = function(a, b, c)
        local where, name, fn = a, b, c
        if type(a) == "string" then where, name, fn = env, a, b end
        local original = assert(where[name], "nothing to hook: " .. tostring(name))
        where[name] = function(...)
            local results = { original(...) }
            fn(...)
            return unpack(results)
        end
    end
    -- Shift-clicking an item calls this to put its link in the chat box (see game.ShiftClickItem).
    env.ChatFrameUtil = { InsertLink = function() return false end }
    -- The popup that splits a stack in your bags. While it's open, it takes the
    -- number keys you type (seen in the game: see game.Type).
    env.StackSplitFrame = New("Frame")
    env.StackSplitFrame:Hide()
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(game.printed, table.concat(parts, " "))
        if options.echo then print(...) end
    end

    -- The libraries: just enough to catch the minimap button's data.
    env.LibStub = function()
        return {
            NewDataObject = function(_, _, data) return data end,
            Register = function(_, _, data) game.minimapButton = data end,
            Hide = function() end,
            Show = function() end,
        }
    end

    ---------------------------------------------------------------- you and your guild
    env.IsInGuild = function() return true end
    game.guildName = options.guildName or "IPforEVER"
    env.GetGuildInfo = function() return game.guildName end
    env.GetNormalizedRealmName = function() return "Forever" end
    env.C_GuildInfo = { GuildRoster = function() end }
    env.GetNumGuildMembers = function() return #roster end
    env.GetGuildRosterInfo = function(i)
        local m = roster[i]   -- name 1st, level 4th, online 9th, class 11th, character ID 17th
        local isOnline = not options.isOnline or options.isOnline(m.name)
        return m.name, nil, nil, m.level, nil, nil, nil, nil, isOnline, nil, m.class,
            nil, nil, nil, nil, nil, m.guid
    end
    env.UnitName = function() return member.first end   -- the first name only, like WoW Forever
    env.UnitGUID = function() return member.guid end
    env.UnitLevel = function() return member.level end
    env.UnitClass = function() return "Class", member.class end
    env.GetLocale = function() return member.locale or "enUS" end

    ---------------------------------------------------------------- professions and dungeons
    -- Spellbook slots, with nil for empty ones: 1, nil, nil, 4.
    env.GetProfessions = function()
        local slots, last = {}, 0
        for slot in pairs(game.profs) do last = math.max(last, slot) end
        for slot = 1, last do slots[slot] = game.profs[slot] and slot or nil end
        return unpack(slots, 1, last)
    end
    -- 8000 stands for the wrong skill line IDs WoW Forever reports.
    env.GetProfessionInfo = function(slot)
        local p = game.profs[slot]
        return p[1], "icon", p[2], p[3], nil, nil, 8000, 0
    end
    local skillLines = options.skillLines or {}
    env.GetNumSkillLines = function() return #skillLines end
    env.GetSkillLineInfo = function(i)
        local line = skillLines[i]
        return line[1], line[2], nil, line[3], nil, nil, line[4]
    end
    -- The open profession window (game.tradeSkill), and the names of professions.
    local function Recipe(id)
        for _, recipe in ipairs(game.tradeSkill.recipes or {}) do
            if recipe.id == id then return recipe end
        end
    end
    env.C_TradeSkillUI = {
        GetAllRecipeIDs = function()
            local ids = {}
            for _, recipe in ipairs(game.tradeSkill.recipes or {}) do table.insert(ids, recipe.id) end
            return ids
        end,
        GetRecipeInfo = function(id)
            local recipe = Recipe(id)
            return recipe and { recipeID = id, learned = recipe.learned }
        end,
        GetRecipeSchematic = function(id)
            local recipe = Recipe(id)
            return recipe and { recipeID = id, outputItemID = recipe.output }
        end,
        IsTradeSkillLinked = function() return game.tradeSkill.linked == true end,
        IsTradeSkillGuild = function() return false end,
        GetBaseProfessionInfo = function() return { professionName = game.tradeSkill.name } end,
    }
    if options.gameNames then
        env.C_TradeSkillUI.GetTradeSkillDisplayName = function(id) return options.gameNames[id] end
    end

    ---------------------------------------------------------------- items
    -- An item's link, the way the game makes it: white, like most potions and bags.
    function game.ItemLink(id)
        return "|cffffffff|Hitem:" .. id .. "::::::::20:::::|h[" .. game.items[id] .. "]|h|r"
    end
    env.C_Item = {
        GetItemInfo = function(id)   -- name 1st, link 2nd; nothing while the game doesn't know it
            id = tonumber(id)
            if game.items[id] and not game.loading[id] then
                return game.items[id], game.ItemLink(id)
            end
        end,
        GetItemInfoInstant = function(id)   -- the icon is the 5th value; known even while loading
            id = tonumber(id)
            if game.items[id] then
                return id, "Consumable", "Potion", "", "icon-" .. id
            end
        end,
        GetItemCount = function(id) return game.bags[id] or 0 end,
        RequestLoadItemDataByID = function() end,
    }
    local dungeons = options.dungeons or {}
    env.C_LFGList = {
        GetAvailableActivities = function()
            local ids = {}
            for id in pairs(dungeons) do table.insert(ids, id) end
            table.sort(ids)
            return ids
        end,
        GetActivityInfoTable = function(id) return dungeons[id] end,
    }

    ---------------------------------------------------------------- time and addon messages
    env.GetTime = Now
    env.GetServerTime = options.serverTime or function() return 1796000000 end
    -- The game's date() and time() are plain Lua's os.date and os.time, in your computer's time.
    env.date, env.time = os.date, os.time
    env.C_Timer = {
        NewTicker = function(interval, fn)
            table.insert(game.tickers, { interval = interval, fn = fn, due = Now() + interval })
        end,
        After = function(delay, fn)
            table.insert(game.later, { due = Now() + delay, fn = fn })
        end,
    }
    env.Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3 } }
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() end,
        SendAddonMessage = function(prefix, text, channel)
            assert(#text <= 255, "message too long: " .. text)
            if options.send then
                return options.send(game, prefix, text, channel)
            end
            return env.Enum.SendAddonMessageResult.Success
        end,
    }

    ---------------------------------------------------------------- helpers for tests
    -- Sends a game event to every frame that registered for it.
    function game.Fire(event, ...)
        for _, o in ipairs(game.frames) do
            if o._events[event] and o._scripts.OnEvent then
                o._scripts.OnEvent(o, event, ...)
            end
        end
    end
    -- The first frame for which test(frame) is true, or nil.
    function game.Find(test)
        for _, o in ipairs(game.frames) do
            if test(o) then return o end
        end
    end
    -- Clicks something: a tab, a row, a grid cell. button: "LeftButton" (default) or "RightButton".
    -- Like in the game, nothing happens if it doesn't take the mouse (EnableMouse(false))
    -- or has nothing to do on a click.
    function game.Click(frame, button)
        assert(frame, "nothing to click")
        if frame:IsMouseEnabled() and frame._scripts.OnClick then
            frame._scripts.OnClick(frame, button or "LeftButton")
        end
    end
    -- Moves the mouse over something, so its tooltip shows (see game.tooltip).
    function game.Hover(frame)
        assert(frame, "nothing to hover")
        game.tooltip = {}
        if frame:IsMouseEnabled() and frame._scripts.OnEnter then frame._scripts.OnEnter(frame) end
    end
    -- The window's tabs: 1 Dungeons, 2 Professions, 3 Wishes.
    function game.Tab(index)
        return env["IPforEVERWindowTab" .. index]
    end
    -- A player's row in the list on the left.
    function game.PlayerRow(name)
        return game.Find(function(o) return rawget(o, "playerName") == name and o:IsVisible() end)
    end
    -- Shift-clicks an item in your bags: the game offers its link to whatever
    -- takes links (the chat box, or an addon's box that has the focus). If
    -- nothing says it took it, and it's a stack ("stack" more than 1), the game
    -- opens the popup to split the stack. Addons can't say they took it: they
    -- can only listen in (hooksecurefunc).
    function game.ShiftClickItem(id, stack)
        local taken = env.ChatFrameUtil.InsertLink(game.ItemLink(id))
        if not taken and (stack or 1) > 1 then
            env.StackSplitFrame:Show()
        end
    end
    -- The game draws the next frame: timers from C_Timer.After(0, ...) run.
    function game.NextFrame()
        local due = {}
        for i = #game.later, 1, -1 do
            if game.later[i].due <= Now() then
                table.insert(due, 1, table.remove(game.later, i))
            end
        end
        for _, timer in ipairs(due) do timer.fn() end
    end
    -- Clicks into an edit box and types: replaces the text if it's selected, adds to it if not.
    function game.Type(box, keys)
        box:SetFocus()
        if env.StackSplitFrame:IsShown() then
            return   -- the stack-split popup takes the keys: the box gets nothing
        end
        box._text = box._selected and keys or (box._text .. keys)
        box._selected = false
        Run(box, "OnTextChanged", true)   -- true: you typed it
    end
    -- Presses Enter in an edit box.
    function game.PressEnter(box)
        assert(box._scripts.OnEnterPressed, "Enter does nothing here")(box)
    end
    -- Every text you can see in the window right now (labels and buttons), without color codes.
    function game.Texts()
        local texts = {}
        for _, o in ipairs(game.frames) do
            if (o._kind == "FontString" or o._kind == "Button") and o:IsVisible() and o._text ~= "" then
                table.insert(texts, FakeGame.Plain(o._text))
            end
        end
        return texts
    end
    -- What this game knows of a player's profession: "89/150" (read by their
    -- game), "hand 75" (entered by hand), or "-" (nothing).
    function game.Skill(owner, id)
        local player = game.ns.db.players[owner]
        local entry = player and player.professions and player.professions[id]
        if not entry then
            return "-"
        end
        return entry.skill and (entry.skill .. "/" .. entry.max) or ("hand " .. entry.max)
    end
    -- The visible texts that contain "part".
    function game.Visible(part)
        local found = {}
        for _, text in ipairs(game.Texts()) do
            if text:find(part, 1, true) then table.insert(found, text) end
        end
        return found
    end

    ---------------------------------------------------------------- load the addon
    -- Like the game: every file in the .toc, in order, all sharing one table (ns).
    -- The libraries are faked above (LibStub).
    game.ns = {}
    for line in io.lines(options.folder .. "IPforEVER.toc") do
        if line:match("%.lua$") and not line:match("^Libs/") then
            LoadInto(options.folder .. line, env)("IPforEVER", game.ns)
        end
    end
    return game
end

-- Text without WoW's color codes and link codes, the way you see it:
-- "|cff33ff99IPforEVER:|r hi" -> "IPforEVER: hi", "|Hitem:5631|h[Rage Potion]|h" -> "[Rage Potion]".
function FakeGame.Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

-- Prints one check, lined up, and stops everything at the first one that's wrong.
function FakeGame.Check(what, actual, expected)
    local _, accents = what:gsub("[\128-\191]", "")   -- letters like ö take two bytes, but one column
    local padding = string.rep(" ", math.max(1, 63 - (#what - accents)))
    if actual == expected then
        print(what .. padding .. "ok")
    else
        print(what .. padding .. "WRONG: " .. tostring(actual) .. ", expected " .. tostring(expected))
        os.exit(1)
    end
end

return FakeGame
