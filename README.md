# IPforEVER

A World of Warcraft addon for our guild **&lt;IPforEVER&gt;** on WoW Forever (game version 1.60.1, interface 16001).
It helps us play together: who has time when, which dungeons people still need, and who has which profession.

> **Status:** early and in progress. Professions are shared between guild members who use IPforEVER.
> Free times and dungeons stay on your own computer for now.

## What it does

The window has a player list on the left (filled from the guild roster) and two tabs.
It speaks German when your game is set to German, and English otherwise. The screenshots below show
the German window.

### Dungeons

- Pick a player and click the times they can usually play. Then tick the dungeons they still need.
- Pick **Everyone** to see how many players are free at each time.
- Click a time to see who is free then, and which dungeons those players need most.

![The Dungeons tab in German for Everyone (Alle): a week grid counting who is free when, and the dungeons people still need, most-needed first](docs/dungeons.webp)

### Professions

- Pick a player and click a profession to raise its rank (Apprentice → Journeyman → Expert → Artisan). Right-click removes it.
- Your own characters fill themselves in from the game whenever you play them.
- **Everyone** lists who has each profession, highest skill first. It also gives tips, like a crafter whose materials nobody gathers, or professions nobody has yet.

![The Professions tab in German for Everyone (Alle): each profession with who has it and their skill, and which professions gather for which](docs/professions.webp)

### Sharing professions with the guild

Everyone who installs IPforEVER shares their own professions automatically. Their addon reads the
professions from the game and sends them over the guild's hidden addon channel. Nobody sees these
messages in chat.

- **The newest data wins.** A player's data comes with the time their own game read it. Professions you
  entered by hand are never sent, and they are replaced as soon as that player's own data arrives.
- **Messages only reach players who are online.** The server doesn't keep them. But every addon passes
  on what it knows: when someone comes online, it asks the others, and they answer with the newest data
  they have. So you get a colleague's professions even if you never play at the same time, as long as
  someone else was online with both of you.
- **It sends only a little.** One short message every couple of seconds at most, so it stays well below
  the server's limit.
- **Your own data stays yours.** Nobody else's addon can change your professions: your game knows better.

