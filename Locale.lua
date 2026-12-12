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

    -- Dungeons tab (DungeonsTab.lua)
    ["Dungeons"] = "Dungeons",
    ["free"] = "frei",
    ["not"] = "nicht",
    ["usually"] = "meist",
    ["Next 7 days"] = "Nächste 7 Tage",
    ["Usual week"] = "Gewohnte Woche",
    ["Click a time to say you're free (or not) on that date only. 'usually': from your usual week."] =
        "Klicke eine Zeit an: frei (oder nicht), nur an diesem Tag. „meist“: aus deiner gewohnten Woche.",
    ["Nobody is free."] = "Niemand ist frei.",
    ["%s: nobody is free."] = "%s: Niemand ist frei.",
    ["%s, %d free: %s"] = "%s, %d frei: %s",
    ["Best time so far: %s, %d free. Click a time to plan it."] =
        "Beste Zeit bisher: %s, %d frei. Klicke auf eine Zeit, um sie zu planen.",
    ["Nobody has shared times yet. Click your name on the left to enter yours."] =
        "Noch niemand hat Zeiten geteilt. Klicke links auf deinen Namen, um deine einzutragen.",
    ["%s hasn't shared any times or dungeons yet. Each player enters their own, in their own IPforEVER."] =
        "%s hat noch keine Zeiten oder Dungeons geteilt. Die trägt jeder selbst ein, in seinem eigenen IPforEVER.",
    ["Click the times you can usually play, and tick the dungeons you still need. Guild members with IPforEVER see them."] =
        "Klicke die Zeiten an, zu denen du meistens spielen kannst, und hake die Dungeons ab, die dir noch fehlen. Gildenmitglieder mit IPforEVER sehen sie.",
    ["Dungeons %s still needs (click to tick)"] = "Offene Dungeons von %s (klicken zum Abhaken)",
    ["Dungeons %s still needs"] = "Offene Dungeons von %s",
    ["%s has no dungeons ticked."] = "%s hat keine Dungeons abgehakt.",
    ["Nobody has entered times in the last 30 days. Click your name on the left to enter yours."] =
        "In den letzten 30 Tagen hat niemand Zeiten eingetragen. Klicke links auf deinen Namen, um deine einzutragen.",
    ["Shared by %s's own IPforEVER, %s. Over 30 days old: not counted for Everyone."] =
        "Von %s selbst geteilt (über IPforEVER), %s. Über 30 Tage alt: zählt bei Alle nicht mit.",
    ["Your times and dungeons are over 30 days old and don't count for Everyone. Still right?"] =
        "Deine Zeiten und Dungeons sind über 30 Tage alt und zählen bei Alle nicht mit. Stimmen sie noch?",
    ["Still right"] = "Stimmt noch",
    ["What the players free on %s still need"] = "Was die am %s freien Spieler noch brauchen",
    ["What everyone still needs"] = "Was alle noch brauchen",
    ["The players free then have no dungeons ticked."] = "Die Spieler, die dann frei sind, haben keine Dungeons abgehakt.",
    ["No dungeons ticked yet. Click your name on the left and tick the ones you still need."] =
        "Noch keine Dungeons abgehakt. Klicke links auf deinen Namen und hake die ab, die dir noch fehlen.",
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

    -- Wishes tab (WishesTab.lua, and Data.lua for items)
    ["Wishes"] = "Wünsche",
    ["What the guild wishes for"] = "Was sich die Gilde wünscht",
    ["Your wishes"] = "Deine Wünsche",
    ["%s's wishes"] = "Wünsche von %s",
    ["How many:"] = "Wie viele:",
    ["Add wish"] = "Wünschen",
    ["Item %d"] = "Gegenstand %d",
    ["for %s"] = "für %s",
    ["Bringing it: %s"] = "Bringt es mit: %s",
    ["Nobody has promised it yet."] = "Noch hat es niemand zugesagt.",
    ["You can make it."] = "Du kannst es herstellen.",
    ["You have %d."] = "Du hast %d.",
    ["Shift-click an item (bags, chat, profession window) to put it in the box, or type its item ID. Right-click a wish to take it off the list."] =
        "Umschalt-Klick auf einen Gegenstand (Taschen, Chat, Berufsfenster) setzt ihn ins Feld, oder gib seine Gegenstands-ID ein. Rechtsklick nimmt einen Wunsch wieder heraus.",
    ["Click a wish to promise you'll bring it; click again to take the promise back."] =
        "Klicke auf einen Wunsch, um zuzusagen, dass du ihn bringst; noch einmal klicken nimmt die Zusage zurück.",
    ["To make a wish, click your name on the left."] = "Um dir etwas zu wünschen, klicke links auf deinen Namen.",
    ["Nobody wishes for anything yet."] = "Noch wünscht sich niemand etwas.",
    ["No wishes yet."] = "Noch keine Wünsche.",
    ["%s has no wishes."] = "%s hat keine Wünsche.",
    ["Each player makes their own wishes, in their own IPforEVER."] =
        "Wünsche macht jeder selbst, in seinem eigenen IPforEVER.",
    ["Click: I'll bring it"] = "Klick: Ich bringe es mit",
    ["Click: take back your promise"] = "Klick: Zusage zurücknehmen",
    ["Right-click: take it off your list"] = "Rechtsklick: von der Liste nehmen",
    ["That's not an item. Shift-click one into the box, or type its item ID."] =
        "Das ist kein Gegenstand. Setze einen per Umschalt-Klick ins Feld oder gib seine Gegenstands-ID ein.",
    ["You have %d wishes already. Take one off first."] = "Du hast schon %d Wünsche. Nimm erst einen heraus.",
    ["You have promised %d things already. Bring something first, or take a promise back."] =
        "Du hast schon %d Zusagen. Bring erst etwas oder nimm eine zurück.",
    ["%s wishes for %s x%d: you can make it. Open /ip to promise it."] =
        "%s wünscht sich %s x%d: Du kannst es herstellen. Öffne /ip, um es zuzusagen.",
    ["%s wishes for %s x%d: you have %d. Open /ip to promise it."] =
        "%s wünscht sich %s x%d: Du hast %d. Öffne /ip, um es zuzusagen.",
    ["... and %d more you could help with. Open /ip to see them."] =
        "... und %d weitere, bei denen du helfen kannst. Öffne /ip, um sie zu sehen.",

    -- Appointments tab (AppointmentsTab.lua, and the button on the Dungeons tab)
    ["Appointments"] = "Termine",
    ["What's planned"] = "Was geplant ist",
    ["Your appointments"] = "Deine Termine",
    ["%s's appointments"] = "Termine von %s",
    ["Nothing planned yet. To plan a dungeon run or a meetup, click your name on the left."] =
        "Noch ist nichts geplant. Um einen Dungeon-Run oder ein Treffen zu planen, klicke links auf deinen Namen.",
    ["Answer with the buttons under an appointment; click your answer again to take it back. To plan one, click your name on the left."] =
        "Antworte mit den Knöpfen unter einem Termin; noch einmal klicken nimmt die Antwort zurück. Um selbst einen zu planen, klicke links auf deinen Namen.",
    ["Plan a dungeon run or a meetup: pick the day and time, then a dungeon or a title of your own. Guild members with IPforEVER see it. Below: what you planned, and what you're coming to."] =
        "Plane einen Dungeon-Run oder ein Treffen: Wähle Tag und Uhrzeit, dann einen Dungeon oder einen eigenen Titel. Gildenmitglieder mit IPforEVER sehen ihn. Darunter: was du geplant hast und wo du dabei bist.",
    ["%s hasn't planned anything, and isn't coming to anything yet."] = "%s hat noch nichts geplant und ist noch nirgends dabei.",
    ["What %s planned, and what they're coming to."] = "Was %s geplant oder zugesagt hat.",
    ["When:"] = "Wann:",
    ["What:"] = "Was:",
    ["Title:"] = "Titel:",
    ["Plan"] = "Planen",
    ["Plan this time"] = "Termin planen",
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
