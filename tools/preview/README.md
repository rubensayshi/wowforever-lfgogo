# Preview: an HTML render mock for the addon

Loads an addon in a fake WoW client (LuaJIT), runs a scene (open the window, hover a row, open a menu...), dumps every visible frame, texture and string, paints that as an HTML page with CSS look-alikes of the game's textures, and screenshots it with headless Chrome.
It shows layout and content, not the game's real art: role icons are T/H/D badges, class icons are class-coloured squares, unknown textures are pink dashed boxes with their file name.

```sh
node tools/preview/shoot.mjs <AddonFolder> <outDir> [scene ...]
node tools/preview/shoot.mjs claude/docs/archive/LfgBuddyForever docs/screens/original   # local copy, not in git
node tools/preview/shoot.mjs LFGogo docs/screens/new main who-list
VERBOSE=1 node tools/preview/shoot.mjs LFGogo /tmp/out   # also lists undefined globals and no-op methods
```

Output per scene: `<scene>.html` (self-contained) and `<scene>.png` (1280x800), plus `index.html` with all of them.
Needs `luajit` and Chrome: the Playwright headless shell in `~/Library/Caches/ms-playwright` if present, else Google Chrome; `CHROME=/path` overrides.

## Files

| File                 | What                                                                                                   |
| -------------------- | ------------------------------------------------------------------------------------------------------ |
| `stub.lua`           | the fake client: frames, textures, strings, anchors, templates, scripts, events, timers, tooltip, dump |
| `api.lua`            | game API globals and fake data: group finder results, activities, who list, invite popup                |
| `run.lua`            | `luajit run.lua <addonDir> <adapter> <scene> <out.json>`: load, log in, run the scene, write the dump    |
| `render.mjs`         | dump to HTML                                                                                           |
| `shoot.mjs`          | runs all scenes for one addon and takes the screenshots                                                |
| `scenes/*.lua`       | one scene each; addon-agnostic, they only call `A` (adapter) and `S` (stub)                             |
| `adapters/<Addon>.lua` | maps the scene calls onto one addon's code                                                           |

## Adapter interface

`adapters/<AddonFolder>.lua` returns a table `A`. `run.lua` calls `A.setup()` after login; scenes call the rest.

| Function                  | Must                                                                                                        |
| ------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `A.setup()`               | suppress first-run popups (the tour), so every scene starts clean                                           |
| `A.open()`                | show the main window on the group finder tab                                                                |
| `A.frame()`               | return the main window frame                                                                                |
| `A.setFilters(t)`         | set filters and refresh; `t` may hold `roles = {TANK=true}`, `classes = {MAGE=true}`, `playstyles = {[2]=true}`, `text`, `minLevel`, `maxLevel`, `showGroups`, `showPlayers`, `nearby` |
| `A.openActivityMenu()`    | open the activity (dungeon) dropdown menu                                                                   |
| `A.openLanguageMenu()`    | open the language dropdown menu                                                                             |
| `A.row(name)`             | return the visible list row whose listing leader is `name` (error if none)                                  |
| `A.hoverRow(name)`        | hover that row: `S.enter(A.row(name))` (runs OnEnter, shows its highlight)                                  |
| `A.rightClickRow(name)`   | right-click that row: `S.click(A.row(name), "RightButton")`                                                  |
| `A.selectRow(name)`       | left-click (select) that row                                                                                |
| `A.openListingEditor()`   | open the List Myself / Edit Listing page                                                                    |
| `A.showWho(query)`        | switch to the Who tab and search `query` (the stub answers with `WHO_LIST_UPDATE` after 0.2 s)               |
| `A.startTour(step)`       | start the tutorial and go to step `step`                                                                    |
| `A.openHideWords(words)`  | set the hide-words text to `words` and open its popup                                                       |
| `A.hidePlayers(names)`    | hide each player in `names`                                                                                 |
| `A.openHiddenMenu()`      | open the menu of hidden players (put the cursor on its button first if the menu opens at the cursor)       |
| `A.setTheme(id)`          | switch theme: scenes use `"forever"`, `"horde"`, `"shadow"`                                                  |
| `A.resize(w, h)`          | resize the main window to `w` x `h`, as dragging the grip would                                             |

Scenes not in this table use only `S`, so they work for any addon: `invite-panel` calls `S.partyInvite(...)`, which shows `LFGInvitePopup`, calls the global `LFGInvitePopup_Update(inviter, tank, healer, dps)` (hook it with `hooksecurefunc`) and fires `PARTY_INVITE_REQUEST`.

## Stub helpers for scenes (`S`)

| Helper                          | Does                                                                                  |
| ------------------------------- | ------------------------------------------------------------------------------------- |
| `S.results()`                   | fires `LFG_LIST_SEARCH_RESULTS_RECEIVED` (the results in `S.resultData` are always there) |
| `S.tick(dt)`                    | moves the clock `dt` seconds, runs due timers and every visible frame's OnUpdate       |
| `S.flush(maxSeconds)`           | runs `C_Timer` callbacks due within `maxSeconds`                                       |
| `S.fire(event, ...)`            | fires a game event to every frame that registered it                                  |
| `S.enter(f)`, `S.click(f, btn)`, `S.doubleClick(f)` | mouse over / click a frame                                       |
| `S.type(editBox, text)`         | types into an edit box (`OnTextChanged` with userInput true)                           |
| `S.cursorAt(f, fx, fy)`         | puts the cursor on a frame (`GetCursorPosition`)                                       |
| `S.partyInvite(name, t, h, d)`  | a group invite arrives (see above)                                                     |
| `S.activeEntry`, `S.inGroup`, `S.isLeader`, `S.roles`, `S.player` | state the API reads; set before `A.open()`               |

## What is faked (things a new addon may trip over)

- The player: Testchar, level 30 Orc Hunter on Soulseeker (US, enUS), listed for SM Graveyard (`S.activeEntry`), not in a group, never in combat.
- Search results (`S.resultData`, 16) are returned by `C_LFGList.GetFilteredSearchResults` at any time, before any `Search`. Ids 1 to 16; one is `hasSelf`, one delisted, one has a friend, one a guild mate, one is a 20-player ZG raid.
- Activities: ids 801 to 822 (dungeons, category 2), 901 to 905 (raids, 114), 951 to 953 (quests, 116), real level ranges and instance map ids.
- Who list: 12 people, always the same whatever is searched.
- `C_Texture.GetAtlasInfo` says every atlas exists. `C_Map.GetAreaInfo` returns nil; `GetRealZoneText` always "Orgrimmar".
- `LFGInvitePopup`, `LFGInvitePopup_Update` and `LFGListingComment` (with `.EditBox`) exist; `LFGParentFrame`, `LFGBrowseFrame` and the minimap LFG button do not.
- `C_Log.LogMessage` is captured (`S.logLines`, padding lines skipped).
- Undefined globals read as nil (as in the client) and are listed with `VERBOSE=1`; unknown methods on frames do nothing.
- Text width is estimated per character; it is close to the game font, not exact, so tight rows can overflow a little differently in game.
- Anchors: two edge anchors on an axis give the size; a centre anchor never stretches a frame that also has an edge anchor on that axis. A negative span falls back to the natural size.
- Frames have no hit testing: `IsMouseOver` is true only for the frame passed to `S.enter`.