The details are in [How data sharing works](#how-data-sharing-works).

## Install

1. Get the files in one of two ways:
   - Download **Code → Download source code → zip** on GitLab.
   - Clone the project with git (see below).
2. Put the folder into `World of Warcraft/_forever_/Interface/AddOns/` and name it exactly
   **`IPforEVER`**. The folder name must match the `.toc` file inside it (`IPforEVER.toc`), or the game
   ignores the addon. A downloaded zip unpacks as something like `ipforever-main`, so rename it.
3. Start the game. If the addon doesn't show up, check the **AddOns** button on the character selection screen.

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
| `Data.lua` | Saved data, guild roster, Group Finder dungeons, your own professions |
| `UI.lua` | The window, the player list, and the tabs |
| `DungeonsTab.lua`, `ProfessionsTab.lua` | One page per tab |
| `Comm.lua` | Sends and receives the shared professions over the guild's addon channel |
| `Main.lua` | Startup, events, minimap button, slash commands |
| `Tests/` | A tiny test harness and the tests for `Locale.lua`, `Planner.lua`, `Professions.lua` and `Sharing.lua`; `FakeGame.lua`, a fake WoW to run the whole addon on your Mac; and two tests that use it: `WindowTest.lua` (the window, in English and German) and `GuildSimulation.lua` (a guild of fake games sharing with each other) |
| `Libs/` | Embedded libraries (see below) |
| `docs/` | The screenshots in this README (the game ignores this folder) |
| `CLAUDE.md` | Rules for working on the addon with Claude Code: workflow, Lua 5.1, Forever quirks (useful for people too) |

### Set your editor to Lua 5.1

WoW addons run on **Lua 5.1**, in every WoW version, Forever included. Tell your editor so, and it warns you
about newer Lua features that would break in the game:

- **IntelliJ and other JetBrains IDEs:** when the bar "Choose the Lua dialect for this project" appears, pick **Lua 5.1**.
- **VS Code** with the Lua extension (LuaLS): add `"Lua.runtime.version": "Lua 5.1"` to your settings.

Editor settings aren't shared through git (`.idea/` and `.vscode/` are ignored), so everyone sets this once.

### Run the tests

On a Mac (needs Lua: `brew install lua`), from the addon folder:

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
- **`Tests/WindowTest.lua`** opens the window in a fake game and clicks through it like a player: both tabs,
  entering times, dungeons and professions, tooltips, someone leaving the guild, the minimap button and
  `/ip`. It does that in an English game and then in a German one, and fails if any English is left in the
  German window. `lua Tests/WindowTest.lua show` also prints every text it sees, handy for proofreading
  the German. Run it whenever you change the window or its texts.
- **`Tests/GuildSimulation.lua`** plays out a few evenings in a guild of fake games. Each one runs the whole
  addon, and they're joined by a fake guild channel with the server's speed limit. It checks that
  professions get passed on, that made-up messages don't stick, that German and French game clients work,
  and that nobody ever sends too fast. It stops at the first wrong result and prints
  `WRONG: <what it got>, expected <what it should be>`. Run it whenever you change sharing (`Comm.lua`,
  `Sharing.lua`, `Data.lua`). The comments at its top explain how to add a scenario.

Each takes under a second and ends with exit code 0 when everything is fine.

The last two run the whole addon in **`Tests/FakeGame.lua`**, a fake WoW with just enough of the game's
functions. When the addon starts using a game function it doesn't fake yet, they stop with
"attempt to call a nil value": add a fake for it there.

Things to keep in mind:

- **Lua version:** Homebrew installs a newer Lua than the game's 5.1 to run the tests. Keep the code to plain Lua that behaves the same in both.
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

- Every player's addon shares the professions that player's **own game** read.
- It also passes on everyone else's newest data it knows.
- The newest data wins.

### What is shared, and what isn't

- **Shared:** professions, as a player's own game reads them (skill and rank for each profession).
- **Not shared:** professions you enter by hand for someone. Only the player's own game knows for sure.
- **Not shared:** anything from the Dungeons tab (free times, dungeons still needed). It stays on your computer.

### Where the data is kept

In the saved variable `IPforEVERDB.players`, one entry per guild member, under the name the guild roster
uses. On WoW Forever that is the full name with surname, like `"Halsin Pierog"`:

```lua
IPforEVERDB.players["Halsin Pierog"] = {
    class = "DRUID", level = 16, inGuild = true,
    slots = { ... }, needs = { ... },         -- Dungeons tab: never shared
    professions = {                            -- by the profession's skill line ID
        [165] = { skill = 89, max = 150 },     -- Leatherworking 89/150
        [129] = { skill = 50, max = 75 },      -- First Aid 50/75
    },
    professionsTime = 1796000000,              -- when Halsin's own game read them (nil: entered by hand)
}
```

`professionsTime` is the realm's clock (`GetServerTime()`, seconds), which is the same for everyone. It is
what decides which data is newest.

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
| `R` | `R\tid` | `R\t482913` | "I just came online: tell me what you know." The `id` is random for each login, so the addon can ignore its own request when it comes back. |

Anything else is ignored:

- kinds the addon doesn't know,
- missing or non-numeric fields,
- a skill above its rank's maximum,
- more than 20 professions,
- lines longer than 255 characters.

Unknown profession IDs are kept but not shown.

### Which data wins

When a `P` message arrives, `Sharing.Apply` decides:

1. **Dated more than 5 minutes ahead of the realm's clock:** turned away ("future"). Everyone's game uses
   the same clock (`GetServerTime`), so a real record is never that far ahead: it's made up or broken.
   It isn't stored or passed on. A saved record like that (from before this rule) loses to the next real one.
2. **Newer than ours, or ours was entered by hand:** it replaces ours ("stored").
3. **Older than ours:** ignored. We send our newer copy back, so the sender catches up ("older").
4. **Same time as ours:** nothing new ("same").
5. **About you:** never stored. Only your own game sets your professions. If it's older than yours, yours
   goes back ("older"). If it's different from yours (newer, or the same time with other professions),
   wrong data about you is going round: your record gets a time later than theirs, and goes out again,
   so it wins everywhere ("corrected"). If you're offline then, that happens at your next login, when the
   others answer your `R` with what they have.
6. **About someone who isn't in our player list** (someone the guild roster never showed us): ignored.

If you change someone's professions by hand, their `professionsTime` is cleared. Their data then counts as
entered by hand until their own data arrives again.

### When messages are sent

Logging in includes `/reload`, since the addon starts fresh then.

| When | What | How long it waits |
| --- | --- | --- |
| After logging in, once the guild roster shows who you are | your own `P` | 5 s |
| After logging in, once the guild roster shows who you are | `R` | 6 s |
| Your professions changed (a new profession, a skill-up) | your own `P` | 30 s, so a run of skill-ups becomes one message |
| Someone else's `R` arrived | a `P` for every player still in the guild whose data came from their own game (`Sharing.AllShared`) | 2–8 s, at random |
| A `P` older than ours arrived | our newer `P` for that player | 2–8 s, at random |
| A wrong `P` about you arrived | your own `P`, with a newer time | 2–8 s, at random |

Messages wait in an outbox (`Sharing.Queue`). While a message waits, it can still change:

- **Someone else already sent it:** if another addon sends the same player's data, with the same time or
  newer, ours is dropped (`Sharing.Heard`). The random wait makes this work: when five addons hear a
  request, usually only one of them answers for each player.
- **A newer version for the same player:** it takes the waiting message's place, and keeps the earlier
  send time.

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
that it can't change the receiver's own professions. That's fine for a guild of colleagues, but don't
build anything on it that needs to be secure.

Two rules keep a single made-up or broken message from sticking: records dated in the future are turned
away, and your own game corrects wrong data about you as soon as it hears it. A fake can still show
until then, for example while you're offline.

### Where the code is

| File | Its part in sharing |
| --- | --- |
| `Sharing.lua` | The rules, without game functions:<br>• the messages: `EncodeProfessions`, `EncodeRequest`, `Decode`<br>• which data wins: `Apply`, `AllShared`<br>• the outbox: `NewOutbox`, `Queue`, `Heard`, `Next`, `PutBack`<br>• `AgeText`<br>Tested in `Tests/SharingTests.lua`. |
| `Comm.lua` | Talks to the game:<br>• registers the prefix<br>• `StartSharing` (once per login) and `ShareOwnProfessions`<br>• sends one waiting message every 2 s<br>• handles `CHAT_MSG_ADDON` |
| `Data.lua` | `ReadOwnProfessions`, which shares your professions when they change, and `OwnPlayerKey` |
| `Professions.lua` | `SetFromGame` sets `professionsTime`; hand changes (`CycleRank`, `Remove`) clear it |
| `Main.lua` | Calls `StartSharing` once the guild roster has arrived |
| `ProfessionsTab.lua` | Shows whether a player's data was shared ("Shared by … own IPforEVER, 1 h ago") or entered by hand |

### Changing the format

Older versions of the addon ignore messages they don't understand. So:

- **To share something new** (for example the Dungeons tab), add a new kind with its own letter. Give it an
  owner and a time like `P`, and follow the same "newest wins" rule. Older versions will simply ignore it.
- **Don't change what `P` or `R` mean.** Older versions would misread them. Use a new letter instead.
- **Keep every message at 255 characters or less.** A test checks this for professions.

### Testing it

- **On your Mac:** `lua Tests/run.lua` checks all the rules: the format, which data wins, and the outbox.
  `lua Tests/GuildSimulation.lua` checks them working together, over several evenings, in a guild of fake
  games (see "Run the tests").
- **In the game:** you need two players with this version. Log in together and wait about 10 seconds.
  The other player's page on the Professions tab then says "Shared by … own IPforEVER, just now".

## Libraries

These are embedded in `Libs/`, each under its own license:

- LibStub
- CallbackHandler-1.0
- LibDataBroker-1.1
- LibDBIcon-1.0, which draws the minimap button
