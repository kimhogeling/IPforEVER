# IPforEVER

A World of Warcraft addon for our guild **&lt;IPforEVER&gt;** on WoW Forever (game version 1.60.1, interface 16001).
It helps us play together: who has time which evening, what they want to do, appointments to actually meet
up, what people need and who brings it, and who has which profession.

> **Status:** early and in progress. Professions, free evenings, the dungeons people want to do, what people
> need, promises, appointments and answers to them are shared between guild members who use IPforEVER.

## What it does

The window has a player list on the left (filled from the guild roster) and three tabs.
It speaks German when your game is set to German, and English otherwise. The screenshots below show
the German window.

### Times & Appointments

The first tab: who is free when, what they want to do, and what's planned. Doing things together starts here.
We meet in the evening, from 20:00, so there's one row: the evenings.

- The evenings open on the **next 7 days**, today first, with their dates. Pick your name and click an
  evening to say you're free then (or, on an evening you're usually free, not this time): that counts for that
  date only.
- **Usual week** (top right) switches to Monday to Sunday: click the evenings you can usually play. In the next
  7 days they show as "usually", unless you said otherwise for that date.
- Below your evenings: **what you want to do**. Tick the dungeons, from those at your level or within 2 levels.
  Someone else's page shows what they ticked. A player counts for a dungeon only while their level fits it: on
  their page, a dungeon they're too high for shows in grey.
- Pick **Everyone** to see how many players are free each evening. Hover one to see who. The line below
  suggests the best evening, and which dungeon most of the players free then want.
