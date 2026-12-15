# LFGogo: what the addon does

This is the behaviour spec for LFGogo, our own rewrite of a Looking For Group window for WoW: Forever (classic-era client, `## Interface: 16001`).
It describes what the window shows and does, not how any earlier addon was written.
To see it, run the interactive preview in `preview/`, or render screenshots with `tools/preview/`.

## 1. Overview

- One movable, resizable window with two tabs at the bottom: **Group Finder** and **Who List**.
- It replaces Blizzard's Looking For Group window: the LFG key and anything else that opens Blizzard's window opens ours instead (can be turned off).
- Extras around the window: a listing editor ("List Myself"), a settings window, a group panel under party invites, a guided tour, colour themes, and a log export for the companion app.
- Slash commands: `/lfgo` and `/lfgogo`. Saved variable: `LFGogoDB` (account wide).
- English only, but every user-facing string goes through `L[...]` with the English text as key, so translations can be added later.

## 2. Data model

### 2.1 Entries

After a search, every result id from `C_LFGList.GetFilteredSearchResults()` becomes an entry (a failed read skips that result):

| Field                          | From                                                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------- |
| `id`                           | the result id                                                                                                        |
| `name`                         | the leader: `GetSearchResultLeaderInfo(id).name`, else `GetSearchResultInfo(id).leaderName`, else `"?"`             |
| `class`, `level`, `area`       | the leader info; else the member flagged leader (or member 1 for a solo player); empty area counts as none          |
| `numMembers`, `isSolo`         | `numMembers` (default 1); solo when 1 or less                                                                        |
| `hasSelf`, `delisted`, `age`   | `hasSelf`, `isDelisted`, `age` (seconds)                                                                             |
| `comment`, `playstyle`, `npf`  | `comment`, `generalPlaystyle` (0 = none), `newPlayerFriendly`                                                        |
| `activityIDs`                  | `activityIDs`                                                                                                        |
| `numFriends`, `numGuild`       | `numBNetFriends + numCharFriends`, `numGuildMates`                                                                   |
| `members[]`                    | `GetSearchResultPlayerInfo(id, i)` for i = 1..min(numMembers, 40): name, class, level, assigned role, leader flag, lfgRoles, area |
| `classes`                      | set of every class in the listing                                                                                    |
| `avgLevel`                     | rounded average member level, else the leader level                                                                  |
| `roles`                        | solo: the roles the player signed up with (lfgRoles of member 1 or the leader). Group: the roles it already has (`GetSearchResultMemberCounts` count > 0) |
| `needs` (groups)               | the roles it still needs (`*_REMAINING` > 0)                                                                         |
| `counts` (groups)              | the member counts table                                                                                              |
| `social`                       | has a friend or guild mate                                                                                           |
| `roleRank`                     | 1 tank, 2 healer, 3 damage: the first role it has; 9 when none                                                       |
| `mainActivity`, `activityText` | activities you are searching for come first; text is the short name of the first, plus `" +N"` for the rest        |
| `maxPlayers`, `openSlots`      | largest `maxNumPlayers` of its activities (at least 5); free slots                                                   |

`LFG_LIST_SEARCH_RESULT_UPDATED` rebuilds that one entry in place.

### 2.2 Activities

- Activity info comes from `C_LFGList.GetActivityInfoTable` and is cached until `LFG_LIST_AVAILABILITY_UPDATE`.
- A short name is `shortName`, else `fullName`.
- The activities of a category are sorted by minimum suggested level, then name. Activities outside your level are left out, unless "Show all levels" is on or you are listed for them.
- Difficulty colour of an activity, by your level against its suggested range `lo..hi`: above `hi` grey, below `lo - 2` red, below `lo` orange, below the middle of the range yellow, else green. Uses the game's quest difficulty colours. No range means no colour.

### 2.3 Filters

A listing that has you in it always shows. Otherwise, it is hidden when any of these holds:

