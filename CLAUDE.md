# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

LFGogo, our own Looking For Group addon for WoW: Forever, plus a companion desktop app.
It is a fresh rewrite of the behaviour of LfgBuddy Forever v1.9.7 by Kotz (CurseForge project 1804603), whose code is "All rights reserved".
`docs/SPEC.md` is the behaviour spec LFGogo is written from; keep it in step when behaviour changes.
The original addon (with our earlier changes) is in `claude/docs/archive/LfgBuddyForever/`, which git ignores: it is only there to look at for the spec and the preview comparison. Do not commit it, ship it or copy code from it.

Parts:
- `LFGogo/`: the addon (Lua, no build step). The client version is in the `.toc` (`## Interface: 16001`).
- `companion/`: a Tauri v2 desktop app (Rust + the OS webview) that follows the game's log and shows armory lookups.
- `preview/`: an interactive browser preview of the addon (Fengari Lua VM + WoW widget look-alike, real textures from a public mirror).
- `tools/preview/`: a static render mock that screenshots fixed scenes, for side-by-side comparisons (see its README).

## Commands

Addon: no build, lint or tests. Copy the `LFGogo` folder into the game's `Interface/AddOns`; in game, `/lfgo` (or `/lfgogo`) and `/reload` after changes.

Interactive preview: `cd preview && npm install && node server.js`, then http://localhost:8765 (the addon's real Lua in the browser, clickable, live reload; `node smoke.js` is a headless check with exit code 1 on a Lua error). See `preview/README.md`.

Screenshot preview (needs `luajit` and Chrome): `node tools/preview/shoot.mjs LFGogo docs/screens/lfgogo [scene ...]` renders every scene to HTML + PNG; the same with `claude/docs/archive/LfgBuddyForever` (if you have it locally) gives reference screens of the original. `docs/screens/` is git-ignored: renders are not committed.
After a UI change, render it and look at the PNGs. `VERBOSE=1` lists undefined globals and methods the mock doesn't know.

Companion, from `companion/` (`npm install` once):

| Command                                                                  | What                                                                        |
| ------------------------------------------------------------------------ | --------------------------------------------------------------------------- |
| `npm run dev`                                                            | run the app locally                                                         |
| `npm test`                                                               | Rust unit tests (`cargo test` in `src-tauri/`)                              |
| `cargo test --manifest-path src-tauri/Cargo.toml <name>`                 | a single test, e.g. `joins_parts`                                           |
| `npm run build:mac`                                                      | `src-tauri/target/release/bundle/macos/LfgBuddy Companion.app`              |
| `npm run build:win`                                                      | `src-tauri/target/x86_64-pc-windows-msvc/release/lfgbuddy-companion.exe`    |

`build:win` cross-compiles from a Mac with `cargo-xwin`; it needs `rustup target add x86_64-pc-windows-msvc`, `cargo install cargo-xwin`, `brew install llvm lld`. The Windows exe is shipped bare (no installer) and relies on WebView2.

## Architecture

### Addon
- Every file starts with `local _, ns = ...`; `ns` is the shared table (also the global `LFGogo`). Load order is the file list in `LFGogo.toc`.
- Modules hang off `ns`: `ns.Act` (activities), `ns.Res` (search results: read, filter, sort, search), `ns.Menu`, `ns.UI` (widgets), `ns.Win` (window, tabs), `ns.Finder` (Group Finder tab), `ns.Editor` (listing editor), `ns.WhoTab`, `ns.Invite`, `ns.Blizz` (taking over Blizzard's window), `ns.Tour`, `ns.Export`, `ns.Nearby`. Shared helpers (colours, classes, roles, whisper marks, hidden players) live on `ns` directly (`Util.lua`, `Social.lua`).
- Game events: `ns.OnEvent(event, fn)`, any number of handlers. Between our own parts: `ns.Listen(topic, fn)` / `ns.Emit(topic, ...)`; the topics are listed in `Util.lua`.
- Saved settings: `LFGogoDB`, defaults filled on `ADDON_LOADED` in `Store.lua`, live as `ns.db`.
- Themes: anything painted registers with `ns.Skin(obj, part)` (`Skin.lua`), so a theme switch repaints it without a reload.
- Translations: the English text is the key (`L["Armory"]`); only English ships.
- Taint: never use Blizzard's shared menu frames (`MenuUtil.CreateContextMenu` and friends). Once addon code opens them, Blizzard's own menus run tainted and break on the game's secret values. Use our own `ns.Menu` (`Menu.lua`). Guard values that may be secret with `issecretvalue` (`ns.IsSecret`).

### Addon → companion protocol (log export)
The game gives addons no way to talk to other programs, so `Export.lua` writes JSON messages to `Logs\General.log` via `C_Log.LogMessage`, and the companion tails that file.
- Line format: `~LFGB1 <msgId> <part>/<parts> <data>`; join the parts of one msgId to get one JSON object, its `"t"` field is the message type. The full list of types is in the header comment of `LFGogo/Export.lua`.
- `~LFGB0` lines are padding: the client only flushes its log about every 50 KB, so the addon pushes filler after real data. Readers must ignore them.
- The companion currently acts only on `hello` (sets the session: player, realm, region) and `lookup` (the "Armory" right-click). Snapshot/entry/update messages are written but not used yet.
- Changing the format means changing both `Export.lua` and `companion/src-tauri/src/tail.rs`.

### Companion
- `src-tauri/src/tail.rs`: polls the log every 200 ms from the end (old lines are not replayed), restarts on truncation, joins multi-part messages.
- `src-tauri/src/armory.rs`: builds wowf.io / Blizzard links (`/players/{region}/{name-slug}`; ruleset is not part of the URL) and reads a profile by pulling the Next.js "flight" JSON out of the wowf.io page HTML and summarizing it. Results are cached 5 minutes.
- `src-tauri/src/main.rs`: shared state (lookups, session, log status, settings), the Tauri commands the page calls (`snapshot`, `lookup`, `remove`, `set_settings`, `pick_log`, `open_url`) and the events it emits (`status`, `lookup`, `profile`, `removed`). Settings (log path, auto-open, search region) live in `settings.json` in the app's config folder.
- `ui/index.html`: the whole UI, one plain HTML file, no bundler. It uses `window.__TAURI__` (`withGlobalTauri`). Links are caught and opened in the default browser via `open_url`.
- The profile summary used to come from a Node server (removed); its JSON shape is what `ui/index.html` expects, so keep field names in sync when changing `summarize`.

## Git
- Pushing to our own remote (`origin`, github.com/rubensayshi/wowforever-lfgogo) is fine without asking first, even though the repo is public and the README says to keep it private.
