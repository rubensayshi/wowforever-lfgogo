# wowforeverlfgogo

A private, personal-use modification of LfgBuddy Forever v1.9.7 by Kotz
(https://www.curseforge.com/wow/addons/lfgbuddy-forever, CurseForge project 1804603).

The original is "All rights reserved" (see `LfgBuddyForever/LICENSE`): this repo must stay private.
Do not push it to a public remote or share the addon.

## Companion app

`companion/` is a small desktop app (Tauri v2: Rust plus the OS's own webview, no bundled browser).
It follows the game's `Logs\General.log`, opens "Armory" lookups from the addon on wowf.io and shows everyone looked up as cards.
Under ⚙ in the app, pick the log file and the region (US or EU) the search box looks people up in; settings are kept in the app's config folder.

Build, from `companion/` (needs Rust and Node; `npm install` once):

| Command              | Output                                                                                     |
| -------------------- | ------------------------------------------------------------------------------------------ |
| `npm run dev`        | runs the app on this machine, reloads the page on save                                     |
| `npm run build:mac`  | `src-tauri/target/release/bundle/macos/LfgBuddy Companion.app`                             |
| `npm run build:win`  | `src-tauri/target/x86_64-pc-windows-msvc/release/lfgbuddy-companion.exe`, a single exe     |
| `npm test`           | the Rust tests                                                                             |

`build:win` cross-compiles from a Mac and needs, once: `rustup target add x86_64-pc-windows-msvc`, `cargo install cargo-xwin`, `brew install llvm lld` (the build also finds `llvm@21`).
The Windows exe needs the WebView2 runtime, which Windows 10 and 11 already have.