1. its leader is on your hidden-players list (hidden for good, or for an hour that has not run out yet);
2. its description or leader name contains one of your hide words (case-insensitive, part of a word counts);
3. it is delisted and "hide delisted" is on (always on, there is no control for it);
4. it is a player and Players is off, or a group and Groups is off;
5. activities are picked in the Activity menu and it is listed for none of them (so a pick applies at once, also to rows from an older search);
6. Has roles are on and it doesn't match: a player must be able to play any of them, a group must already have all of them;
7. Needs roles are on and it is a group that still needs none of them (players are not affected);
8. classes are picked to show and none of its classes is one of them, or classes are picked to hide and any of its classes is one of them (a group: any member);
9. its level (the leader's, else the average) is outside the min or max level;
10. playstyles are picked and its playstyle is not one of them;
11. Nearby is on and it is not near the dungeon (2.5);
12. Find text is set and found in none of: leader name, description, activity text, zone, any member's name or zone.

Reset clears Has, Needs, classes, level range, playstyles, Nearby and Find, and turns Groups and Players back on.
Hide words and hidden players are not touched by Reset.

### 2.4 Sorting

- Sort keys: name, level, class, role, activity, zone (unknown zones last), group size, playstyle, age. Default: age, descending (longest listed first). Zone has no column header any more (the zone sits under the name); a saved zone sort goes back to the default.
- Clicking a column header sorts by it; clicking it again flips the order; a third click goes back to the default (age, longest listed first). The first direction is ascending for text columns (name, class, role, activity, style) and descending for numbers. The Note column does not sort.
- Always first, before the chosen key: your own listing, then live before delisted, then listings with friends or guild mates. Ties go to the older listing, then the lower id.

### 2.5 Distance and Nearby

A listing's distance is how many zone borders its leader or closest member has to cross on foot to reach the zone of the dungeon's entrance: 0 in that zone (or inside the dungeon), 1 in a bordering zone, and so on. A known zone that can't be reached on foot (another continent) is "far"; an unknown zone or dungeon has no distance.
A listing is "nearby" when its distance is 0 or 1 (for a group: its closest member).
The distance is shown whether or not the Nearby filter is on: under the name and in the tooltip's distance line a group shows its farthest member, and the tooltip puts each member's own distance before their zone.

- Data: a table of classic zones by area id (English name + bordering zones) and a table of dungeons and raids by instance map id (entrance zones + English names). Blackrock Mountain's instances count as Blackrock Mountain, Burning Steppes and Searing Gorge.
- Names are matched in lower case. Localised names come from `C_Map.GetAreaInfo` and `GetRealZoneText(instanceID)` (the latter only if it answers differently per instance); the English names are the fallback.
- An activity's place: its `mapID` if known, else the longest known name found in its full or short name (so "Scarlet Monastery: Library" works).
- Only the activities you search for are checked when the listing has some of them; all of its activities otherwise. Distances are counted outward from the entrance zone(s) over the border table. No known place or zone means not nearby.

### 2.6 Whisper marks

- Sending a whisper (`CHAT_MSG_WHISPER_INFORM`) stores the time per name (lower case, realm removed). An answer from someone you whispered (`CHAT_MSG_WHISPER`) stores the answer time.
- For 3 hours a speech-bubble icon in your whisper colour follows their name in both lists, with a green `!` once they answered. The tooltip says how long ago.
- Secret chat values (in combat) are skipped.

### 2.7 Check location

A search result's zone can be old or missing. **Check location(s)** in the row menu asks /who where the leader and every member (not you) are now.

- The game only sends a /who from a click or key press, and the server throttles them. So the names wait in a queue: the menu click sends the first, then every click on a row and every key press while the window is open on the Group Finder tab sends the next, at most one every 10 seconds. A key press that sends a /who does not also search. Names checked in the last 30 seconds are not queued again. Closing the window drops the queue.
- Each /who is `n-"Name"` with results to the UI, not chat. The result whose name matches gives the zone; none means "not found" (offline or no such name). A /who with no answer in 8 seconds is given up. Who results go back to the UI only while the Who List shows. If Blizzard's window opens for these results, it is closed again without touching ours (6).
- A zone found this way replaces the search result's zone of that player (leader or member) for 10 minutes, also in later searches, so the zone under the name, distances (2.5) and Nearby use it.
- Progress: the search status line adds "Location check: N left (press any key)"; the row tooltip shows "Checking location: N to go, next in 7s (press any key)", or once done "Location checked 20s ago" plus ", N not found (offline?)".

## 3. Main window, Group Finder tab

Default size 960 × 560, at least 960 × 420, at most 1600 × 1200 and never bigger than the screen minus 20 px.
Position and size are saved. Escape closes it. It opens and closes with sounds like the character panel.

From top to bottom:

### 3.1 Title area

- Title "Looking For Group" in the theme's title colour: on a plaque centred on the top edge, or in the flat themes (Modern, Shadow) large at the top left, next to the eye, on a slim title strip.
- Top right, right to left: close button, gear (opens the settings window, 9), `?` (start the tour).
- Top left: the LFG eye icon (28 px), lit while you are listed, grey otherwise.
- A faint faction crest top right in the Horde and Alliance themes.

### 3.2 Search bar

The search bar and the filter bar (3.4) share one framed panel, with a faint line between the search row and the filter rows.

Left to right: **Category** dropdown, **Activity** dropdown, **Search** button, then one status line next to it: "Searching...", "Press Search to update" (green, only when auto search is off and the results are out of date), "Updated 12s ago", ticking every second.
Search languages and auto search are set in the settings window (9).

Dropdowns look like the old vanilla dropdown (left/middle/right art, arrow on the right, centred text), or in the flat themes a flat dark box with a thin line and left-aligned text. They open our own menu below them. A second click on the button closes the menu.

- Category menu: one radio item per category. Picking another category clears the picked activities.
- Activity menu: "Your listing" (green, only while listed: searches for what you are listed for), "Clear (search all)", a "Show all levels" checkbox (the menu rebuilds at once), a divider, then one checkbox per activity in its difficulty colour with `(lo-hi)` in grey. Text on the button: "All activities", the short name of the single pick, or "N activities selected".
- Search: needs a category. Searches the picked activities, or all of the category's (level filtered) activities when none is picked, in the languages picked in settings (your own when none is picked). The button greys out for 2 seconds. Starting a search clears the selection and scrolls to the top.

Auto search: the game only allows a search from a key press or click. While the window is open on the Group Finder tab (and the listing editor is closed), any key press searches again, at most every 5 seconds, without swallowing the key. Changing category, activity or language also searches (at most every 3 seconds). Opening the window with the LFG key searches when the last search is 5 seconds old. The status line does not hint at this; it keeps showing "Updated 12s ago". In combat the key listener is switched off.

### 3.3 Your listing

At the right end of the search row, right-aligned text before its buttons:

- Listed: "Listed: " (green) + up to 3 activity short names and "+N", plus your roles in grey when solo. Buttons **Edit Listing** and **Delist** (Delist is disabled in a group unless you lead).
- Not listed: "You are not listed." in grey and a **List Myself** button.
- Delisting plays the game's "denied" sound once the game confirms it.

### 3.4 Filter bar

Two rows. Top row, left to right:

- "Lvl:" min and max number boxes (2 digits).
- **Style** dropdown: "Any style", divider, the 4 playstyles as checkboxes. Text: "Any style", the style, or "N styles".
- **Nearby** checkbox with a tooltip.
- **Hide words** button ("Hide words (N)" when set). It opens a small popup under it with one line of text and an edit box ("e.g. service, unwanted, wts" as grey placeholder). Words are separated by commas, semicolons or new lines and apply while you type. Enter or Escape closes it.
- **Find** box, 180 px, right aligned next to Reset ("Find..." placeholder), applies while you type.
- **Reset** button, right aligned, only enabled when a filter is active.

Bottom row, left to right:

- **Groups** and **Players** checkboxes.
- "Class:" and one class icon toggle per class. Click: show only this class (full colour with a glow). Again: hide this class (icon with a red X). Again: off (grey, half transparent). Right-click: off. Tooltip: the class name and how it works.
- "Has:" and three role icon toggles (tank, healer, damage): groups that already have the role, players who can play it. Off: grey and half transparent. On: full colour with a glow.
- "Needs:" and three role icon toggles: groups that still need the role.

### 3.5 Column headers and list

Headers in the old Who-list tab style (flat themes: a thin line under the label), gold text, white with a sort arrow on the sorted column:

| Column   | Base width | Shows                                                                                                            |
| -------- | ---------- | ---------------------------------------------------------------------------------------------------------------- |
| Name     | 150        | leader name in class colour; crown icon for groups; friend, guild and whisper icons; "(you)" in green on your own. Under it, small: the distance tag (2.5: `0` to `8`, then `9+`, also for another continent; green to red) then the leader zone in grey |
| Lvl      | 32         | leader level (average for groups without one)                                                                    |
| Class    | 92         | class icon + class name                                                                                          |
| Roles    | 96         | a player's roles; for a group one icon per member by role (tank, healer, damage order), up to 5                  |
| Activity | 126        | activity text in its difficulty colour (light blue when it has no range)                                        |
| Group    | 104        | "solo" in grey; for up to 5-player activities a class icon per member (leader first, then by role) plus empty-slot icons; for raids "N/M" |
| Style    | 78         | playstyle in green                                                                                               |
| Note     | 200        | the description on up to two lines (line breaks become spaces), cut off with `...` when too long; full text in the tooltip |

- Columns sit side by side with 2 px gaps. Extra window width goes 25 % to Name, 25 % to Activity and 50 % to Note.
- Rows are 32 px. Each row has a 3 px bar in the leader's class colour on its left edge (grey when delisted). Alternate rows have a faint stripe, the mouse-over row a soft warm highlight, the selected row a gold tint with a gold line under it. Delisted listings are drawn grey with desaturated icons.
- The list is split into two collapsible sections, **Groups** and **Players**, each with a header bar fading out to the right (in the theme's inset colour), a plus/minus icon and the count in a small box; collapsing is saved. When you are in a group, Players comes first. Your own listing sits above both sections.
- Empty list text in the middle: "Searching...", "Search failed. Wait a moment and try again." (red), "Pick a category and press Search.", "No listings found." or "Your filters hide every listing.".
- Mouse wheel scrolls 3 rows; a slider on the right shows only when needed. Rows are added as the window grows.

Row clicks:

- Left click selects, again deselects. Double left click whispers (not on your own listing).
- Two small buttons at the right end of the Name column (fixed slots, so they line up): a spyglass (only when the log export can run) looks a player up in the companion app, like the row menu's Armory, and for a group sends every member, like "Armory: compare the whole group" ("Armory: <name>"); an X (not on your own row) hides the leader for an hour, like Hide 1h ("Hide <name> for 1 hour").
- Right click selects and opens the row menu: the name as title, Whisper, Invite (players only, not yourself, not delisted), Copy name, Check locations (groups) or Check location (players, not yourself) (2.7), Armory (when the log export can run), for groups of up to 10 "Armory: compare the whole group" and "Armory: <member>" per other member, "Hide for 1 hour", "Hide for good", Report....
- A header row click collapses or expands that section.

Row tooltip (to the right of the row):

- Name in class colour, "This listing was removed." in red when delisted, whisper times.
- Player: "Your friend", "In your guild", "Level 30 Mage", "Can play: Tank, Healer", zone, then the distance ("At Scarlet Monastery: Library", "2 zones from ...", "Far from ...") in the distance colour.
- Group: friend and guild counts, "3/5 members", one line per member (`*` before the leader, name, level in grey, on the right zone and role), "Needs: Healer" in green, then the distance line with "(farthest member)". Each member line has that member's distance tag before the zone.
- The description in quotes in gold, every activity (the ones you search for in light blue), "Playstyle: ...", "New player friendly", the location check line (2.7) in light blue, "Listed 5m ago", and the hint "Double-click to whisper. Right-click for options.".

**Copy name** opens a small box at the cursor with the name selected: "Press Ctrl+C to copy". Typing cannot change it; Ctrl+C (or Cmd+C), Enter and Escape close it.

### 3.6 Bottom bar

Left to right, all working on the selected row:

- **Whisper**: opens a whisper to them.
- **Saved msg**: whispers your saved message (9) at once and prints what was sent; disabled when none is saved. Tooltip shows the message, or how to set it.
- **Invite**: invites a selected player (not groups). When you are in a group without lead or assist it reads **Suggest** and the tooltip explains the leader gets asked.
- **Hide 1h**: hides the selected leader for an hour; they come back by themselves when it runs out (also across reloads).
- **Hide ~**: hides the selected leader for good.
- **Hidden (N)**: menu of hidden names (timed ones with "(42m left)" in grey), click one to bring it back; "Show everyone" when there are two or more. Disabled at 0.
- A count line: "N groups, M players" plus "(K filtered)" in grey.
- **Blizzard UI** button, bottom right: opens Blizzard's own window once (see 6).
- Resize grip in the bottom-right corner ("Drag to resize").

Buttons grow to fit their text.

### 3.7 Listing editor

**List Myself** / **Edit Listing** opens a solid page over the list (it also covers the filter bar and headers). The List Myself button hides while it is open.

- Title: "List Yourself" or "Edit Your Listing". An X in the top right closes it like Cancel.
- Left: a category dropdown, an "All levels" checkbox, and a scrollable box with one checkbox per activity (difficulty colour, `(lo-hi)`), "scroll for more" when it does not fit. Under it "N selected" or "No activity selected" in red.
- Right: "Your roles" with tank, healer and damage checkboxes with icons when solo, or a **Role Check** button in a group (enabled for leader and assistants, tooltip otherwise). "Playstyle" with 4 radio-like checkboxes in two columns, only changeable for a new listing ("Set when the listing is created."). "New player friendly" checkbox. "Voice Chat" dropdown (None, Discord when the client has it, In-game voice, Other). "Description": Blizzard's own description box, borrowed into our page while it is open and given back after (the game only accepts the description from its own box).
- Bottom: **List Me** / **Update** and **Cancel** buttons.
- Starting values: from your current listing, else from the activities you search for, playstyle "Relaxed", voice from the active voice channel, roles from `C_LFGListRoles.GetRoles`.
- Submit checks: only the leader may change a group listing, at least one activity, at least one role when solo. Then it sets your roles, creates or updates the listing, closes, and points the search filter at the listed activities ("Press Search to update", because the click was spent on the listing).

## 4. Who List tab

- In a framed panel: a search box ("Name, guild, zone or level (like 30-40)") and a **Who** button; Enter also searches. A tip line after it: "Tip: g-Guild, z-Zone, c-Class, r-Race, or a level like 25-30".
- Columns Name (228, class icon + class-coloured name + whisper mark), Lvl (36), Class (84), Race (84), Guild (160, `<Guild>`), Zone (rest). Sortable like the group list; default level descending; ties by name.
- Rows 20 px, same look as the group list. Tooltip: name, "Level 30 Human Mage", guild in green, zone, the click hint.
- Right click: Whisper, Invite (or Suggest Invite), Add Friend, Armory. Double click whispers.
- Bottom: Whisper, Invite, Add Friend, and "N players found" or "N players found (showing 50)".
- While the tab is shown, who results go to the UI, not chat. A `/who` typed in chat (only chat-origin searches, not other addons' hidden ones) opens our window on this tab with that text, when replacing Blizzard's window is on.
- The Group Finder controls hide on this tab; the listing editor closes.

Tabs look like the old character-panel tabs: the active one bright and slightly raised, the other dimmed. In the flat themes they are flat boxes side by side, the active one lighter.

## 5. Invite panel

While you are listed, a party invite shows a panel under Blizzard's invite popup with who is in that group, taken from your last search:

- Title "Group of <name>  3/5", activity in its colour, then up to 8 member rows (role icon, class icon, `*` for the leader, name in class colour, level, zone in grey, leader first then by role), "+N" for more.
- If the inviter is a solo player in the results: "<name> is not in a group yet." and their one row.
- Unknown: "Group of <name>" and "This group wasn't in your last search, so its members aren't known."
- "Needs: ..." in green from the role popup's role flags.
- It only reads Blizzard's popups (the role popup via a secure hook on its update function, the plain party invite dialog one frame after the event), never clicks anything, and hides with the popup. New results refresh it.

## 6. Replacing Blizzard's window

- The LFG key binding gets an override that clicks a hidden button of ours, so our window toggles instead (works in combat). Redone when bindings change, delayed until combat ends.
- When Blizzard's window shows anyway (micro button, minimap), it is made invisible at once and closed on the next frame, and ours toggles. When it popped up because of who results, ours opens on the Who List instead.
- **Blizzard UI** opens Blizzard's window once: through a secure button over ours that clicks Blizzard's minimap LFG button (so Blizzard's window is not tainted), else by calling its show function.
- `/lfgo replace` turns the whole takeover on or off.
- **Report...** guide: addons cannot report. It prints how to do it, makes the Blizzard UI button pulse, then outlines Blizzard's Browse tab and then the row of that listing ("Right-click, then Report", or "Scroll to find <name>"). It stops after 3 minutes, after a report, or when you close Blizzard's window.
- Never open Blizzard's shared menu frames (`MenuUtil`): all menus are our own frames.

## 7. Tour

A guided tour: a pulsing gold outline around one part of the window and a callout box beside the window (on the side with room) with a step counter, title, text, **Previous**, **Skip**, **Next** (**Finish** on the last) and "Don't show this again".
Steps: welcome (centred), search bar, your listing, filter bar, column headers, the list, the bottom buttons, the tabs. Steps whose target is hidden are skipped.
It runs once on the first open, from `?` and from `/lfgo tour`; closing the window ends it.

## 8. Themes

Picked in the settings window (9). The theme repaints everything at once, no reload, and is saved.

| Theme         | Look                                                                             |
| ------------- | -------------------------------------------------------------------------------- |
| Modern        | flat warm-dark panels with thin gold lines, flat buttons, title strip (default)  |
| Classic       | gold dialog border, dark background, black insets, gold accent                   |
| WoW: Forever  | the game's metal frame art and rock background, no plaque, line insets           |
| Horde         | red border and tint, Horde crest watermark                                       |
| Alliance      | blue border and tint, Alliance crest watermark                                   |
| Rusty         | copper border and tint                                                           |
| Guild colours | colours from your guild tabard (Classic when not in a guild)                     |
| Shadow        | flat near-black panels with thin grey lines, flat buttons, title strip, white title |

Painted parts: window, insets (list), wells (search and filter panel, activity box, description), solid panels (menus, popups, editor), title colour and place, plaque, title strip, watermark, and the widgets: buttons, dropdowns, column headers and tabs. The flat themes (Modern, Shadow) draw those widgets as flat boxes in colours taken from the theme's inset edge; the others use the game's art (red panel buttons and so on).

## 9. Settings window

The gear opens a small movable window next to the main window (over it when there is no room), titled "Settings", with an X. Escape closes it. Every change is saved at once.

- **Look**: Theme dropdown (8).
- **Searching**: Languages dropdown: title, "All languages", "Only my language", divider, one checkbox per language shown in its own name (English, Deutsch, Français, Español (EU), Español (AL), Português, Italiano, Русский, 한국어, 简体中文, 繁體中文). Button text: "All languages", "Only my language", the one language, or "N languages". A change searches again like the search bar does. "Search again when I press any key" checkbox (auto search, 3.2).
- **Messages**: "Saved message (this character)" edit box (placeholder `e.g. "Hi level 44 balance druid"`, saved while typing). "Whisper players when I invite them" checkbox and its message box: every invite sent from LFGogo (row menu, Group Invite, Who List) also whispers that message, when it is on and not empty, and not when the invite only asks your leader.
- **Window**: "Replace Blizzard's LFG window" (6), "Send results to the companion app" (log export on/off, 11; disabled when the client can't write the log) and under it "Write them to disk at once" (the padding).
- Bottom: **Reset window** (like `/lfgo resetwindow`) and **Show the tour**.

## 10. Slash commands

| Command                 | Does                                                   |
| ----------------------- | ------------------------------------------------------ |
| `/lfgo`                 | open or close the window                               |
| `/lfgo replace`         | turn replacing Blizzard's window on or off             |
| `/lfgo blizzard`        | open Blizzard's window once                            |
| `/lfgo settings`        | open the settings window (also `options`, `config`)    |
| `/lfgo tour`            | show the tour again                                    |
| `/lfgo unhide`          | show every hidden player again                         |
| `/lfgo resetwindow`     | window back to the middle at its normal size           |
| `/lfgo version`         | print the version                                      |
| `/lfgo help`            | list the commands                                      |
| `/lfgo export on\|off`  | turn the log export on or off                          |
| `/lfgo export pump`     | turn the log padding on or off                         |

## 11. Log export (companion protocol)

Unchanged from the existing companion protocol, so `companion/` keeps working.

- Lines are written with `C_Log.LogMessage` to `Logs\General.log`: `~LFGB1 <msgId> <part>/<parts> <data>`. Joining the data of one msgId gives one JSON object; parts are at most 1500 bytes and never split a UTF-8 character.
- JSON escapes `|` and `%` as `|` and `%` (both mean something to the client); keys are sorted; NaN and infinity become null.
- Types: `hello` (on login: protocol 1, addon version, region, session id, player, realm, locale, time), `snapshot_begin`/`entry`/`snapshot_end` (every search result set, with a sequence number), `update` (changed listings, collected for 1 second, only sent when the JSON really changed), `search_failed`, `lookup` (the Armory menu item: name, class, level, region, realm, time, `open` false for the "compare the whole group" bulk lookups).
- After real data, about 66 KB of `~LFGB0` padding lines push the client's log buffer to disk, at most once a second. Lookups always push.
- Region from `GetCurrentRegion`: 1 us, 2 kr, 3 eu, 4 tw, 5 cn.
- Settings in `LFGogoDB.export`: `enabled` (default on), `pump` (default on).

## 12. Saved settings (`LFGogoDB`)

| Key                         | Default                                         |
| --------------------------- | ----------------------------------------------- |
| `theme`                     | `"modern"`                                      |
| `sortKey`, `sortAsc`        | `"age"`, false                                  |
| `replaceBlizzard`           | true                                            |
| `showAllLevels`             | false                                           |
| `autoSearch`                | true                                            |
| `hideWords`                 | `""`                                            |
| `languages`                 | all languages, set on first load                |
| `category`, `activities`    | first category when the window opens, `{}`      |
| `hidden`                    | `{}`: name = `true` (for good) or end `time()`  |
| `contacted`                 | `{}` (whisper marks, 2.6)                       |
| `whispers`                  | `{}` (saved message per `Name-Realm`)           |
| `collapsed`                 | `{}` (`groups`, `players`)                      |
| `filters`                   | groups and players on, nothing else, hide delisted on; `has`, `needs`, `classes`, `noClasses` are `[KEY] = true` sets |
| `point`, `size`             | none (centre, 960 × 560)                        |
| `tourDone`                  | false                                           |
| `export`                    | `{ enabled = true, pump = true }`               |
| `inviteWhisper`             | `{ on = false, text = "" }`                     |
