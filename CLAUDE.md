# CLAUDE.md

Notes for Claude Code (and anyone else) working on IPforEVER. The README explains what the addon does
and how sharing works in detail; this file holds the rules for changing it.

## What this is

A guild addon for **WoW Forever**: client 1.60.1, `## Interface: 16001`. It's a Classic-style game on the
modern engine, so its API is a mix of Classic and Retail, with quirks of its own (below). The guild is a
group of German-speaking colleagues, many of them learning addon development: write code and comments
that a beginner can follow.

## Layout

Files load in the order `IPforEVER.toc` lists them, and share one table: `local _, ns = ...`.

- **Logic, no game functions:** `Locale.lua`, `Planner.lua`, `Professions.lua`, `Sharing.lua`, `Wishes.lua`, `Appointments.lua`. Each ends with
  `if ns then ns.X = X end return X`, so the same file loads in the game and in plain Lua.
- **Game side:** `Data.lua` (saved data, roster, reading the game: professions, items, recipes), `UI.lua`
  (window, player list, tabs), the tabs in their order (`TimesTab.lua`, `DungeonsTab.lua`, `WishesTab.lua`,
  `ProfessionsTab.lua`: the order in the TOC is the order of the tabs), `AppointmentsChat.lua` (appointments in
  chat), `Comm.lua` (addon messages), `Main.lua` (events, minimap button, `/ip` commands).
- `ns.db.tab` remembers the open tab by number. When the tabs change places, raise `tabOrder` in
  `ns.InitData`, so everyone starts on the first tab once.
- **Tests:** `Tests/Harness.lua` and one `Tests/<Name>Tests.lua` per logic file (in the TOC, for `/ip test`);
  not in the TOC: `Tests/run.lua`, `Tests/FakeGame.lua` (a fake WoW), and the two tests that run the whole
  addon in it, `Tests/WindowTest.lua` and `Tests/GuildSimulation.lua`.

Put new logic in a logic file, not in the game side, so it can be tested. A new logic file needs three
entries: the TOC, `Tests/run.lua`, and the test suites in `Main.lua` (`/ip test`).

## Workflow

