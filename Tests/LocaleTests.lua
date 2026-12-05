-- Tests/LocaleTests.lua
-- Tests for Locale.lua: the addon's texts in German.
--
-- Run them in the game with /ip test, or outside it with Tests/run.lua.
-- Outside the game, run.lua also collects every L["..."] in the code
-- (codeKeys), so two more tests check that the German table matches the code.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

-- subject: { Locale = Locale, codeKeys = { "Everyone", ... } or nil }
local function DefineTests(subject, test, expect)
    local Locale, codeKeys = subject.Locale, subject.codeKeys
    local German = Locale.TRANSLATIONS.deDE

    -- The placeholders in a text, in order: "%s, %d free: %s" -> { "%s", "%d", "%s" }.
    local function Placeholders(text)
        local found = {}
        for placeholder in text:gmatch("%%[-+ #0-9.]*[%a%%]") do
            table.insert(found, placeholder)
        end
        return found
    end

    -- The keys of a table, A to Z, so failures list them in a fixed order.
    local function Sorted(list)
        table.sort(list)
        return list
    end

    test("New gives the translation, or the English text when there is none", function()
        local L = Locale.New({ Everyone = "Alle" })
        expect(L["Everyone"], "Alle")
        expect(L["Nobody yet"], "Nobody yet")                -- not translated: stays English
        expect(Locale.New(nil)["Everyone"], "Everyone")      -- an English game has no table
    end)

    test("German texts keep the English placeholders, in the same order", function()
        -- string.format fills the placeholders in order, so a sentence that
        -- reads "%s ... %d" in English must read "%s ... %d" in German too.
        expect(Placeholders("%s, %d free: %s"), { "%s", "%d", "%s" })
        local wrong = {}
        for english, german in pairs(German) do
            if type(german) ~= "string" or german == ""
                or table.concat(Placeholders(english), " ") ~= table.concat(Placeholders(german), " ") then
                table.insert(wrong, english)
            end
        end
        expect(Sorted(wrong), {})
    end)

    if codeKeys then
        test("Every text the addon shows has a German translation", function()
            local missing = {}
            for _, key in ipairs(codeKeys) do
                if not German[key] then
                    table.insert(missing, key)
                end
            end
            expect(Sorted(missing), {})
        end)

        test("Every German translation is still used in the code", function()
            -- Catches a translation left behind when an English text changes.
            local used = {}
            for _, key in ipairs(codeKeys) do
                used[key] = true
            end
            local unused = {}
            for key in pairs(German) do
                if not used[key] then
                    table.insert(unused, key)
                end
            end
            expect(Sorted(unused), {})
        end)
    end
end

if ns then
    ns.DefineLocaleTests = DefineTests
end
return DefineTests
