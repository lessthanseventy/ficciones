// Screenshots and recordings, off the rail's capture item. Shots go to ~/pictures/screenshots
// and the clipboard; a notice says where. Recordings (wf-recorder) go to ~/videos/recordings;
// the bar's REC cell shows one running, and the card offers stop. slurp for a region.
import GLib from "gi://GLib?version=2.0"
import { createState } from "ags"
import { execAsync, subprocess, type Process } from "ags/process"
import { logEvent } from "./log"
import { hypr } from "./hypr"
import { L, dispatchNow } from "./hyprlua"
import { isCaptureWindow } from "./capture-core"

const stamp = () => GLib.DateTime.new_now_local().format("%Y-%m-%d_%H.%M.%S")
const shotsDir = () => `${GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES) ?? `${GLib.get_home_dir()}/pictures`}/screenshots`
const recsDir = () => `${GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_VIDEOS) ?? `${GLib.get_home_dir()}/videos`}/recordings`

const notify = (summary: string, body: string, icon = "camera-photo-symbolic") =>
  execAsync(["notify-send", "-a", "capture", "-i", icon, summary, body]).catch(() => {})

/** The last slurp pick (`x,y wxh`), for a repeat shot of the same region; null until one lands. */
export const [lastRegion, setLastRegion] = createState<string | null>(null)

/** `x,y wxh` for a region (slurp), the last one, the focused monitor, or the active window; null if cancelled */
async function geometry(what: Target): Promise<string | null> {
  if (what === "region") {
    try {
      const g = (await execAsync(["slurp"])).trim() || null
      if (g) setLastRegion(g)
      return g
    } catch { return null }
  }
  if (what === "last") return lastRegion.peek()
  if (what === "window") {
    const c = hypr.focusedClient
    return c ? `${c.x},${c.y} ${c.width}x${c.height}` : null
  }
  const m = hypr.focusedMonitor
  return m ? `${m.x},${m.y} ${m.width}x${m.height}` : null
}

// The card's shots are grim's, as are the Print and Super+S keys: slurp picks a region; a window is
// its geometry; a monitor is its whole box. The clipboard is wl-copy's — it forks and holds the
// selection, where a capture tool that exits on copy loses it.
export type Sink = "file" | "clip" | "both"
export type Target = "region" | "last" | "monitor" | "window"
const clientOf = (address?: string) =>
  address ? hypr.get_client(address.replace(/^0x/, "")) ?? hypr.get_client(address) : hypr.focusedClient
/** the window's ext-foreign-toplevel-list identifier, which Hyprland reports as its `stableId` */
async function stableId(address: string): Promise<string> {
  const a = `0x${address.replace(/^0x/, "")}`
  const c = (JSON.parse(await execAsync(["hyprctl", "clients", "-j"])) as { address: string; stableId: string }[]).find((x) => x.address === a)
  if (!c) throw new Error(`no window ${a}`)
  return c.stableId
}
export async function screenshot(what: Target, sink: Sink = "both", address?: string) {
  GLib.mkdir_with_parents(shotsDir(), 0o755)
  const where = sink === "both" ? "file + clipboard" : sink === "file" ? shotsDir().replace(GLib.get_home_dir(), "~") : "clipboard"
  try {
    // a window is captured as itself (`grim -T`, ext-image-copy-capture), not as the screen region
    // it covers: one on another workspace, or parked past a monitor's edge by the scrolling layout,
    // comes out whole, with nothing scrolled or focused to get it
    let src: string[] | null
    if (what === "window") {
      const c = clientOf(address)
      src = c ? ["-T", await stableId(c.address)] : null
    } else {
      const g = await geometry(what)
      src = g ? ["-g", g] : null
    }
    if (!src) return
    // one grim to a file (a temp one when only the clipboard wants it), wl-copy from that
    const file = sink === "clip" ? `${GLib.get_tmp_dir()}/shot-${stamp()}.png` : `${shotsDir()}/${stamp()}.png`
    await execAsync(["grim", ...src, file])
    if (sink !== "file") await execAsync(["sh", "-c", `wl-copy --type image/png < "$1"${sink === "clip" ? ' && rm -f "$1"' : ""}`, "_", file])
    logEvent("shell", `screenshot (${what}) → ${where}`)
    notify("screenshot", where)
  } catch (e) { notify("screenshot failed", String(e), "dialog-error-symbolic") }
}

