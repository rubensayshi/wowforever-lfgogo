# Addon preview

Renders the addon's UI in a browser, outside the game. The addon's real Lua
files run unchanged in a Lua VM (Fengari) against a look-alike of the WoW
widget API; the page draws the result and feeds mouse and keyboard back in.

## Run it

```
cd preview
npm install        # once
node server.js     # then open http://localhost:8765
```

The page reloads by itself when a file in the addon folder (or in `preview/`)
changes. The addon's SavedVariables are kept in the browser between reloads;
**Reset settings** in the toolbar clears them.

Headless check, no browser, exit code 1 on a Lua error:

```
node smoke.js                    # load the addon, open the window, run 60 frames
node smoke.js "/lfgo version"    # also run slash commands
node smoke.js --missing          # list globals the addon asked for that the preview lacks
```

(In Git Bash, prefix slash commands with `MSYS_NO_PATHCONV=1`, or it rewrites them as paths.)

## What you can do on the page

- Click, right-click, double-click, hover (tooltips), scroll, drag and resize, type in edit boxes. Escape closes windows like in game.
- **Command** runs a slash command (`/lfgo tour`). Also built in: `/reload`, `/run <lua>`, `/dump <expression>`.
- **In a group / Leader / In combat** flip the fake player state and fire the matching events.
- The status button (top right) lists Lua errors with tracebacks, warnings, and textures the preview has no image for.

## Files

| File | What it is |
| --- | --- |
| `config.json` | Which addon folder, which slash commands to run at start, locale, port. |
| `fixtures.lua` | The fake game data: your character, dungeons, LFG listings, `/who` results. Edit this to try other situations. |
| `shim/widgets.lua` | Frames, textures, font strings, anchors and layout, scripts, events, input. |
| `shim/templates.lua` | Standard fonts, `UIParent`, `GameTooltip`, and the Blizzard templates (`UIPanelButtonTemplate`, `UICheckButtonTemplate`, `InputBoxTemplate`, `UIPanelCloseButton`). |
| `shim/api.lua` | Game API stubs (`C_LFGList`, `C_FriendList`, units, chat) answering from the fixtures. |
| `shim/compat.lua` | Lua 5.1 and WoW global functions on top of Fengari's Lua 5.3. |
| `web/main.js` | The renderer. |

## Textures and fonts

Blizzard's interface art is not in this repository. The first time a texture is
needed, the server downloads it as a PNG from the public
[Gethe/wow-ui-textures](https://github.com/Gethe/wow-ui-textures) mirror
(branch set by `textureBranch` in `config.json`) and keeps it in
`preview/.cache/`. Set `"textures": false` in `config.json` to stay offline;
missing art is then outlined in pink. Your own PNGs in
`preview/textures/interface/...` (lower-case path) win over the mirror.

Text uses a fallback serif font. For the game's own look, copy `FRIZQT__.TTF`
and `ARIALN.TTF` from the game's `Fonts` folder into `preview/fonts/`.

`.cache/`, `fonts/`, `textures/` and `node_modules/` are git-ignored.

## What is not the same as the game

- It is a look-alike, not the game's engine. Layout follows the same anchor rules, but text widths differ a little (more so without the game's fonts), so truncation and wrapping can be off by a few pixels.
- Atlases (`SetAtlas`) are not available: `C_Texture.GetAtlasInfo` returns nil, so the addon takes its texture-file fallbacks. `NineSliceUtil` is missing too, so the "WoW: Forever" theme draws with its dialog-border fallback.
- Not drawn: texture rotation, animations, models, cooldowns, `SetScale` on single frames (use the Zoom box).
- No secure/taint or combat-lockdown rules. Code that would be blocked in game runs fine here.
- Blizzard's own windows (`LFGParentFrame` and friends) do not exist, so code that hooks them is skipped.
- XML files in the `.toc` are not loaded (this addon has none).
- Lua is 5.3 underneath, with 32-bit integers. Number formatting is patched to behave like 5.1, with one gap: a non-integer result that happens to be whole (`10 / 2`) joined with `..` prints as `5.0`.
- Server data is canned: a search always returns the listings from `fixtures.lua` after half a second.

When the addon calls something the preview lacks, it shows up as a Lua error in
the status button (a missing method) or in the browser console (a missing
global). Add it to the matching file in `shim/`.
