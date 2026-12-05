# IPforEVER

A World of Warcraft addon for our guild **&lt;IPforEVER&gt;** on WoW Forever (game version 1.60.1, interface 16001).
It helps us play together: who has time when, which dungeons people still need, and who has which profession.

> **Status:** early and in progress. Professions are shared between guild members who use IPforEVER.
> Free times and dungeons stay on your own computer for now.

## What it does

The window has a player list on the left (filled from the guild roster) and two tabs.

### Dungeons

- Pick a player and click the times they can usually play. Then tick the dungeons they still need.
- Pick **Everyone** to see how many players are free at each time.
- Click a time to see who is free then, and which dungeons those players need most.

![The Dungeons tab for Everyone: a week grid counting who is free when, and the dungeons people still need, most-needed first](docs/dungeons.webp)

### Professions

- Pick a player and click a profession to raise its rank (Apprentice → Journeyman → Expert → Artisan). Right-click removes it.
- Your own characters fill themselves in from the game whenever you play them.
- **Everyone** lists who has each profession, highest skill first. It also gives tips, like a crafter whose materials nobody gathers, or professions nobody has yet.

![The Professions tab for Everyone: each profession with who has it and their skill, and which professions gather for which](docs/professions.webp)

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

To update, run `git pull` in that folder (or download the zip again), then `/reload` in the game.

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
| `Planner.lua` | Availability and dungeon logic (no game functions) |
| `Professions.lua` | Profession list, ranks, who has what, supply tips (no game functions) |
| `Sharing.lua` | The messages addons send each other, which data wins, the outbox (no game functions) |
| `Data.lua` | Saved data, guild roster, Group Finder dungeons, your own professions |
| `UI.lua` | The window, the player list, and the tabs |
| `DungeonsTab.lua`, `ProfessionsTab.lua` | One page per tab |
| `Comm.lua` | Sends and receives the shared professions over the guild's addon channel |
| `Main.lua` | Startup, events, minimap button, slash commands |
| `Tests/` | A tiny test harness and the tests for `Planner.lua`, `Professions.lua` and `Sharing.lua` |
| `Libs/` | Embedded libraries (see below) |
| `docs/` | The screenshots in this README (the game ignores this folder) |

### Set your editor to Lua 5.1

WoW addons run on **Lua 5.1**, in every WoW version, Forever included. Tell your editor so, and it warns you
about newer Lua features that would break in the game:

- **IntelliJ and other JetBrains IDEs:** when the bar "Choose the Lua dialect for this project" appears, pick **Lua 5.1**.
- **VS Code** with the Lua extension (LuaLS): add `"Lua.runtime.version": "Lua 5.1"` to your settings.

Editor settings aren't shared through git (`.idea/` and `.vscode/` are ignored), so everyone sets this once.

### Run the tests

On a Mac (needs Lua: `brew install lua`):

```bash
lua Tests/run.lua
```

Things to keep in mind:

- **Lua version:** Homebrew installs a newer Lua than the game's 5.1 to run the tests. Keep the code to plain Lua that behaves the same in both.
- **Where data is saved:** in `WTF/Account/<account>/SavedVariables/IPforEVER.lua`. The game writes it when you log out or `/reload`.
- **Renaming the folder:** the saved file is named after the addon folder. Rename the folder only while the game is closed, and move that file along with it.

## Libraries

These are embedded in `Libs/`, each under its own license:

- LibStub
- CallbackHandler-1.0
- LibDataBroker-1.1
- LibDBIcon-1.0, which draws the minimap button
