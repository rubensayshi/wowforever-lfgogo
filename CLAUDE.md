# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A private, personal-use modification of the WoW addon LfgBuddy Forever v1.9.7 by Kotz (CurseForge project 1804603), plus a companion desktop app.
The original addon is "All rights reserved" (`LfgBuddyForever/LICENSE`): do not share or publish the addon.
Commit `7ace7af` is the untouched original; `git diff 7ace7af -- LfgBuddyForever` shows everything we changed.

Two parts:
- `LfgBuddyForever/`: the addon (Lua, no build step). The client version is in the `.toc` (`## Interface: 16001`).
- `companion/`: a Tauri v2 desktop app (Rust + the OS webview) that follows the game's log and shows armory lookups.

## Commands

Addon: no build, lint or tests. Copy the `LfgBuddyForever` folder into the game's `Interface/AddOns`; in game, `/lfgb` (or `/lfgbuddy`) and `/reload` after changes.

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
- Every file starts with `local ADDON, M = ...`: `M` is the shared addon table, files add functions to it (`M.ArmoryLookup`, `M.db`, ...). Load order is the file list in `LfgBuddyForever.toc`; `Locales.lua` comes first and sets `M.L`.
- `Core.lua` owns saved settings (`LfgBuddyDB`, defaults merged on `ADDON_LOADED`, exposed as `M.db`), the event frame (Group Finder `LFG_LIST_*` events and others) and the slash command. `UI.lua` is the main window; `Listing.lua`, `Who.lua`, `Invite.lua`, `Nearby.lua`, `Tour.lua` are its tabs and panels.
- Translations: the English text is the key (`L["Armory"]`); a missing translation stays English.
- Taint: never use Blizzard's shared menu frames (`MenuUtil.CreateContextMenu` and friends). Once addon code opens them, Blizzard's own menus run tainted and break on the game's secret values. Use our own `Menu.lua`, which mimics the same `root:CreateButton(...)` API. Guard values that may be secret with `issecretvalue` before using them.

### Addon → companion protocol (log export)
The game gives addons no way to talk to other programs, so `Export.lua` writes JSON messages to `Logs\General.log` via `C_Log.LogMessage`, and the companion tails that file.
- Line format: `~LFGB1 <msgId> <part>/<parts> <data>`; join the parts of one msgId to get one JSON object, its `"t"` field is the message type. The full list of types is in the header comment of `Export.lua`.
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
