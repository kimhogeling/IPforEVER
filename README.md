# IPforEVER

A World of Warcraft addon for our guild **&lt;IPforEVER&gt;** on WoW Forever (game version 1.60.1, interface 16001).
It helps us play together: who has time when, which dungeons people still need, and who has which profession.

> **Status:** early and in progress. Everything you enter stays on your own computer: there is no syncing
> between players yet.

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
| `Data.lua` | Saved data, guild roster, Group Finder dungeons, your own professions |
| `UI.lua` | The window, the player list, and the tabs |
| `DungeonsTab.lua`, `ProfessionsTab.lua` | One page per tab |
| `Main.lua` | Startup, events, minimap button, slash commands |
| `Tests/` | A tiny test harness and the tests for `Planner.lua` and `Professions.lua` |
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