/** Every monitor as it is now, to a file in ~/pictures/screenshots: its path, or null when grim fails. */
export async function grab(): Promise<string | null> {
  GLib.mkdir_with_parents(shotsDir(), 0o755)
  const file = `${shotsDir()}/${stamp()}.png`
  try {
    await execAsync(["grim", file])
    return file
  } catch (e) {
    notify("screenshot failed", String(e), "dialog-error-symbolic")
    return null
  }
}

/** True from the pick until satty has exited: the F12 dropdown must not read the focus changes in between as a click away. */
export let annotating = false

/** a region shot opened in satty to mark up: Enter saves it to ~/pictures/screenshots, Ctrl+C copies it */
export async function annotate(what: Target = "region") {
  GLib.mkdir_with_parents(shotsDir(), 0o755)
  annotating = true
  try {
    if (what === "last" && !lastRegion.peek()) {
      notify("no region to repeat yet", "pick one", "dialog-information-symbolic")
      what = "region"
    }
    const before = hypr.focusedClient?.address
    const g = await geometry(what)
    // the picker's layer leaves the focus on whatever Hyprland picks next: back to where it was until satty maps
    if (before && hypr.focusedClient?.address !== before) dispatchNow(L.focusWindow(`address:0x${before.replace(/^0x/, "")}`))
    if (!g) return
    const raw = `${GLib.get_tmp_dir()}/shot-${stamp()}.png`
    await execAsync(["grim", "-g", g, raw])
    logEvent("shell", `screenshot (${what}) → annotate`)
    await execAsync(["satty", "--filename", raw, "--output-filename", `${shotsDir()}/${stamp()}-marked.png`,
      "--copy-command", "wl-copy", "--initial-tool", "arrow", "--actions-on-enter", "save-to-file,exit", "--early-exit"])
    GLib.unlink(raw)
  } catch (e) { notify("annotate failed", String(e), "dialog-error-symbolic") }
  finally { annotating = false }
}

let rec: Process | null = null
let recStarting = false
let recFile = ""
export const [recording, setRecording] = createState<string | null>(null)

export async function startRecording(what: "region" | "monitor") {
  // a second start while the first is still picking its region would spawn a second recorder
  if (rec || recStarting) return
  recStarting = true
  const g = await geometry(what).finally(() => { recStarting = false })
  if (!g) return
  GLib.mkdir_with_parents(recsDir(), 0o755)
  recFile = `${recsDir()}/${stamp()}_${what}.mp4`
  try {
    rec = subprocess(["wf-recorder", "-g", g, "-f", recFile], () => {}, () => {})
    rec.connect("exit", () => {
      rec = null
      setRecording(null)
      logEvent("shell", `recording saved → ${recFile.replace(GLib.get_home_dir(), "~")}`)
      notify("recording saved", recFile.replace(GLib.get_home_dir(), "~"), "camera-video-symbolic")
    })
    setRecording(what)
    logEvent("shell", `recording ${what}…`, "warn")
  } catch (e) { rec = null; notify("recording failed", String(e), "dialog-error-symbolic") }
}
/** SIGINT: wf-recorder finalises the file on it; `exit` above does the rest. */
export function stopRecording() { rec?.signal(2) }

/** True while a screenshot tool's window has the focus: the dropdown stays up and the panels give up the keyboard. */
export const [capturing, setCapturing] = createState(false)
hypr.connect("notify::focused-client", () => setCapturing(isCaptureWindow(hypr.focusedClient)))
