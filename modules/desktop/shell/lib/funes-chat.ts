// Funes's conversation, read from his Claude transcript (the newest *.jsonl in his project
// directory) into turns: only what was appended since the last read, the last 200 kept.
import { createState } from "ags"
import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"
import { append, projectDir, state as stateOf, wholeLines, type Turn } from "./funes-chat-core"

const CWD = `${GLib.get_home_dir()}/.local/share/funes`
const DIR = `${GLib.get_home_dir()}/.claude/projects/${projectDir(CWD)}`

export const [turns, setTurns] = createState<Turn[]>([])
export const [funesState, setFunesState] = createState<"thinking" | "idle">("idle")

let file = ""
let offset = 0
const decoder = new TextDecoder()

function newest(): string {
  let best = ""
  let at = 0
  const en = Gio.File.new_for_path(DIR).enumerate_children("standard::name,time::modified", Gio.FileQueryInfoFlags.NONE, null)
  for (let i = en.next_file(null); i; i = en.next_file(null)) {
    const name = i.get_name()
    const t = i.get_attribute_uint64("time::modified")
    if (name.endsWith(".jsonl") && t >= at) { best = name; at = t }
  }
  return best ? `${DIR}/${best}` : ""
}

function refresh() {
  try {
    const path = newest()
    if (!path) return
    if (path !== file) { file = path; offset = 0; setTurns([]) }
    const f = Gio.File.new_for_path(path)
    const size = f.query_info("standard::size", Gio.FileQueryInfoFlags.NONE, null).get_size()
    if (size < offset) { offset = 0; setTurns([]) }
    if (size === offset) return
    const s = f.read(null)
    s.seek(offset, GLib.SeekType.SET, null)
    const bytes = s.read_bytes(size - offset, null).toArray()
    s.close(null)
    // only up to the last newline byte: a line still being written (or a short read, or a
    // character split across reads) is read again, whole, next time
    const end = bytes.lastIndexOf(10) + 1
    if (end === 0) return
    offset += end
    const { lines } = wholeLines(decoder.decode(bytes.subarray(0, end)))
    const next = append(turns.peek(), lines)
    setTurns(next)
    setFunesState(stateOf(next))
  } catch (e) { console.error("funes-chat:", String(e)) }
}

// Pinned like lib/board.ts's: a collected monitor goes silent. The directory may not exist until
// Funes has first run, so a missing one is read again on the next call of start().
let monitor: Gio.FileMonitor | null = null
let pending = 0

/** Begin watching the transcript; calling it again once the directory exists is harmless. */
export function startFunesChat() {
  if (!monitor) {
    try {
      monitor = Gio.File.new_for_path(DIR).monitor_directory(Gio.FileMonitorFlags.NONE, null)
      monitor.connect("changed", () => {
        if (pending) return
        pending = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 300, () => { pending = 0; refresh(); return GLib.SOURCE_REMOVE })
      })
    } catch (e) { console.error("funes-chat: no transcript directory yet:", String(e)) }
  }
  refresh()
}

const TMUX = ["tmux", "-L", "funes", "send-keys", "-t", "funes"]

function tmux(argv: string[], then?: () => void) {
  try {
    const p = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDERR_SILENCE)
    p.wait_async(null, (_, r) => {
      try { p.wait_finish(r) } catch { /* reported below */ }
      if (!p.get_successful()) return console.error(`funes-chat: ${argv.join(" ")} exited ${p.get_exit_status()}`)
      then?.()
    })
  } catch (e) { console.error("funes-chat:", String(e)) }
}

/** Type the human's line into Funes's pane and press Enter. */
export function sendToFunes(text: string) {
  tmux([...TMUX, "-l", "--", text], () => tmux([...TMUX, "Enter"]))
}
