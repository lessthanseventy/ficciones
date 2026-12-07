// Funes's face in his home's header: lib/funes-face-core.ts picks the state and holds the frames;
// this draws them as rows of markup, ticking only while the home is open.
import Gtk from "gi://Gtk?version=4.0"
import GLib from "gi://GLib?version=2.0"
import { createState, onCleanup, type Accessor } from "ags"
import { interval, type Timer } from "ags/time"
import { ROLE } from "../lib/palette"
import { funesState } from "../lib/funes-chat"
import { FRAMES, TICK_MS, faceState, frame, markup } from "../lib/funes-face-core"

const AWAY = GLib.build_filenamev([GLib.get_user_state_dir(), "funes-telegram", "away"])
// a dev-only override, for pictures of each state: FUNES_FACE=away|waits|thinking|idle
const FORCED = GLib.getenv("FUNES_FACE")

export default function FunesFace({ open, waits }: { open: Accessor<boolean>; waits: Accessor<number> }) {
  const rows = FRAMES.idle[0].map(() => createState(""))
  let tick = 0, timer: Timer | null = null
  const draw = () => {
    const s = faceState({ away: GLib.file_test(AWAY, GLib.FileTest.EXISTS), waits: waits.peek(), thinking: funesState.peek() === "thinking", forced: FORCED })
    const f = frame(s, tick++)
    for (let i = 0; i < f.length; i++) rows[i][1](markup(f[i], ROLE))
  }
  const run = () => {
    timer?.cancel(); timer = null
    if (open.peek()) { draw(); timer = interval(TICK_MS, draw) }
  }
  run()
  onCleanup(open.subscribe(run))
  onCleanup(() => timer?.cancel())
  return (
    <box cssClasses={["funes-face-art"]} orientation={Gtk.Orientation.VERTICAL}>
      {rows.map(([line]) => <label useMarkup label={line} xalign={0} />)}
    </box>
  )
}
