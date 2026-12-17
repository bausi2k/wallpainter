# Wallpainter user commands

Case-insensitive, anywhere in a message. Loaded on demand from `SKILL.md` §2.

| Command | Effect |
|---|---|
| `wp off` / `wp on` | Pause or resume the protocol. |
| `wp` | Reprint open decisions and the next list in chat (§9 format). |
| `wp open` | Open the board in the system browser (§3, step 4). |
| `wp new <title>` | Archive the board (rename `state.js` to `state-<YYYYMMDD-HHMM>.js`), start a fresh one. |
| `focus T3` | Make T3 the current topic. |
| `wp show` | Run `.wallpainter/wp.sh serve`, open the printed URL in its own tab of the embedded browser (`preview_start` with `url`) and remember the `tabId`; without one, use the system browser. |
| `wp help` | Point to the **Commands** card in the overview; chat gets one line. |
| `rt <key> - <text>` | Save a routine (`routine` event); `<key>` is the user's own short word, no 4-hex code, text only from the user. `rt <key>` runs its text as a task, `rt del <key>` removes it (`routine-del`). `up` is built in: `wp version`. |
| `wp limit <n>` | Raise or lower the open-topic limit: append `{"t":"board","limit":<n>}` (1 to 25, else refuse in one line). Default 5. Lowering below the current open count only blocks new topics. |
| `wp update` | Run `.wallpainter/wp.sh update` (add the skill folder as argument if it is not in a usual place); report its one line (`updated: old -> new` or `up to date`). It copies only the viewer and the helper, never `state.js`. Tell the user to reload the board tab. |
| `ran <ID> <n>` | The user ran the `n`-th code block (counted in reading order across the card) of card `<ID>` (`S42`, `D3`, `T2`): append `{"t":"ran","in":"<ID>","n":<n>}`. Never run the block yourself. Do the same without being asked when a `<bash-input>` message equals a block of the board exactly. |
| `wp version` | Run `.wallpainter/wp.sh version <skill-dir>`; report installed vs. newest in one line and show the printed update command. Never run the update yourself; the user runs it, then types `/wallpainter`. |