1. **Tests first.** Write or change the test, see it fail, then change the code.
2. `make check` must pass. It runs the three tests below and steps 3 and 4 in a Docker container, with
   Lua 5.1 (the game's) and 5.4, and removes the container afterwards. There's no CI on GitLab (no runner for
   this project), so this is the check before every push. Without Docker, `make test` and `make lint` do the
   same with the Mac's Lua. The three tests, each must end with exit code 0:
   - `lua Tests/run.lua`: the unit tests and the translation checks.
   - `lua Tests/WindowTest.lua`: clicks through the window in English and German; fails on English left
     in the German window. A new screen or text needs a step or check there too.
   - `lua Tests/GuildSimulation.lua`: fake games sharing over a fake guild channel. A sharing change needs
     a scenario there too.

   Both of the last two run in `Tests/FakeGame.lua`. When the addon starts calling a WoW function it
   doesn't fake yet, add a fake there.
3. `luac -p <file>` on every changed `.lua` file.
4. No accidental globals. This lists every global the code sets:

   ```bash
   for f in *.lua; do luac -l -l -p "$f" | grep SETTABUP | grep -oE '_ENV "[A-Za-z_0-9]+"'; done | sort -u
   ```

   Only `IPforEVERDB` and `SLASH_IPFOREVER1`–`3` should appear. Everything else is `local` or in `ns`.
5. The user tests in the game: `/reload`, then `/ip test`. **A new file needs a full game restart**;
   `/reload` doesn't pick it up.

## Lua 5.1

The game runs Lua 5.1; the Mac runs the tests on a newer Lua. Write code that behaves the same in both:

- No `goto`, `//`, bitwise operators (`&`, `|`, `<<`), or `<const>`.
- `string.format("%d", 1.5)` works in 5.1 but errors in newer Lua: round first.
- `unpack` is `table.unpack` in newer Lua. Avoid both in logic files. Where values can contain nil,
  walk them with `select("#", ...)`.

## Forever quirks

Check that a game function exists on Forever before relying on it (look at another addon in
`Interface/AddOns/` that targets Forever, or ask the user to try it in the game). Retail and Classic
docs don't always apply.

- **Your name:** `UnitName("player")` gives only the first name ("Halsin"), while the guild roster has
  "Halsin Pierog". Find yourself with `Planner.OwnName`, which compares `UnitGUID("player")` with the
  roster's 17th value. Use `ns.OwnPlayerKey()` for your key in `ns.db.players`.
- **Professions:** the IDs from `GetProfessionInfo` are wrong, so professions are matched by their
  **name** (`Professions.ByName`). The name is in the client's language: English and German are in
  `Professions.LIST`; others come from `C_TradeSkillUI.GetTradeSkillDisplayName` (`Professions.LocalNames`),
  which works on Forever with the classic skill line IDs (checked on a German client: 165 → "Lederverarbeitung").
  Test new matching code with a German name. `GetProfessions` returns nil gaps: walk `select("#", ...)`.
- **Secret values:** some game values can't be used by addons (in combat, in dungeons). Pass game
  values through `ns.Plain`, which turns them into nil.
- **Items:** `GetItemInfo`, `GetItemInfoInstant` and `GetItemCount` are only under `C_Item`. The name is nil
  until the game has seen the item: `ns.ItemInfo` asks the server, and `GET_ITEM_INFO_RECEIVED` follows.
- **Shift-clicked links** go through `ChatFrameUtil.InsertLink` (older clients: `ChatEdit_InsertLink`):
  hook it with `hooksecurefunc`, never replace it. A hook can't tell the game it took the link, so for a stack
  in the bags the game also opens `StackSplitFrame`, which takes the number keys: close it a frame later
  (`C_Timer.After(0, ...)`), like Auctionator does.
- **New events:** register ones that may not exist on Forever with `pcall(frame.RegisterEvent, frame, "X")`:
  the game refuses unknown events with an error.
- **Script handlers get more than the frame.** Never pass a widget method as a handler
  (`SetScript("OnEditFocusGained", box.HighlightText)`): the extra values land in its optional arguments.
  Write `function(self) self:HighlightText() end`. That broke 0.6.1 with a Lua error.
- **Dates:** the game has `date()` and `time()` (plain Lua's `os.date` and `os.time`, in the player's computer
  time), not `os`. Logic files take them as arguments (see `Appointments.At`); compare them with
  `GetServerTime()`, which is the same kind of number.
- **Tabs:** use `PanelTabButtonTemplate`. `CharacterFrameTabButtonTemplate` doesn't exist here.
- **Addon messages:** the server allows about 10 per 10 seconds. Never call `SendAddonMessage`
  directly: queue through the outbox in `Comm.lua`, which sends one every 2 s.

## Our guild only

For now the addon works in the guild `ns.GUILD` ("IPforEVER", `Data.lua`) only. `ns.InOurGuild()` guards the
entry points: `ns.ReadRoster` (so `ns.OwnPlayerKey()` stays nil elsewhere, and everything that needs it waits),
sending and receiving in `Comm.lua`, and `ns.ToggleWindow`. The saved data is one list per account, not per
guild: never let another guild's roster or messages into it. When tidying up your characters' records, skip
those not in the guild right now (`inGuild == false`).

## Saved data

`IPforEVERDB`, in `WTF/Account/<account>/SavedVariables/IPforEVER.lua`, saved at logout or `/reload`.

- Colleagues already have data: keep the format compatible, or migrate it in `ns.InitData`.
- Renaming the addon folder or the saved variable only works with the game fully closed.
- `professionsTime`, `slotsTime`, `needsTime`, `wishesTime`, `promisesTime`, `appointmentsTime`, `signupsTime` and `daysTime` set means "from the player
  themselves, shareable"; nil means not shared.
- **Each player enters only their own data** (since 0.7): the window changes nothing of anyone but your own
  characters (`ns.IsYours`). Everyone else's comes from their own IPforEVER. Keep it that way. Hand entries
  for others from older versions are removed at login (`Sharing.DropHandEntries`).
- `crafts` (your characters only): what each profession can make, read from its window. Never shared.
- `yourCharacters`: your account's characters, played since 0.5 (`ns.IsYours`). What you enter for them
  is yours to share.

## Sharing

See "How data sharing works" in the README, and keep it up to date when you change sharing.

- Eight kinds of records (`P` professions, `T` free times in the usual week, `N` dungeons still needed, `W`
  wishes, `B` promises to bring a wish, `A` appointments, `S` answers to appointments, `D` free or not on a
  date of the next 7 days) and the request `R`.
  Never change what a letter means: older versions would misread it. Add a new letter instead, with a line
  in `Sharing.lua`'s `KINDS`; the rules below then apply to it too.
- Every message is 255 characters or less.
- Newest wins (by `GetServerTime`), each kind by its own time; your own record is never overwritten by a
  message (except free times and dungeons on a computer that has none of yours yet); data without a time
  is never sent.
- Records more than `Sharing.MAX_AHEAD` (5 min) ahead of the realm clock are turned away, never stored or
  passed on. Wrong data about you is answered with your own record, re-timed to win ("corrected").

## Style

- Comments explain *why*, in plain English, for readers learning Lua and the WoW API.
- **Every text the player sees goes through `L["English text"]`** and gets a German line in `Locale.lua`
  (window, tooltips, minimap button, `/ip` messages). Write the text itself inside `L[...]`, never a variable:
  `lua Tests/run.lua` reads the code to check every text has German, and that no German line is unused;
  `lua Tests/WindowTest.lua` checks the German window shows no English.
  Sentences with values use `string.format(L["...%s..."], ...)`; keep the placeholders in the same order in
  German (Lua 5.1 can't reorder them; a test checks). German uses "du". `/ip test` output stays English.
- Keep the README in step with changes to features, commands, files, or sharing.

## Git

- Remote: `ssh://git@gitlab.ipit.rocks:2222/interpersonal/ipforever.git` (port 2222, not 22). Branch `main`.
- Stage files by name, not `git add -A`: editor folders and stray files must stay out.

## Releases

Colleagues install from a zip on GitLab's Releases page (see "Install" in the README).

Write the release notes (what changed, how to install or update) in a file outside the repo, then:

```bash
make release VERSION=<version> NOTES=<notes file>
```

It stops before changing anything unless you're on `main` with nothing uncommitted and the tag is new. Then
it runs `make check`, sets `## Version` in `IPforEVER.toc`, commits, tags `v<version>`, pushes both, builds
the zip from the tag (`make zip`: `git archive`, checked that every file the `.toc` loads is in it), and creates
the GitLab release with `glab`. `.gitattributes` decides what the zip leaves out (`export-ignore`): a new file
only for development needs a line there.
