# LFGogo

A Looking For Group window for WoW: Forever, plus a companion app.

LFGogo takes the best of various LFG addons.
Thanks to all the addon developers who inspired it, and special thanks to LfgBuddy for the core idea.

## Install

1. Download `LFGogo.zip` from the [latest release](https://github.com/rubensayshi/wowforever-lfgogo/releases/latest) ([direct link](https://github.com/rubensayshi/wowforever-lfgogo/releases/latest/download/LFGogo.zip)).
2. Unzip it into the game's `_forever_/Interface/AddOns` folder, so you get `Interface/AddOns/LFGogo`.
3. Start the game (or restart it if it was running) and type `/lfgo`. `/lfgo help` lists the commands.

The companion app is on the same release page: `LFGogo-Companion-mac-arm64.zip` for a Mac with Apple Silicon, `lfgogo-companion-windows-x64.exe` for Windows.
The Mac app is not signed, so right-click it and choose Open the first time.

## Development

The addon has no build step: symlink or copy `LFGogo/` into `Interface/AddOns` and `/reload` after changes.
`docs/SPEC.md` describes everything the addon does; keep it in step when behaviour changes.
To look at the UI outside the game: `preview/` (interactive, in the browser) or `tools/preview/` (screenshots of fixed scenes).

## Companion app

`companion/` is a small desktop app (Tauri v2: Rust plus the OS's own webview, no bundled browser).
It follows the game's `Logs\General.log` and shows everyone you look up with the addon's Armory button as cards, with their wowf.io profile.
Under ⚙ in the app, pick the log file, the region (US or EU) the search box looks people up in, and whether lookups also open in your browser (off by default); settings are kept in the app's config folder.

Build, from `companion/` (needs Rust and Node; `npm install` once):

| Command              | Output                                                                                     |
| -------------------- | ------------------------------------------------------------------------------------------ |
| `npm run dev`        | runs the app on this machine, reloads the page on save                                     |
| `npm run build:mac`  | `src-tauri/target/release/bundle/macos/LFGogo Companion.app`                               |
| `npm run build:win`  | `src-tauri/target/x86_64-pc-windows-msvc/release/lfgogo-companion.exe`, a single exe       |
| `npm test`           | the Rust tests                                                                             |

`build:win` cross-compiles from a Mac and needs, once: `rustup target add x86_64-pc-windows-msvc`, `cargo install cargo-xwin`, `brew install llvm lld` (the build also finds `llvm@21`).
The Windows exe needs the WebView2 runtime, which Windows 10 and 11 already have.
