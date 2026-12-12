-- Locale.lua
-- The addon's texts in your game's language.
--
-- The code writes every text in English, inside L[...]:
--     note:SetText(L["Nobody yet"])
--     info:SetText(string.format(L["%s: nobody is free."], when))
-- In a German game, L["Nobody yet"] gives "Noch niemand". Any text without a
-- translation stays English, so nothing is ever blank.
--
-- Adding a text: put it in L[ ] in the code, then add its German here.
-- lua Tests/run.lua finds every such text in the code and fails if one has
-- no German text (see Tests/LocaleTests.lua). Keep the placeholders (%s, %d) in
-- the same order as in English: string.format fills them in order.
--
-- Like Planner.lua, this file uses no game functions. Data.lua picks the
-- language with GetLocale() and puts the result in ns.L.

local _, ns = ...   -- in the game: the addon's name and shared table; outside: nothing

local Locale = {}

-- The translations, by the game's language code. English needs none.
Locale.TRANSLATIONS = {}

Locale.TRANSLATIONS.deDE = {
    -- The week (Data.lua)
    ["Mon"] = "Mo",
    ["Tue"] = "Di",
    ["Wed"] = "Mi",
    ["Thu"] = "Do",
    ["Fri"] = "Fr",
    ["Sat"] = "Sa",
    ["Sun"] = "So",

    -- The window: player list and header (UI.lua)
    ["Everyone"] = "Alle",
    ["Level %s"] = "Stufe %s",
    ["No players yet. Your guild members appear here once the game has sent the guild roster."] =
        "Noch keine Spieler. Deine Gildenmitglieder erscheinen hier, sobald das Spiel die Gildenliste geschickt hat.",

    -- The days and the dungeons (TimesTab.lua)
    ["free"] = "frei",
    ["from 20:00"] = "ab 20:00",
    ["not"] = "nicht",
    ["usually"] = "meist",
    ["Next 7 days"] = "Nächste 7 Tage",
    ["Usual week"] = "Gewohnte Woche",
    ["Click an evening to say you're free (or not) on that date only. 'usually': from your usual week."] =
        "Klicke einen Abend an: frei (oder nicht), nur an diesem Tag. „meist“: aus deiner gewohnten Woche.",
    ["Nobody is free."] = "Niemand ist frei.",
    ["%s: nobody is free."] = "%s: Niemand ist frei.",
    ["%s, %d free: %s"] = "%s, %d frei: %s",
    ["Nobody has shared evenings yet. Click your name on the left to enter yours."] =
        "Noch niemand hat Abende geteilt. Klicke links auf deinen Namen, um deine einzutragen.",
    ["%s has no dungeons ticked."] = "%s hat keine Dungeons abgehakt.",
    ["Nobody has entered evenings in the last 30 days. Click your name on the left to enter yours."] =
        "In den letzten 30 Tagen hat niemand Abende eingetragen. Klicke links auf deinen Namen, um deine einzutragen.",
    ["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."] =
        "Von %s selbst geteilt (über IPforEVER), %s. Über 30 Tage alt: zählt bei Alle nicht mit.",
    ["Your evenings and dungeons are over 30 days old and don't count for Everyone. Still right?"] =
        "Deine Abende und Dungeons sind über 30 Tage alt und zählen bei Alle nicht mit. Stimmen sie noch?",
    ["Still right"] = "Stimmt noch",
    ["The Group Finder hasn't listed any dungeons yet. Close this window and open it again in a moment."] =
        "Die Gruppensuche hat noch keine Dungeons geliefert. Schließe dieses Fenster und öffne es gleich noch einmal.",

    -- Professions tab (ProfessionsTab.lua)
    ["Professions"] = "Berufe",
    ["Crafting"] = "Herstellung",
    ["Gathering"] = "Sammeln",
    ["Secondary skills"] = "Sekundäre Fertigkeiten",
    ["Apprentice"] = "Lehrling",
    ["Journeyman"] = "Geselle",
    ["Expert"] = "Experte",
    ["Artisan"] = "Fachmann",
    ["%s or %s"] = "%s oder %s",
    ["%s and %s"] = "%s und %s",
    ["gathers for %s"] = "sammelt für %s",
    ["materials from %s"] = "braucht %s",   -- like the tip "Alchimie (...) braucht Kräuterkunde"
    ["%s's professions"] = "Berufe von %s",
    ["Who has which profession"] = "Wer welchen Beruf hat",
    ["Nobody yet"] = "Noch niemand",
    ["This is you: read from the game whenever your skills change, and shared with guild members who use IPforEVER."] =
        "Das bist du: aus dem Spiel gelesen, sobald sich deine Fertigkeiten ändern, und mit Gildenmitgliedern geteilt, die IPforEVER nutzen.",
    ["Shared by %s's own IPforEVER, %s."] = "Von %s selbst geteilt (über IPforEVER), %s.",
    ["One of your characters: read from the game when you play %s."] =
        "Einer deiner Charaktere: Die Berufe kommen aus dem Spiel, sobald du mit %s spielst.",
    ["%s has no professions yet."] = "%s hat noch keine Berufe.",
    ["If %s installs IPforEVER, their own professions arrive by themselves."] =
        "Wenn %s IPforEVER installiert, kommen die Berufe von selbst.",
    ["Main professions: %d, but a character can only learn 2."] =
        "Hauptberufe: %d, aber ein Charakter kann nur 2 lernen.",
    ["Main professions (crafting and gathering): %d of 2."] = "Hauptberufe (Herstellung und Sammeln): %d von 2.",
    ["Nobody has shared professions yet. They arrive from each player's own IPforEVER."] =
        "Noch hat niemand Berufe geteilt. Sie kommen vom IPforEVER der Spieler selbst.",
    ["%s (%s) needs %s, which nobody has yet."] = "%s (%s) braucht %s, das hat aber noch niemand.",
    ["Nobody has %s yet."] = "Noch niemand hat %s.",

    -- The Need tab (WishesTab.lua; "wishes" in the code), and Data.lua for items
    ["Need"] = "Bedarf",
    ["What the guild needs"] = "Was die Gilde braucht",
    ["What you need"] = "Was du brauchst",
    ["What %s needs"] = "Was %s braucht",
    ["How many:"] = "Wie viele:",
    ["Add"] = "Eintragen",
    ["Item %d"] = "Gegenstand %d",
    ["for %s"] = "für %s",
    ["Bringing it: %s"] = "Bringt es mit: %s",
    ["Nobody has promised it yet."] = "Noch hat es niemand zugesagt.",
    ["You can make it."] = "Du kannst es herstellen.",
    ["You have %d."] = "Du hast %d.",
    ["Shift-click an item (bags, chat, profession window) to put it in the box, or type its item ID. Right-click an entry to take it off the list."] =
        "Umschalt-Klick auf einen Gegenstand (Taschen, Chat, Berufsfenster) setzt ihn ins Feld, oder gib seine Gegenstands-ID ein. Rechtsklick nimmt einen Eintrag wieder heraus.",
    ["Click an entry to promise you'll bring it; click again to take the promise back."] =
        "Klicke auf einen Eintrag, um zuzusagen, dass du es mitbringst; noch einmal klicken nimmt die Zusage zurück.",
    ["To add what you need, click your name on the left."] = "Um einzutragen, was du brauchst, klicke links auf deinen Namen.",
    ["Nobody needs anything yet."] = "Noch braucht niemand etwas.",
    ["Nothing entered yet."] = "Noch nichts eingetragen.",
    ["%s needs nothing."] = "%s braucht nichts.",
    ["Each player enters what they need, in their own IPforEVER."] = "Was man braucht, trägt jeder selbst ein, in seinem eigenen IPforEVER.",
    ["Click: I'll bring it"] = "Klick: Ich bringe es mit",
    ["Click: take back your promise"] = "Klick: Zusage zurücknehmen",
    ["Right-click: take it off your list"] = "Rechtsklick: von der Liste nehmen",
    ["That's not an item. Shift-click one into the box, or type its item ID."] =
        "Das ist kein Gegenstand. Setze einen per Umschalt-Klick ins Feld oder gib seine Gegenstands-ID ein.",
    ["You have %d entries already. Take one off first."] = "Du hast schon %d Einträge. Nimm erst einen heraus.",
    ["You have promised %d things already. Bring something first, or take a promise back."] =
        "Du hast schon %d Zusagen. Bring erst etwas oder nimm eine zurück.",
    ["%s needs %s x%d: you can make it. Open /ip to promise it."] = "%s braucht %s x%d: Du kannst es herstellen. Öffne /ip, um es zuzusagen.",
    ["%s needs %s x%d: you have %d. Open /ip to promise it."] = "%s braucht %s x%d: Du hast %d. Öffne /ip, um es zuzusagen.",
    ["... and %d more you could help with. Open /ip to see them."] =
        "... und %d weitere, bei denen du helfen kannst. Öffne /ip, um sie zu sehen.",

    -- Times & Appointments tab (TimesTab.lua) and appointments in chat (AppointmentsChat.lua)
    ["Best evening so far: %s, %d free. Click an evening to plan it."] =
        "Bester Abend bisher: %s, %d frei. Klicke auf einen Abend, um ihn zu planen.",
    ["Best evening so far: %s, %d free; %d of them want %s. Click an evening to plan it."] =
        "Bester Abend bisher: %s, %d frei; %d davon wollen: %s. Klicke auf einen Abend, um ihn zu planen.",
    ["Nothing planned yet. Click an evening above to plan a dungeon run or a meetup."] =
        "Noch nichts geplant. Klicke oben auf einen Abend, um einen Dungeon-Run oder ein Treffen zu planen.",
    ["They want to do: %s"] = "Das wollen sie machen: %s",
    ["What %s wants to do"] = "Was %s machen will",
    ["What %s wants to do (click to tick)"] = "Was %s machen will (zum Abhaken anklicken)",
    ["Times & Appointments"] = "Zeit & Termine",
    ["Click your answer again to take it back."] = "Klicke deine Antwort noch einmal an, um sie zurückzunehmen.",
    ["Click the evenings you can usually play. Guild members with IPforEVER see them."] =
        "Klicke die Abende an, an denen du meistens spielen kannst. Gildenmitglieder mit IPforEVER sehen sie.",
    ["%s hasn't shared any evenings yet. Each player enters their own, in their own IPforEVER."] =
        "%s hat noch keine Abende geteilt. Die trägt jeder selbst ein, in seinem eigenen IPforEVER.",
    ["%s hasn't shared any dungeons yet. Each player enters their own, in their own IPforEVER."] =
        "%s hat noch keine Dungeons geteilt. Die trägt jeder selbst ein, in seinem eigenen IPforEVER.",
    ["What's planned"] = "Was geplant ist",
    ["When:"] = "Wann:",
    ["What:"] = "Was:",
    ["Title:"] = "Titel:",
    ["Plan"] = "Planen",
    ["Today"] = "Heute",
    ["Tomorrow"] = "Morgen",
    ["a dungeon"] = "ein Dungeon",
    ["planned by %s"] = "geplant von %s",
    ["Tank"] = "Tank",
    ["Healer"] = "Heiler",
    ["Damage"] = "Schaden",
    ["Maybe"] = "Vielleicht",
    ["No"] = "Nein",
    ["Tank %d, Healer %d, Damage %d, Maybe %d"] = "Tank %d, Heiler %d, Schaden %d, Vielleicht %d",
    ["You: %s"] = "Du: %s",
    ["%s: %s"] = "%s: %s",
    ["Cancel"] = "Streichen",
    ["Really cancel?"] = "Wirklich streichen?",
    ["Pick a dungeon with the arrows, or type a title."] = "Wähle mit den Pfeilen einen Dungeon oder gib einen Titel ein.",
    ["That time is over already. Pick a later one."] = "Diese Zeit ist schon vorbei. Wähle eine spätere.",
    ["You can plan up to two weeks ahead."] = "Du kannst bis zu zwei Wochen im Voraus planen.",
    ["You have an appointment at that time already."] = "Zu dieser Zeit hast du schon einen Termin.",
    ["You have %d appointments planned already. Cancel one first."] =
        "Du hast schon %d Termine geplant. Streiche erst einen.",
    ["You have answered %d appointments already. Take an answer back first."] =
        "Du hast schon %d Termine beantwortet. Nimm erst eine Antwort zurück.",
    ["New appointment: %s, %s, planned by %s. Open /ip to answer."] =
        "Neuer Termin: %s, %s, geplant von %s. Öffne /ip, um zu antworten.",
    ["Today at %s: %s, planned by %s. %s."] = "Heute um %s: %s, geplant von %s. %s.",
    ["In %d minutes: %s, planned by %s. %s."] = "In %d Minuten: %s, geplant von %s. %s.",

    -- How long ago (Sharing.lua). No dot after Min/Std: the sentence around them ends with one.
    ["just now"] = "gerade eben",
    ["%d min ago"] = "vor %d Min",
    ["%d h ago"] = "vor %d Std",
    ["1 day ago"] = "vor 1 Tag",
    ["%d days ago"] = "vor %d Tagen",

    -- Minimap button and /ip commands (Main.lua)
    ["IPforEVER only works in the guild %s for now."] = "IPforEVER funktioniert vorerst nur in der Gilde %s.",
    ["Click to open or close the window."] = "Klicken: Fenster öffnen oder schließen.",
    ["Drag to move this button."] = "Ziehen: diesen Knopf verschieben.",
    ["Minimap button hidden. Type /ip minimap to show it again."] =
        "Minikarten-Knopf ausgeblendet. Mit /ip minimap kommt er wieder.",
    ["Minimap button shown."] = "Minikarten-Knopf eingeblendet.",
    ["Commands:"] = "Befehle:",
    ["/ip - open or close the window"] = "/ip - Fenster öffnen oder schließen",
    ["/ip minimap - hide or show the minimap button"] = "/ip minimap - Minikarten-Knopf aus- oder einblenden",
    ["/ip test - run the addon's tests"] = "/ip test - die Tests des Addons ausführen",
}

-- The texts for one language: a table where L["Everyone"] gives the
-- translation, or "Everyone" itself when there is none (or no table at all).
function Locale.New(translations)
    translations = translations or {}
    return setmetatable({}, {
        __index = function(_, text)
            return translations[text] or text
        end,
    })
end

if ns then
    ns.Locale = Locale
end
return Locale
