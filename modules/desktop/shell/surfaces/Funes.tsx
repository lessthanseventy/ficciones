// Funes, the rail companion (Super+M, or its rail cell): a terminal on the right edge attached to its
// tmux session (`tmux -L funes`, kept up by the funes unit). Closing the pane detaches the client;
// the session runs on. A gjs without VTE for GTK4 gets a ghostty attached to the session instead.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import GLib from "gi://GLib?version=2.0"
import type Gio from "gi://Gio?version=2.0"
import Pango from "gi://Pango?version=1.0"
import { createRoot, createState } from "ags"
import { moveToFocusedMonitor } from "../lib/monitors"
import { armClickaway, closeAny, disarmClickaway, clickawayField } from "./Clickaway"
import { Panel } from "../lib/tui"
import { outside } from "../lib/launch"
import { ROLE } from "../lib/palette"

const ATTACH = ["tmux", "-L", "funes", "attach-session", "-t", "funes"]

// The typelib is imported by a name tsc cannot follow: the gate's `ags types` reads the installed
// ags, which has no VTE until a switch has put this package's in place.
const VTE = "gi://Vte?version=3.91"
type Terminal = Gtk.Widget & {
  spawn_async(pty: number, cwd: string, argv: string[], env: string[] | null, flags: GLib.SpawnFlags, setup: null, timeout: number,
    cancel: Gio.Cancellable | null, done: (t: unknown, pid: number, err: GLib.Error | null) => void): void
  feed(data: Uint8Array): void
  reset(clearTabstops: boolean, clearHistory: boolean): void
  set_font(font: Pango.FontDescription): void
  set_colors(fg: Gdk.RGBA, bg: Gdk.RGBA, palette: Gdk.RGBA[] | null): void
  connect(signal: "child-exited", done: () => void): number
}
type Vte = { Terminal: new () => Terminal; PtyFlags: { DEFAULT: number } }
let vte: Vte | null | undefined

async function loadVte(): Promise<Vte | null> {
  if (vte === undefined) {
    try { vte = (await import(VTE)).default as Vte } catch (e) { console.error("funes: no VTE, falling back to ghostty:", String(e)); vte = null }
  }
  return vte
}

let win: Astal.Window | null = null
let term: Terminal | null = null
let pid = 0
/** True while the pane is up, for the rail cell. */
export const [funesOpen, setFunesOpen] = createState(false)

const rgba = (hex: string) => { const c = new Gdk.RGBA(); c.parse(hex); return c }
const say = (line: string) => term?.feed(new TextEncoder().encode(`\r\n\x1b[2m${line}\x1b[0m\r\n`))

function attach(v: Vte) {
  if (!term) return
  term.reset(true, true)
  term.set_colors(rgba(ROLE.body), rgba(ROLE.ground), null)
  term.spawn_async(v.PtyFlags.DEFAULT, GLib.get_home_dir(), ATTACH, null, GLib.SpawnFlags.SEARCH_PATH, null, -1, null, (_t, p, err) => {
    if (err) say(`funes: ${err.message}`)
    else pid = p
  })
}

function hide() {
  if (!win?.visible) return
  win.visible = false
  win.keymode = Astal.Keymode.NONE
  setFunesOpen(false)
  disarmClickaway()
  // SIGHUP is a detach to a tmux client: the session keeps running
  if (pid) GLib.spawn_command_line_async(`kill -HUP ${pid}`)
  pid = 0
}

async function show() {
  const v = await loadVte()
  if (!v) return void outside(["ghostty", "--class=ficciones.funes", "-e", ...ATTACH]).catch((e) => console.error("funes:", String(e)))
  if (!win) createRoot(() => Funes(v))
  if (!win || !term) return
  closeAny()
  moveToFocusedMonitor(win)
  win.keymode = Astal.Keymode.EXCLUSIVE
  win.visible = true
  setFunesOpen(true)
  armClickaway(hide)
  attach(v)
  term.grab_focus()
}

export function toggleFunes() { if (win?.visible) hide(); else void show() }

function Funes(v: Vte) {
  const t = new v.Terminal()
  term = t
  t.hexpand = t.vexpand = true
  t.set_font(Pango.FontDescription.from_string("ComicShannsMono Nerd Font Mono 11"))
  t.connect("child-exited", () => {
    pid = 0
    if (win?.visible) say("funes: not attached. Is its unit up? systemctl --user status funes")
  })
  return (
    <window
      $={(self) => (win = self)}
      visible={false}
      cssClasses={["launcher", "funes"]}
      namespace="astal-shell-funes"
      name="funes"
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.NONE}
      exclusivity={Astal.Exclusivity.NORMAL}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.RIGHT | Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.LEFT}
      application={app}
    >
      <overlay>
        <box cssClasses={["clickaway-field"]} hexpand vexpand $={(self) => clickawayField(self, hide)} />
        <box $type="overlay" halign={Gtk.Align.END} valign={Gtk.Align.FILL}>
          <Panel title={"\u{f075}  FUNES"} cssClasses={["launch-pane", "focused", "funes-pane"]} vexpand>
            <box hexpand vexpand $={(self) => self.append(t)} />
          </Panel>
        </box>
      </overlay>
    </window>
  )
}