- In the next 7 days, an evening with an appointment has a **gold strip** at the bottom; hover it to see
  what's planned. Whoever planned it, or answered Tank, Healer or Damage, counts as free that evening
  (Maybe and No don't). On a player's page, the strip marks the evenings they plan or come to.
- On **Everyone**, click an evening to plan something then: who is free, what they want to do together, and a
  form, set to 20:00 and the dungeon most of them want. Change the day, the time or the dungeon with the arrows,
  or pick a title of your own, like "Guild outing". Click **Plan**. You can plan up to two weeks ahead, and have
  up to 3 planned. Click the evening again to close the form.
- Below, everything planned. Answer with **Tank**, **Healer**, **Damage**, **Maybe** or **No**. Click your
  answer again to take it back. Everyone sees how many come in each role; hover an appointment to see who. You
  can have up to 4 answers at a time.
- Your own appointment has a **Cancel** button: click it twice. Answers to it then disappear by themselves.
- Chat tells you about new appointments you haven't answered yet, and at login about yours today. 15 minutes
  before one you planned or are coming to, it reminds you. An appointment disappears 3 hours after it started.
- Evenings and dungeons nobody changed for **30 days** don't count for **Everyone**: that player may have
  stopped playing. Their page says so. On your own page, the **Still right** button makes yours count again, or
  just change them.
- Your evenings and dungeons are shared with the guild (see below). Everyone enters their own: on someone
  else's page you see theirs, as their own IPforEVER shared them, but you can't change them.

![The Times & Appointments tab in German for Everyone (Alle), the next 7 days: how many are free each evening, gold strips on the two evenings with an appointment, the best evening with the dungeon most want, and the two appointments with their answer buttons](docs/times.webp)

![The Times & Appointments tab in German on a player's own page (Halsin Pierog): the next 7 days with one evening free for that date, one usually free, gold strips on the evenings with an appointment, and the dungeons the player wants to do, ticked](docs/times-player.webp)

### Need (Bedarf)

What players need, and who brings it. In the code (and the saved data) these are still called "wishes".

- On your own page, shift-click an item into the box (from your bags, chat or a profession window), or type
  its item ID. Say how many and click **Add**. Once you have it, right-click the entry to take it off
  your list. You can have up to 12 entries.
- On someone else's page, or on **Everyone**, click an entry to promise you'll bring it. The entry then says
  who brings it. Click again to take the promise back. You can have up to 5 promises.
- Your game tells you in chat about things others need that you could help with: items you have in your bags
  or bank, or that one of your professions can make (it learns that when you open the profession's window).
  It tells you about each one once per login.
- Entries nobody touched for 30 days are hidden from the others. When an entry comes off its list, the
  promises to it disappear by themselves.
- What players need, and the promises, are shared with the guild. Everyone enters their own: you can't enter
  them for someone else.

![The Need tab, then called Wishes (Wünsche), in German for Everyone (Alle): what the guild needs, each with its item, how many, who needs it, and who promised to bring it](docs/wishes.webp)

![The Need tab, then called Wishes (Wünsche), in German on a player's own page (Halsin Pierog): the box with a shift-clicked item, how many, the button to add it, and what the player needs, none promised yet](docs/wishes-player.webp)

### Professions

- Your characters fill themselves in from the game whenever you play them, and are shared with the guild.
- Pick a player to see the professions they have, with their skills, as their own IPforEVER shared them.
  There's nothing to click: only a player's own game knows their professions. Your own page lists every
  profession, also the ones you don't have.
- **Everyone** lists who has each profession, highest skill first. It also gives tips, like a crafter whose materials nobody gathers, or professions nobody has yet.

![The Professions tab in German for Everyone (Alle): each profession with who has it and their skill, and which professions gather for which](docs/professions.webp)

![The Professions tab in German on a player's own page (Halsin Pierog): a note that it's read from the game and shared, the count of main professions, and every profession, with the skill in the ones the player has](docs/professions-player.webp)

### Sharing with the guild

Everyone who installs IPforEVER shares their own data automatically: the professions their addon reads
from the game, the free evenings and dungeons they enter for themselves, what they need
and their promises, and their appointments and answers. It goes over the guild's hidden addon channel. Nobody sees these messages in chat.

- **Only in our guild.** For now, IPforEVER works in the guild <IPforEVER> only. With a character in another
  guild (or none) it stays quiet: it sends nothing, takes in nothing, and changes no saved data. `/ip` says so.
- **Everyone enters their own.** You can only change your own characters' evenings, dungeons and what they need.
  Versions before 0.7 let you type in other players' data too. That was never shared, and it's removed when
  you log in with 0.7 or newer.
- **The newest data wins.** Each piece of data comes with the time it was read or entered.
- **Messages only reach players who are online.** The server doesn't keep them. But every addon passes
  on what it knows: when someone comes online, it asks the others, and they answer with the newest data
  they have. So you get a colleague's data even if you never play at the same time, as long as
  someone else was online with both of you.
- **It sends only a little.** One short message every couple of seconds at most, so it stays well below
  the server's limit.
- **Your own data stays yours.** Nobody else's addon can change your professions, free evenings, dungeons,
  what you need, promises, appointments or answers.
- **Your other characters too.** Once you've played a character with IPforEVER, what you enter for it while
  playing another one is shared as well.
- **New computer?** Your free evenings, dungeons, what you need, promises, appointments and answers come back
  from the guild the first time you log in.

The details are in [How data sharing works](#how-data-sharing-works).

## Install

1. On GitLab, open **Deploy → Releases** and download the newest `IPforEVER-<version>.zip`.
2. Unzip it. It holds one folder, **`IPforEVER`**. Put that folder into
   `World of Warcraft/_forever_/Interface/AddOns/`.
3. Start the game. If the addon doesn't show up, check the **AddOns** button on the character selection screen.

**To update:** close the game, move the old `IPforEVER` folder to the Trash, put the new one in its place,
and start the game. Your saved data (evenings, what you need and so on) is kept in the game's `WTF` folder, not
in the addon's folder, so it stays.

### For developers: the source code

The release zip leaves out the developer files (the tests that run on your Mac, `CLAUDE.md`, the
screenshots). To work on the addon, get the whole project instead, in one of two ways:

- Download **Code → Download source code → zip** on GitLab. It unpacks as something like `ipforever-main`:
  rename the folder to exactly **`IPforEVER`**. The folder name must match the `.toc` file inside it
  (`IPforEVER.toc`), or the game ignores the addon.
- Clone the project with git (see below).

With git (macOS):

```bash
cd "/Applications/World of Warcraft/_forever_/Interface/AddOns"
git clone ssh://git@gitlab.ipit.rocks:2222/interpersonal/ipforever.git IPforEVER
```

To update, run `git pull` in that folder (or download the zip again), then restart the game. A `/reload`
is enough when no files were added, but the game only picks up new files on a full start.

## Commands

| Command | What it does |
| --- | --- |
| `/ip` | Open or close the window (the minimap button does the same) |
| `/ip minimap` | Hide or show the minimap button |
| `/ip test` | Run the addon's tests in the game |

`/ipf` and `/ipforever` work the same way, in case another addon ever takes `/ip`.

## Development

The addon is written test-first. Game-independent logic lives in plain Lua files that also run outside the game:

| File | What's in it |
| --- | --- |
| `IPforEVER.toc` | The addon's name, saved variables, and the files to load, in order |
| `Locale.lua` | The German texts, by their English text (no game functions) |
| `Planner.lua` | Availability and dungeon logic (no game functions) |
| `Professions.lua` | Profession list, ranks, who has what, supply tips (no game functions) |
| `Sharing.lua` | The messages addons send each other, which data wins, the outbox (no game functions) |
| `Wishes.lua` | Wishes, promises, which wishes are open, and who can help (no game functions) |
| `Appointments.lua` | Appointments and answers: planning, signing up, what's coming up, reminders, dates (no game functions) |
| `Data.lua` | Saved data, guild roster, Group Finder dungeons, your own professions and characters, items and recipes |
| `UI.lua` | The window, the player list, and the tabs |
| `TimesTab.lua`, `WishesTab.lua`, `ProfessionsTab.lua` | One page per tab, in this order |
| `AppointmentsChat.lua` | Appointments in chat: new ones, yours today, the reminder |
| `Comm.lua` | Sends and receives professions, free times, dungeons, wishes, promises, appointments and answers over the guild's addon channel |
| `Main.lua` | Startup, events, minimap button, slash commands |
| `Tests/` | A tiny test harness and the tests for `Locale.lua`, `Planner.lua`, `Professions.lua`, `Sharing.lua`, `Wishes.lua` and `Appointments.lua`; `FakeGame.lua`, a fake WoW to run the whole addon on your Mac; and two tests that use it: `WindowTest.lua` (the window, in English and German) and `GuildSimulation.lua` (a guild of fake games sharing with each other) |
| `Libs/` | Embedded libraries (see below) |
| `docs/` | The screenshots in this README (the game ignores this folder) |
| `.gitattributes` | What the release zip leaves out: the files only needed for development |
| `Makefile` | `make check` (the tests in Docker), `make test`, `make zip` and `make release` |
| `CLAUDE.md` | Rules for working on the addon with Claude Code: workflow, Lua 5.1, Forever quirks (useful for people too) |

### Set your editor to Lua 5.1

WoW addons run on **Lua 5.1**, in every WoW version, Forever included. Tell your editor so, and it warns you
about newer Lua features that would break in the game:

- **IntelliJ and other JetBrains IDEs:** when the bar "Choose the Lua dialect for this project" appears, pick **Lua 5.1**.
- **VS Code** with the Lua extension (LuaLS): add `"Lua.runtime.version": "Lua 5.1"` to your settings.

Editor settings aren't shared through git (`.idea/` and `.vscode/` are ignored), so everyone sets this once.

### Run the tests

There's no CI on GitLab for this project: **run `make check` before every push.** From the addon folder:

```bash
make check
```

It runs all the tests below in a Docker container (needs Docker Desktop), twice: with **Lua 5.1**, the
game's version, and with Lua 5.4. Then it checks that every file compiles and that no file sets a global by
accident. The container is thrown away afterwards (`--rm`), so nothing piles up. It takes about half a minute.

Without Docker, `make test` runs the same three tests with the Lua on your computer (`brew install lua`).
Or run them one at a time:

```bash
lua Tests/run.lua
```

```bash
lua Tests/WindowTest.lua
```

```bash
lua Tests/GuildSimulation.lua
```

- **`Tests/run.lua`** tests the rules one at a time: the logic files, and that every text has its German version.
  `/ip test` runs the same tests in the game.
- **`Tests/WindowTest.lua`** opens the window in a fake game and clicks through it like a player: all three
  tabs, entering your own evenings and dungeons (and that others' can't be clicked), planning, answering and
  cancelling appointments, shared professions, adding what you need and promising it (shift-clicking an item, too),
  tooltips, chat messages, someone leaving the guild, the minimap button and `/ip`. It does that in an English game and then in a German one, and fails if any English is left in the
  German window. `lua Tests/WindowTest.lua show` also prints every text it sees, handy for proofreading
  the German. Run it whenever you change the window or its texts.
- **`Tests/GuildSimulation.lua`** plays out a few evenings in a guild of fake games. Each one runs the whole
  addon, and they're joined by a fake guild channel with the server's speed limit. It checks that
  professions, free times, dungeons, wishes, promises, appointments and answers get passed on, that an alt's and a new computer's work,
  that hand entries from before 0.7 are removed at login, that made-up
  messages don't stick, that German and French game clients work, and that nobody ever sends too fast. It stops at the first wrong result and prints
  `WRONG: <what it got>, expected <what it should be>`. Run it whenever you change sharing (`Comm.lua`,
  `Sharing.lua`, `Data.lua`). The comments at its top explain how to add a scenario.

Each takes under a second and ends with exit code 0 when everything is fine.

The last two run the whole addon in **`Tests/FakeGame.lua`**, a fake WoW with just enough of the game's
functions. When the addon starts using a game function it doesn't fake yet, they stop with
"attempt to call a nil value": add a fake for it there.

Things to keep in mind:

- **Lua version:** Homebrew installs a newer Lua than the game's 5.1. Keep the code to plain Lua that behaves the same in both; `make check` tests it with Lua 5.1 too.
- **Where data is saved:** in `WTF/Account/<account>/SavedVariables/IPforEVER.lua`. The game writes it when you log out or `/reload`.
- **Renaming the folder:** the saved file is named after the addon folder. Rename the folder only while the game is closed, and move that file along with it.

### Texts and translations

Every text the addon shows is written in English inside `L[...]`, and `Locale.lua` has its German version:

```lua
info:SetText(string.format(L["%s: nobody is free."], when))   -- German: "%s: Niemand ist frei."
```

- **Adding or changing a text:** change it in the code, then add or update its German line in `Locale.lua`.
  `lua Tests/run.lua` fails if a text has no German version, or if a German line is no longer used.
- **Placeholders** (`%s`, `%d`) must stay in the same order in German: Lua 5.1 fills them in order. A test checks this.
- **Write the text itself inside `L[...]`**, not a variable: the test finds the texts by reading the code.
- **Profession and dungeon names** come from the game, already in your language.
- Another language: add a table like `Locale.TRANSLATIONS.deDE` for its code (for example `frFR`).

## How data sharing works

This section is for anyone who changes the sharing code, or wants to know exactly what happens.
That includes an AI assistant helping you. In short:

- Every player's addon shares the professions that player's **own game** read, and the free times,
  dungeons, wishes, promises, appointments and answers that player entered **for themselves**.
- It also passes on everyone else's newest data it knows.
- The newest data wins.

### What is shared, and what isn't

- **Shared:** professions, as a player's own game reads them (skill and rank for each profession).
- **Shared:** free evenings (the usual week, and exceptions for dates of the next 7 days) and the dungeons
  they want to do, as a player enters them on the Times & Appointments tab for themselves, or for another of their own
  characters.
- **Shared:** what a player needs ("wishes" in the code) and promises, as a player makes them on the Need tab for themselves, or for another of
  their own characters.
- **Shared:** appointments a player planned, and a player's answers to appointments (Times & Appointments tab).
- **Nobody enters data for someone else** (since 0.7). Only they know for sure.
- **Not shared:** which items your professions can make, and how many of an item you have. Your game only uses
  them to tell you about wishes you could help with.

### Where the data is kept

In the saved variable `IPforEVERDB.players`, one entry per guild member, under the name the guild roster
uses. On WoW Forever that is the full name with surname, like `"Halsin Pierog"`:

```lua
IPforEVERDB.players["Halsin Pierog"] = {
    class = "DRUID", level = 16, inGuild = true,
    slots = { ["4:evening"] = true },          -- usually free on Thursday evenings (day 1 = Monday, blocks: ns.BLOCKS)
    slotsTime = 1796000000,                    -- when Halsin entered them himself (nil: not shared)
    days = { ["1215:evening"] = true },        -- free on 15 December too, that date only (false: not this time)
    daysTime = 1796000000,
    needs = { [799] = true },                  -- wants to do the Deadmines (Group Finder ID; "needs" from older versions)
    needsTime = 1796000000,                    -- when Halsin ticked them himself (nil: not shared)
    professions = {                            -- by the profession's skill line ID
        [165] = { skill = 89, max = 150 },     -- Leatherworking 89/150
        [129] = { skill = 50, max = 75 },      -- First Aid 50/75
    },
    professionsTime = 1796000000,              -- when Halsin's own game read them (nil: not shared)
    wishes = { [5631] = 5 },                   -- needs 5 Rage Potions (by item ID; the Need tab)
    wishesTime = 1796000000,                   -- when Halsin last changed his wishes
    promises = { ["Ben Jones"] = { [785] = true } },   -- will bring Ben the Mageroyal he wished for
    promisesTime = 1796000000,                 -- when Halsin last changed his promises
    crafts = { Leatherworking = { [4237] = true } },   -- only your own characters: what each profession
}                                              --   can make, read from its window. Never shared.
```

`professionsTime`, `slotsTime`, `daysTime`, `needsTime`, `wishesTime` and `promisesTime` (and the appointments' times, see
`Appointments.lua`) are the realm's clock (`GetServerTime()`, seconds), which is
the same for everyone. They decide which data is newest. Each kind has its own time, so changing your free
times doesn't make your professions "new".

`IPforEVERDB.yourCharacters` lists your characters (by roster name) that you've played since version 0.5.
The saved file is the same for all characters of your account, so this is how the addon knows your alts
(`ns.IsYours`).

These are the skill line IDs: Alchemy 171, Blacksmithing 164, Enchanting 333, Engineering 202,
Leatherworking 165, Tailoring 197, Herbalism 182, Mining 186, Skinning 393, Cooking 185, First Aid 129,
Fishing 356 (`Professions.LIST`). The game's own profession IDs are wrong on Forever, so your professions
are matched to these by their name (see below).

### How your own professions are read

`Data.lua` reads them in two ways, and keeps each profession once: `GetProfessions` / `GetProfessionInfo`, and the character sheet's skill list (`GetSkillLineInfo`).
This happens:

- when the guild roster arrives,
- whenever your skills change (`SKILL_LINES_CHANGED`),
- when you open the window.

The game reports names, in the language your game is set to. The addon recognises:

- **English and German** names: they're in `Professions.LIST` (`name` and `de`).
- **Any other language**, by asking the game for each profession's name with
  `C_TradeSkillUI.GetTradeSkillDisplayName(skill line)` (`Professions.LocalNames`).

Names aren't shared, only skill line IDs, so players with different languages share with each other just
fine. The window shows the names in your game's language.

`Professions.SetFromGame` only gives them a new time when something actually changed, so logging in
doesn't create "new" data.

The game calls you by your first name only (`UnitName("player")` gives `"Halsin"`), but the roster lists
`"Halsin Pierog"`. So the addon finds you in the roster by your character's ID
(`UnitGUID("player")`, see `Planner.OwnName`).

### How free times and dungeons get their time

The Times & Appointments tab only lets you click the evenings and dungeons of your own characters
(`ns.IsYours`). A click
calls `ns.Entered` (`Comm.lua`), which calls `Sharing.Entered`: the record gets the realm's time (always later
than its last one), and is shared 30 seconds later.

Three more cases:

- **Entered before version 0.5:** at login, your own free times and dungeons that have no time get one
  (`Sharing.ClaimOldEntries`), so they're shared. Empty ones don't: sharing "nothing" would wipe out what
  others entered for you.
- **A new computer:** nothing of yours is saved there. When the guild's copy of your free times, dungeons,
  wishes or promises arrives, the addon takes it. Professions aren't taken this way: your game reads them.
- **Entered by hand for others, before version 0.7:** those have no time. At login, right before the addon
  asks the guild for everyone's data, they're removed (`Sharing.DropHandEntries`). What those players shared
  themselves stays, and so does everything of your own characters.

### How wishes and promises work

The Need tab: in the code and the messages, what a player needs is still called a "wish". A player's wishes (`W`) and their promises (`B`, for "bring") are two records of their own, like their free
times: nobody writes into anyone else's. Making a wish, taking one off, or clicking a wish to promise it
calls `ns.Entered`, which gives that record a new time and shares it 30 seconds later.

- **When a wish is done,** the wisher takes it off their list. When the new list arrives at a helper's game,
  the helper's promises to wishes that are gone are dropped, and that is shared too (`Wishes.PruneClosed`,
  called from `ns.WishesChanged`). This also happens at login, for promises to wishes untouched for 30 days
  and to players who left the guild.
- **Who can help** is worked out on each helper's own computer, and never shared: the items your characters'
  professions can make (read with `C_TradeSkillUI` when you open a profession's window, `ns.ReadOwnRecipes`),
  and how many you have in your bags and bank (`C_Item.GetItemCount`).
- **Limits:** 12 wishes of up to 200 each, and 5 promises, so each list fits in one message.
- **Languages:** items are shared by their item ID, so players with different languages share wishes just
  fine. The window and chat show the item's name in your game's language.

### How appointments and answers work

A player's appointments (`A`) and their answers (`S`, for "sign-up") are two records of their own, like
wishes and promises. An appointment is known by who planned it and when it starts (the realm's clock).

- **Answers** are `T` tank, `H` healer, `D` damage, `M` maybe, `N` no.
- **When an appointment is cancelled or over** (3 hours after its start), each player's game drops its
  answers to it, and shares that (`Appointments.PruneClosed` and `DropOver`, called from
  `ns.AppointmentsChanged` when an `A` arrives and at login).
- **Chat** (each once per login): new appointments by others that none of your characters answered; at
  login, today's that you planned or are coming to; and 15 minutes before those (a timer checks every 30 s).
- **Limits:** 3 appointments planned and 4 answers per player, titles of up to 40 bytes without `;` or `|`,
  so each list fits in one message.
- **Times** are shared as the realm's clock; the window and chat show them in your computer's time.

### The messages

The messages are WoW addon messages:

- **Sending:** `C_ChatInfo.SendAddonMessage("IPforEVER", text, "GUILD")`.
- **Receiving:** the `CHAT_MSG_ADDON` event.
- **Who gets them:** only guild members who are online right now and run IPforEVER. The server doesn't
  keep them for later.
- **Your own messages:** they come back to you too, and the addon recognizes them.

A message is one line of text, at most 255 characters, with fields separated by tabs (shown as `\t`):

| Kind | Format | Example | Meaning |
| --- | --- | --- | --- |
| `P` | `P\tname\ttime\tid:skill:max,...` | `P\tHalsin Pierog\t1796000000\t129:50:75,165:89:150` | A player's professions, as their own game read them at `time`. The IDs are sorted. |
| `T` | `T\tname\ttime\tblock=days;...` | `T\tHalsin Pierog\t1796000000\tevening=24` | When a player is usually free: for each time block (A to Z), the days, Monday = 1. Here: Tuesday and Thursday evenings. Today the only block is `evening` (from 20:00); older versions also sent `afternoon` and `late`: those are dropped. Empty: free at no time. |
| `N` | `N\tname\ttime\tid,...` | `N\tHalsin Pierog\t1796000000\t799,1982` | The dungeons a player wants to do, by Group Finder ID, smallest first. Empty: none. |
| `W` | `W\tname\ttime\tid:count,...` | `W\tJörg Weber\t1796000000\t785:20,5631:5` | What a player needs (the Need tab): the item ID and how many, smallest ID first. Here: 20 Mageroyal and 5 Rage Potions. Empty: nothing. |
| `B` | `B\tname\ttime\twisher:id;...` | `B\tAnna Smith\t1796000000\tBen Jones:5631;Jörg Weber:785` | What a player promised to bring, and to whom: by wisher A to Z, then by item ID. Empty: no promises. |
| `A` | `A\tname\ttime\tstart:dID;start:tTitle;...` | `A\tAnna Smith\t1796000000\t1796050800:d799;1796137200:tGuild outing` | A player's appointments: when each starts (the realm's clock), and a dungeon (Group Finder ID) or a title; soonest first. Empty: none. |
| `S` | `S\tname\ttime\tplanner:start:answer;...` | `S\tBen Jones\t1796000000\tAnna Smith:1796050800:T` | A player's answers: whose appointment, when it starts, and `T`, `H`, `D`, `M` or `N`. By planner A to Z, then by start. Empty: none. |
| `D` | `D\tname\ttime\tblock=MMDD±,...;...` | `D\tHalsin Pierog\t1796000000\tevening=1204-,1205+` | A player's exceptions for dates of the next 7 days: for each time block (A to Z), the dates by month and day, `+` free, `-` not this time. Here: not on the evening of 4 December (though usually free then), but on 5 December. Without the year: a `D` older than 8 days counts for nothing. Empty: none. |
| `R` | `R\tid` | `R\t482913` | "I just came online: tell me what you know." The `id` is random for each login, so the addon can ignore its own request when it comes back. |

Anything else is ignored:

- kinds the addon doesn't know,
- missing or non-numeric fields,
- a skill above its rank's maximum,
- more than 20 professions,
- a day other than 1 to 7, or a time block without days,
- more than 60 dungeons,
- more than 12 wishes, a count other than 1 to 200, or more than 5 promises,
- more than 3 appointments, a title longer than 40 bytes or with `|` in it, more than 4 answers, or an
  answer other than `T`, `H`, `D`, `M`, `N`,
- lines longer than 255 characters.

Unknown profession IDs, time blocks and dungeons are kept but not shown.

### Which data wins

When a `P`, `T`, `N`, `W`, `B`, `A`, `S` or `D` message arrives, `Sharing.Apply` decides. Each kind is decided on its own, by its own
time:

1. **Dated more than 5 minutes ahead of the realm's clock:** turned away ("future"). Everyone's game uses
   the same clock (`GetServerTime`), so a real record is never that far ahead: it's made up or broken.
   It isn't stored or passed on. A saved record like that (from before this rule) loses to the next real one.
2. **Newer than ours, or ours has no time (not shared):** it replaces ours ("stored").
3. **Older than ours:** ignored. We send our newer copy back, so the sender catches up ("older").
4. **Same time as ours:** nothing new ("same").
5. **About you:** never stored: you know best. If it's older than yours, yours goes back ("older"). If
   it's different from yours (newer, or the same time with other data), wrong data about you is going
   round: your record gets a time later than theirs, and goes out again, so it wins everywhere
   ("corrected"). If you're offline then, that happens at your next login, when the others answer your
   `R` with what they have.
   One exception: if this computer has no free times, dungeons, wishes or promises of yours yet (no time,
   like on a new computer), the guild's copy is taken ("stored"). Professions about you are ignored until your game has
   read yours ("ignored").
6. **About someone who isn't in our player list** (someone the guild roster never showed us): ignored.

A record without a time (not shared) loses to any record that arrives. Since 0.7 that's only your own
characters' data from older versions, until it gets its time.

### When messages are sent

Logging in includes `/reload`, since the addon starts fresh then.

| When | What | How long it waits |
| --- | --- | --- |
| After logging in, once the guild roster shows who you are | your own `P`, `T`, `N`, `W`, `B`, `A`, `S` and `D` (those that have a time) | 5 s |
| After logging in, once the guild roster shows who you are | `R` | 6 s |
| Your professions changed (a new profession, a skill-up) | your own `P` | 30 s, so a run of skill-ups becomes one message |
| You changed free times or dungeons of yours (or of another of your characters) | that `T`, `D` or `N` | 30 s, so a few clicks become one message |
| You changed your wishes or promises (or another of your characters') | that `W` or `B` | 30 s |
| A wish list arrived (or you logged in), and a wish you promised is gone | your `B`, without that promise | 30 s |
| You planned or cancelled an appointment, or answered one | that `A` or `S` | 30 s |
| An appointment list arrived (or you logged in), and one you answered is cancelled or over | your `S`, without that answer (and your `A`, without your appointments that are over) | 30 s |
| Someone else's `R` arrived | every record we can pass on: the `P`, `T`, `N`, `W`, `B`, `A`, `S` and `D` of every player still in the guild, where they came from the player themselves (`Sharing.AllShared`) | 2–8 s, at random |
| A record older than ours arrived | our newer one | 2–8 s, at random |
| A wrong record about you arrived | your own, with a newer time | 2–8 s, at random |

Messages wait in an outbox (`Sharing.Queue`). While a message waits, it can still change:

- **Someone else already sent it:** if another addon sends the same player's record of the same kind, with
  the same time or newer, ours is dropped (`Sharing.Heard`). The random wait makes this work: when five addons hear a
  request, usually only one of them answers for each player.
- **A newer version for the same player and kind:** it takes the waiting message's place, and keeps the
  earlier send time.

### The speed limit

`Comm.lua` sends at most one message every 2 seconds. Forever's server complains at about 10 addon
messages in 10 seconds; TheFishingLog's code documents this.

If the game answers "too fast" (`Enum.SendAddonMessageResult.AddonMessageThrottle`), the message goes back
to the front of the line, and sending pauses for 15 seconds.

### An example

Halsin logs in while Anna and Ben are online. Every message goes to everyone online in the guild; the
arrows show who acts on it.

```mermaid
sequenceDiagram
    participant H as Halsin (logs in)
    participant A as Anna (online)
    participant B as Ben (online)
    Note over H: reads his professions from the game
    H->>A: P Halsin (his own professions)
    H->>B: P Halsin
    H->>A: R (what do you know?)
    H->>B: R
    Note over A,B: each waits 2 to 8 seconds at random
    A->>H: P Anna, P Ben, P Isabella ...
    Note over B: heard Anna send them, so drops its own copies
```

Later Anna logs off, and Isabella comes online. Isabella's addon asks, and Halsin's addon answers with
Anna's data too. So Isabella gets Anna's professions without ever being online at the same time as Anna.

### Trust

There is no signature or password. Any guild member's addon can send data about any guild member, except
that it can't change the receiver's own records. That's fine for a guild of colleagues, but don't
build anything on it that needs to be secure.

Two rules keep a single made-up or broken message from sticking: records dated in the future are turned
away, and your own game corrects wrong data about you as soon as it hears it. A fake can still show
until then, for example while you're offline.

### Where the code is

| File | Its part in sharing |
| --- | --- |
| `Sharing.lua` | The rules, without game functions:<br>• the kinds of records: `KINDS`<br>• the messages: `Encode`, `EncodeRequest`, `Decode`<br>• which data wins: `Apply`, `AllShared`<br>• free times and dungeons entered in the window: `Entered`, `ClaimOldEntries`, `DropHandEntries`<br>• the outbox: `NewOutbox`, `Queue`, `Heard`, `Next`, `PutBack`<br>• `AgeText`<br>Tested in `Tests/SharingTests.lua`. |
| `Wishes.lua` | The wishlist's rules, without game functions: `Add`, `Remove`, `TogglePromise`, `PruneClosed`, `Open`, `SetCrafts`, `ForYou`. Tested in `Tests/WishesTests.lua`. |
| `Appointments.lua` | The appointments' rules, without game functions: `Plan`, `Cancel`, `DropOver`, `Answer`, `PruneClosed`, `Upcoming`, `NewForYou`, `Due`, and dates (`At`, `NextStart`). Tested in `Tests/AppointmentsTests.lua`. |
| `Comm.lua` | Talks to the game:<br>• registers the prefix<br>• `StartSharing` (once per login; also removes old hand entries for others) and `ShareYours`<br>• `Entered`, for the Times & Appointments and Need tabs<br>• sends one waiting message every 2 s<br>• handles `CHAT_MSG_ADDON`, and calls `WishesChanged` when a wish list arrives, `AppointmentsChanged` when an appointment list does |
| `Data.lua` | `ReadOwnProfessions`, which shares your professions when they change, `OwnPlayerKey`, `IsYours` (your characters), and `ReadOwnRecipes` (what you can make, never shared) |
| `TimesTab.lua` | Calls `ns.Entered` when you click an evening or tick a dungeon of yours (others' can't be clicked), and for appointments you plan and answer; shows when a player's data was shared; `TidyTimes` drops your free times in time blocks that are gone |
| `WishesTab.lua` | Calls `ns.Entered` for wishes and promises; `WishesChanged` drops promises to closed wishes and tells you in chat about wishes you can help with |
| `AppointmentsChat.lua` | `AppointmentsChanged` drops what's over or cancelled and tells you in chat about new and today's appointments; a timer reminds you 15 minutes before |
| `Professions.lua` | `SetFromGame` sets `professionsTime` |
| `Main.lua` | Calls `StartSharing` once the guild roster has arrived, and `ReadOwnRecipes` when a profession window opens |
| `ProfessionsTab.lua` | Shows when a player's professions were shared ("Shared by … own IPforEVER, 1 h ago"), or that they weren't yet |

### Changing the format

Older versions of the addon ignore messages they don't understand. So:

- **To share something new,** add a new kind with its own letter, like `T` and `N` were added for free times
  and dungeons, `W` and `B` for wishes, `A` and `S` for appointments, and `D` for dates. In `Sharing.lua`, give it a line in `KINDS`: where it's saved, its time, and how it's
  written as text and read back. `Apply`, the outbox and `Comm.lua` then handle it like the others, with the
  same "newest wins" rule. Older versions will simply ignore it.
- **Don't change what `P` or `R` mean.** Older versions would misread them. Use a new letter instead.
- **Keep every message at 255 characters or less.** Tests check the longest professions, free times,
  dungeon, wish, promise, appointment and answer lists; `Encode` sends nothing longer.

### Testing it

- **On your Mac:** `lua Tests/run.lua` checks all the rules: the format, which data wins, and the outbox.
  `lua Tests/GuildSimulation.lua` checks them working together, over several evenings, in a guild of fake
  games (see "Run the tests").
- **In the game:** you need two players with this version. Log in together and wait about 10 seconds.
  The other player's page on the Professions tab then says "Shared by … own IPforEVER, just now".
  Then click an evening on your own page on the Times & Appointments tab: about 30 seconds later, it shows on the
  other player's window too, and your page there says "Shared by …".
  Then add something you need on your own page on the Need tab: about 30 seconds later it shows on the other
  player's Need tab. When they click it, your entry says who brings it.

## Libraries

These are embedded in `Libs/`, each under its own license:

- LibStub
- CallbackHandler-1.0
- LibDataBroker-1.1
- LibDBIcon-1.0, which draws the minimap button
