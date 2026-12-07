# Surfaces

Two surfaces, one generated palette.

| Surface | Where | Day-to-day job | Open it |
|---|---|---|---|
| **nvim-config** (Neovim) | `~/projects/nvim-config`, linked at `~/.config/nvim` | code · diffs · review | `nvim` |
| **shell** (astal) | `modules/desktop/shell` | rail, bar, launcher (`>` verbs), the deck, notifications, OSD, lock, theme toggle | always up (`astal-shell.service`) |

**Rule of thumb.** If it is about *the code* (read it, edit it, review the diff), you are in
Neovim. If it is *the machine* (volume, workspace, a verb, a toast), the shell.

## The shell's wheel

The scroll wheel means one thing per place, and the same thing wherever it appears.

| Over | The wheel does | Step |
|---|---|---|
| the rail's workspace strip | switch workspace | one per notch |
| the bar's window strip | focus the next or previous window in the strip, stopping at the ends | one per notch |
| the bar's battery cell | brightness | 5 % |
| the rail's volume item | volume | 2 %, capped at 100 % |
| the deck's now-playing cell | volume (the same function) | 2 %, capped at 100 % |
| anywhere else | nothing; the launcher has no wheel on purpose | |

## What opens on hover, what on click

| Cell | Opens on | Notes |
|---|---|---|
| the rail's workspace strip | click | goes to that workspace; `astal-shell pop ws N` shows its windows |
| every other bar and rail cell (clock, weather, volume, network, perf...) | click | sliding to a neighbour while one is open swaps at once |
| the deck's now-playing title | click | the media card |
| the deck's log, the Aleph | click | toggles the drawer, the dashboard |

The five quick toggles (wifi, bluetooth, do-not-disturb, awake, night light) are the rail foot's `quick` item, below volume: click it for a popover with the five. The dashboard keeps the full set.

The MACHINE card (home:switch, machine:update, the restarts, hypr:check and the two reports) is on the dashboard (Super+D). Click a row, or Tab to it and press Enter; j/k there are the log's. Its output prints under the rows.

The dwell, the grace after the pointer leaves and the hot edge are in Settings, under FEEL.

**The shell makes sound.** A short effect plays when a session starts waiting on you, when a long
turn lands, and when a deck timer or pomodoro phase ends (`lib/sfx.ts`, through `pw-play`).
Setting `sound.sfx` (Settings, "sound effects"; on by default) turns it off, and do-not-disturb
mutes it, as it mutes toasts. The WAVs live in `modules/desktop/shell/assets/sfx/`.

**The rail clock has its jokes.** It reads the time through `clockFace` (`lib/clock-core.ts`):
at 4:04 it says `404` (the time cannot be found), at 3:14 `π`.

**The bar has no orchestrator cell for now, and the deck pins no needs-you chips.** What waits on you
shows in Funes's home (below) and in arena; `SUPER+U` has no card to open until the
orchestrator's place in the UI is designed (idea #3452). When something asks you, a chat glyph and
the count sit among the bar's state glyphs; a click opens the home.

**`SUPER+N` is Funes's home**, the one you talk to: a sheet on the right edge (also opened by parking the
pointer there) with his face (long hair, drawn in text: a slow blink when idle, eyes moving while he
thinks, looking at you with a `!` when something waits on you, eyes shut with a `z` while you are
away), what waits on you, his chat, and the last
five notices from apps at the foot (one line per app and text, `×N` when repeated; a click dismisses;
notices that need you are not listed). The chat is his conversation read from his Claude transcript
(the newest `*.jsonl` in `~/.claude/projects/-home-<you>--local-share-funes/`) as text blocks you can
select: yours, his, and one dim line for each tool he ran or note a hook typed. A line typed in the entry
below and sent with Return is typed into his pane (`tmux -L funes send-keys`). `CTRL+T` swaps the blocks
for the raw terminal attached to his session (`tmux -L funes attach -t funes`), where a prompt or a long
tool output is seen, and back. `SUPER+M` opens the home with the entry focused, or focuses it when the
home is already open. `SUPER+N`, a click away, or Esc / q outside the chat closes it and
leaves the session running. The `funes` user unit keeps that session up from login
(`systemctl --user status funes`). Esc goes to Funes while the terminal has the keys.
Its settings (`modules/agents/funes-settings.json`) let it read the web and the personal connectors
and change nothing on the machine: it files wants and asks through babylon.

**`SUPER+SHIFT+B` says "this is wrong".** It takes every monitor as it is into
`~/pictures/screenshots` first, then opens the tell entry as `what is wrong ❯`; Enter files the
sentence with the screenshot's path as a want in this computer's project
(`babylon idea "<sentence>" --project Ficciones`). Esc files nothing, and the screenshot stays.

**Each item in `needs_you` is a row under WAITS ON YOU in the home**, not a desktop notice: its text, a
button for each action that is one command (it runs at once), and `arena`, which opens arena on the item
(`arena inbox` for one with no ticket) for what needs words or a pick. What only informs is greyed and
last; with nothing waiting the card says so in one line.
