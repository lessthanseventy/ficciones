// What is actually making sound: PipeWire's output streams in state "running" (pw-dump), read
// when PulseAudio's event stream names a stream, and every 10 s while one is running: a stream
// that goes idle without being corked says nothing. Mpris says PLAYING/Paused as the page feels like it — Floorp on a streaming
// site sat on Paused with the audio live — and AstalWp's stream state never
// leaves CREATING here, so this is the one honest signal. Per process, so a player can be
// matched to its stream (its Mpris bus name → pid, through the bus).
import Gtk from "gi://Gtk?version=4.0"
import Wp from "gi://AstalWp"
import { createState } from "ags"
import { execAsync, subprocess } from "ags/process"
import { interval, timeout, type Timer } from "ags/time"

/** pids with a running output stream */
export const [soundPids, setSoundPids] = createState<Set<number>>(new Set())
export const soundRunning = soundPids((s) => s.size > 0)

type Node = { info?: { state?: string; props?: Record<string, string | number> } }
function poll() {
  execAsync(["env", "PIPEWIRE_DEBUG=0", "pw-dump"]).then((out) => {
    const pids = new Set<number>()
    for (const n of JSON.parse(out) as Node[]) {
      const p = n.info?.props
      if (p?.["media.class"] === "Stream/Output/Audio" && n.info?.state === "running") pids.add(Number(p["application.process.id"] ?? 0))
    }
    const cur = soundPids.peek()
    if (cur.size !== pids.size || [...pids].some((x) => !cur.has(x))) setSoundPids(pids)
  }).catch(() => {})
}
// one read per burst: a track change is several events
let soon: Timer | null = null
const onEvent = (line: string) => {
  if (!line.includes("sink-input") || soon) return
  soon = timeout(150, () => { soon = null; poll() })
}
// without pactl (no pipewire-pulse) the old pace is the only signal there is
let evented = true
try { subprocess(["pactl", "subscribe"], onEvent, () => {}) } catch { evented = false }
// a stream that starts says so; one that goes idle does not, so only a sounding shell re-reads
interval(evented ? 10_000 : 2000, () => { if (!evented || soundPids.peek().size > 0) poll() })
poll()

// an Mpris bus name → its process; 0 while unresolved, -1 when the bus has no answer. Asked again
// after a while: a player that restarts keeps its bus name and takes a new pid
const PID_TTL = 30_000
const pidOf = new Map<string, { pid: number; at: number }>()
export function playerPid(busName: string | null | undefined): number {
  if (!busName) return -1
  const known = pidOf.get(busName)
  if (known && Date.now() - known.at < PID_TTL) return known.pid
  const put = (pid: number) => pidOf.set(busName, { pid, at: Date.now() })
  put(known?.pid ?? 0)
  execAsync(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", busName])
    .then((out) => put(Number(out.trim().split(/\s+/).pop() ?? 0)))
    .catch(() => put(-1))
  return known?.pid ?? 0
}
/** the player's process has a running output stream */
export const playerSounding = (busName: string | null | undefined, pids: Set<number>) => pids.has(playerPid(busName))

/**
 * The wheel's volume: 2 % a notch on the default speaker, capped at 100 % (the keys go to 150 %;
 * the wheel is for nudging). The OSD shows it. Every surface whose wheel means volume attaches this.
 */
export function volumeWheel(): Gtk.EventControllerScroll {
  const scroll = new Gtk.EventControllerScroll({ flags: Gtk.EventControllerScrollFlags.VERTICAL })
  scroll.connect("scroll", (_, __, dy) => {
    const speaker = Wp.get_default()?.defaultSpeaker
    if (!speaker) return false
    speaker.set_volume(Math.max(0, Math.min(1, speaker.volume + (dy > 0 ? -0.02 : 0.02))))
    return true
  })
  return scroll
}
